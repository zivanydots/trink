local addonName, Trink = ...

-- These actions never depend on the current item. Secure buttons can keep using
-- the equipment slots in combat while their artwork is refreshed afterward.
local SLOTS = { 13, 14 }
local EMPTY_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local DEFAULT_SIZE = 40
local DRAG_STRIP = 8

BINDING_HEADER_TRINK = "Trink"
_G["BINDING_NAME_CLICK TrinkSlot1Button:LeftButton"] = "Use Trink slot 1"
_G["BINDING_NAME_CLICK TrinkSlot2Button:LeftButton"] = "Use Trink slot 2"

local bar
local buttons = {}
local holders = {}
local activeLayout = "horizontal"
local activeDragModifier = "ctrl"
local activeSettings
local reanchorAfterCombat = false
local previewActive = false
local previewNeedsClear = false

local function StoredSettings()
    return Trink.db or TrinkDB or {}
end

local function NormalizedSettings(settings)
    settings = type(settings) == "table" and settings or {}
    local size = math.floor((tonumber(settings.barSize) or DEFAULT_SIZE) + .5)
    size = math.max(24, math.min(64, size))
    local layout = settings.barLayout
    if layout ~= "vertical" and layout ~= "separate" then layout = "horizontal" end
    local modifier = settings.barDragModifier
    if modifier ~= "shift" and modifier ~= "alt" then modifier = "ctrl" end
    return size, layout, settings.barFrameVisible ~= false, modifier
end

local function DragModifierHeld()
    if activeDragModifier == "shift" then return IsShiftKeyDown and IsShiftKeyDown() end
    if activeDragModifier == "alt" then return IsAltKeyDown and IsAltKeyDown() end
    return IsControlKeyDown and IsControlKeyDown()
end

local function DragModifierLabel()
    return activeDragModifier == "shift" and "Shift"
        or activeDragModifier == "alt" and "Alt" or "Ctrl"
end

local function UpdateDragCovers()
    -- Combat visibility is controlled by the secure state driver below. Do not
    -- modify a frame covering an action button from insecure combat code.
    if InCombatLockdown() then return end
    local enabled = DragModifierHeld() == true
    for _, slot in ipairs(SLOTS) do
        local cover = buttons[slot] and buttons[slot].dragCover
        -- Keep receiving mouse-up after the modifier is released mid-drag.
        if cover then cover:EnableMouse(enabled or cover.dragging == true) end
    end
end

local function StopActiveDrag()
    for _, slot in ipairs(SLOTS) do
        local cover = buttons[slot] and buttons[slot].dragCover
        if cover and cover.dragging then
            cover.dragging = nil
            if activeLayout == "separate" then holders[slot]:StopMovingOrSizing()
            else bar:StopMovingOrSizing() end
        end
    end
end

local function UpdateIcons()
    if not bar or InCombatLockdown() then return end
    for _, slot in ipairs(SLOTS) do
        local button = buttons[slot]
        button.itemID = GetInventoryItemID("player", slot)
        button.icon:SetTexture(GetInventoryItemTexture("player", slot) or EMPTY_ICON)
        button.icon:SetDesaturated(button.itemID == nil)
    end
end

local function UpdateCooldowns()
    if not bar then return end
    for _, slot in ipairs(SLOTS) do
        local start, duration, enabled = GetInventoryItemCooldown("player", slot)
        CooldownFrame_Set(buttons[slot].cooldown, start, duration, enabled)
    end
end

function Trink:UpdateBarBindings()
    if not bar then return end
    for _, slot in ipairs(SLOTS) do
        local key = GetBindingKey and GetBindingKey("CLICK TrinkSlot" .. (slot - 12) .. "Button:LeftButton")
        local label = key and (GetBindingText and GetBindingText(key) or key) or ""
        buttons[slot].hotkey:SetText(label)
        if buttons[slot].previewHotkey then buttons[slot].previewHotkey:SetText(label) end
    end
end

