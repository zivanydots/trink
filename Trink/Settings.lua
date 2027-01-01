local addonName, Trink = ...

local SLOTS = { 13, 14 }
local ACTIONS = {
    [13] = "CLICK TrinkSlot1Button:LeftButton",
    [14] = "CLICK TrinkSlot2Button:LeftButton",
}
local LAYOUTS = {
    { key = "horizontal", label = "Horizontal" },
    { key = "vertical", label = "Vertical" },
    { key = "separate", label = "Separate" },
}
local DRAG_MODIFIERS = {
    { key = "ctrl", label = "Ctrl" },
    { key = "shift", label = "Shift" },
    { key = "alt", label = "Alt" },
}
local window
local Hint = Trink.AddActionHint
local PAGE_TOP, FOOTER_HEIGHT = 75, 47

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. message)
end

local function SavedSettings()
    local db = type(TrinkDB) == "table" and TrinkDB or {}
    local size = tonumber(db.barSize) or 40
    size = math.max(24, math.min(64, math.floor(size + .5)))
    local layout = db.barLayout
    if layout ~= "vertical" and layout ~= "separate" then layout = "horizontal" end
    local modifier = db.barDragModifier
    if modifier ~= "shift" and modifier ~= "alt" then modifier = "ctrl" end
    return {
        barSize = size,
        barLayout = layout,
        barFrameVisible = db.barFrameVisible ~= false,
        barDragModifier = modifier,
        showItemBadges = db.showItemBadges ~= false,
        showSwapReports = db.showSwapReports ~= false,
        restoreDefaultsAfterUse = db.restoreDefaultsAfterUse == true,
        travelRun = db.travelRun == true,
        travelSwim = db.travelSwim == true,
        travelMount = db.travelMount == true,
        travelDelay = Trink:MovementDelay(db.travelDelay),
        fishingEnabled = db.fishingEnabled ~= false,
        fishingFlash = db.fishingFlash ~= false,
        fishingWarning = db.fishingWarning ~= false,
        fishingSound = db.fishingSound == true,
        fishingPlacement = db.fishingPlacement == "before" and "before"
            or db.fishingPlacement == "custom" and "custom" or "after",
        fishingMode = db.fishingMode == "specified" and "specified" or "last",
        fishingMain = db.fishingMain or false,
        fishingOff = db.fishingOff or false,
    }
end

