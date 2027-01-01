local addonName, Trink = ...

-- These actions never depend on the current item. Secure buttons can keep using
-- the equipment slots in combat while their artwork is refreshed afterward.
local SLOTS = { 13, 14 }
local DISPLAY_SLOTS = { 13, 14, 16 }
local EMPTY_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local DEFAULT_SIZE = 40
local DRAG_STRIP = 8
local RIDING_ENCHANTS = { [8] = 464, [10] = 930 }
local SPEED_STEPS, SPEED_STEP_TIME = 8, .05

BINDING_HEADER_TRINK = "Trink"
_G["BINDING_NAME_CLICK TrinkSlot1Button:LeftButton"] = "Use Trink slot 1"
_G["BINDING_NAME_CLICK TrinkSlot2Button:LeftButton"] = "Use Trink slot 2"

local bar
local buttons = {}
local holders = {}
local activeLayout = "horizontal"
local activeDragModifier = "ctrl"
local activeSettings
local barExtension, extendBefore = 0, false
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

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function HasRidingEnchant(slot)
    if not GetInventoryItemLink then return false end
    local link = Public(GetInventoryItemLink("player", slot))
    if type(link) ~= "string" then return false end
    local enchant = link:match("item:%d+:(%d+)")
    return tonumber(enchant) == RIDING_ENCHANTS[slot]
end

local function EquippedSpeedTrinkets()
    if not GetInventoryItemID then return nil end
    local first = Public(GetInventoryItemID("player", 13))
    local second = Public(GetInventoryItemID("player", 14))
    if not (Trink:IsSpeedTrinket(first) or Trink:IsSpeedTrinket(second)) then return nil end
    local zone, subzone = Public(GetZoneText()), Public(GetSubZoneText())
    local instance = GetInstanceInfo and Public(GetInstanceInfo())
    if zone == "Deeprun Tram" or subzone == "Deeprun Tram" or instance == "Deeprun Tram" then
        -- Keep passenger and mount stats hidden even when the Movement ticker
        -- shares a speed sample with a manually equipped riding trinket.
        local state = Trink.movementState
        local continued = state and state.resumeRunAt and state.running
        if (IsPlayerMoving and not continued and Public(IsPlayerMoving()) ~= true) or Public(IsMounted and IsMounted()) then
            return nil
        end
        if not Trink.MOVEMENT_TRINKETS[first] then first = nil end
        if not Trink.MOVEMENT_TRINKETS[second] then second = nil end
    end
    return first, second, zone, subzone, instance
end