-- Hover previews are artwork above the secure buttons. Their /use slot
-- actions, equipped-item icons, and cooldowns always remain unchanged.
function Trink:ShowBarPreview(plan, pulse)
    if not bar or InCombatLockdown() or type(plan) ~= "table" then return false end
    for _, slot in ipairs(SLOTS) do
        local button = buttons[slot]
        local id = tonumber(plan[slot])
        local icon = id and C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(id) or EMPTY_ICON
        button.previewIcon:SetTexture(icon)
        button.previewHotkey:SetText(button.hotkey:GetText() or "")
        -- Keep the planned item's artwork opaque so the equipped trinket
        -- cannot show through it. Only the border pulses.
        button.previewArt:SetAlpha(1)
        button.previewIcon:SetAlpha(1)
        if button.previewPulse then button.previewPulse:Stop() end
        if button.previewGlow then button.previewGlow:SetAlpha(pulse == false and .7 or 1) end
        button.previewArt:Show()
        if pulse ~= false and button.previewPulse then button.previewPulse:Play() end
    end
    previewActive = true
    previewNeedsClear = false
    return true
end

function Trink:ClearBarPreview()
    if not previewActive and not previewNeedsClear then return end
    previewActive = false
    -- The secure state driver hides the artwork's parent in combat. Clear its
    -- nonsecure child only after lockdown ends, avoiding protected-frame churn.
    if InCombatLockdown() then previewNeedsClear = true; return end
    previewNeedsClear = false
    for _, slot in ipairs(SLOTS) do
        local button = buttons[slot]
        if button and button.previewArt then
            if button.previewPulse then button.previewPulse:Stop() end
            if button.previewGlow then button.previewGlow:SetAlpha(1) end
            button.previewArt:SetAlpha(1)
            button.previewArt:Hide()
        end
    end
end

Trink.HideBarPreview = Trink.ClearBarPreview

local function SaveLayoutPosition(key, slot, frame)
    if not Trink.db or InCombatLockdown() then return end
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    local position = { point = point, relativePoint = relativePoint, x = x, y = y }
    local saved = type(TrinkDB) == "table" and TrinkDB or Trink.db
    if slot then
        saved.barButtonPositions = type(saved.barButtonPositions) == "table" and saved.barButtonPositions or {}
        saved.barButtonPositions[slot] = position
        if Trink.db ~= saved then
            Trink.db.barButtonPositions = type(Trink.db.barButtonPositions) == "table"
                and Trink.db.barButtonPositions or {}
            Trink.db.barButtonPositions[slot] = position
        end
    else
        saved[key] = position
        if Trink.db ~= saved then Trink.db[key] = position end
    end
end

local function SavePosition()
    SaveLayoutPosition("barPosition", nil, bar)
end

local function RestoreBarPosition()
    local position = StoredSettings().barPosition
    bar:ClearAllPoints()
    if type(position) == "table" and type(position.x) == "number"
        and type(position.y) == "number" and type(position.point) == "string" then
        bar:SetPoint(position.point, UIParent, position.relativePoint or position.point,
            position.x, position.y)
    else
        bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
    end
end

local function InitialSeparatePosition(holder, slot, size)
    local x, y = holder:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if x and y and parentX and parentY then
        return { point = "CENTER", relativePoint = "CENTER", x = x - parentX, y = y - parentY }
    end
    local offset = (size + 4) / 2
    return { point = "BOTTOM", relativePoint = "BOTTOM",
        x = slot == 13 and -offset or offset, y = 180 }
end