local function BindingKeys(slot)
    local keys = {}
    if GetBindingKey then
        local first, second = GetBindingKey(ACTIONS[slot])
        if first then keys[#keys + 1] = first end
        if second and second ~= first then keys[#keys + 1] = second end
    end
    return keys
end

local function CopyKeys(keys)
    local copy = {}
    for _, key in ipairs(keys or {}) do copy[#copy + 1] = key end
    return copy
end

local function SameKeys(left, right)
    if #left ~= #right then return false end
    for index, key in ipairs(left) do
        if key ~= right[index] then return false end
    end
    return true
end

local function DisplayKeys(keys)
    local labels = {}
    for _, key in ipairs(keys) do
        labels[#labels + 1] = GetBindingText and GetBindingText(key) or key
    end
    return #labels > 0 and table.concat(labels, " / ") or "Unbound"
end

local function MakeText(parent, value, font, x, y, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then label:SetWidth(width) end
    label:SetJustifyH("LEFT")
    label:SetText(value)
    return label
end

local function MakeButton(parent, value, width, x, y, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 25)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(value)
    button:SetScript("OnClick", onClick)
    return button
end

local function MakeCheck(page, label, x, y, onClick, help)
    local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    check.caption = MakeText(page, label, "GameFontHighlightSmall", x + 27, y - 4, 202)
    check:SetHitRectInsets(0, -math.min(207, 5 + check.caption:GetStringWidth()), 0, 0)
    check:SetScript("OnClick", onClick)
    if help then Hint(check, label, help) end
    return check
end

local function Divider(parent, y, x, width)
    local line = parent:CreateTexture(nil, "OVERLAY")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 12, y)
    line:SetSize(width or 468, 1)
    line:SetColorTexture(1, .82, 0, .35)
    return line
end

local function CurrentBindingSet()
    return GetCurrentBindingSet and GetCurrentBindingSet() or 1
end

local function LoadDraft()
    window.draft = SavedSettings()
    window.draft.keys = {}
    window.draft.confirmed = {}
    window.baseKeys = {}
    for _, slot in ipairs(SLOTS) do
        window.baseKeys[slot] = BindingKeys(slot)
        window.draft.keys[slot] = CopyKeys(window.baseKeys[slot])
    end
    window.bindingSet = CurrentBindingSet()
    window:BindingStatus()
end

local function BindingDraftChanged()
    if not window or not window.draft then return false end
    for _, slot in ipairs(SLOTS) do
        if not SameKeys(window.draft.keys[slot], window.baseKeys[slot]) then return true end
    end
    return false
end

local function SettingsDraftChanged()
    if not window or not window.draft then return false end
    if window.draft.fishingPlacement == "custom" and window.draft.fishingPosition then return true end
    local saved = SavedSettings()
    for key, value in pairs(saved) do
        if window.draft[key] ~= value then return true end
    end
    return BindingDraftChanged()
end

local function Preview()
    if window and window.draft and Trink.ApplyBarSettings and not InCombatLockdown() then
        Trink:ApplyBarSettings(window.draft)
    end
end

local function CancelCapture()
    if not window or not window.capturing then return end
    local button = window.controls.keybinds[window.capturing].set
    button:EnableKeyboard(false)
    button.capturing = nil
    button.conflictKey = nil
    button.conflictAction = nil
    window.capturing = nil
    window:BindingStatus()
    window:Sync()
end

local function StageKey(slot, key, confirmedAction)
    if not window or not window.draft or InCombatLockdown() then return false, "Edit keybinds outside combat." end
    if type(key) ~= "string" or #key > 48 or key:find("[%c|]") then
        return false, "Choose another key."
    end
    local other = slot == 13 and 14 or 13
    for _, assigned in ipairs(window.draft.keys[other]) do
        if assigned == key then return false, "That key is already set for the other Trink slot." end
    end
    local action = GetBindingAction and GetBindingAction(key) or nil
    local override = GetBindingAction and GetBindingAction(key, true) or nil
    if override and override ~= "" and override ~= action and override ~= ACTIONS[slot] then
        return false, "Another addon is using that shortcut. Choose another key."
    end
    if action and action ~= "" and action ~= ACTIONS[slot] and action ~= confirmedAction then
        local label = GetBindingName and GetBindingName(action) or action
        local display = GetBindingText and GetBindingText(key) or key
        return false, display .. " is bound to " .. label .. ". Press it again to replace that binding.", action
    end
    window.draft.keys[slot] = { key }
    window.draft.confirmed[slot] = action and action ~= ACTIONS[slot] and action or nil
    window:Sync()
    return true
end

local function SaveBindingsDraft()
    if not BindingDraftChanged() then return true end
    if not SetBinding or not SetBindingClick or not SaveBindings then
        return false, "WoW's keybinding controls are unavailable."
    end
    if CurrentBindingSet() ~= window.bindingSet then
        return false, "WoW changed the binding profile. Reopen Trink settings and set the keys again."
    end
    for _, slot in ipairs(SLOTS) do
        if not SameKeys(BindingKeys(slot), window.baseKeys[slot]) then
            return false, "WoW changed these keybinds. Reopen Trink settings and set them again."
        end
        for _, key in ipairs(window.draft.keys[slot]) do
            local action = GetBindingAction and GetBindingAction(key) or nil
            if action and action ~= "" and action ~= ACTIONS[slot]
                and action ~= window.draft.confirmed[slot] then
                return false, "A chosen key is now assigned elsewhere. Set the Trink key again."
            end
        end
    end
    local previous = {}
    local function remember(key)
        if previous[key] == nil then previous[key] = GetBindingAction and GetBindingAction(key) or "" end
    end
    local function restore()
        for key, action in pairs(previous) do
            SetBinding(key, action ~= "" and action or nil)
        end
        return false, "WoW couldn't save the keybinds. Check the keys and try again."
    end
    for _, slot in ipairs(SLOTS) do
        for _, key in ipairs(BindingKeys(slot)) do
            remember(key)
            if SetBinding(key) == false then return restore() end
        end
    end
    for _, slot in ipairs(SLOTS) do
        for _, key in ipairs(window.draft.keys[slot]) do
            remember(key)
            if SetBindingClick(key, "TrinkSlot" .. (slot - 12) .. "Button", "LeftButton") == false then
                return restore()
            end
        end
    end
    if SaveBindings(CurrentBindingSet()) == false then return restore() end
    if Trink.UpdateBarBindings then Trink:UpdateBarBindings() end
    return true
end

local function SaveDraft()
    if not window or not window.draft or InCombatLockdown() then return end
    CancelCapture()
    window.savingBindings = true
    local ok, reason = SaveBindingsDraft()
    window.savingBindings = nil
    if not ok then
        window:SelectPage(2)
        window:BindingStatus(reason)
        return
    end
    local saved = SavedSettings()
    local equipmentChanged = saved.restoreDefaultsAfterUse ~= window.draft.restoreDefaultsAfterUse
        or saved.travelRun ~= window.draft.travelRun or saved.travelSwim ~= window.draft.travelSwim
        or saved.travelMount ~= window.draft.travelMount
        or saved.travelDelay ~= window.draft.travelDelay
    for key in pairs(saved) do
        TrinkDB[key] = window.draft[key]
        if Trink.db and Trink.db ~= TrinkDB then Trink.db[key] = window.draft[key] end
    end
    if window.draft.fishingPlacement == "custom" and window.draft.fishingPosition then
        Trink:SaveFishingPosition(window.draft.fishingPosition)
    end
    if Trink.ApplyBarSettings then Trink:ApplyBarSettings(TrinkDB) end
    Trink:UpdateFishingReminder()
    Trink.itemBadgesPreviewEnabled = nil
    LoadDraft()
    window:Sync()
    if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
    if equipmentChanged then
        local editor = TrinkOptions and TrinkOptions.ruleEditor
        if editor and editor:IsShown() then editor:Refresh() end
        Trink:RefreshPanel()
        Trink:Schedule(0)
    end
    Print("Trink settings saved.")
end

function Trink:RefreshMinimapSetting()
    if window and window.controls and window.controls.minimap then
        window.controls.minimap:SetChecked(type(TrinkDB) ~= "table" or TrinkDB.minimapEnabled ~= false)
    end
end

local MODES = {
    { key = "last", label = "Last equipped weapons" },
    { key = "specified", label = "Specified weapons" },
}
local HANDS = {
    { slot = 16, label = "Main hand", key = "fishingMain", other = "fishingOff" },
    { slot = 17, label = "Off hand", key = "fishingOff", other = "fishingMain" },
}

local function CreateFishingPage(page)
    local controls = { slots = {}, checks = {} }
    window.controls.fishing = controls
    local heading = MakeText(page, "Fishing pole reminder", "GameFontNormal", 0, -4)
    local switch = Trink:CreateSwitch(page)
    switch:SetPoint("LEFT", heading, "RIGHT", 12, 0)
    switch:SetScript("OnClick", function(self)
        if InCombatLockdown() or not window.draft then return end
        window.draft.fishingEnabled = self:GetChecked() == true
        window:Sync()
    end)
    Hint(switch, "Fishing pole reminder", "Show the pole button and alerts while a fishing pole is equipped.")
    controls.checks.fishingEnabled = switch
    Divider(page, -26, 0, 468)

    local body = CreateFrame("Frame", nil, page)
    body:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -38)
    body:SetWidth(468)
    MakeText(body, "Button position", "GameFontNormal", 0, -6)
    local placement = CreateFrame("DropdownButton", "TrinkFishingPlacement", body, "WowStyle1DropdownTemplate")
    placement:SetPoint("TOPLEFT", body, "TOPLEFT", 174, 0)
    placement:SetSize(290, 25)
    local function PlacementLabel(key)
        local vertical = window.draft and window.draft.barLayout == "vertical"
        if key == "before" then return vertical and "Above Slot 1" or "Left of Slot 1" end
        if key == "custom" then return "Custom position" end
        return vertical and "Below Slot 2" or "Right of Slot 2"
    end
    placement:SetupMenu(function(_, root)
        for _, key in ipairs({ "before", "after", "custom" }) do
            root:CreateRadio(PlacementLabel(key), function()
                return window.draft and window.draft.fishingPlacement == key
            end, function()
                if InCombatLockdown() or not window.draft or not window.draft.fishingEnabled then return end
                window.draft.fishingPlacement = key
                Preview()
                window:Sync()
            end)
        end
    end)
    controls.placement = placement
    controls.dragHint = MakeText(body, "", "GameFontHighlightSmall", 0, -32, 466)

    local restoration = CreateFrame("Frame", nil, body)
    MakeText(restoration, "Weapon restoration", "GameFontNormal", 0, -6)
    local menu = CreateFrame("DropdownButton", "TrinkFishingMode", restoration, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", restoration, "TOPLEFT", 174, 0)
    menu:SetSize(290, 25)
    menu:SetupMenu(function(_, root)
        for _, mode in ipairs(MODES) do
            root:CreateRadio(mode.label, function()
                return window.draft and window.draft.fishingMode == mode.key
            end, function()
                if InCombatLockdown() or not window.draft or not window.draft.fishingEnabled then return end
                window.draft.fishingMode = mode.key
                window:Sync()
            end)
        end
    end)
    controls.mode = menu
    local status = MakeText(restoration, "", "GameFontHighlightSmall", 0, -33, 466)
    controls.status = status
    for index, hand in ipairs(HANDS) do
        local x = (index - 1) * 238
        local slot = CreateFrame("Button", nil, restoration, "BackdropTemplate")
        slot.weaponKey = hand.key
        slot.caption = MakeText(restoration, hand.label, "GameFontNormalSmall", x, -54)
        slot:SetSize(228, 54)
        slot:SetPoint("TOPLEFT", restoration, "TOPLEFT", x, -72)
        slot:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        slot:SetBackdropColor(.035, .035, .04, 1)
        slot:SetBackdropBorderColor(.44, .37, .23, 1)
        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetSize(38, 38)
        slot.icon:SetPoint("LEFT", slot, "LEFT", 8, 0)
        slot.label = MakeText(slot, "", "GameFontHighlightSmall", 0, 0, 166)
        slot.label:ClearAllPoints()
        slot.label:SetPoint("LEFT", slot.icon, "RIGHT", 8, 0)
        slot.label:SetHeight(44)
        slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local function Drop(_, mouse)
            local draft = window.draft
            if not draft or not draft.fishingEnabled or draft.fishingMode ~= "specified" or InCombatLockdown() then return end
            if mouse == "RightButton" then
                draft[hand.key] = false
            elseif GetCursorInfo() == "item" then
                local item, problem = Trink:ReadWeaponDrop(hand.slot, draft[hand.other])
                ClearCursor()
                if not item then status:SetTextColor(1, .6, .42); status:SetText(problem); return end
                draft[hand.key] = item
                if item.equip == "INVTYPE_2HWEAPON" then draft.fishingOff = false end
            else return end
            window:Sync()
        end
        slot:SetScript("OnReceiveDrag", Drop)
        slot:SetScript("OnClick", Drop)
        slot:SetScript("OnEnter", function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.item.link then GameTooltip:SetHyperlink(self.item.link)
            else GameTooltip:SetText(Trink:WeaponLabel(self.item)) end
            GameTooltip:Show()
        end)
        local function HideTooltip(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end
        slot:SetScript("OnLeave", HideTooltip)
        slot:SetScript("OnHide", HideTooltip)
        controls.slots[hand.slot] = slot
    end

    local alerts = CreateFrame("Frame", nil, body)
    alerts:SetPoint("TOPLEFT", restoration, "BOTTOMLEFT", 0, -14)
    alerts:SetSize(468, 94)
    MakeText(alerts, "Alerts", "GameFontNormal", 0, 0)
    Divider(alerts, -18, 0, 468)
    local function Alert(key, label, x, y, help)
        controls.checks[key] = MakeCheck(alerts, label, x, y, function(self)
            local draft = window.draft
            if InCombatLockdown() or not draft or not draft.fishingEnabled then return end
            draft[key] = self:GetChecked() == true
            window:Sync()
        end, help)
    end
    Alert("fishingFlash", "Flash on enemy target", 0, -28,
        "Pulse the pole button red when you target an enemy.")
    Alert("fishingWarning", "Show combat warning", 238, -28,
        "Show “Fishing pole equipped!” when combat starts.")
    Alert("fishingSound", "Play sound on combat entry", 0, -60,
        "Play a sound once per fight, even if the warning text is off.")

    function window:SyncFishing()
        local draft = self.draft
        local enabled = draft.fishingEnabled
        switch:SetState(enabled)
        body:SetAlpha(enabled and 1 or .5)
        for key, check in pairs(controls.checks) do
            if check ~= switch then
                check:SetChecked(draft[key])
                check:SetEnabled(enabled)
            end
        end
        placement:SetEnabled(enabled)
        placement:SetDefaultText(PlacementLabel(draft.fishingPlacement))
        placement:GenerateMenu()
        local custom = draft.fishingPlacement == "custom"
        local modifier = draft.barDragModifier == "shift" and "Shift"
            or draft.barDragModifier == "alt" and "Alt" or "Ctrl"
        controls.dragHint:SetText("Hold " .. modifier .. " and drag the pole button to move it.")
        controls.dragHint:SetShown(custom)
        local manual = draft.fishingMode == "specified"
        local offset = custom and 58 or 38
        restoration:ClearAllPoints()
        restoration:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -offset)
        restoration:SetSize(468, manual and 126 or 25)
        menu:SetEnabled(enabled)
        menu:SetDefaultText(MODES[manual and 2 or 1].label)
        menu:GenerateMenu()
        status:SetShown(manual)
        status:SetTextColor(1, 1, 1)
        status:SetText("Drag items into the slots. Right-click to clear.")
        for hand, slot in pairs(controls.slots) do
            slot.caption:SetShown(manual)
            slot:SetShown(manual)
            slot:SetEnabled(enabled and manual)
            local item = manual and draft[slot.weaponKey]
            local blocked = hand == 17 and draft.fishingMain and draft.fishingMain.equip == "INVTYPE_2HWEAPON"
            slot.item = item
            slot.icon:SetTexture(item and item.icon or "Interface\\PaperDoll\\UI-PaperDoll-Slot-"
                .. (hand == 16 and "MainHand" or "SecondaryHand"))
            slot.label:SetText(item and Trink:WeaponLabel(item) or blocked and "Two-handed weapon" or "Drop item here")
            slot:SetAlpha(blocked and .5 or 1)
        end
        body:SetHeight(offset + restoration:GetHeight() + 14 + alerts:GetHeight())
        page:SetHeight(38 + body:GetHeight())
    end
end

local function CreateFishingPicker()
    local picker = CreateFrame("Frame", "TrinkFishingPicker", UIParent, "BackdropTemplate")
    picker:Hide()
    picker:SetSize(316, 204)
    picker:SetClampedToScreen(true)
    picker:SetFrameStrata("DIALOG")
    picker:EnableMouse(true)
    picker:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    picker:SetBackdropColor(.07, .07, .07, 1)
    picker:SetBackdropBorderColor(.44, .37, .23, 1)
    MakeText(picker, "Choose weapons from bags", "GameFontNormal", 12, -12)
    Divider(picker, -31, 12, 292)
    picker.menus, picker.choices, picker.items = {}, {}, {}
    local function Sync()
        local twoHand = picker.items[16] and picker.items[16].equip == "INVTYPE_2HWEAPON"
        for _, hand in ipairs(HANDS) do
            local menu = picker.menus[hand.slot]
            menu:SetEnabled(not (hand.slot == 17 and twoHand))
            menu:SetDefaultText(hand.slot == 17 and (twoHand and "Two-handed weapon" or "Empty")
                or (#(picker.choices[16] or {}) > 0 and "Choose a weapon..." or "No weapons found"))
            menu:GenerateMenu()
        end
        picker.equip:SetEnabled(picker.items[16] ~= nil)
    end
    for index, hand in ipairs(HANDS) do
        local y = -42 - (index - 1) * 55
        MakeText(picker, hand.label, "GameFontNormalSmall", 12, y)
        local menu = CreateFrame("DropdownButton", nil, picker, "WowStyle1DropdownTemplate")
        menu:SetSize(292, 24)
        menu:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, y - 17)
        picker.menus[hand.slot] = menu
        menu:SetupMenu(function(_, root)
            if root.SetScrollMode then root:SetScrollMode(250) end
            if hand.slot == 17 then
                root:CreateRadio("Empty", function() return not picker.items[17] end,
                    function() picker.items[17] = nil; Sync() end)
            end
            for _, item in ipairs(picker.choices[hand.slot] or {}) do
                local other = picker.items[hand.slot == 16 and 17 or 16]
                if not other or other.bag ~= item.bag or other.bagSlot ~= item.bagSlot then
                    local label = Trink:WeaponLabel(item) .. "  (" .. item.bag .. ":" .. item.bagSlot .. ")"
                    local radio = root:CreateRadio(label, function() return picker.items[hand.slot] == item end,
                        function()
                            picker.items[hand.slot] = item
                            if item.equip == "INVTYPE_2HWEAPON" then picker.items[17] = nil end
                            Sync()
                        end)
                    if radio and radio.SetTooltip and item.link then
                        radio:SetTooltip(function(tooltip) tooltip:SetHyperlink(item.link) end)
                    end
                end
            end
        end)
    end
    MakeButton(picker, "Cancel", 92, 12, -166, function() picker:Hide() end)
    picker.equip = MakeButton(picker, "Equip", 92, 212, -166, function()
        if Trink:RestoreFishingWeapons(picker.items[16], picker.items[17]) then picker:Hide() end
    end)
    picker:SetScript("OnShow", function(self)
        self.items = {}
        self.choices = Trink:FishingWeaponChoices()
        Sync()
    end)
    return picker
end

function Trink:ToggleFishingPicker(owner)
    if InCombatLockdown() then Print("Choose weapons after combat."); return end
    if not self.fishingPicker then self.fishingPicker = CreateFishingPicker() end
    local picker = self.fishingPicker
    if picker:IsShown() then picker:Hide(); return end
    picker:ClearAllPoints()
    picker:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 8)
    picker:Show()
end

local function CreateFrameOptions(page)
    local row = CreateFrame("Frame", nil, page)
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -60)
    row:SetWidth(468)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.label:SetPoint("LEFT", row, "LEFT")
    row.label:SetText("Bar frame")
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.note:SetPoint("LEFT", row, "LEFT", 100, 0)
    row.note:SetText("Separate icons have no shared frame.")
    local backdrop = { bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
    local function Choice(framed, x)
        local choice = CreateFrame("Button", nil, row, "BackdropTemplate")
        choice:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
        choice:SetSize(178, 62)
        choice:SetBackdrop(backdrop)
        choice.check = choice:CreateTexture(nil, "OVERLAY")
        choice.check:SetSize(20, 20)
        choice.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        choice.check:SetPoint("LEFT", choice, "LEFT", 10, 0)
        choice.caption = choice:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        choice.caption:SetPoint("LEFT", choice, "LEFT", 35, 0)
        choice.caption:SetText(framed and "On" or "Off")
        local highlight = choice:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(choice)
        highlight:SetColorTexture(1, .82, .2, .08)

        -- Only artwork. The whole choice is one click target with no item action.
        local sample = CreateFrame("Frame", nil, choice, "BackdropTemplate")
        sample:SetSize(72, 48)
        sample:SetPoint("CENTER", choice, "CENTER", 30, 0)
        sample:EnableMouse(false)
        if framed then
            sample:SetBackdrop(backdrop)
            sample:SetBackdropColor(.055, .055, .055, .94)
            sample:SetBackdropBorderColor(.57, .44, .1, 1)
            sample.title = sample:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            sample.title:SetPoint("TOP", sample, "TOP", 0, -2)
            sample.title:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
            sample.title:SetText("Trink")
        end
        choice.sample, choice.icons, choice.borders = sample, {}, {}
        for _, slot in ipairs(SLOTS) do
            local border = sample:CreateTexture(nil, "ARTWORK")
            border:SetColorTexture(.57, .44, .1, 1)
            local icon = sample:CreateTexture(nil, "OVERLAY")
            icon:SetPoint("TOPLEFT", border, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(.055, .945, .055, .945)
            choice.icons[slot], choice.borders[slot] = icon, border
        end
        choice:SetScript("OnClick", function()
            local draft = window.draft
            if not draft or InCombatLockdown() or draft.barLayout == "separate"
                or draft.barFrameVisible == framed then return end
            draft.barFrameVisible = framed
            Preview()
            window:Sync()
        end)
        function choice:Arrange(vertical)
            local size = vertical and 24 or 30
            local step = size + (vertical and not framed and 12 or 4)
            local width = size + (vertical and 0 or step)
            local height = size + (vertical and step or 0)
            self:SetHeight(row:GetHeight())
            sample:SetSize(width + (framed and 8 or 0), height + (framed and 18 or 0))
            for index, slot in ipairs(SLOTS) do
                local border = self.borders[slot]
                local offset = (index - 1) * step
                border:SetSize(size, size)
                border:ClearAllPoints()
                border:SetPoint("TOPLEFT", sample, "TOPLEFT", (framed and 4 or 0) + (vertical and 0 or offset),
                    (framed and -14 or 0) - (vertical and offset or 0))
            end
        end
        function choice:Select(selected)
            self.check:SetShown(selected)
            if selected then
                self:SetBackdropColor(.18, .145, .065, 1)
                self:SetBackdropBorderColor(1, .82, 0, 1)
                self.caption:SetTextColor(1, .82, 0)
            else
                self:SetBackdropColor(.11, .105, .095, 1)
                self:SetBackdropBorderColor(.32, .29, .24, 1)
                self.caption:SetTextColor(1, 1, 1)
            end
        end
        return choice
    end
    row.on, row.off = Choice(true, 100), Choice(false, 288)
    function row:Sync(layout, visible)
        if self.layout ~= layout then
            self.layout = layout
            local separate, vertical = layout == "separate", layout == "vertical"
            self:SetHeight(separate and 20 or vertical and 82 or 62)
            self.note:SetShown(separate)
            self.on:SetShown(not separate)
            self.off:SetShown(not separate)
            if not separate then
                self.on:Arrange(vertical)
                self.off:Arrange(vertical)
            end
        end
        if self.frameVisible ~= visible then
            self.frameVisible = visible
            self.on:Select(visible)
            self.off:Select(not visible)
        end
    end
    return row
end

local function CreateBarPage(barPage)
    barPage:SetHeight(300)
    MakeText(barPage, "Layout", "GameFontNormal", 0, 0)
    local layoutMenu = CreateFrame("DropdownButton", "TrinkBarLayout", barPage,
        "WowStyle1DropdownTemplate")
    layoutMenu:SetSize(204, 24)
    layoutMenu:SetPoint("TOPLEFT", barPage, "TOPLEFT", 4, -19)
    layoutMenu:SetupMenu(function(_, root)
        for _, choice in ipairs(LAYOUTS) do
            local value = choice.key
            root:CreateRadio(choice.label,
                function() return window.draft and window.draft.barLayout == value end,
                function()
                    if InCombatLockdown() or not window.draft then return end
                    window.draft.barLayout = value
                    Preview()
                    window:Sync()
                end)
        end
    end)
    window.controls.layout = layoutMenu

    local sliderName = "TrinkIconSizeSlider"
    local slider = CreateFrame("Slider", sliderName, barPage, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", barPage, "TOPLEFT", 260, -25)
    slider:SetWidth(185)
    slider:SetMinMaxValues(24, 64)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local sliderLow, sliderHigh = _G[sliderName .. "Low"], _G[sliderName .. "High"]
    if sliderLow then sliderLow:SetText("24") end
    if sliderHigh then sliderHigh:SetText("64") end
    local sliderText = _G[sliderName .. "Text"]
    if not sliderText then sliderText = MakeText(barPage, "", "GameFontNormal", 260, 0, 185) end
    sliderText:ClearAllPoints()
    sliderText:SetPoint("TOP", slider, "TOP", 0, 25)
    sliderText:SetJustifyH("CENTER")
    sliderText:SetTextColor(1, .82, 0)
    slider:SetScript("OnValueChanged", function(_, value)
        if window.syncing or InCombatLockdown() or not window.draft then return end
        value = math.max(24, math.min(64, math.floor(value + .5)))
        if window.draft.barSize == value then return end
        window.draft.barSize = value
        Preview()
        window:Sync()
    end)
    window.controls.size = { slider = slider, label = sliderText,
        low = sliderLow, high = sliderHigh }

    local function ChangeDisplay(key, preview)
        return function(self)
            if InCombatLockdown() or not window.draft then return end
            window.draft[key] = self:GetChecked() == true
            if preview then preview() end
            window:Sync()
        end
    end
    local frame = CreateFrameOptions(barPage)
    window.controls.frame = frame
    local lower = CreateFrame("Frame", nil, barPage)
    lower:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -12)
    lower:SetSize(468, 166)
    Divider(lower, 0, 0)
    MakeText(lower, "Drag modifier", "GameFontNormal", 0, -13)
    local modifierMenu = CreateFrame("DropdownButton", "TrinkDragModifier", lower,
        "WowStyle1DropdownTemplate")
    modifierMenu:SetSize(204, 24)
    modifierMenu:SetPoint("TOPLEFT", lower, "TOPLEFT", 4, -32)
    modifierMenu:SetupMenu(function(_, root)
        for _, choice in ipairs(DRAG_MODIFIERS) do
            local value = choice.key
            root:CreateRadio(choice.label,
                function() return window.draft and window.draft.barDragModifier == value end,
                function()
                    if InCombatLockdown() or not window.draft then return end
                    window.draft.barDragModifier = value
                    Preview()
                    window:Sync()
                end)
        end
    end)
    window.controls.dragModifier = modifierMenu
    local layoutHint = lower:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    layoutHint:SetPoint("LEFT", modifierMenu, "RIGHT", 32, 0)
    layoutHint:SetWidth(220)
    layoutHint:SetJustifyH("LEFT")
    window.controls.layoutHint = layoutHint

    MakeText(lower, "General", "GameFontNormal", 0, -75)
    Divider(lower, -93, 0)
    window.controls.minimap = MakeCheck(lower, "Show minimap icon", 0, -103, function(self)
        if not InCombatLockdown() and Trink.SetMinimapIconVisible then
            Trink:SetMinimapIconVisible(self:GetChecked() == true)
        end
        Trink:RefreshMinimapSetting()
    end, "Show the Trink shortcut on your minimap. This takes effect immediately.")
    local function PreviewBadges()
        Trink.itemBadgesPreviewEnabled = window.draft.showItemBadges
        if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
    end
    local badgesCheck = MakeCheck(lower, "Show TR item badges", 238, -103, ChangeDisplay("showItemBadges", PreviewBadges),
        "Mark configured items in your bags, bank and character sheet.")
    local reportCheck = MakeCheck(lower, "Report swaps in chat", 0, -133, ChangeDisplay("showSwapReports"),
        "Show a private chat message when Trink swaps trinkets or travel gear.")
    window.controls.badges, window.controls.reports = badgesCheck, reportCheck
    local restoreCheck = MakeCheck(lower, "Restore defaults after use", 238, -133, ChangeDisplay("restoreDefaultsAfterUse"),
        "For long cooldowns, restore the slot's default once combat and the effect have ended. Individual trinket choices take priority.")
    window.controls.restoreDefaultsAfterUse = restoreCheck

    function window:SyncBar()
        local layoutLabel = "Horizontal"
        for _, choice in ipairs(LAYOUTS) do
            if choice.key == self.draft.barLayout then layoutLabel = choice.label; break end
        end
        layoutMenu:SetDefaultText(layoutLabel)
        if layoutMenu.GenerateMenu then layoutMenu:GenerateMenu() end
        local separate = self.draft.barLayout == "separate"
        local modifierLabel = "Ctrl"
        for _, choice in ipairs(DRAG_MODIFIERS) do
            if choice.key == self.draft.barDragModifier then modifierLabel = choice.label; break end
        end
        layoutHint:SetText("Hold " .. modifierLabel .. " and drag an icon to move "
            .. (separate and "it" or "the bar") .. " outside combat.")
        frame:Sync(self.draft.barLayout, self.draft.barFrameVisible)
        barPage:SetHeight(60 + frame:GetHeight() + 12 + lower:GetHeight())
        badgesCheck:SetChecked(self.draft.showItemBadges)
        reportCheck:SetChecked(self.draft.showSwapReports)
        restoreCheck:SetChecked(self.draft.restoreDefaultsAfterUse)
        Trink:RefreshMinimapSetting()
        slider:SetValue(self.draft.barSize)
        sliderText:SetText("Icon size (" .. self.draft.barSize .. " px)")
        modifierMenu:SetDefaultText(modifierLabel)
        if modifierMenu.GenerateMenu then modifierMenu:GenerateMenu() end
    end
end

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function RefreshEquippedItem(slot)
    local controls = window.controls.keybinds[slot]
    local id = Public(GetInventoryItemID("player", slot))
    local texture = Public(GetInventoryItemTexture("player", slot))
    if not texture and id and C_Item.GetItemIconByID then texture = Public(C_Item.GetItemIconByID(id)) end
    local name = id and Public(C_Item.GetItemNameByID(id))
    local quality = id and GetInventoryItemQuality and Public(GetInventoryItemQuality("player", slot))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    controls.waitingFor = id and (not name or not texture) and id or nil
    texture = texture or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"
    controls.icon:SetTexture(texture)
    window.controls.frame.on.icons[slot]:SetTexture(texture)
    window.controls.frame.off.icons[slot]:SetTexture(texture)
    controls.name:SetText(name or (id and "Item #" .. id or "Empty slot"))
    if color then controls.name:SetTextColor(color.r, color.g, color.b)
    else controls.name:SetTextColor(.8, .8, .8) end
end

local function SettingsRow(page, index, top, height, dividerX)
    local row = CreateFrame("Frame", nil, page, "BackdropTemplate")
    row:SetSize(468, height)
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 0, top)
    row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    if index % 2 == 1 then row:SetBackdropColor(.06, .06, .06, 1)
    else row:SetBackdropColor(.125, .12, .075, 1) end
    row:SetBackdropBorderColor(.27, .24, .19, 1)
    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetSize(1, height - 18)
    divider:SetPoint("LEFT", row, "LEFT", dividerX, 0)
    divider:SetColorTexture(.27, .24, .19, 1)
    return row
end

local function CreateKeyPage(page)
    local buttons = window.controls.keybinds
    local keyX, keyWidth, itemX = 88, 142, 280
    MakeText(page, "Trinket slot", "GameFontNormal", 12, 0)
    local keyHeading = MakeText(page, "Keybinding", "GameFontNormal", keyX, 0, keyWidth)
    keyHeading:SetJustifyH("CENTER")
    MakeText(page, "Currently equipped", "GameFontNormal", itemX, 0)
    for index, slot in ipairs(SLOTS) do
        local row = SettingsRow(page, index, -21 - (index - 1) * 57, 58, itemX - 12)
        local label = MakeText(row, "Use Slot " .. index, "GameFontHighlight", 12, 0, keyX - 18)
        label:SetHeight(58)
        label:SetJustifyV("MIDDLE")
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(32, 32)
        icon:SetPoint("LEFT", row, "LEFT", itemX, 0)
        local name = MakeText(row, "", "GameFontHighlightSmall", itemX + 40, -9, 468 - itemX - 52)
        name:SetHeight(40)
        name:SetJustifyV("MIDDLE")
        local set = MakeButton(row, "", keyWidth, keyX, -15, function(self)
            if InCombatLockdown() or not window.draft then return end
            if self.capturing then CancelCapture(); return end
            CancelCapture()
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
            self.capturing = true
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(false)
            window.capturing = slot
            window:BindingStatus("Press a key for Slot " .. index .. ". Esc cancels.")
            window:Sync()
        end)
        set:SetHeight(28)
        Hint(set, "Use Slot " .. index, function()
            local keys = window.draft.keys[slot]
            return DisplayKeys(keys) .. "\nClick, then press a key to " ..
                (#keys > 1 and "replace both bindings." or "set the binding.")
        end)
        set:EnableKeyboard(false)
        set:SetScript("OnKeyDown", function(self, key)
            if not self.capturing then return end
            if InCombatLockdown() or key == "ESCAPE" then CancelCapture(); return end
            if IsKeyPressIgnoredForBinding and IsKeyPressIgnoredForBinding(key) then return end
            local chord = CreateKeyChordStringUsingMetaKeyState
                and CreateKeyChordStringUsingMetaKeyState(key) or key
            local confirmed = self.conflictKey == chord and self.conflictAction or nil
            local ok, reason, conflict = StageKey(slot, chord, confirmed)
            if ok then CancelCapture()
            else
                self.conflictKey, self.conflictAction = conflict and chord or nil, conflict
                window:BindingStatus(reason)
            end
        end)
        local clear = MakeButton(row, "X", 22, keyX + keyWidth + 5, -18, function()
            if InCombatLockdown() or not window.draft then return end
            CancelCapture()
            window.draft.keys[slot] = {}
            window.draft.confirmed[slot] = nil
            window:Sync()
        end)
        clear:SetHeight(22)
        Hint(clear, "Clear Slot " .. index, "Remove this slot's keybindings when you save.")
        buttons[slot] = { label = label, icon = icon, name = name, set = set, clear = clear }
    end

    local status = MakeText(page, "", "GameFontHighlightSmall", 0, -149, 468)
    window.controls.status = status
    function window:BindingStatus(message)
        status:SetText(message or "Each key uses the trinket in its slot, even after a swap.")
        if not message then status:SetTextColor(1, 1, 1)
        elseif self.capturing and not buttons[self.capturing].set.conflictKey then status:SetTextColor(1, .82, 0)
        else status:SetTextColor(1, .6, .42) end
        page:SetHeight(162 + math.max(14, status:GetStringHeight()))
        if self.selectedPage == 2 then self:FitPage() end
    end
end

local function TravelIcon(icon)
    if type(icon) == "number" then
        local _, _, _, _, file = C_Item.GetItemInfoInstant(icon)
        icon = Public(C_Item.GetItemIconByID(icon)) or Public(file)
    end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function TravelList(parent, width, rowHeight)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll(math.max(0, math.min(self.limit, self:GetVerticalScroll() - delta * rowHeight * 2)))
    end)
    function scroll:FitRows(count, capacity, reset)
        local visible = math.min(count, capacity)
        local w = width - (count > visible and 24 or 0)
        self.limit = (count - visible) * rowHeight
        self:SetSize(w, math.max(1, visible * rowHeight))
        content:SetSize(w, math.max(1, count * rowHeight))
        self:SetVerticalScroll(reset and 0 or math.min(self.limit, self:GetVerticalScroll()))
        if self.ScrollBar then self.ScrollBar:SetShown(count > visible) end
        self:SetShown(count > 0)
    end
    return scroll, content
end

local SOURCE_ART = {
    Boss = "Icons\\INV_Misc_Bone_HumanSkull_01", Rare = "Icons\\INV_Misc_Bone_HumanSkull_02",
    Quest = "GossipFrame\\AvailableQuestIcon", Vendor = "GossipFrame\\VendorGossipIcon",
    Drop = "Icons\\INV_Misc_Bag_10", Tailoring = "Icons\\Trade_Tailoring",
    Blacksmithing = "Icons\\Trade_BlackSmithing", Enchanting = "Icons\\Trade_Engraving",
    Set = "Icons\\INV_Chest_Cloth_03",
}

-- The guide is a real frame so the cursor can move onto the items.
-- Only the currently hovered row needs an ordinary, non-interactive tooltip.
local function CreateTravelGuide(page, controls, modes)
    local panel = CreateFrame("Frame", nil, page, "BackdropTemplate")
    controls.guidePanel = panel
    panel:SetWidth(324)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    panel:SetBackdropColor(.07, .07, .07, 1)
    panel:SetBackdropBorderColor(.44, .37, .23, 1)
    panel:EnableMouse(true)
    panel:Hide()
    panel.rows = {}
    panel.title = MakeText(panel, "", "GameFontNormal", 11, -11, 156)
    panel.pin = CreateFrame("Button", nil, panel)
    panel.pin:SetSize(114, 23)
    panel.pin:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -35, -5)
    panel.pin.label = MakeText(panel.pin, "Click to pin", "GameFontHighlightSmall", 0, -6, 114)
    panel.pin.label:SetJustifyH("RIGHT")
    panel.close = MakeButton(panel, "X", 22, 294, -6, function() panel:Hide() end)
    panel.close:SetHeight(22)
    Divider(panel, -33, 8, 308)
    local list, content = TravelList(panel, 308, 26)
    panel.scroll = list
    list:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -37)

    local function Anchor()
        local left = window:GetLeft() or 0
        local scale = UIParent:GetEffectiveScale() / window:GetEffectiveScale()
        local right = UIParent:GetWidth() * scale - left - window:GetWidth()
        panel.left = right < panel:GetWidth() and left > right
        panel:ClearAllPoints()
        panel:SetPoint(panel.left and "TOPRIGHT" or "TOPLEFT", window,
            panel.left and "TOPLEFT" or "TOPRIGHT", 0, -PAGE_TOP)
    end

    local function Leave(row)
        if GameTooltip:GetOwner() == row then GameTooltip:Hide() end
        if panel.pinned or panel.closing or not panel:IsShown() then return end
        -- Allow time to cross the gap. A guide on the left opens farther
        -- from its trigger, so also allow the cursor to cross the header.
        local token = {}
        panel.closing = token
        C_Timer.After(panel.left and .8 or .35, function()
            if panel.closing ~= token then return end
            panel.closing = nil
            if not panel.pinned and not panel:IsMouseOver() and not controls.guide:IsMouseOver()
                and not (controls.empty:IsShown() and controls.empty:IsMouseOver()) then panel:Hide() end
        end)
    end

    local function Source(text)
        if not text then return end
        local art = SOURCE_ART[text:match("^(%a+)")] or "Icons\\INV_Misc_Map_01"
        GameTooltip:AddLine("|TInterface\\" .. art .. ":15:15|t " .. text, 1, 1, 1, true)
    end

    -- Use the tab's order, icons and bonus values. Keep the single-item case
    -- easy to read and wrap long combinations instead of widening the tooltip.
    local function BonusLine(label, preview, mode, upgrade)
        local keys = {}
        for _, key in ipairs(controls.totals[mode].keys) do
            if Trink:TravelBonusPart(preview, mode, key) > 0 then keys[#keys + 1] = key end
        end
        local total = Trink:TravelBonusTotal(preview, mode)
        local line = label
        for i, key in ipairs(keys) do
            local display = controls.items[key]
            local icon = key ~= upgrade and display.item and display.item.icon or TravelIcon(display.fallback)
            local part = Trink:TravelBonusPart(preview, mode, key)
            local value = #keys == 1 and display.label or ("|cff78ed75+" .. part .. "%|r")
            line = line .. "   |T" .. icon .. ":16:16|t " .. value
            if i % 4 == 0 and i < #keys then
                GameTooltip:AddLine(line, 1, 1, 1)
                line = ""
            end
        end
        GameTooltip:AddDoubleLine(line, "+" .. total .. "%", 1, 1, 1, .47, .93, .46)
    end

    local function Breakdown(mode, before, after, details)
        local title = controls.totals[mode].caption:GetText()
        if details.zone then title = title .. " in " .. details.zone end
        GameTooltip:AddLine(" ", 1, 1, 1)
        GameTooltip:AddDoubleLine(title, "Total", 1, .82, 0, 1, .82, 0)
        BonusLine("Now", before, mode)
        local total = Trink:TravelBonusTotal(after, mode)
        if total > Trink:TravelBonusTotal(before, mode) then
            BonusLine("Preview", after, mode)
        end
        if details.reapplied and Trink:TravelBonusTotal(details.reapplied, mode) > total then
            BonusLine(details.upgrade == "boots" and "With new Spurs" or "Re-enchanted",
                details.reapplied, mode, details.upgrade)
        end
    end

    local function Details(row)
        local gear, key = controls.gear, row.key
        local display, item = controls.items[key], gear[key]
        local data = display.extra
        GameTooltip:SetOwner(row, panel.left and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
        GameTooltip:SetText(display.label .. " (+" .. Trink.TRAVEL_BONUSES[key] .. "%)", 1, .82, 0)
        if display.tip then GameTooltip:AddLine(display.tip, 1, 1, 1, true) end
        if data and data.pieces then
            local common = Trink.TRAVEL_SOURCES[data.pieces[1]]
            for _, id in ipairs(data.pieces) do
                if Trink.TRAVEL_SOURCES[id] ~= common then common = nil; break end
            end
            Source(common)
            for _, id in ipairs(data.pieces) do
                local owned = item and item.pieces and item.pieces[id]
                local name = data.names[id] or Public(C_Item.GetItemNameByID(id)) or ("Item " .. id)
                local check = owned and " |TInterface\\RAIDFRAME\\ReadyCheck-Ready:14:14|t" or ""
                GameTooltip:AddLine("|T" .. TravelIcon(id) .. ":16:16|t " .. name .. check, 1, 1, 1, true)
                if not common then Source(Trink.TRAVEL_SOURCES[id]) end
            end
        else
            Source(Trink.TRAVEL_SOURCES[key])
        end
        local mode = controls.selected
        local before, after, details = Trink:TravelGuidePreview(key, mode, gear, window.draft)
        local winner = after[mode]
        if not details.hint and mode ~= "mounted" and winner and winner ~= key
            and (mode == "swim" or key == "minor" or key == "speed" or key == "clasp" or key == "runeblade") then
            details.hint = "Doesn't stack with " .. controls.items[winner].label .. "."
        end
        if details.hint then
            GameTooltip:AddLine(" ", 1, 1, 1)
            GameTooltip:AddLine(details.hint, 1, 1, 1, true)
        end
        if not details.enabled then GameTooltip:AddLine("Preview assumes auto-equip is on.", 1, 1, 1, true) end
        if key ~= "rose" then Breakdown(mode, before, after, details) end
        if mode == "mounted" and not (data and data.zones) and after.desert
            and (key == "rose" or after.desert.total ~= after.mounted.total
            or (before.desert and before.desert.total ~= before.mounted.total)) then
            Breakdown("desert", before, after, details)
        end
        GameTooltip:Show()
    end

    local function GuideRow(index)
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(26)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(index - 1) * 26)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(index - 1) * 26)
        if index % 2 == 0 then
            local tint = row:CreateTexture(nil, "BACKGROUND")
            tint:SetAllPoints(row)
            tint:SetColorTexture(1, .82, 0, .055)
        end
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(row)
        highlight:SetColorTexture(1, .82, 0, .15)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.icon:SetTexCoord(.06, .94, .06, .94)
        row.label = MakeText(row, "", "GameFontHighlightSmall", 30, -7)
        row.label:SetPoint("TOPRIGHT", row, "TOPRIGHT", -67, -7)
        row.label:SetWordWrap(false)
        row.check = row:CreateTexture(nil, "ARTWORK")
        row.check:SetSize(15, 15)
        row.check:SetTexture("Interface\\RAIDFRAME\\ReadyCheck-Ready")
        row.check:SetPoint("RIGHT", row, "RIGHT", -48, 0)
        row.value = MakeText(row, "", "GameFontNormalSmall", 0, 0)
        row.value:ClearAllPoints()
        row.value:SetPoint("RIGHT", row, "RIGHT", -5, 0)
        row:SetScript("OnEnter", Details)
        row:SetScript("OnLeave", Leave)
        row:SetScript("OnHide", function(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        panel.rows[index] = row
        return row
    end

    function panel:Refresh()
        local info = modes[controls.selected]
        local count = 0
        self.title:SetText(info.label .. " gear")
        self.pin.label:SetText(self.pinned and "Unpin" or "Click to pin")
        for _, key in ipairs(info.keys) do
            local item = controls.gear[key]
            if item or Trink:TravelGuideVisible(key, controls.gear) then
                count = count + 1
                local row = self.rows[count] or GuideRow(count)
                local display = controls.items[key]
                row.key = key
                row.icon:SetTexture(TravelIcon(display.fallback))
                row.label:SetText(display.label)
                row.check:SetShown(item ~= nil and (not item.count or item.count >= 2))
                row.value:SetText("+" .. Trink.TRAVEL_BONUSES[key] .. "%")
                row:Show()
                if GameTooltip:GetOwner() == row and row:IsMouseOver() then Details(row) end
            end
        end
        for i = count + 1, #self.rows do self.rows[i]:Hide() end
        local height = UIParent:GetHeight() * UIParent:GetEffectiveScale() / page:GetEffectiveScale()
        list:FitRows(count, math.max(3, math.min(12, math.floor((height - 56) / 26))), not self:IsShown())
        self:SetHeight(45 + list:GetHeight())
        Anchor()
    end

    local function Open()
        panel.closing = nil
        panel:Refresh()
        panel:Show()
    end
    local function Pin()
        if panel.pinned then panel:Hide()
        else panel.pinned = true; Open() end
    end
    local function Close() panel:Hide() end
    panel.pin:SetScript("OnClick", Pin)
    panel:SetScript("OnHide", function(self)
        self.pinned, self.closing = nil, nil
        local owner = GameTooltip:GetOwner()
        for _, row in ipairs(self.rows) do
            if owner == row then GameTooltip:Hide(); break end
        end
    end)
    panel:SetScript("OnLeave", Leave)
    panel.pin:SetScript("OnLeave", Leave)
    panel.close:HookScript("OnLeave", Leave)
    list:HookScript("OnLeave", Leave)
    if list.ScrollBar then list.ScrollBar:HookScript("OnLeave", Leave) end
    page:HookScript("OnHide", Close)
    window:HookScript("OnHide", Close)
    window:HookScript("OnDragStop", function() if panel:IsShown() then Anchor() end end)
    for _, button in pairs(controls.tabs) do button:HookScript("OnClick", Close) end
    controls.guide = CreateFrame("Button", nil, page)
    controls.guide:SetSize(100, 24)
    controls.guide:SetPoint("TOPRIGHT", page, "TOPRIGHT", -3, -31)
    MakeText(controls.guide, "|TInterface\\Common\\UI-Searchbox-Icon:15:15|t Gear guide", "GameFontNormalSmall", 0, -4, 100):SetJustifyH("RIGHT")
    controls.empty = CreateFrame("Button", nil, page)
    controls.empty:SetSize(468, 46)
    MakeText(controls.empty, "No gear found. Hover here to browse the gear guide.", "GameFontHighlightSmall", 0, -17, 468):SetJustifyH("CENTER")
    for _, button in ipairs({ controls.guide, controls.empty }) do
        button:SetScript("OnEnter", Open)
        button:SetScript("OnLeave", Leave)
        button:SetScript("OnClick", Pin)
    end
end

local function CreateTravelPage(page)
    local controls = { checks = {}, items = {}, totals = {}, tabs = {}, selected = "run" }
    local bonuses = Trink.TRAVEL_BONUSES
    window.controls.travel = controls

    local function Tint(frame, index)
        frame.tint:SetColorTexture(1, .82, 0, index % 2 == 0 and .055 or 0)
    end

    local function Shade(frame, index)
        local base = frame:CreateTexture(nil, "BACKGROUND")
        base:SetAllPoints(frame)
        base:SetColorTexture(.065, .065, .065, 1)
        frame.tint = frame:CreateTexture(nil, "BORDER")
        frame.tint:SetAllPoints(frame)
        Tint(frame, index)
    end

    local modes = {
        run = { label = "Running", setting = "travelRun", keys = { "clasp", "speed", "minor", "spry" },
            hint = "Use your fastest running gear. Trinkets follow their own rules." },
        swim = { label = "Swimming", setting = "travelSwim", keys = { "clasp", "belt", "cloak", "spry" },
            hint = "Use your fastest swim gear. Trinkets follow their own rules." },
        mounted = { label = "Riding", setting = "travelMount", keys = { "carrot", "rose", "boots", "ridingSkill", "outrider", "gift" },
            hint = "Use your fastest riding gear. Trinkets follow their own rules." },
    }
    for _, ring in ipairs(Trink.TRAVEL_RINGS) do table.insert(modes.run.keys, ring.key) end
    for index, mode in ipairs({ "run", "swim", "mounted" }) do
        local info = modes[mode]
        local tab = Trink.CreateOptionsTab(page, info.label, function()
            controls.selected = mode
            window:LayoutTravel()
        end)
        tab:SetSize(154, 22)
        tab:SetPoint("TOPLEFT", page, "TOPLEFT", (index - 1) * 157, 0)
        controls.tabs[mode] = tab

        local header = CreateFrame("Frame", nil, page)
        header:SetSize(300, 30)
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -28)
        MakeText(header, "Auto-equip gear", "GameFontNormal", 2, -9)
        local toggle = Trink:CreateSwitch(header)
        toggle:SetPoint("TOPLEFT", header, "TOPLEFT", 119, -4)
        toggle:SetScript("OnClick", function(self)
            if InCombatLockdown() or not window.draft or not self:IsEnabled() then return end
            window.draft[info.setting] = self:GetChecked() == true
            window:Sync()
        end)
        Hint(toggle, info.label, info.hint)
        controls.checks[info.setting] = toggle
    end

    local list, content = TravelList(page, 468, 32)
    controls.list = list
    local function Item(key, label, icon, tip, ring, extra)
        local bonus = bonuses[key]
        local box = CreateFrame("Frame", nil, content)
        box:SetHeight(32)
        box:EnableMouse(true)
        Shade(box, 1)
        local art = box:CreateTexture(nil, "ARTWORK")
        art:SetSize(24, 24)
        art:SetPoint("LEFT", box, "LEFT", 8, 0)
        art:SetTexCoord(.06, .94, .06, .94)
        local title = MakeText(box, label, "GameFontHighlightSmall", 41, -10, 186)
        title:SetWordWrap(false)
        local percent = MakeText(box, "+" .. bonus .. "%", "GameFontNormalSmall", 417, -10, 41)
        percent:ClearAllPoints()
        percent:SetPoint("RIGHT", box, "RIGHT", -9, 0)
        percent:SetJustifyH("RIGHT")
        local name = MakeText(box, "", "GameFontHighlightSmall", 230, -10, 182)
        name:SetWordWrap(false)
        local display = { box = box, icon = art, name = name, title = title, bonus = percent,
            fallback = icon, ring = ring, extra = extra, label = label, tip = tip }
        controls.items[key] = display
        Hint(box, label .. " (+" .. bonus .. "%)", function()
            local item = display.item
            if not item or key == "gift" then return tip or label end
            if item.unusable then return item.unusable end
            if item.count then return tip .. " See the gear guide for pieces." end
            local prefix = item.name and item.name ~= label and (item.name .. "\n") or ""
            if item.unbound then return prefix .. "Equip this item once to bind it." end
            if item.pending then return prefix .. "Waiting for item information." end
            return prefix .. (item.equipped and "Equipped." or "In your bags.") .. (tip and " " .. tip or "")
        end)
    end

    Item("clasp", "Hyjal Postal Clasp", 260308, "Set the Clasp's delay in My trinkets.")
    Item("spry", "Spry Boots", 18411, "These boots help with both running and swimming.")
    Item("speed", "Boots - Speed", "Interface\\Icons\\Spell_Holy_GreaterHeal")
    Item("minor", "Boots - Minor Speed", "Interface\\Icons\\Spell_Holy_GreaterHeal")
    for _, ring in ipairs(Trink.TRAVEL_RINGS) do
        Item(ring.key, ring.name, ring.id, "Works in " .. ring.area .. ".", ring)
    end
    Item("belt", "Azure Silk Belt", 7052)
    Item("cloak", "Cloak of Hermitic Bliss", 273084,
        "Slows running by 25%. Trink restores your usual cloak on land as soon as combat allows.")
    Item("carrot", "Carrot on a Stick", 11122)
    Item("rose", "The Desert Rose", 274648, "Only applies in deserts.")
    Item("boots", "Mithril Spurs", 7969)
    Item("ridingSkill", "Gloves - Riding Skill", "Interface\\Icons\\Spell_Holy_GreaterHeal")
    Item("outrider", "Outrider's Gloves", 287010, "The gloves' built-in bonus doesn't stack with other riding bonuses.")
    Item("gift", "Gift of Galloping", 271871, "Temporary riding buff.")

    for _, extra in ipairs(Trink.TRAVEL_EXTRA) do
        table.insert(modes[extra.mode].keys, extra.key)
        local tip = (extra.area or extra.pieces) and extra.tip or nil
        Item(extra.key, extra.name, extra.id, tip, nil, extra)
    end
    CreateTravelGuide(page, controls, modes)
    Shade(controls.empty, 2)

    local delay = CreateFrame("Frame", nil, page)
    delay:SetSize(468, 40)
    local slider = CreateFrame("Slider", "TrinkTravelDelay", delay, "OptionsSliderTemplate")
    controls.delay = slider
    slider:SetPoint("TOPLEFT", delay, "TOPLEFT", 253, -9)
    slider:SetSize(195, 16)
    slider:SetMinMaxValues(1, Trink.MAX_MOVEMENT_DELAY)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    if TrinkTravelDelayLow then TrinkTravelDelayLow:SetText("1s") end
    if TrinkTravelDelayHigh then TrinkTravelDelayHigh:SetText(Trink.MAX_MOVEMENT_DELAY .. "s") end
    if TrinkTravelDelayText then TrinkTravelDelayText:Hide() end
    slider.caption = MakeText(delay, "", "GameFontNormal", 9, -5, 225)
    slider.help = MakeText(delay, "Excludes trinkets.", "GameFontHighlightSmall", 9, -22, 225)
    slider:SetScript("OnValueChanged", function(_, value)
        if window.syncing or InCombatLockdown() or not window.draft then return end
        window.draft.travelDelay = Trink:MovementDelay(value)
        window:Sync()
    end)
    Hint(slider, "Gear delay", "Running and swimming share this delay. Set trinket delays in My trinkets.")

    local function UpdateDelayCaption()
        local activity = modes[controls.selected].label
        slider.caption:SetText(activity .. " gear equip delay (" .. window.draft.travelDelay .. "s)")
    end

    local function UsableForDelay(item)
        if item.unbound or item.pending or item.unusable then return false end
        if not item.pieces then return true end
        local ready = 0
        for _, piece in pairs(item.pieces) do
            if not piece.unbound and not piece.pending and not piece.unusable then
                ready = ready + 1
                if ready == 2 then return true end
            end
        end
        return false
    end

    local heading = CreateFrame("Frame", nil, page)
    heading:SetSize(468, 23)
    heading.label = MakeText(heading, "Speed bonuses", "GameFontNormal", 2, 0)
    MakeText(heading, "Total", "GameFontNormalSmall", 417, -1, 41):SetJustifyH("RIGHT")
    Divider(heading, -18, 0)
    controls.bonusHeading = heading

    local function BonusHint(row, key, counted)
        local item = controls.gear[key]
        if not item then return "Missing" end
        if item.unusable then return item.unusable end
        if item.pending then return "Waiting for item information." end
        if item.unbound then return "Equip this item once to bind it." end
        if key == "rose" and row.mode == "mounted" then return "Only applies in deserts." end
        local reason = controls.inactive[key]
        if reason == "disabled" then return "Enable this trinket in My trinkets." end
        if reason == "manual" then return "Set to Manual. Equip it or choose an automatic rule." end
        if reason == "unconfigured" then return "Add this item to My trinkets to use its bonus." end
        local display = controls.items[key]
        local gear = display.ring or display.extra
        if reason == "location" and gear and gear.area then return "Works in " .. gear.area .. "." end
        if reason == "set" and item.count < 2 then return "You need two pieces for this bonus." end
        if counted then
            if row.parts[key].paired then return "Both rings count toward your running speed here." end
            if row.best == key then return "Your fastest available bonus." end
            return "Counts toward your " .. row.activity:lower() .. " speed bonus."
        end
        if key ~= "clasp" and key ~= "rose" and key ~= "carrot" and not window.draft[row.setting] then
            return "Turn on " .. row.activity .. " to use this gear."
        end
        if reason == "set" then return "Trink needs two usable pieces for this bonus." end
        if reason == "slot" then return "Trink found a faster combination for this slot." end
        if display.ring then return "Trink uses the fastest rings it can swap back." end
        if row.best then
            return "Doesn't stack with " .. controls.items[row.best].title:GetText()
                .. " (+" .. bonuses[row.best] .. "%)."
        end
        if key == "outrider" or key == "footwraps" then
            return "The built-in 5% doesn't stack with your other riding bonuses."
        end
        if row.parts.outrider and row.parts.outrider.counted then return "Doesn't stack with Outrider's Gloves." end
        if row.parts.footwraps and row.parts.footwraps.counted then return "Doesn't stack with Xorothian Footwraps." end
        return "Trink found a faster combination for this slot."
    end

    local function Total(index, mode, label, setting, keys)
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(468, 26)
        Shade(row, index)
        row.mode, row.setting, row.keys, row.parts = mode, setting, keys, {}
        row.activity = setting == "travelMount" and "Riding" or label
        row.caption = MakeText(row, label, "GameFontHighlightSmall", 9, -7, 112)
        row.empty = MakeText(row, "None", "GameFontDisableSmall", 124, -7)
        row.amount = MakeText(row, "", "GameFontHighlightSmall", 417, -7, 41)
        row.amount:SetJustifyH("RIGHT")
        for _, key in ipairs(keys) do
            local part = CreateFrame("Frame", nil, row)
            part:SetSize(56, 24)
            part.icon = part:CreateTexture(nil, "ARTWORK")
            part.icon:SetSize(17, 17)
            part.icon:SetPoint("LEFT", part, "LEFT", 0, 0)
            part.icon:SetTexCoord(.06, .94, .06, .94)
            part.value = MakeText(part, "+" .. bonuses[key] .. "%", "GameFontHighlightSmall", 20, -6, 36)
            part:EnableMouse(true)
            local name = controls.items[key].title:GetText()
            Hint(part, name .. " (+" .. bonuses[key] .. "%)", function()
                if part.paired then GameTooltip:SetText(name .. " (" .. part.value:GetText() .. ")", 1, .82, 0) end
                return BonusHint(row, key, part.counted)
            end)
            row.parts[key] = part
        end
        controls.totals[mode] = row
        return row
    end

    local rows = {
        Total(1, "run", "Running", "travelRun", modes.run.keys),
        Total(1, "swim", "Swimming", "travelSwim", modes.swim.keys),
        Total(1, "mounted", "Mounted", "travelMount", modes.mounted.keys),
        Total(2, "desert", "Mounted (deserts)", "travelMount", modes.mounted.keys),
    }

    local function Colour(text, counted)
        if counted then text:SetTextColor(.47, .93, .46)
        else text:SetTextColor(.6, .6, .6) end
    end

    function window:RefreshTravelTotals()
        if not self.watchingTravel or not controls.gear or not self.draft then return end
        local preview = Trink:TravelBonusPreview(controls.gear, window.draft)
        controls.inactive = preview.inactive
        for _, row in ipairs(rows) do
            row.best = row.setting ~= "travelMount" and preview[row.mode] or nil
            local total = Trink:TravelBonusTotal(preview, row.mode)
            local count = 0
            for _, key in ipairs(row.keys) do
                local part, item = row.parts[key], controls.gear[key]
                part.counted = false
                part:SetShown(item ~= nil)
                if item then
                    part:ClearAllPoints()
                    part:SetPoint("TOPLEFT", row, "TOPLEFT", 124 + (count % 5) * 57, -1 - math.floor(count / 5) * 24)
                    local value = Trink:TravelBonusPart(preview, row.mode, key)
                    part.paired = value > bonuses[key]
                    part.counted = value > 0
                    part.value:SetText("+" .. (part.counted and value or bonuses[key]) .. "%")
                    part.icon:SetTexture(controls.items[key].icon:GetTexture())
                    part.icon:SetDesaturated(not part.counted)
                    part.icon:SetAlpha(part.counted and 1 or .55)
                    Colour(part.value, part.counted)
                    count = count + 1
                end
            end
            row:SetHeight(2 + 24 * math.max(1, math.ceil(count / 5)))
            row.empty:SetShown(count == 0)
            row.amount:SetText("+" .. total .. "%")
            Colour(row.amount, total > 0)
        end
        if controls.guidePanel:IsShown() then controls.guidePanel:Refresh() end
    end

    function window:SyncTravel()
        for key, check in pairs(controls.checks) do check:SetState(self.draft[key]) end
        slider:SetValue(self.draft.travelDelay)
        if delay:IsShown() then UpdateDelayCaption() end
        self:RefreshTravelTotals()
    end

    function window:LayoutTravel()
        local info = modes[controls.selected]
        for mode, tab in pairs(controls.tabs) do
            local selected = mode == controls.selected
            tab.selected:SetShown(selected)
            tab:SetEnabled(not selected)
            tab.label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
            controls.checks[modes[mode].setting]:GetParent():SetShown(selected)
        end
        local y, count, showDelay = 62, 0, false
        local function Place(frame, gap)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            y = y + frame:GetHeight() + gap
        end
        for _, display in pairs(controls.items) do display.box:Hide() end
        for _, key in ipairs(info.keys) do
            local display = controls.items[key]
            if display.item then
                if not showDelay and controls.selected ~= "mounted" and key ~= "clasp" then
                    showDelay = UsableForDelay(display.item)
                end
                count = count + 1
                Tint(display.box, count)
                display.box:ClearAllPoints()
                display.box:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(count - 1) * 32)
                display.box:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(count - 1) * 32)
                display.box:Show()
            end
        end
        list:FitRows(count, 7, controls.listMode ~= controls.selected)
        controls.listMode = controls.selected
        for _, key in ipairs(info.keys) do
            controls.items[key].name:SetWidth(list:GetWidth() - 286)
        end
        controls.empty:SetShown(count == 0)
        Place(count == 0 and controls.empty or list, 0)
        delay:SetShown(showDelay)
        if showDelay then
            UpdateDelayCaption()
            y = y + 10
            Place(delay, 0)
        end
        y = y + 15
        Place(heading, 0)
        for _, row in ipairs(rows) do
            local visible = info.setting == row.setting
            row:SetShown(visible)
            if visible then Place(row, 0) end
        end
        page:SetHeight(y + 10)
        self:FitPage()
    end

    function window:RefreshTravelGear(gear)
        gear = gear or Trink:TravelGearStatus()
        controls.gear, controls.waiting = gear, gear.waiting
        self:WatchItemData()
        for key, display in pairs(controls.items) do
            local item = gear[key]
            display.item = item
            if item then
                display.icon:SetTexture(item.icon or TravelIcon(display.fallback))
                local status = display.name
                if item.unusable then
                    status:SetText("Unavailable")
                    status:SetTextColor(1, .72, .45)
                elseif item.unbound or item.pending then
                    status:SetText(item.pending and "Checking item..." or "Equip once to bind")
                    status:SetTextColor(1, .72, .45)
                else
                    local enchant = key == "minor" or key == "speed" or key == "boots" or key == "ridingSkill"
                    local value = enchant and item.name or (item.equipped and "Equipped" or "In bags")
                    if key == "gift" then value = "Active buff" end
                    if key == "rose" then value = value .. " (deserts only)" end
                    local entry = display.ring or display.extra
                    if item.count then
                        value = item.count == 1 and "1 of 2 pieces" or (item.count .. " pieces")
                    elseif entry and entry.area then
                        value = entry.area
                        if entry.zones and #value > 25 then value = "Works in " .. #entry.zones .. " areas" end
                    end
                    if display.ring then
                        display.title:SetText(display.ring.name .. (item.second and " (2)" or ""))
                    end
                    status:SetText(value)
                    status:SetTextColor(1, 1, 1)
                end
            end
        end
        self:RefreshTravelTotals()
        self:LayoutTravel()
    end
end

local function SetupEquipmentPreview()
    local buttons = window.controls.keybinds
    function window:WatchEquipment()
        local travel = self:IsShown() and self.draft and self.selectedPage == 4
        local active = self:IsShown() and self.draft and (self.selectedPage == 2
            or (self.selectedPage == 1 and self.draft.barLayout ~= "separate"))
        if self.watchingEquipment == active and self.watchingTravel == travel then return end
        self.watchingEquipment, self.watchingTravel = active, travel
        if active or travel then
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        else
            self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        end
        if travel then
            self:RegisterEvent("BAG_UPDATE_DELAYED")
            self:RegisterEvent("UNIT_AURA")
            self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
            self:RegisterEvent("ZONE_CHANGED")
            self:RegisterEvent("ZONE_CHANGED_INDOORS")
            self:RefreshTravelGear()
        else
            self:UnregisterEvent("BAG_UPDATE_DELAYED")
            self:UnregisterEvent("UNIT_AURA")
            self:UnregisterEvent("ZONE_CHANGED_NEW_AREA")
            self:UnregisterEvent("ZONE_CHANGED")
            self:UnregisterEvent("ZONE_CHANGED_INDOORS")
        end
        if active then
            for _, slot in ipairs(SLOTS) do RefreshEquippedItem(slot) end
            self:WatchItemData()
        elseif not travel then
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        end
    end
    function window:WatchItemData()
        local waiting = self.controls.travel.waiting
        if (self.watchingTravel and waiting and next(waiting))
            or (self.watchingEquipment and (buttons[13].waitingFor or buttons[14].waitingFor)) then
            self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        else
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        end
    end
    window:SetScript("OnEvent", function(_, event, arg, success)
        if InCombatLockdown() then return end
        if window.watchingTravel then
            if event:find("^ZONE_CHANGED") then window:RefreshTravelTotals(); return end
            if event == "UNIT_AURA" then
                if arg ~= "player" then return end
                local gear = window.controls.travel.gear
                local active = Trink:HasGalloping()
                if active ~= (gear.gift ~= nil) then
                    gear.gift = active and {} or nil
                    window:RefreshTravelGear(gear)
                end
                return
            end
            if event == "GET_ITEM_INFO_RECEIVED" and not (Public(success)
                and window.controls.travel.waiting[Public(arg)]) then return end
            window:RefreshTravelGear()
            return
        end
        if not Public(arg) then return end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            if not buttons[arg] then return end
            RefreshEquippedItem(arg)
        elseif event == "GET_ITEM_INFO_RECEIVED" and Public(success) then
            if buttons[13].waitingFor ~= arg and buttons[14].waitingFor ~= arg then return end
            for _, slot in ipairs(SLOTS) do
                if buttons[slot].waitingFor == arg then RefreshEquippedItem(slot) end
            end
        end
        window:WatchItemData()
    end)
end

-- WoW can reanchor the window to any edge after a drag. Keep the top still
-- when switching pages, including positions saved by older versions.
local function AnchorTop(frame, point, relativePoint, x, y)
    if not point:find("TOP") then
        y = y + frame:GetHeight() * (point:find("BOTTOM") and 1 or .5)
        point = point:find("LEFT") and "TOPLEFT" or point:find("RIGHT") and "TOPRIGHT" or "TOP"
    end
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, relativePoint, x, y)
    return point, y