local function SpeedDetails(first, second, zone, subzone, instance)
    if not (Trink:IsRidingTrinket(first) or Trink:IsRidingTrinket(second)) then return nil end
    local _, full = Trink:TravelSpeed()
    if not full then return nil end
    local mounted = Public(IsMounted and IsMounted()) == true
    local bonuses = {}
    local known = 0
    if mounted then
        local rose, carrot, boots
        known, rose, carrot, boots = Trink:RidingBonuses(first, second, HasRidingEnchant(8), zone, subzone, instance)
        if rose > 0 then bonuses[#bonuses + 1] = { "Desert Rose", rose } end
        if carrot > 0 then bonuses[#bonuses + 1] = { "Carrot on a Stick", carrot } end
        if boots > 0 then bonuses[#bonuses + 1] = { "Mithril Spurs", boots } end
    end
    local gloves = mounted and Public(GetInventoryItemID("player", 10))
    local outrider = gloves == Trink.OUTRIDER_GLOVES
    local footwraps = mounted and Public(GetInventoryItemID("player", 8)) == 282631
    if gloves == 284266 and zone == "Winterspring" then
        local bonus = Trink.TRAVEL_BONUSES.wintersaber
        bonuses[#bonuses + 1] = { "Wintersaber gloves", bonus }
        known = known + bonus
    end
    if mounted and (zone == "Western Plaguelands" or zone == "Eastern Plaguelands") then
        local pieces = (Public(GetInventoryItemID("player", 15)) == 284100 and 1 or 0)
            + (Public(GetInventoryItemID("player", 16)) == 284101 and 1 or 0)
            + ((Public(GetInventoryItemID("player", 11)) == 284102
                or Public(GetInventoryItemID("player", 12)) == 284102) and 1 or 0)
        if pieces >= 2 then
            local bonus = Trink.TRAVEL_BONUSES.rider
            bonuses[#bonuses + 1] = { "Rider of the Plaguelands", bonus }
            known = known + bonus
        end
    end
    local ridingSkill = mounted and HasRidingEnchant(10)
    local expected = known + (ridingSkill and 2 or 0)
    -- WoW already includes the Gift in full speed. Separate it before
    -- comparing the two glove effects and inferring the mount tier.
    local gift = mounted and Trink:HasGalloping() and Trink.TRAVEL_BONUSES.gift or 0
    local remaining = full - 100 - expected - gift
    local mount = mounted and (math.abs(remaining - 60) <= math.abs(remaining - 100) and 60 or 100)
    local measured = full - 100 - (mount or 0) - gift
    -- The built-in 5% competes with the usual riding bonuses. Never add it
    -- on top of the enchant, spurs or trinkets. WoW supplies the total.
    if (outrider or footwraps) and (measured == 5 or expected < 5) then
        bonuses = { { outrider and "Outrider's Gloves" or "Xorothian Footwraps", 5 } }
        known = 5
    elseif ridingSkill and not (outrider and measured == known) then
        bonuses[#bonuses + 1] = { outrider and "Riding Skill" or "Riding gloves", 2 }
        known = expected
    end
    if gift > 0 then bonuses[#bonuses + 1] = { "Gift of Galloping", gift } end
    local other = measured - known
    return { full = full, mount = mount, bonuses = bonuses, other = other }
end

-- Render the hovered trinket as text. Setting an item hyperlink on the
-- visible tooltip also invites WoW to compare both equipped slots.
function Trink:SetTrinketDetails(tooltip, id, link)
    local name = C_Item and C_Item.GetItemNameByID and Public(C_Item.GetItemNameByID(id))
    tooltip:SetText(name or ("Item #" .. id), 1, .82, 0)
    if not C_TooltipInfo then return end
    local data = link and C_TooltipInfo.GetHyperlink and Public(C_TooltipInfo.GetHyperlink(link))
        or C_TooltipInfo.GetItemByID and Public(C_TooltipInfo.GetItemByID(id))
    local lines = data and Public(data.lines)
    if not lines then return end
    for index = 2, #lines do
        local line = lines[index]
        local value = Public(line.leftText)
        if type(value) == "string" and value:match("%S")
            and not value:match("^Item Level") and not value:match("^Binds ")
            and not value:match("^Unique") and not value:match("^Requires Level")
            and not value:match("^Sell Price") and value ~= "Trinket" then
            local color = Public(line.leftColor)
            tooltip:AddLine(value, color and color.r or .9,
                color and color.g or .9, color and color.b or .9, true)
        end
    end
end

local function ShowButtonTooltip(button, index)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    local id = Public(GetInventoryItemID and GetInventoryItemID("player", button.slot))
    if not id then
        GameTooltip:SetText("Slot " .. index .. " is empty", 1, .82, 0)
    else
        Trink:SetTrinketDetails(GameTooltip, id)
        if Trink:IsRidingTrinket(id) then
            local speed = SpeedDetails(EquippedSpeedTrinkets())
            if speed then
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine("Base movement speed", "100%", 1, 1, 1, 1, 1, 1)
                if speed.mount then
                    GameTooltip:AddDoubleLine("Mount", speed.mount .. "%", 1, 1, 1, 1, 1, 1)
                end
                for _, bonus in ipairs(speed.bonuses) do
                    GameTooltip:AddDoubleLine(bonus[1], bonus[2] .. "%", 1, 1, 1, 1, 1, 1)
                end
                if speed.other ~= 0 then
                    GameTooltip:AddDoubleLine("Other effects", (speed.other > 0 and "+" or "")
                        .. speed.other .. "%", 1, 1, 1, 1, 1, 1)
                end
                GameTooltip:AddDoubleLine("Total", speed.full .. "%", 1, .82, 0, 1, .82, 0)
            end
        end
    end
    local temporary = Trink:OnUsePick(button.slot)
    if temporary then
        GameTooltip:AddLine(temporary.effectExpires and "Waiting for the effect to end." or "Equipped until used.", 1, 1, 1)
    end
    if not InCombatLockdown() then
        GameTooltip:AddLine(temporary and "Right-click to change or cancel."
            or "Right-click to choose an on-use trinket.", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local speedShown, speedTarget, speedToken = nil, nil, 0
local badgeFirst, badgeSecond

local function BarTooltipOwner(owner)
    if not owner then return false end
    if owner == bar then return true end
    for _, slot in ipairs(DISPLAY_SLOTS) do
        local button = buttons[slot]
        if owner == button or owner == holders[slot]
            or button and owner == button.dragCover then return true end
    end
    return false
end

local function HideOwnedTooltip(owner)
    if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == owner then
        GameTooltip:Hide()
    end
end

local function HideStaleBarTooltip()
    if not (GameTooltip and GameTooltip.GetOwner and GameTooltip.IsShown
        and GameTooltip:IsShown()) then return end
    local owner = GameTooltip:GetOwner()
    if BarTooltipOwner(owner) and owner.IsMouseOver
        and Public(owner:IsMouseOver()) == false then GameTooltip:Hide() end
end

local function PaintSpeed(value, restart, counting)
    for _, slot in ipairs(SLOTS) do
        local button = buttons[slot]
        local show = value ~= nil and ((slot == 13 and badgeFirst) or (slot == 14 and badgeSecond))
        local text = show and value .. "%" or ""
        if text ~= button.speedBadge:GetText() or restart then
            button.speedFadeToken = (button.speedFadeToken or 0) + 1
            local token = button.speedFadeToken
            button.speedFade:Stop()
            button.speedFrame:SetAlpha(1)
            button.speedBadge:SetText(text)
            button.speedFrame:SetShown(show == true)
            if text == "0%" and not counting then
                C_Timer.After(5, function()
                    if button.speedFadeToken ~= token then return end
                    button.speedFade:Play()
                    C_Timer.After(1, function()
                        if button.speedFadeToken == token then button.speedFrame:Hide() end
                    end)
                end)
            end
        end
    end
end

local function CountToSpeed(value)
    speedToken = speedToken + 1
    local token = speedToken
    if value == nil then
        speedShown = nil
        PaintSpeed(nil)
        return
    end
    local from = speedShown or 0
    if math.abs(value - from) < 10 then
        speedShown = value
        PaintSpeed(value, true)
        return
    end
    speedShown = from
    PaintSpeed(from, true, true)
    local function step(index)
        if speedToken ~= token then return end
        speedShown = math.floor(from + (value - from) * index / SPEED_STEPS + .5)
        PaintSpeed(speedShown, false, index < SPEED_STEPS)
        if index < SPEED_STEPS then C_Timer.After(SPEED_STEP_TIME, function() step(index + 1) end) end
    end
    C_Timer.After(SPEED_STEP_TIME, function() step(1) end)
end

function Trink:UpdateBarSpeed(sample)
    if not bar then return end
    HideStaleBarTooltip()
    local first, second, zone, subzone, instance = EquippedSpeedTrinkets()
    -- An opt-out hides only that icon's percentage. Both items still contribute
    -- to mount bonuses, even when neither icon shows a speed badge.
    local hidden = StoredSettings().hiddenSpeedItems
    badgeFirst = self:IsSpeedTrinket(first) and not (hidden and hidden[first])
    badgeSecond = self:IsSpeedTrinket(second) and not (hidden and hidden[second])
    local target = (badgeFirst or badgeSecond) and (sample or self:TravelSpeed()) or nil
    if target ~= speedTarget then
        speedTarget = target
        CountToSpeed(target)
    else
        PaintSpeed(speedShown, false, target ~= 0)
    end
    if GameTooltip and GameTooltip.GetOwner and GameTooltip.IsShown
        and GameTooltip:IsShown() then
        local owner = GameTooltip:GetOwner()
        if (owner == buttons[13] or owner == buttons[14])
            and self:IsRidingTrinket(Public(GetInventoryItemID("player", owner.slot))) then
            local tooltipSpeed = SpeedDetails(first, second, zone, subzone, instance)
            local parts = { first or 0, second or 0 }
            if tooltipSpeed then
                parts[#parts + 1] = tooltipSpeed.full
                parts[#parts + 1] = tooltipSpeed.mount or 0
                parts[#parts + 1] = tooltipSpeed.other
                for _, bonus in ipairs(tooltipSpeed.bonuses) do
                    parts[#parts + 1] = bonus[1]
                end
            else
                parts[#parts + 1] = "travel"
            end
            local signature = table.concat(parts, ":")
            if owner.speedTooltipSignature ~= signature then
                owner.speedTooltipSignature = signature
                ShowButtonTooltip(owner, owner.slot - 12)
            end
        end
    end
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
    local fishing = buttons[16]
    if fishing and holders[16].dragging then
        fishing.dragging = nil
        holders[16].dragging = nil
        holders[16]:StopMovingOrSizing()
        reanchorAfterCombat = true
    end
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
    local timing = Trink.movementTiming
    for _, slot in ipairs(SLOTS) do
        local button = buttons[slot]
        button.itemID = Public(GetInventoryItemID("player", slot))
        local texture = Public(GetInventoryItemTexture("player", slot))
        if not texture and button.itemID and C_Item.GetItemIconByID then
            texture = Public(C_Item.GetItemIconByID(button.itemID))
        end
        button.icon:SetTexture(texture or EMPTY_ICON)
        button.icon:SetDesaturated(button.itemID == nil)
        if timing and not timing.icon and texture and slot == timing.slot and timing.id == button.itemID then
            timing.icon = GetTime()
        end
    end
    Trink:UpdateBarSpeed()
end

local function UpdateCooldowns()
    if not bar then return end
    for _, slot in ipairs(SLOTS) do
        local start, duration, enabled = GetInventoryItemCooldown("player", slot)
        CooldownFrame_Set(buttons[slot].cooldown, start, duration, enabled)
    end
end

function Trink:RefreshEquippedBar()
    if not bar or InCombatLockdown() then return end
    UpdateIcons()
    UpdateCooldowns()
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

-- Keep the saved anchor relative to the original two trinkets. The frame can
-- grow in either direction while a pole is equipped without shifting them.
local function BarOffset(point)
    local before = extendBefore and 1 or 0
    if activeLayout == "vertical" then
        local fraction = point:find("TOP") and 0 or point:find("BOTTOM") and 1 or .5
        return 0, (before - fraction) * barExtension
    end
    local fraction = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or .5
    return (fraction - before) * barExtension, 0
end

local function StorePosition(key, slot, position)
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

function Trink:SaveFishingPosition(position)
    StorePosition("barButtonPositions", 16, position)
    TrinkDB.fishingPlacement, self.db.fishingPlacement = "custom", "custom"
end

local function SaveLayoutPosition(key, slot, frame)
    if not Trink.db or InCombatLockdown() then return end
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    if frame == bar then
        local dx, dy = BarOffset(point)
        x, y = x - dx, y - dy
    end
    local position = { point = point, relativePoint = relativePoint, x = x, y = y }
    if slot ~= 16 then StorePosition(key, slot, position); return end
    local window = Trink.barSettingsWindow
    if window and window.draft then
        window.draft.fishingPlacement = "custom"
        window.draft.fishingPosition = position
        window:Sync()
        Trink:ApplyBarSettings(window.draft)
    else
        Trink:SaveFishingPosition(position)
        Trink:ApplyBarSettings(StoredSettings())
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
        local dx, dy = BarOffset(position.point)
        bar:SetPoint(position.point, UIParent, position.relativePoint or position.point,
            position.x + dx, position.y + dy)
    else
        local dx, dy = BarOffset("BOTTOM")
        bar:SetPoint("BOTTOM", UIParent, "BOTTOM", dx, 180 + dy)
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
    settings = settings or StoredSettings()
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
    local saved = StoredSettings()
    local placement = settings.fishingPlacement or saved.fishingPlacement or "after"
    local custom = placement == "custom"
    local framed = frameVisible and not separate
    local step = size + (layout == "vertical" and not framed and 12 or 4)
    barExtension = not separate and not custom and holders[16]:IsShown() and step or 0
    extendBefore = placement == "before" and barExtension > 0
    if layout == "vertical" then
        bar:SetSize(size + (framed and 8 or 0), size * 2 + (framed and 26 or 24) + barExtension)
    else
        bar:SetSize(size * 2 + (framed and 12 or 4) + barExtension, size + (framed and 22 or 12))
    end
    RestoreBarPosition()
    bar:SetBackdropColor(.055, .055, .055, framed and .94 or 0)
    bar:SetBackdropBorderColor(.57, .44, .1, framed and 1 or 0)
    bar.title:SetShown(framed)

    local positions = type(saved.barButtonPositions) == "table" and saved.barButtonPositions or {}
    for index, slot in ipairs(DISPLAY_SLOTS) do
        local holder = holders[slot]
        local button = buttons[slot]
        holder:SetSize(size, size + DRAG_STRIP)
        button:SetSize(size, size)
        -- In grouped layouts only the bar is clamped. Clamping each holder
        -- separately lets a temporary smaller screen pull the icons apart.
        holder:SetClampedToScreen(separate or (slot == 16 and custom))
        holder:ClearAllPoints()
        if slot == 16 and (custom or separate) then
            local position = custom and (settings.fishingPosition or positions[16])
            if type(position) == "table" and type(position.point) == "string"
                and type(position.x) == "number" and type(position.y) == "number" then
                holder:SetPoint(position.point, UIParent, position.relativePoint or position.point,
                    position.x, position.y)
            elseif placement == "before" then
                holder:SetPoint("TOPRIGHT", holders[13], "TOPLEFT", -4, 0)
            elseif layout == "vertical" then
                holder:SetPoint("TOPLEFT", holders[14], "BOTTOMLEFT", 0, -4)
            else
                holder:SetPoint("TOPLEFT", holders[14], "TOPRIGHT", 4, 0)
            end
        elseif separate then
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
            local offset = (index - 1) * step
            if placement == "before" then
                offset = slot == 16 and (barExtension - step) or offset + barExtension
            end
            local x, y = framed and 4 or 0, framed and -10 or 0
            if layout == "vertical" then y = y - offset else x = x + offset end
            holder:SetPoint("TOPLEFT", bar, "TOPLEFT", x, y)
        end
        -- The slot outline belongs to the button. The setting only controls
        -- the shared Trink backing around the icons.
        button.border:Show()
        if button.hotkey then
            button.hotkey:SetWidth(size - 4)
            button.hotkey:SetJustifyH("RIGHT")
            button.hotkey:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size <= 28 and 8 or 10, "OUTLINE")
            button.speedFrame:SetSize(math.max(size - 4, 20), 12)
            button.speedBadge:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
                size <= 28 and 7 or 9, "OUTLINE")
        end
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
    self:UpdateBarSpeed()
    return true
end

function Trink:UpdateFishingFlash()
    local button = buttons[16]
    if not button then return end
    local hostile = holders[16]:IsShown() and TrinkDB.fishingFlash ~= false
        and UnitCanAttack and Public(UnitCanAttack("player", "target"))
        and not (UnitIsDead and Public(UnitIsDead("target")))
    if hostile and not button.flashing then
        button.flashing = true
        button.glow:Show()
        button.pulse:Play()
    elseif not hostile and button.flashing then
        button.flashing = nil
        button.pulse:Stop()
        button.glow:Hide()
    end
end

function Trink:UpdateFishingReminder()
    local holder, button = holders[16], buttons[16]
    if not holder then return end
    local show = self.fishingPole ~= nil and TrinkDB.fishingEnabled ~= false
    if show then
        button.icon:SetTexture(Public(GetInventoryItemTexture("player", 16)) or self.fishingPole.icon or EMPTY_ICON)
    else
        if self.fishingPicker then self.fishingPicker:Hide() end
        if self.fishingWarning then self.fishingWarning:Hide() end
        HideOwnedTooltip(button)
    end
    if holder:IsShown() ~= show then
        holder:SetShown(show)
        -- Only the unprotected reminder may change visibility during lockdown.
        if InCombatLockdown() then reanchorAfterCombat = true
        else self:ApplyBarSettings(activeSettings or StoredSettings()) end
    end
    self:UpdateFishingFlash()
end

local function CreateFishingButton(holder)
    local button = CreateFrame("Button", "TrinkFishingButton", holder)
    button:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -DRAG_STRIP)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.border = button:CreateTexture(nil, "BACKGROUND")
    button.border:SetAllPoints(button)
    button.border:SetColorTexture(.48, .38, .13, 1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexCoord(.055, .945, .055, .945)
    button.icon:SetVertexColor(.76, .76, .76)
    button.glow = button:CreateTexture(nil, "BORDER")
    button.glow:SetAllPoints(button)
    button.glow:SetColorTexture(1, .04, .02, 1)
    button.glow:Hide()
    button.pulse = button.glow:CreateAnimationGroup()
    local fade = button.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(.18)
    fade:SetToAlpha(1)
    fade:SetDuration(.48)
    fade:SetSmoothing("IN_OUT")
    button.pulse:SetLooping("BOUNCE")
    button:SetScript("OnEnter", function(self) Trink:ShowFishingTooltip(self, DragModifierLabel()) end)
    button:SetScript("OnLeave", function(self) HideOwnedTooltip(self) end)
    button:SetScript("OnHide", function(self) HideOwnedTooltip(self) end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not DragModifierHeld() then return end
        self.dragging = true
        holder:GetScript("OnDragStart")(holder)
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        holder:GetScript("OnDragStop")(holder)
    end)
    button:SetScript("OnClick", function(self, mouse)
        if self.dragging or DragModifierHeld() then return end
        HideOwnedTooltip(self)
        if mouse == "RightButton" then
            Trink:ToggleFishingPicker(self)
        elseif mouse == "LeftButton" then
            Trink:RestoreFishingWeapons(Trink:FishingLoadout())
        end
    end)
    holder:Hide()
    Trink.fishingButton = button
    return button
end

local function CreateHolder(index, slot)
    local holder = CreateFrame("Frame", slot == 16 and "TrinkFishingHolder" or "TrinkSlot" .. index .. "Holder", UIParent)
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
        if slot == 16 then
            self.dragging = true
            self:SetClampedToScreen(true)
            self:StartMoving()
        elseif activeLayout == "separate" then self:StartMoving()
        else bar:StartMoving() end
    end)
    holder:SetScript("OnDragStop", function(self)
        if slot == 16 and not self.dragging then return end
        self.dragging = nil
        if slot == 16 or activeLayout == "separate" then
            self:StopMovingOrSizing()
            SaveLayoutPosition("barButtonPositions", slot, self)
        else
            bar:StopMovingOrSizing()
            SavePosition()
        end
    end)
    holder:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(slot == 16 and "Fishing pole" or "Slot " .. index, 1, .82, 0)
        if not InCombatLockdown() then
            GameTooltip:AddLine(DragModifierLabel() .. "-drag to move " ..
                ((slot == 16 or activeLayout == "separate") and "this button." or "the bar."), 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    holder:SetScript("OnLeave", function(self) HideOwnedTooltip(self) end)
    holder:SetScript("OnHide", function(self) HideOwnedTooltip(self) end)
    holders[slot] = holder
    return holder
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
    if not settings.fishingPlacement and type(settings.barButtonPositions) == "table"
        and settings.barButtonPositions[16] then
        settings.fishingPlacement = "custom"
    end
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
        GameTooltip:SetText("Trink button bar", 1, .82, 0)
        if not InCombatLockdown() then
            GameTooltip:AddLine(DragModifierLabel() .. "-drag a trinket to move the bar.", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function(self) HideOwnedTooltip(self) end)
    bar:SetScript("OnHide", function(self) HideOwnedTooltip(self) end)

    for index, slot in ipairs(SLOTS) do
        local holder = CreateHolder(index, slot)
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
        local speedFrame = CreateFrame("Frame", nil, holder)
        speedFrame:SetSize(DEFAULT_SIZE - 4, 12)
        speedFrame:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        speedFrame:SetFrameLevel(overlay:GetFrameLevel() + 1)
        speedFrame:EnableMouse(false)
        local speedBadge = speedFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        speedBadge:SetAllPoints(speedFrame)
        speedBadge:SetJustifyH("RIGHT")
        speedBadge:SetTextColor(1, .95, .45)
        speedBadge:SetText("")
        speedFrame:Hide()
        local speedFade = speedFrame:CreateAnimationGroup()
        local fadeOut = speedFade:CreateAnimation("Alpha")
        fadeOut:SetFromAlpha(1)
        fadeOut:SetToAlpha(0)
        fadeOut:SetDuration(1)
        button.speedFrame = speedFrame
        button.speedBadge = speedBadge
        button.speedFade = speedFade
        button.slot = slot
        -- Leave the secure left-click action and its keybinding untouched.
        button:HookScript("PreClick", function(self, mouse)
            if mouse == "LeftButton" then Trink:OnUsePressed(self.slot) end
        end)
        button:HookScript("PostClick", function(self, mouse)
            if mouse == "RightButton" then Trink:OpenOnUseMenu(self) end
        end)

        button:SetScript("OnEnter", function(self)
            ShowButtonTooltip(self, index)
        end)
        button:SetScript("OnLeave", function(self) HideOwnedTooltip(self) end)
        button:SetScript("OnHide", function(self) HideOwnedTooltip(self) end)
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
            GameTooltip:SetText("Slot " .. index, 1, .82, 0)
            GameTooltip:AddLine(activeLayout == "separate" and "Drag to move this button."
                or "Drag to move the bar.", 1, 1, 1)
            GameTooltip:Show()
        end)
        dragCover:SetScript("OnLeave", function(self) HideOwnedTooltip(self) end)
        dragCover:SetScript("OnHide", function(self) HideOwnedTooltip(self) end)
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
    end

    buttons[16] = CreateFishingButton(CreateHolder(3, 16))
    Trink.bar = bar
    Trink.barButtons = buttons
    Trink.barHolders = holders
    Trink:ApplyBarSettings(settings)
    Trink:UpdateFishingReminder()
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
    if event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN"
        or event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "PLAYER_REGEN_ENABLED" then
        Trink:CheckOnUseCooldowns()
    end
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
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "PLAYER_REGEN_ENABLED" then Trink:UpdateBarSpeed() end
    if (event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED")
        and GameTooltip and GameTooltip:IsShown() then
        HideStaleBarTooltip()
        local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
        if not BarTooltipOwner(owner) then return end
        if owner == buttons[13] or owner == buttons[14] then
            ShowButtonTooltip(owner, owner.slot - 12)
        elseif owner == buttons[16] then
            Trink:ShowFishingTooltip(owner, DragModifierLabel())
        else
            GameTooltip:Hide()
        end
    end
end)