function Trink:ApplyBarSettings(settings)
    if not bar or InCombatLockdown() then return false end
    activeSettings = settings
    local size, layout, frameVisible, modifier = NormalizedSettings(settings)
    local separate = layout == "separate"
    local initialPositions = {}
    if separate then
        for _, slot in ipairs(SLOTS) do
            initialPositions[slot] = InitialSeparatePosition(holders[slot], slot, size)
        end
    end
    activeLayout = layout
    activeDragModifier = modifier
    local framed = frameVisible and not separate
    if layout == "vertical" then
        bar:SetSize(size + (framed and 8 or 0), size * 2 + (framed and 26 or 24))
    else
        bar:SetSize(size * 2 + (framed and 12 or 4), size + (framed and 22 or 12))
    end
    RestoreBarPosition()
    bar:SetBackdropColor(.055, .055, .055, framed and .94 or 0)
    bar:SetBackdropBorderColor(.57, .44, .1, framed and 1 or 0)
    bar.title:SetShown(framed)

    local saved = StoredSettings()
    local positions = type(saved.barButtonPositions) == "table" and saved.barButtonPositions or {}
    for index, slot in ipairs(SLOTS) do
        local holder = holders[slot]
        local button = buttons[slot]
        holder:SetSize(size, size + DRAG_STRIP)
        button:SetSize(size, size)
        -- In grouped layouts only the bar is clamped. Clamping each holder
        -- separately lets a temporary smaller screen pull the icons apart.
        holder:SetClampedToScreen(separate)
        holder:ClearAllPoints()
        if separate then
            local position = positions[slot] or initialPositions[slot]
                or InitialSeparatePosition(holder, slot, size)
            if type(position) == "table" and type(position.point) == "string"
                and type(position.x) == "number" and type(position.y) == "number" then
                holder:SetPoint(position.point, UIParent, position.relativePoint or position.point,
                    position.x, position.y)
            else
                local offset = (size + 4) / 2
                holder:SetPoint("BOTTOM", UIParent, "BOTTOM", index == 1 and -offset or offset, 180)
            end
        else
            local x = framed and 4 or (layout == "vertical" and 0 or (index - 1) * (size + 4))
            local y = framed and (layout == "vertical" and -10 - (index - 1) * (size + 4) or -10)
                or (layout == "vertical" and -(index - 1) * (size + 12) or 0)
            if framed and layout == "horizontal" then x = 4 + (index - 1) * (size + 4) end
            holder:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
        end
        -- The slot outline belongs to the button. The setting only controls
        -- the shared Trink backing around the pair of icons.
        button.border:Show()
        button.hotkey:SetWidth(size - 4)
        button.hotkey:SetJustifyH("RIGHT")
        button.hotkey:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size <= 28 and 8 or 10, "OUTLINE")
        if button.previewLabel then
            button.previewLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
                size <= 28 and 6 or size <= 36 and 7 or 8, "OUTLINE")
        end
        if button.previewHotkey then
            button.previewHotkey:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
                size <= 28 and 7 or 8, "OUTLINE")
        end
        button.icon:ClearAllPoints()
        button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    end
    bar:SetShown(not separate)
    UpdateDragCovers()
    return true
end