end

local function CreateSettingsWindow()
    if window then return window end
    -- Match Buff Rag's compact floating Global Settings frame.
    window = CreateFrame("Frame", "TrinkBarSettings", UIParent, "BackdropTemplate")
    window:SetWidth(492)
    window:SetScale(.9)
    window:SetPoint("TOP", UIParent, "CENTER", 0, 211)
    window:SetClampedToScreen(true)
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    window:SetBackdropColor(.07, .07, .07, 1)
    window:SetBackdropBorderColor(.44, .37, .23, 1)
    window:Hide()
    window.controls = { keybinds = {}, layout = {} }
    Trink.barSettingsWindow = window
    local heading = MakeText(window, "Trink Settings", "GameFontNormal", 12, -11)
    window.heading = heading
    local close = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -8, -7)
    close:SetSize(22, 22)
    close:SetText("X")
    close:SetScript("OnClick", function() window:Hide() end)
    window.CloseButton = close

    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        if type(point) == "string" and type(x) == "number" and type(y) == "number" then
            relativePoint = relativePoint or point
            point, y = AnchorTop(self, point, relativePoint, x, y)
            local position = { point = point, relativePoint = relativePoint, x = x, y = y }
            TrinkDB.barSettingsPosition = position
            if Trink.db and Trink.db ~= TrinkDB then Trink.db.barSettingsPosition = position end
        end
    end)
    window:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        self:WatchEquipment()
        CancelCapture()
        if not self.combatHidden then
            if self.draft and Trink.ApplyBarSettings and not InCombatLockdown() then
                Trink:ApplyBarSettings(SavedSettings())
            end
            self.draft = nil
            Trink.itemBadgesPreviewEnabled = nil
            if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
        end
    end)
    window:SetScript("OnShow", function(self)
        if InCombatLockdown() then self:Hide(); return end
        if not self.draft then LoadDraft() end
        self:Sync()
    end)
    local tabs, pages = {}, {}
    function window:FitPage()
        local page = pages[self.selectedPage]
        if page then self:SetHeight(PAGE_TOP + page:GetHeight() + FOOTER_HEIGHT) end
    end
    local function SelectPage(index)
        CancelCapture()
        window.selectedPage = index
        for i, page in ipairs(pages) do
            local selected = i == index
            page:SetShown(selected)
            tabs[i].selected:SetShown(selected)
            tabs[i]:SetEnabled(not selected)
            tabs[i].label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
        end
        window:WatchEquipment()
        window:FitPage()
    end
    function window:SelectPage(index) SelectPage(index) end
    for index, label in ipairs({ "Button Bar", "Keybindings", "Fishing", "Travel Gear" }) do
        local tab = Trink.CreateOptionsTab(window, label, function() SelectPage(index) end)
        tab:SetSize(114, 22)
        tab:SetPoint("TOPLEFT", window, "TOPLEFT", 12 + (index - 1) * 118, -39)
        tabs[index] = tab
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -PAGE_TOP)
        page:SetWidth(468)
        pages[index] = page
    end
    window.tabs, window.pages = tabs, pages
    Divider(window, -61)
    CreateBarPage(pages[1])
    CreateKeyPage(pages[2])
    CreateFishingPage(pages[3])
    CreateTravelPage(pages[4])
    SetupEquipmentPreview()

    local line = Divider(window, 0)
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 12, FOOTER_HEIGHT)
    local cancel = MakeButton(window, "Cancel", 92, 0, 0, function() window:Hide() end)
    cancel:ClearAllPoints()
    cancel:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 12, 12)
    cancel:SetHeight(23)
    local save = MakeButton(window, "Save", 92, 0, 0, SaveDraft)
    save:ClearAllPoints()
    save:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -12, 12)
    save:SetHeight(23)
    window.controls.cancel, window.controls.save = cancel, save

    function window:Sync()
        if not self.draft then return end
        self.syncing = true
        self:SyncFishing()
        self:SyncBar()
        self:SyncTravel()
        for _, slot in ipairs(SLOTS) do
            local controls = self.controls.keybinds[slot]
            local keys = self.draft.keys[slot]
            controls.set:SetText(self.capturing == slot and "Press a key..." or DisplayKeys(keys))
            controls.clear:SetEnabled(#keys > 0)
        end
        save:SetEnabled(not self.capturing and SettingsDraftChanged())
        self:WatchEquipment()
        self:FitPage()
        self.syncing = false
    end
    SelectPage(1)
    return window
end

function Trink:OpenBarSettings()
    if InCombatLockdown() then Print("Settings are available out of combat."); return end
    local settings = CreateSettingsWindow()
    if not settings:IsShown() then
        local position = type(TrinkDB) == "table" and TrinkDB.barSettingsPosition
        if type(position) == "table" and type(position.point) == "string"
            and type(position.x) == "number" and type(position.y) == "number" then
            AnchorTop(settings, position.point, position.relativePoint or position.point,
                position.x, position.y)
        end
        settings:Show()
    else
        settings:Raise()
    end
end

function Trink:ToggleBarSettings()
    if window and window:IsShown() then window:Hide()
    else self:OpenBarSettings() end
end

local function OpenMainOptions()
    if InCombatLockdown() then Print("Settings are available out of combat."); return end
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() and HideUIPanel then
        HideUIPanel(InterfaceOptionsFrame)
    end
    Trink:CreatePanel()
    if TrinkOptions:IsShown() then TrinkOptions:Raise()
    else TrinkOptions:Show() end
end

function Trink:RegisterAddonOptions()
    if self.addonOptionsPage then return end
    local page = CreateFrame("Frame", "TrinkAddonOptions", UIParent)
    page.name = "Trink"
    page:Hide()
    local gradient = page:CreateTexture(nil, "BACKGROUND")
    gradient:SetAllPoints(page)
    gradient:SetColorTexture(1, 1, 1, 1)
    if gradient.SetGradient and CreateColor then
        gradient:SetGradient("VERTICAL", CreateColor(.55, .30, 0, .4), CreateColor(.55, .30, 0, 0))
    end
    local function title(value, size, point, relativePoint, x, y)
        local label = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size)
        label:SetTextColor(1, .82, 0)
        label:SetText(value)
        label:SetPoint(point, page, relativePoint, x, y)
        return label
    end
    title("Trink", 64, "TOP", "TOP", 0, -70)
    title("By Zivany Dots", 27, "TOP", "TOP", 0, -145)
    local open = CreateFrame("Button", "TrinkOpenOptions", page, "UIPanelButtonTemplate")
    open:SetSize(170, 30)
    open:SetPoint("CENTER", page, "CENTER", 0, 0)
    open:SetText("Open Options")
    open:SetScript("OnClick", OpenMainOptions)
    title("/trink", 52, "CENTER", "CENTER", 0, -125)
    self.addonOptionsPage = page
    self.addonOptionsOpenButton = open

    local bindingsPage = CreateFrame("Frame", "TrinkAddonKeybindings", UIParent)
    bindingsPage.name = "Keybindings"
    bindingsPage.parent = page.name
    bindingsPage:Hide()
    MakeText(bindingsPage, "Trink Keybindings", "GameFontNormalLarge", 24, -28)
    MakeText(bindingsPage, "Use these keys to activate the trinkets currently equipped in slots 1 and 2.",
        "GameFontHighlight", 24, -65, 600)
    local bindingLabels = {}
    for index, slot in ipairs(SLOTS) do
        bindingLabels[slot] = MakeText(bindingsPage, "", "GameFontHighlight", 24,
            -110 - (index - 1) * 34, 600)
    end
    function bindingsPage:Sync()
        for index, slot in ipairs(SLOTS) do
            bindingLabels[slot]:SetText("Slot " .. index .. ": " .. DisplayKeys(BindingKeys(slot)))
        end
    end
    bindingsPage:SetScript("OnShow", function(self) self:Sync() end)
    local keySettings = CreateFrame("Button", "TrinkOpenKeySettings", bindingsPage, "UIPanelButtonTemplate")
    keySettings:SetSize(180, 30)
    keySettings:SetPoint("TOPLEFT", bindingsPage, "TOPLEFT", 24, -195)
    keySettings:SetText("Open Trink settings")
    keySettings:SetScript("OnClick", function()
        Trink:OpenBarSettings()
        if window and window:IsShown() then window:SelectPage(2) end
    end)
    self.addonKeybindingsPage = bindingsPage
    self.addonKeybindingsOpenButton = keySettings

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(page, page.name)
        if Settings.RegisterCanvasLayoutSubcategory then
            self.addonKeybindingsCategory = Settings.RegisterCanvasLayoutSubcategory(
                category, bindingsPage, "Keybindings")
        end
        Settings.RegisterAddOnCategory(category)
        self.addonOptionsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(page)
        InterfaceOptions_AddCategory(bindingsPage)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        Trink:RegisterAddonOptions()
        events:UnregisterEvent("ADDON_LOADED")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:RegisterEvent("UPDATE_BINDINGS")
    elseif event == "PLAYER_REGEN_DISABLED" then
        if window and window:IsShown() then
            CancelCapture()
            window.combatHidden = true
            window.resumeAfterCombat = true
            window:Hide()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if window and window.resumeAfterCombat then
            window.resumeAfterCombat = nil
            window.combatHidden = nil
            window:Show()
        end
    elseif event == "UPDATE_BINDINGS" then
        if Trink.addonKeybindingsPage and Trink.addonKeybindingsPage:IsShown() then
            Trink.addonKeybindingsPage:Sync()
        end
        if window and window:IsShown() and not window.savingBindings then
            local changed = false
            for _, slot in ipairs(SLOTS) do
                if not SameKeys(BindingKeys(slot), window.baseKeys[slot]) then changed = true; break end
            end
            if changed and not BindingDraftChanged() then
                for _, slot in ipairs(SLOTS) do
                    window.baseKeys[slot] = BindingKeys(slot)
                    window.draft.keys[slot] = CopyKeys(window.baseKeys[slot])
                end
                window.bindingSet = CurrentBindingSet()
            elseif changed then
                window:BindingStatus("WoW keybinds changed. Reopen Trink settings before saving.")
            end
            window:Sync()
        end
    end
end)
