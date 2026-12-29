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
        movementDelay = Trink:MovementDelay(db.movementDelay),
        barLayout = layout,
        barFrameVisible = db.barFrameVisible ~= false,
        barDragModifier = modifier,
        showSpeedOnBar = db.showSpeedOnBar ~= false,
        showItemBadges = db.showItemBadges ~= false,
        showSwapReports = db.showSwapReports ~= false,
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
    return #labels > 0 and table.concat(labels, " / ") or "Not bound"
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
    window.controls.status:SetText("")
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
    local delayChanged = window.draft.movementDelay ~= Trink:MovementDelay(TrinkDB.movementDelay)
    CancelCapture()
    window.savingBindings = true
    local ok, reason = SaveBindingsDraft()
    window.savingBindings = nil
    if not ok then window.controls.status:SetText(reason); return end
    for key in pairs(SavedSettings()) do
        TrinkDB[key] = window.draft[key]
        if Trink.db and Trink.db ~= TrinkDB then Trink.db[key] = window.draft[key] end
    end
    if window.draft.fishingPlacement == "custom" and window.draft.fishingPosition then
        Trink:SaveFishingPosition(window.draft.fishingPosition)
    end
    if Trink.ApplyBarSettings then Trink:ApplyBarSettings(TrinkDB) end
    Trink:UpdateFishingReminder()
    window.draft = nil
    Trink.itemBadgesPreviewEnabled = nil
    window:Hide()
    if delayChanged then
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule(0)
    end
    if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
    Print("Trink settings saved.")
end

function Trink:RefreshMinimapSetting()
    if window and window.controls and window.controls.minimap then
        window.controls.minimap:SetChecked(type(TrinkDB) ~= "table" or TrinkDB.minimapEnabled ~= false)
    end
end

local MODES = {
    { key = "last", label = "Restore last equipped weapons" },
    { key = "specified", label = "Restore specified weapons" },
}
local HANDS = {
    { slot = 16, label = "Main hand", key = "fishingMain", other = "fishingOff" },
    { slot = 17, label = "Off hand", key = "fishingOff", other = "fishingMain" },
}