local function CreateBar()
    if bar then return end
    bar = CreateFrame("Frame", "TrinkButtonBar", UIParent, "BackdropTemplate")
    bar:SetSize(92, 62)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    bar:SetBackdropColor(.055, .055, .055, .94)
    bar:SetBackdropBorderColor(.57, .44, .1, 1)
    local settings = StoredSettings()
    RestoreBarPosition()

    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOP", bar, "TOP", 0, -1)
    title:SetText("Trink")
    title:SetTextColor(1, .82, 0)
    bar.title = title
    bar:SetScript("OnDragStart", function(self)
        if activeLayout ~= "separate" and not InCombatLockdown() then self:StartMoving() end
    end)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if activeLayout ~= "separate" then SavePosition() end
    end)
    bar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Trink button bar")
        GameTooltip:AddLine("Hold " .. DragModifierLabel() .. " and drag an icon to move the bar.",
            .8, .8, .8, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)

    for index, slot in ipairs(SLOTS) do
        local holder = CreateFrame("Frame", "TrinkSlot" .. index .. "Holder", UIParent)
        holder:SetSize(DEFAULT_SIZE, DEFAULT_SIZE + DRAG_STRIP)
        holder:SetPoint("TOPLEFT", bar, "TOPLEFT", 4 + (index - 1) * 44, -10)
        holder:SetFrameStrata("MEDIUM")
        holder:SetFrameLevel(bar:GetFrameLevel() + 2)
        holder:SetMovable(true)
        holder:SetClampedToScreen(true)
        holder:RegisterForDrag("LeftButton")
        holder:EnableMouse(true)
        holder:SetScript("OnDragStart", function(self)
            if InCombatLockdown() then return end
            if activeLayout == "separate" then self:StartMoving()
            else bar:StartMoving() end
        end)
        holder:SetScript("OnDragStop", function(self)
            if activeLayout == "separate" then
                self:StopMovingOrSizing()
                SaveLayoutPosition("barButtonPositions", slot, self)
            else
                bar:StopMovingOrSizing()
                SavePosition()
            end
        end)
        holder:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Trink slot " .. index)
            GameTooltip:AddLine("Hold " .. DragModifierLabel() .. " and drag this icon to move " ..
                (activeLayout == "separate" and "this button." or "the bar."), .8, .8, .8, true)
            GameTooltip:Show()
        end)
        holder:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local button = CreateFrame("Button", "TrinkSlot" .. index .. "Button", holder,
            "SecureActionButtonTemplate")
        button:SetSize(DEFAULT_SIZE, DEFAULT_SIZE)
        button:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -DRAG_STRIP)
        button:RegisterForClicks("AnyDown")
        button:SetAttribute("useOnKeyDown", true)
        button:SetAttribute("*type1", "macro")
        button:SetAttribute("*macrotext1", "/use " .. slot)

        local border = button:CreateTexture(nil, "BACKGROUND")
        border:SetAllPoints(button)
        border:SetColorTexture(.57, .44, .1, 1)
        button.border = border
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        icon:SetTexture(EMPTY_ICON)
        icon:SetTexCoord(.055, .945, .055, .945)
        button.icon = icon

        local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:EnableMouse(false)
        if cooldown.SetDrawBling then cooldown:SetDrawBling(false) end
        if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(false) end
        button.cooldown = cooldown

        local overlay = CreateFrame("Frame", nil, button)
        overlay:SetAllPoints(button)
        overlay:SetFrameLevel(cooldown:GetFrameLevel() + 1)
        overlay:EnableMouse(false)
        local number = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        number:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 2)
        number:SetText(index)
        number:SetTextColor(1, .82, 0)
        local hotkey = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hotkey:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
        hotkey:SetTextColor(1, .95, .75)
        button.hotkey = hotkey

        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.itemID then
                GameTooltip:SetHyperlink("item:" .. self.itemID)
            else
                GameTooltip:SetText("Trink slot " .. index .. " is empty")
            end
            GameTooltip:AddLine("Uses equipped trinket slot " .. index .. ".", .8, .8, .8)
            if not InCombatLockdown() then
                GameTooltip:AddLine("Hold " .. DragModifierLabel() .. " and drag to move.",
                    .8, .8, .8)
            end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- A physical modifier-click hits this transparent cover rather than
        -- the secure action button. Keyboard CLICK bindings still target the
        -- secure button directly, including bindings with the same modifier.
        local dragCover = CreateFrame("Frame", nil, holder, "SecureHandlerStateTemplate")
        dragCover:SetAllPoints(button)
        dragCover:SetFrameLevel(overlay:GetFrameLevel() + 1)
        dragCover:EnableMouse(false)
        dragCover:RegisterForDrag("LeftButton")
        -- The physical mouse cover disappears in combat without an insecure
        -- Show/Hide or EnableMouse call. The secure button then receives clicks.
        RegisterStateDriver(dragCover, "visibility", "[combat] hide; show")
        dragCover:SetScript("OnDragStart", function(self)
            if InCombatLockdown() or not DragModifierHeld() then return end
            self.dragging = true
            if activeLayout == "separate" then holder:StartMoving()
            else bar:StartMoving() end
        end)
        dragCover:SetScript("OnDragStop", function(self)
            if not self.dragging then return end
            self.dragging = nil
            if activeLayout == "separate" then
                holder:StopMovingOrSizing()
                SaveLayoutPosition("barButtonPositions", slot, holder)
            else
                bar:StopMovingOrSizing()
                SavePosition()
            end
            UpdateDragCovers()
        end)
        dragCover:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Move Trink slot " .. index)
            GameTooltip:AddLine("Drag this icon to move " ..
                (activeLayout == "separate" and "this button." or "both buttons."), .8, .8, .8, true)
            GameTooltip:Show()
        end)
        dragCover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button.dragCover = dragCover

        local preview = CreateFrame("Frame", nil, holder, "SecureHandlerStateTemplate")
        preview:SetAllPoints(button)
        preview:SetFrameLevel(dragCover:GetFrameLevel() + 1)
        preview:EnableMouse(false)
        RegisterStateDriver(preview, "visibility", "[combat] hide; show")
        local previewArt = CreateFrame("Frame", nil, preview)
        previewArt:SetAllPoints(preview)
        previewArt:EnableMouse(false)
        previewArt:Hide()
        local previewIcon = previewArt:CreateTexture(nil, "ARTWORK")
        previewIcon:SetPoint("TOPLEFT", previewArt, "TOPLEFT", 2, -2)
        previewIcon:SetPoint("BOTTOMRIGHT", previewArt, "BOTTOMRIGHT", -2, 2)
        previewIcon:SetTexCoord(.055, .945, .055, .945)
        previewIcon:SetAlpha(1)
        local previewGlow = CreateFrame("Frame", nil, previewArt)
        previewGlow:SetAllPoints(previewIcon)
        previewGlow:EnableMouse(false)
        for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local glow = previewGlow:CreateTexture(nil, "OVERLAY")
            glow:SetColorTexture(1, .82, 0, .95)
            if edge == "TOP" then
                glow:SetPoint("TOPLEFT", previewGlow, "TOPLEFT", 0, 0)
                glow:SetPoint("TOPRIGHT", previewGlow, "TOPRIGHT", 0, 0)
                glow:SetHeight(2)
            elseif edge == "BOTTOM" then
                glow:SetPoint("BOTTOMLEFT", previewGlow, "BOTTOMLEFT", 0, 0)
                glow:SetPoint("BOTTOMRIGHT", previewGlow, "BOTTOMRIGHT", 0, 0)
                glow:SetHeight(2)
            elseif edge == "LEFT" then
                glow:SetPoint("TOPLEFT", previewGlow, "TOPLEFT", 0, 0)
                glow:SetPoint("BOTTOMLEFT", previewGlow, "BOTTOMLEFT", 0, 0)
                glow:SetWidth(2)
            else
                glow:SetPoint("TOPRIGHT", previewGlow, "TOPRIGHT", 0, 0)
                glow:SetPoint("BOTTOMRIGHT", previewGlow, "BOTTOMRIGHT", 0, 0)
                glow:SetWidth(2)
            end
        end
        local previewLabel = previewArt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        previewLabel:SetPoint("BOTTOM", previewArt, "BOTTOM", 0, 3)
        previewLabel:SetText("PREVIEW")
        previewLabel:SetTextColor(1, .82, 0)
        previewLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        local previewHotkey = previewArt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        previewHotkey:SetPoint("TOPRIGHT", previewArt, "TOPRIGHT", -3, -3)
        previewHotkey:SetTextColor(1, .95, .75)
        previewHotkey:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        button.previewIcon = previewIcon
        button.previewArt = previewArt
        button.previewGlow = previewGlow
        button.previewHotkey = previewHotkey
        button.previewLabel = previewLabel
        if previewGlow.CreateAnimationGroup then
            local pulse = previewGlow:CreateAnimationGroup()
            if pulse and pulse.CreateAnimation then
                local fade = pulse:CreateAnimation("Alpha")
                if fade then
                    -- Pulse only the gold outline; the planned item stays
                    -- fully visible above the equipped icon underneath.
                    fade:SetFromAlpha(.2)
                    fade:SetToAlpha(1)
                    fade:SetDuration(.6)
                    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
                    pulse:SetLooping("BOUNCE")
                    button.previewPulse = pulse
                end
            end
        end

        buttons[slot] = button
        holders[slot] = holder
    end

    Trink.bar = bar
    Trink.barButtons = buttons
    Trink.barHolders = holders
    Trink:ApplyBarSettings(settings)
    UpdateIcons()
    UpdateCooldowns()
    Trink:UpdateBarBindings()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        CreateBar()
        events:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "MODIFIER_STATE_CHANGED",
            "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED",
            "BAG_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN",
            "SPELL_UPDATE_COOLDOWN", "UPDATE_BINDINGS" }) do
            events:RegisterEvent(name)
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "PLAYER_REGEN_ENABLED" then
        UpdateIcons()
    end
    if event == "UPDATE_BINDINGS" then Trink:UpdateBarBindings() end
    if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if InCombatLockdown() then reanchorAfterCombat = true
        else Trink:ApplyBarSettings(activeSettings or StoredSettings()) end
    elseif event == "PLAYER_REGEN_ENABLED" and reanchorAfterCombat then
        reanchorAfterCombat = false
        Trink:ApplyBarSettings(activeSettings or StoredSettings())
    end
    if event == "PLAYER_REGEN_DISABLED" then
        StopActiveDrag()
        Trink:ClearBarPreview()
    end
    if event == "PLAYER_REGEN_ENABLED" and previewNeedsClear then Trink:ClearBarPreview() end
    if event == "MODIFIER_STATE_CHANGED" or event == "PLAYER_REGEN_DISABLED"
        or event == "PLAYER_REGEN_ENABLED" then UpdateDragCovers() end
    if event ~= "UPDATE_BINDINGS" and event ~= "MODIFIER_STATE_CHANGED" then UpdateCooldowns() end
end)