local function CreateFishingPage(page)
    local controls = { slots = {}, checks = {} }
    window.controls.fishing = controls
    MakeText(page, "Fishing pole reminder", "GameFontNormal", 0, 0)
    Divider(page, -18, 0, 468)
    local function Checkbox(key, label, x, y)
        local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
        check.caption = MakeText(page, label, "GameFontHighlightSmall", x + 27, y - 4, 202)
        check:SetScript("OnClick", function(self)
            if InCombatLockdown() or not window.draft then return end
            window.draft[key] = self:GetChecked() == true
            window:Sync()
        end)
        controls.checks[key] = check
    end
    Checkbox("fishingEnabled", "Enable fishing pole reminder", 0, -32)
    Checkbox("fishingFlash", "Flash when targeting an enemy", 238, -32)
    Checkbox("fishingWarning", "Show warning when entering combat", 0, -72)
    Checkbox("fishingSound", "Play warning sound", 238, -72)
    Divider(page, -112, 0, 468)
    MakeText(page, "Button position", "GameFontNormal", 0, -133)
    local placement = CreateFrame("DropdownButton", "TrinkFishingPlacement", page, "WowStyle1DropdownTemplate")
    placement:SetPoint("TOPLEFT", page, "TOPLEFT", 174, -126)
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
                if InCombatLockdown() or not window.draft then return end
                window.draft.fishingPlacement = key
                Preview()
                window:Sync()
            end)
        end
    end)
    controls.placement = placement
    controls.dragHint = MakeText(page, "", "GameFontHighlightSmall", 0, -163, 466)
    Divider(page, -194, 0, 468)
    MakeText(page, "Weapon restoration", "GameFontNormal", 0, -215)
    local menu = CreateFrame("DropdownButton", "TrinkFishingMode", page, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", page, "TOPLEFT", 174, -208)
    menu:SetSize(290, 25)
    menu:SetupMenu(function(_, root)
        for _, mode in ipairs(MODES) do
            root:CreateRadio(mode.label, function()
                return window.draft and window.draft.fishingMode == mode.key
            end, function()
                if InCombatLockdown() or not window.draft then return end
                window.draft.fishingMode = mode.key
                window:Sync()
            end)
        end
    end)
    controls.mode = menu
    local status = MakeText(page, "", "GameFontHighlightSmall", 0, -245, 466)
    controls.status = status
    for index, hand in ipairs(HANDS) do
        local x = (index - 1) * 238
        local slot = CreateFrame("Button", nil, page, "BackdropTemplate")
        slot.weaponKey = hand.key
        slot.caption = MakeText(page, hand.label, "GameFontNormalSmall", x, -272)
        slot:SetSize(228, 54)
        slot:SetPoint("TOPLEFT", page, "TOPLEFT", x, -290)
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
            if not draft or draft.fishingMode ~= "specified" or InCombatLockdown() then return end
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

    function window:SyncFishing()
        local draft = self.draft
        for key, check in pairs(controls.checks) do
            local enabled = key == "fishingEnabled" or draft.fishingEnabled
            check:SetChecked(draft[key])
            check:SetEnabled(enabled)
            check.caption:SetAlpha(enabled and 1 or .5)
        end
        placement:SetDefaultText(PlacementLabel(draft.fishingPlacement))
        placement:GenerateMenu()
        local modifier = draft.barDragModifier == "shift" and "Shift"
            or draft.barDragModifier == "alt" and "Alt" or "Ctrl"
        controls.dragHint:SetText("Hold " .. modifier .. " and drag the fishing pole button to place it anywhere.")
        local manual = draft.fishingMode == "specified"
        menu:SetDefaultText(MODES[manual and 2 or 1].label)
        menu:GenerateMenu()
        status:SetShown(manual)
        status:SetTextColor(1, 1, 1)
        status:SetText("Drag items into the slots below. Right-click a slot to clear it.")
        for hand, slot in pairs(controls.slots) do
            slot.caption:SetShown(manual)
            slot:SetShown(manual)
            local item = manual and draft[slot.weaponKey]
            local blocked = hand == 17 and draft.fishingMain and draft.fishingMain.equip == "INVTYPE_2HWEAPON"
            slot.item = item
            slot.icon:SetTexture(item and item.icon or "Interface\\PaperDoll\\UI-PaperDoll-Slot-"
                .. (hand == 16 and "MainHand" or "SecondaryHand"))
            slot.label:SetText(item and Trink:WeaponLabel(item) or blocked and "Two-handed weapon" or "Drop item here")
            slot:SetAlpha(blocked and .5 or 1)
        end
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

local function CreateSettingsWindow()
    if window then return window end
    -- Match Buff Rag's compact floating Global Settings frame.
    window = CreateFrame("Frame", "TrinkBarSettings", UIParent, "BackdropTemplate")
    window:SetSize(492, 480)
    window:SetScale(.9)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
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
            local position = { point = point, relativePoint = relativePoint, x = x, y = y }
            TrinkDB.barSettingsPosition = position
            if Trink.db and Trink.db ~= TrinkDB then Trink.db.barSettingsPosition = position end
        end
    end)
    window:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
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
        if not self.draft then
            self.draft = SavedSettings()
            self.draft.keys = {}
            self.draft.confirmed = {}
            self.baseKeys = {}
            for _, slot in ipairs(SLOTS) do
                self.baseKeys[slot] = BindingKeys(slot)
                self.draft.keys[slot] = CopyKeys(self.baseKeys[slot])
            end
            self.bindingSet = CurrentBindingSet()
        end
        self:Sync()
    end)
    local tabs, pages = {}, {}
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
    end
    function window:SelectPage(index) SelectPage(index) end
    for index, label in ipairs({ "Button Bar", "Keybindings", "Fishing" }) do
        local tab = CreateFrame("Button", nil, window)
        tab:SetSize(153, 22)
        tab:SetPoint("TOPLEFT", window, "TOPLEFT", 12 + (index - 1) * 157, -39)
        tab.background = tab:CreateTexture(nil, "BACKGROUND")
        tab.background:SetAllPoints(tab)
        tab.background:SetColorTexture(.22, .21, .18, 1)
        tab.selected = tab:CreateTexture(nil, "ARTWORK")
        tab.selected:SetAllPoints(tab)
        tab.selected:SetColorTexture(.42, .04, .025, 1)
        tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tab.label:SetPoint("CENTER", tab, "CENTER", 0, 0)
        tab:SetFontString(tab.label)
        tab:SetText(label)
        local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(tab)
        highlight:SetColorTexture(1, 1, 1, .07)
        tab:SetHighlightTexture(highlight)
        tab:SetScript("OnClick", function() SelectPage(index) end)
        tabs[index] = tab
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -75)
        page:SetSize(468, 350)
        pages[index] = page
    end
    window.tabs, window.pages = tabs, pages
    Divider(window, -61)
    local barPage, keyPage = pages[1], pages[2]
    CreateFishingPage(pages[3])

    MakeText(barPage, "Button layout", "GameFontNormal", 0, 0)
    Divider(barPage, -18, 0, 468)
    MakeText(barPage, "Choose how the equipped trinkets appear on your screen.",
        "GameFontHighlightSmall", 0, -30, 460)
    MakeText(barPage, "Layout", "GameFontNormal", 0, -68)
    local layoutMenu = CreateFrame("DropdownButton", "TrinkBarLayout", barPage,
        "WowStyle1DropdownTemplate")
    layoutMenu:SetSize(204, 24)
    layoutMenu:SetPoint("TOPLEFT", barPage, "TOPLEFT", 4, -87)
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
    local layoutHint = MakeText(barPage, "Hold Ctrl and drag a trinket icon to move the bar outside combat.",
        "GameFontHighlightSmall", 0, -157, 460)
    window.controls.layoutHint = layoutHint
    local frameCheck = CreateFrame("CheckButton", nil, barPage, "UICheckButtonTemplate")
    frameCheck:SetSize(22, 22)
    frameCheck:SetPoint("TOPLEFT", barPage, "TOPLEFT", 0, -124)
    local frameLabel = MakeText(barPage, "Show Trink frame around icons",
        "GameFontHighlightSmall", 30, -127, 420)
    frameCheck:SetScript("OnClick", function(self)
        if InCombatLockdown() or not window.draft then return end
        window.draft.barFrameVisible = self:GetChecked() == true
        Preview()
        window:Sync()
    end)
    window.controls.frame = frameCheck
    window.controls.frameLabel = frameLabel

    local sliderName = "TrinkIconSizeSlider"
    local slider = CreateFrame("Slider", sliderName, barPage, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", barPage, "TOPLEFT", 260, -93)
    slider:SetWidth(185)
    slider:SetMinMaxValues(24, 64)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local sliderLow, sliderHigh = _G[sliderName .. "Low"], _G[sliderName .. "High"]
    if sliderLow then sliderLow:SetText("24") end
    if sliderHigh then sliderHigh:SetText("64") end
    local sliderText = _G[sliderName .. "Text"]
    if not sliderText then sliderText = MakeText(barPage, "", "GameFontNormal", 250, -68, 210) end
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
    MakeText(barPage, "Drag modifier", "GameFontNormal", 0, -190)
    local modifierMenu = CreateFrame("DropdownButton", "TrinkDragModifier", barPage,
        "WowStyle1DropdownTemplate")
    modifierMenu:SetSize(204, 24)
    modifierMenu:SetPoint("TOPLEFT", barPage, "TOPLEFT", 4, -209)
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
    local delayName = "TrinkMovementDelaySlider"
    local delay = CreateFrame("Slider", delayName, barPage, "OptionsSliderTemplate")
    delay:SetPoint("TOPLEFT", barPage, "TOPLEFT", 260, -215)
    delay:SetWidth(185)
    delay:SetMinMaxValues(1, 30)
    delay:SetValueStep(1)
    delay:SetObeyStepOnDrag(true)
    local low, high = _G[delayName .. "Low"], _G[delayName .. "High"]
    if low then low:SetText("1s") end
    if high then high:SetText("30s") end
    local label = _G[delayName .. "Text"] or MakeText(barPage, "", "GameFontNormal", 250, -190, 210)
    delay:SetScript("OnValueChanged", function(_, value)
        if window.syncing or InCombatLockdown() or not window.draft then return end
        window.draft.movementDelay = Trink:MovementDelay(value)
        window:Sync()
    end)
    delay:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Movement delay")
        GameTooltip:AddLine("How long to run or swim before Movement rules apply.", .9, .9, .9)
        GameTooltip:AddLine("Trink swaps back after 1.5 seconds at rest.", .9, .9, .9)
        GameTooltip:Show()
    end)
    delay:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.controls.movementDelay = { slider = delay, label = label }
    local speedCheck = CreateFrame("CheckButton", nil, barPage, "UICheckButtonTemplate")
    speedCheck:SetSize(22, 22)
    speedCheck:SetPoint("TOPLEFT", barPage, "TOPLEFT", 0, -265)
    MakeText(barPage, "Show speed % on mount and movement trinkets",
        "GameFontHighlightSmall", 30, -268, 190)
    speedCheck:SetScript("OnClick", function(self)
        if InCombatLockdown() or not window.draft then return end
        window.draft.showSpeedOnBar = self:GetChecked() == true
        Preview()
        window:Sync()
    end)
    window.controls.speed = speedCheck

    local minimapCheck = CreateFrame("CheckButton", nil, barPage, "UICheckButtonTemplate")
    minimapCheck:SetSize(22, 22)
    minimapCheck:SetPoint("TOPLEFT", barPage, "TOPLEFT", 236, -265)
    MakeText(barPage, "Show minimap icon", "GameFontHighlightSmall", 266, -268, 190)
    minimapCheck:SetScript("OnClick", function(self)
        if InCombatLockdown() then
            Trink:RefreshMinimapSetting()
            return
        end
        if Trink.SetMinimapIconVisible then
            Trink:SetMinimapIconVisible(self:GetChecked() == true)
        end
        Trink:RefreshMinimapSetting()
    end)
    window.controls.minimap = minimapCheck

    local badgesCheck = CreateFrame("CheckButton", nil, barPage, "UICheckButtonTemplate")
    badgesCheck:SetSize(22, 22)
    badgesCheck:SetPoint("TOPLEFT", barPage, "TOPLEFT", 0, -310)
    MakeText(barPage, "Show TR badges on bag and equipped items",
        "GameFontHighlightSmall", 30, -313, 190)
    badgesCheck:SetScript("OnClick", function(self)
        if InCombatLockdown() or not window.draft then return end
        window.draft.showItemBadges = self:GetChecked() == true
        Trink.itemBadgesPreviewEnabled = window.draft.showItemBadges
        if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
        window:Sync()
    end)
    window.controls.badges = badgesCheck

    local reportCheck = CreateFrame("CheckButton", nil, barPage, "UICheckButtonTemplate")
    reportCheck:SetSize(22, 22)
    reportCheck:SetPoint("TOPLEFT", barPage, "TOPLEFT", 236, -310)
    MakeText(barPage, "Show equipment swap updates in chat",
        "GameFontHighlightSmall", 266, -313, 190)
    reportCheck:SetScript("OnClick", function(self)
        if InCombatLockdown() or not window.draft then return end
        window.draft.showSwapReports = self:GetChecked() == true
        window:Sync()
    end)
    window.controls.reports = reportCheck

    MakeText(keyPage, "Trinket keybindings", "GameFontNormal", 0, 0)
    Divider(keyPage, -18, 0, 468)
    MakeText(keyPage, "Click Set, then press a key. You can also use WoW's Key Bindings menu.",
        "GameFontHighlightSmall", 0, -30, 460)
    for index, slot in ipairs(SLOTS) do
        local y = -82 - (index - 1) * 76
        local label = MakeText(keyPage, "Slot " .. index .. ": Not bound",
            "GameFontHighlightSmall", 0, y, 460)
        local set = MakeButton(keyPage, "Set binding", 145, 0, y - 24, function(self)
            if InCombatLockdown() or not window.draft then return end
            CancelCapture()
            self.capturing = true
            self:EnableKeyboard(true)
            self:SetPropagateKeyboardInput(false)
            window.capturing = slot
            window.controls.status:SetText("Press a key with optional Shift, Ctrl or Alt. Escape cancels.")
            window:Sync()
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
                window.controls.status:SetText(reason)
            end
        end)
        local clear = MakeButton(keyPage, "Clear binding", 145, 160, y - 24, function()
            if InCombatLockdown() or not window.draft then return end
            CancelCapture()
            window.draft.keys[slot] = {}
            window.draft.confirmed[slot] = nil
            window:Sync()
        end)
        window.controls.keybinds[slot] = { label = label, set = set, clear = clear }
    end
    local status = MakeText(keyPage, "", "GameFontHighlightSmall", 0, -254, 460)
    status:SetTextColor(1, .6, .42)
    window.controls.status = status
    local cancel = MakeButton(window, "Cancel", 92, 12, -443, function() window:Hide() end)
    cancel:SetHeight(22)
    local save = MakeButton(window, "Save", 92, 388, -443, SaveDraft)
    save:SetHeight(22)
    window.controls.cancel, window.controls.save = cancel, save

    function window:Sync()
        if not self.draft then return end
        self.syncing = true
        self:SyncFishing()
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
        layoutHint:SetText("Hold " .. modifierLabel .. " and drag a trinket icon to move "
            .. (separate and "that icon" or "the bar") .. " outside combat.")
        frameCheck:SetChecked(self.draft.barFrameVisible)
        speedCheck:SetChecked(self.draft.showSpeedOnBar)
        badgesCheck:SetChecked(self.draft.showItemBadges)
        reportCheck:SetChecked(self.draft.showSwapReports)
        frameCheck:SetEnabled(not separate)
        frameLabel:SetAlpha(separate and .5 or 1)
        Trink:RefreshMinimapSetting()
        slider:SetValue(self.draft.barSize)
        sliderText:SetText("Icon size (" .. self.draft.barSize .. " px)")
        delay:SetValue(self.draft.movementDelay)
        label:SetText("Movement delay (" .. self.draft.movementDelay .. "s)")
        modifierMenu:SetDefaultText(modifierLabel)
        if modifierMenu.GenerateMenu then modifierMenu:GenerateMenu() end
        for index, slot in ipairs(SLOTS) do
            local controls = self.controls.keybinds[slot]
            controls.label:SetText("Slot " .. index .. ": " .. DisplayKeys(self.draft.keys[slot]))
            controls.set:SetText(self.capturing == slot and "Press key..." or "Set binding")
            controls.clear:SetEnabled(#self.draft.keys[slot] > 0)
        end
        save:SetEnabled(SettingsDraftChanged())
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
            settings:ClearAllPoints()
            settings:SetPoint(position.point, UIParent, position.relativePoint or position.point,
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
    keySettings:SetScript("OnClick", function() Trink:OpenBarSettings() end)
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
                window.controls.status:SetText("WoW keybinds changed. Reopen Trink settings before saving.")
            end
            window:Sync()
        end
    end
end)
