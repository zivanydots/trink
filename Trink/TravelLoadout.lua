local _, Trink = ...

-- Keep the bag snapshot separate from saved preferences. Discovery by itself
-- never changes a character's settings or adds an item to the bank queue.
local modes = { "run", "swim", "mounted" }
local activities = { run = "running", swim = "swimming", mounted = "mounted" }
local switches = { run = "travelRun", swim = "travelSwim", mounted = "travelMount" }

local function SaveItem(item, rule)
    if not rule then
        rule = { enabled = true, autoStoreInBank = true }
        Trink.db.travelItems[item.gearKey] = rule
    end
    if item.gearKey == rule.gearKey or not rule.gearKey then
        Trink:WriteTravelRule(item, rule)
    end
    return rule
end

local function Name(item)
    local name = item.name or C_Item.GetItemNameByID(item.id)
    if issecretvalue and issecretvalue(name) then name = nil end
    return name or ("Item #" .. item.id)
end

local function SortGear(a, b)
    if a.order ~= b.order then return a.order < b.order end
    if a.item.name ~= b.item.name then return Name(a.item) < Name(b.item) end
    return a.item.gearKey < b.item.gearKey
end

function Trink:TravelRows()
    local active, disabled, ignored, seen = {}, {}, {}, {}
    local function Add(item, rule, carried)
        local key = rule and rule.gearKey or item.gearKey
        if seen[key] then return end
        seen[key] = true
        local list = rule and rule.ignored and ignored
            or rule and rule.enabled == false and disabled or active
        local order = item.run and 1 or item.swim and 2 or 3
        list[#list + 1] = { item = item, rule = rule, order = order, carried = carried }
    end
    for _, item in ipairs(self:DiscoverTravelGear()) do
        local rule = self:TravelGearRule(item)
        if rule or (not item.unbound and not item.pending) then Add(item, rule, true) end
    end
    for key, rule in pairs(self.db.travelItems or {}) do
        if not seen[key] and not rule.ignored and rule.bonuses and self:IsPrimaryTravelRule(rule) then
            local item = {}
            for _, field in ipairs(self.TravelRuleFields) do item[field] = rule[field] end
            for activity, value in pairs(rule.bonuses) do item[activity] = value end
            Add(item, rule, false)
        end
    end
    table.sort(active, SortGear)
    table.sort(disabled, SortGear)
    table.sort(ignored, SortGear)
    return active, disabled, ignored
end

local function Activity(item, rule)
    local names, values, bonus, different = {}, {}, nil, false
    for _, mode in ipairs(modes) do
        if item[mode] and (not rule or rule[mode] ~= false) then
            names[#names + 1] = activities[mode]
            local value = item[mode]
            if bonus and value ~= bonus then different = true end
            values[#values + 1] = "+" .. value .. "%"
            bonus = value
        end
    end
    if not bonus then return "Choose activity", "" end
    return "While " .. table.concat(names, " or "), different and table.concat(values, " / ") or values[1]
end

local function Locations(rule)
    local names = {}
    for _, name in pairs(rule and rule.placeNames or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
end

local function Describe(item, rule)
    local text = Activity(item, rule)
    local places = Locations(rule)
    if #places > 0 then
        local names = table.concat(places, ", ")
        return text, (rule.include and "Only in " or "Except ") .. names
    end
    return text, item.area
end

local function Sentence(item, rule)
    local action, where = Describe(item, rule)
    if action == "Choose activity" then return "Choose an activity for " .. Name(item) .. "." end
    local text = "Equip " .. Name(item) .. " " .. action:lower()
    if where and where ~= "" then
        if rule and rule.include then text = text .. " only in " .. where:sub(9)
        elseif rule and rule.exclude then text = text .. " except in " .. where:sub(8)
        else text = text .. " in " .. where end
    end
    return text .. "."
end

local function Text(parent, style, width)
    local text = parent:CreateFontString(nil, "OVERLAY", style or "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    if width then text:SetWidth(width) end
    text:SetWordWrap(false)
    return text
end

local function Anchor(region, parent, x, y)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
end

local function Paint(control, index)
    local bg = control:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(control)
    bg:SetColorTexture(1, .82, 0, index % 2 == 0 and .055 or 0)
    local edge = control:CreateTexture(nil, "BORDER")
    edge:SetHeight(1)
    edge:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT")
    edge:SetPoint("BOTTOMRIGHT", control, "BOTTOMRIGHT")
    edge:SetColorTexture(.25, .22, .17, 1)
end

local function HideTip(self)
    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local function CanEdit()
    return Trink.editingOptions and not InCombatLockdown() and not Trink.bankTransfer and not Trink.bindingSwap
end

-- Dropping an item explicitly includes a tradeable copy, without equipping
-- it. Keep the opt-in in the options draft until the player clicks Save.
function Trink:AddTravelGear(id, link, guid)
    if not CanEdit() then return false, "Wait until you can edit travel gear." end
    local item, reason = self:TravelGearFromBag(id, link, guid)
    if not item then return false, reason end
    local rule = self:TravelGearRule(item)
    if rule and rule.guid and rule.guid ~= item.guid then return false, "Trink can't identify this copy." end
    local duplicate = Name(item) .. " is already in Active Travel Gear."
    if rule and rule.ignored then
        self.db.travelItems[rule.gearKey] = nil
        SaveItem(item).secondCopy = rule.secondCopy
    elseif rule and rule.enabled == false then
        return false, "Enable " .. Name(item) .. " on the Disabled tab."
    elseif rule then
        return false, duplicate
    else
        local first = self:TravelCopyRule(item)
        local pair = item.ring and item.ring.pair
        local original
        for _, known in ipairs(self:DiscoverTravelGear()) do
            if known.id == item.id and (pair or known.enchant == item.enchant)
                and not known.pending and not known.unbound and not (self:TravelGearRule(known) or {}).secondCopy then
                original = known
                break
            end
        end
        if first or original then
            if not pair or original == item or (first and first.ignored) or self:TravelCopyRule(item, true) then
                return false, duplicate
            end
            -- Pin both copies so a bag sort or a third band cannot silently
            -- change either choice. The second one may still need binding.
            if not first then SaveItem(original) end
            SaveItem(item).secondCopy = true
        elseif item.unbound then
            SaveItem(item)
        else
            return false, duplicate
        end
    end
    self:TravelChanged()
    return true, nil, item.gearKey
end

-- Only supported activities are offered. Location filters can narrow the
-- built-in area of an item, but never extend its bonus to other areas.
local function CreateGearEditor(panel, ui)
    local editor = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    editor:SetSize(468, 284)
    editor:SetScale(.9)
    editor:SetPoint("CENTER", UIParent, "CENTER")
    editor:SetClampedToScreen(true)
    editor:SetFrameStrata("DIALOG")
    editor:SetToplevel(true)
    editor:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    editor:SetBackdropColor(.07, .07, .07, 1)
    editor:SetBackdropBorderColor(.44, .37, .23, 1)
    editor:EnableMouse(true)
    Trink:CaptureOptionsWheel(editor)
    editor:SetMovable(true)
    editor:RegisterForDrag("LeftButton")
    editor:SetScript("OnDragStart", function(self) if CanEdit() then self:StartMoving() end end)
    editor:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    editor:SetScript("OnHide", function(self) self:StopMovingOrSizing(); self.item = nil end)
    local function Label(value, x, y, width, style)
        local label = Text(editor, style or "GameFontNormal", width)
        Anchor(label, editor, x, y)
        label:SetText(value)
        return label
    end
    editor.icon = editor:CreateTexture(nil, "ARTWORK")
    editor.icon:SetSize(28, 28)
    Anchor(editor.icon, editor, 12, 9)
    editor.title = Label("", 48, 17, 375)
    local function close() editor:Hide() end
    ui.Button(editor, "X", 22, 24, 436, -10, close)
    editor.done = ui.Button(editor, "Done", 88, 24, 0, 0, close)
    editor.done:ClearAllPoints()
    editor.done:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", -12, 10)
    Label("Equip when", 12, 50)
    editor.reset = ui.Button(editor, "Reset", 70, 22, 386, -44, function()
        if not CanEdit() or not editor.item then return end
        local rule = editor:Rule()
        if rule then
            rule.run, rule.swim, rule.mounted, rule.unequipOnTarget = nil, nil, nil, nil
            rule.include, rule.exclude, rule.placeNames = nil, nil, nil
            editor:Changed()
        end
    end)
    editor.modes = {}
    for _, mode in ipairs(modes) do
        local check = ui.Check(editor, mode == "mounted" and "Riding" or mode == "run" and "Running" or "Swimming")
        editor.modes[mode] = check
        check:SetScript("OnClick", function(self)
            if not CanEdit() or not editor.item then return end
            local rule = editor:Edit()
            rule[mode] = self:GetChecked() == true
            editor:Changed()
        end)
    end
    editor.target = ui.Check(editor, "Unequip when targeting an enemy")
    Anchor(editor.target, editor, 12, 96)
    editor.target:SetScript("OnClick", function(self)
        if not CanEdit() or not editor.item then return end
        editor:Edit().unequipOnTarget = self:GetChecked() == true
        editor:Changed()
    end)
    ui.Hint(editor.target, "Enemy target", "Restore your usual gear before combat when running or swimming.")
    editor.area = Label("", 12, 120, 444, "GameFontHighlightSmall")
    editor.area:SetWordWrap(true)
    editor.line = ui.Divider(editor, 12, -143)
    editor.line:SetWidth(444)
    editor.whereHeading = Label("Where", 12, 155)
    editor.where = ui.Value(editor, 310)
    local choices = {
        { label = "Anywhere it works", value = "all" },
        { label = "Only in selected locations", value = "include" },
        { label = "Except in selected locations", value = "exclude" },
    }
    editor.where:SetScript("OnClick", function(self)
        local item = editor.item
        ui.Choose(self, "Where", choices, editor.kind, function(value)
            if not CanEdit() or not item or item ~= editor.item or editor.kind == value then return end
            local rule = editor:Rule()
            if rule and rule.placeNames then
                local places = rule.exclude or rule.include
                rule.exclude, rule.include = nil, nil
                if value == "all" then rule.placeNames = nil else rule[value] = places end
            end
            editor.kind = value
            editor:Changed()
        end)
    end)
    editor.picker = CreateFrame("Frame", nil, editor)
    editor.picker:SetSize(444, 30)
    local picker = editor.picker
    local function Pick(name)
        editor.place = name
        editor.placeButton:SetRuleValue(name or "Select a location...")
        editor.add:SetEnabled(name ~= nil)
    end
    editor.here = ui.Button(picker, "Here", 59, 24, 0, 0, function()
        local zone, _, instance = Trink.TravelArea({})
        local name = instance and instance ~= "" and instance or zone
        if name and name ~= "" then Pick(name) end
    end)
    editor.placeButton = ui.Value(picker, 296)
    Anchor(editor.placeButton, picker, 73, 0)
    editor.placeButton:SetScript("OnClick", function(self)
        if not MenuUtil then return end
        MenuUtil.CreateContextMenu(self, function(_, root)
            for _, category in ipairs(ui.categories) do
                local group = root:CreateButton(ui.labels[category])
                if group.SetScrollMode then group:SetScrollMode(12 * 22) end
                for _, option in ipairs(ui.places[category]) do
                    if option.value ~= Trink.ALL_BATTLEGROUNDS then
                        group:CreateButton(option.label, function() Pick(option.value) end)
                    end
                end
            end
        end)
    end)
    editor.add = ui.Button(picker, "Add", 64, 24, 380, 0, function()
        if not CanEdit() or not editor.item or not editor.place or editor.kind == "all" then return end
        local rule = editor:Edit()
        rule[editor.kind], rule.placeNames = rule[editor.kind] or {}, rule.placeNames or {}
        local key = editor.place:lower()
        rule[editor.kind][key], rule.placeNames[key] = true, editor.place
        Pick(nil)
        editor:Changed()
    end)
    local scroll = CreateFrame("ScrollFrame", nil, editor, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(420, 1)
    scroll:SetScrollChild(content)
    editor.placeRows = {}
    local function PlaceRow(i)
        local row = CreateFrame("Frame", nil, content)
        row:SetSize(420, 25)
        Anchor(row, content, 0, (i - 1) * 25)
        Paint(row, i)
        row.name = Text(row, nil, 374)
        Anchor(row.name, row, 6, 6)
        row.remove = ui.Button(row, "X", 22, 23, 394, -1, function()
            if not CanEdit() or not editor.item then return end
            local rule = editor:Rule()
            if not rule or not rule.placeNames then return end
            local key = row.name:GetText():lower()
            rule[editor.kind][key], rule.placeNames[key] = nil, nil
            if not next(rule.placeNames) then rule.placeNames, rule[editor.kind] = nil, nil end
            editor:Changed()
        end)
        editor.placeRows[i] = row
        return row
    end
    editor.bottom = ui.Divider(editor, 12, 0)
    editor.bottom:SetWidth(444)
    editor.summary = Label("", 12, 0, 444, "GameFontHighlightSmall")
    editor.summary:SetWordWrap(true)
    function editor:Rule()
        return Trink:TravelGearRule(self.item)
    end
    function editor:Edit()
        return SaveItem(self.item, self:Rule())
    end
    function editor:Changed()
        self:Refresh()
        Trink:TravelChanged()
    end
    function editor:Refresh()
        local item, rule = self.item, self:Rule()
        local count, selected, onFoot = 0, 0, false
        for _, mode in ipairs(modes) do
            local check = self.modes[mode]
            check:SetShown(item[mode] ~= nil)
            if item[mode] then
                Anchor(check, self, 12 + count * 144, 70)
                count = count + 1
                local enabled = not rule or rule[mode] ~= false
                check:SetChecked(enabled)
                if enabled then
                    selected = selected + 1
                    if mode ~= "mounted" then onFoot = true end
                end
            end
        end
        for _, check in pairs(self.modes) do
            check:SetEnabled(selected > 1 or not check:GetChecked())
        end
        self.target:SetShown(onFoot)
        self.target:SetChecked(not rule or rule.unequipOnTarget ~= false)
        local y = onFoot and 126 or 100
        Anchor(self.area, self, 12, y)
        self.area:SetText(item.area and ("Works in " .. item.area .. ".") or "")
        if item.area then y = y + math.ceil(self.area:GetStringHeight()) + 10 end
        Anchor(self.line, self, 12, y)
        Anchor(self.whereHeading, self, 12, y + 14)
        Anchor(self.where, self, 128, y + 8)
        for _, option in ipairs(choices) do
            if option.value == self.kind then self.where:SetRuleValue(option.label) end
        end
        y = y + 40
        self.picker:SetShown(self.kind ~= "all")
        if self.kind ~= "all" then
            Anchor(self.picker, self, 12, y)
            y = y + 32
        end
        local names = Locations(rule)
        scroll:SetShown(#names > 0)
        if #names > 0 then
            local height = math.min(#names, 4) * 25
            scroll:SetSize(420, height)
            Anchor(scroll, self, 12, y)
            content:SetHeight(#names * 25)
            if scroll.ScrollBar then scroll.ScrollBar:SetShown(#names > 4) end
            scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), #names * 25 - height))
            y = y + height + 8
        end
        for i, name in ipairs(names) do
            local row = self.placeRows[i] or PlaceRow(i)
            row.name:SetText(name)
            row:Show()
        end
        for i = #names + 1, #self.placeRows do self.placeRows[i]:Hide() end
        Anchor(self.bottom, self, 12, y)
        Anchor(self.summary, self, 12, y + 12)
        self.summary:SetText(self.kind ~= "all" and #names == 0
            and "Add a location to restrict this rule." or Sentence(item, rule))
        self:SetHeight(y + math.ceil(self.summary:GetStringHeight()) + 56)
    end
    function editor:Open(item)
        self.item = item
        local rule = self:Rule()
        self.kind = rule and (rule.include and "include" or rule.exclude and "exclude") or "all"
        self.title:SetText(Name(item) .. " — Travel rules")
        self.icon:SetTexture(item.icon or C_Item.GetItemIconByID(item.id))
        Pick(nil)
        scroll:SetVerticalScroll(0)
        self:Refresh()
        self:Show()
        self:Raise()
    end
    editor:Hide()
    return editor
end

local function SetActive(item, enabled, ui)
    if not CanEdit() then return end
    local rule = SaveItem(item, Trink:TravelGearRule(item))
    if enabled then
        local location = Trink:TravelItemLocation(rule)
        if location == "In bank" then
            if Trink:BankOpen() then
                local _, reason = Trink:RecoverDisabledGear(rule)
                ui.Message(reason)
                return
            end
            rule.recoverOnBankOpen = true
            ui.Message("Pickup queued. Save, then open your character bank.")
        elseif location == "Missing" then
            ui.Message("Bring " .. Name(item) .. " into your bags to enable it.")
            return
        else rule.recoverOnBankOpen = nil end
    else rule.recoverOnBankOpen = nil end
    rule.enabled = enabled
    Trink:TravelChanged()
end

local function CreateRow(row, ui, index)
    row:SetHeight(40)
    Paint(row, index)
    row.number = Text(row, "GameFontNormalSmall", 21)
    row.number:SetJustifyH("RIGHT")
    row.number:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.enabled = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.enabled:SetSize(22, 22)
    Anchor(row.enabled, row, 36, 9)
    row.enabled:SetScript("OnClick", function(self)
        self:SetChecked(not row.disabled)
        ui.CloseEditor()
        SetActive(row.gear, row.disabled, ui)
    end)
    row.art = CreateFrame("Frame", nil, row)
    row.art:SetSize(28, 28)
    Anchor(row.art, row, 70, 6)
    row.art:EnableMouse(true)
    row.icon = row.art:CreateTexture(nil, "ARTWORK")
    row.icon:SetAllPoints(row.art)
    row.art:SetScript("OnEnter", function(self)
        local item = row.gear
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        Trink:SetTrinketDetails(GameTooltip, item.id)
        if item.enchantName then GameTooltip:AddLine(item.enchantName, .47, .93, .46) end
        if item.area then GameTooltip:AddLine("Works in " .. item.area .. ".", 1, 1, 1, true) end
        if item.setName then GameTooltip:AddLine("Wear two pieces of " .. item.setName .. ".", 1, 1, 1, true) end
        if item.ambiguous then GameTooltip:AddLine("Matching copies share this rule. Auto-bank skips them.", 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    row.art:SetScript("OnLeave", HideTip)
    row.art:SetScript("OnHide", HideTip)
    row.name, row.sub = Text(row), Text(row)
    row.sub:SetTextColor(.84, .78, .64)
    row.trinket = ui.LinkedBadge(row, "trinkets")
    row.bindButton = ui.BindButton(row, function()
        if not CanEdit() or row.disabled or not row.gear.unbound then return end
        local _, reason = Trink:BindOnce(row.gear, row.gear.slot)
        if reason then ui.Message(reason) end
    end)
    Anchor(row.bindButton, row, 103, 19)
    row.rule = CreateFrame("Button", nil, row)
    row.rule:SetHeight(40)
    row.condition, row.detail = Text(row.rule), Text(row.rule)
    row.rule:SetScript("OnEnter", function(self)
        local item = row.gear
        row.condition:SetTextColor(1, .82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(Name(item), 1, .82, 0)
        GameTooltip:AddLine(Sentence(item, Trink:TravelGearRule(item)), 1, 1, 1, true)
        if row.reason then GameTooltip:AddLine(row.reason, 1, 1, 1, true) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to edit this rule.", 1, 1, 1)
        GameTooltip:Show()
    end)
    local function Leave(self)
        row.condition:SetTextColor(1, 1, 1)
        HideTip(self)
    end
    row.rule:SetScript("OnLeave", Leave)
    row.rule:SetScript("OnHide", Leave)
    row.rule:SetScript("OnClick", function(self)
        if not CanEdit() then return end
        Leave(self)
        ui.Open(row.gear)
    end)
    row.bonus, row.location = Text(row, "GameFontNormalSmall", 95), Text(row, nil, 61)
    row.store = ui.Button(row, "Store", 38, 24, 0, 0, function()
        local ok, reason = Trink:StoreDisabledGear(Trink:TravelGearRule(row.gear))
        ui.Message(reason or (ok and "Storing gear in your bank."))
    end)
    ui.Hint(row.store, "Store in bank", "Move this item into your character bank.")
    row.autoBank = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.autoBank:SetSize(22, 22)
    row.autoBank:SetScript("OnClick", function(self)
        local rule = Trink:TravelGearRule(row.gear)
        if rule and CanEdit() then rule.autoStoreInBank = self:GetChecked() == true end
        Trink:RefreshPanel()
    end)
    ui.Hint(row.autoBank, "Auto-bank", "Store this item at your next bank visit. Trink keeps gear you need to swap back.")
    row.remove = ui.Button(row, "X", 22, 24, 0, 0, function()
        HideTip(row.remove)
        ui.Remove(row.gear)
    end)
    row.remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Remove from Trink", 1, .82, 0)
        GameTooltip:AddLine(Name(row.gear) .. " will not be deleted.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.remove:SetScript("OnLeave", HideTip)
    row.remove:SetScript("OnHide", HideTip)
end

local function SelectedFor(item, mode, preview)
    local selected = preview.selected
    return selected[mode][item.gearKey] or (mode == "mounted" and selected.desert[item.gearKey])
end

-- Keep a worn item's passive speed separate from whether Trink will swap it.
local function InactiveReason(item, rule, preview)
    if item.pending then return "Checking item..." end
    if item.unbound then return "Click Equip once to bind to start using this item." end
    if item.unusable then return item.unusable end
    if not preview or not preview.selected then return end
    if not Trink.db.enabled then return "All swaps are paused." end
    local allowed
    for _, mode in ipairs(modes) do
        if item[mode] and (not rule or rule[mode] ~= false) and Trink.db[switches[mode]] then
            if SelectedFor(item, mode, preview) then return end
            allowed = true
        end
    end
    if not allowed then
        if Trink.db.travelRun or Trink.db.travelSwim or Trink.db.travelMount then
            return "Click Use all to include this activity."
        end
        return "Turn on Auto-equip travel gear to use this item."
    end
    if preview.inactive[item.travelKey] == "location" then return "This bonus applies in another area." end
    return "Trink uses your fastest available combination here."
end

-- Both icons describe the same pairings. The activity connects the two
-- lists; a speed bonus only counts if both pieces fit the same plan.
local links = Trink.TRAVEL_TRINKETS
local linkByID = {}
for _, link in ipairs(links) do linkByID[link.id] = link end

local function MatchesActivity(entry, link, mode)
    return link[mode] and entry.item[mode] and (not entry.rule or entry.rule[mode] ~= false)
end

local function TravelRule(rule)
    return rule.enabled and rule.environment ~= "off"
        and (not Trink.STOPWATCH_DURATIONS[rule.id] or rule.environment == "movement")
end

local function GearOff()
    local db = Trink.db
    if not db.enabled then return "All swaps are paused." end
    if not db.travelRun and not db.travelSwim and not db.travelMount then return "Auto-equip travel gear is off." end
end

local function PairedMode(entry, link, preview)
    local item = entry.item
    if not entry.carried or item.unbound or item.pending or item.unusable then return end
    for _, mode in ipairs(modes) do
        if MatchesActivity(entry, link, mode) and Trink.db[switches[mode]] then
            if mode == "mounted" then
                for _, area in ipairs({ "mounted", "desert" }) do
                    if preview.selected[area][item.gearKey] and (preview[area][link.key] or 0) > 0 then return area end
                end
            elseif preview.selected[mode][item.gearKey] and (link.key ~= "clasp" or preview[mode] == "clasp") then
                return mode
            end
        end
    end
end

-- Show the contribution in this pairing, not the best bonus on the item.
local function LinkedGearBonus(item, mode, preview)
    local key = item.travelKey
    local bonus = Trink:TravelBonusPart(preview, mode, key)
    if mode == "run" then
        if item.ring then
            bonus = item.run -- The preview groups identical rings together.
        elseif item.slot == 8 and key ~= preview.run and (preview.run == "speed" or preview.run == "minor") then
            bonus = bonus + Trink.TRAVEL_BONUSES[preview.run]
        end
    elseif mode == "mounted" or mode == "desert" then
        local plan = preview[mode]
        if item.enchant == 464 then bonus = plan.boots
        elseif item.enchant == 930 then bonus = plan.ridingSkill + plan.wintersaber end
    end
    return "+" .. bonus .. "%"
end

-- Reuse a single inventory and each speed calculation across all visible
-- badges, including the defaults. Never scan the bags on mouseover.
function Trink:TravelBadgeStatus(travel, id, rule)
    local link = linkByID[id]
    if not link then return end
    -- Stopwatches are manual by default. Link one when worn or assigned
    -- to Movement, without hiding the gear guide on passive trinkets.
    if rule and self.STOPWATCH_DURATIONS[id] and not TravelRule(rule) then
        travel.gear = travel.gear or self:TravelGearStatus(true)
        local source = travel.gear[link.key]
        if not (source and source.equipped) then return end
    end
    if travel[id] then return travel[id] end
    local result = { state = "none", partner = Name(link) }
    travel[id] = result
    result.hint = GearOff()
    if not result.hint and not (link.mounted and self.db.travelMount
        or link.run and self.db.travelRun or link.swim and self.db.travelSwim) then
        result.hint = "Click Use all in Active Travel Gear to include " .. (link.mounted and "riding." or "movement.")
    end
    if result.hint then
        result.state = self.db.enabled and "off" or "paused"
        return result
    end
    for _, entry in ipairs(travel.rows) do
        local item = entry.item
        if (MatchesActivity(entry, link, "mounted") and self.db.travelMount)
            or (MatchesActivity(entry, link, "run") and self.db.travelRun)
            or (MatchesActivity(entry, link, "swim") and self.db.travelSwim) then
            travel.gear = travel.gear or self:TravelGearStatus(true)
            if not travel.preview then travel.preview = self:RidingBonusPreview(travel.gear, self.db) end
            if not link.mounted and not travel.preview.selected.run then
                self:TravelBonusPreview(travel.gear, self.db, travel.preview)
            end
            local preview = travel.preview
            local mode = PairedMode(entry, link, preview)
            local status
            if not entry.carried then status = self:TravelItemLocation(entry.rule)
            elseif item.pending then status = "Checking item..."
            elseif item.unbound then status = "Bind first"
            elseif item.unusable then status = "Unusable"
            elseif link.mounted and item.skipMounted then status = "Excluded here"
            elseif mode then result.state = "ready"
            elseif link.mounted and SelectedFor(item, "mounted", preview) then status = "Alternative"
            elseif preview.inactive[item.travelKey] == "location" then status = "Other area"
            elseif preview.inactive[item.travelKey] == "set" then status = "Needs 2 pieces"
            else status = link.mounted and "Backup" or "Alternative" end
            result[#result + 1] = {
                name = Name(item), icon = item.icon or C_Item.GetItemIconByID(item.id),
                enchant = item.enchantName, active = not status,
                status = status or LinkedGearBonus(item, mode, preview),
            }
        end
    end
    if #result == 0 then result.hint = link.mounted and "No riding gear is enabled." or "No matching gear is enabled." end
    return result
end

function Trink:LinkTravelTrinkets(rows, gear, preview)
    if #rows == 0 then return false end
    local enabled, show = {}, false
    for _, id in pairs(self.db.defaults) do enabled[id] = true end
    for _, rule in ipairs(self.db.items) do
        if TravelRule(rule) then enabled[rule.id] = true end
    end
    local hint = GearOff() or not self:AutoTrinketsEnabled() and "Auto-equip trinkets is off."
    for _, link in ipairs(links) do
        local source = gear[link.key]
        if source and (source.equipped or enabled[link.id] and not self:UnboundTrinket(link.id)) then
            local name, icon = Name(link), C_Item.GetItemIconByID(link.id)
            local bonus = "+" .. (link.useBonus or self.TRAVEL_BONUSES[link.key]) .. "%"
            for _, entry in ipairs(rows) do
                if MatchesActivity(entry, link, "mounted") or MatchesActivity(entry, link, "run")
                    or MatchesActivity(entry, link, "swim") then
                    local result = entry.trinkets or { state = "none", hint = hint, partner = Name(entry.item) }
                    entry.trinkets, show = result, true
                    if source.equipped or not hint then
                        local paired = not hint and PairedMode(entry, link, preview) ~= nil
                        if paired then result.state = "ready" end
                        result[#result + 1] = {
                            name = name, icon = icon, active = paired,
                            status = paired and bonus or source.equipped and "Equipped" or "Alternative",
                        }
                    end
                end
            end
        end
    end
    return show
end

local function Display(row, entry, index, width, nameExtra, disabled, preview, badgeLeft)
    local item, rule = entry.item, entry.rule
    row.gear, row.disabled = item, disabled
    row.number:SetText(index .. ".")
    row.enabled:SetChecked(not disabled)
    row.enabled:SetEnabled(CanEdit())
    row.remove:SetEnabled(CanEdit())
    row.icon:SetTexture(item.icon or C_Item.GetItemIconByID(item.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local location = entry.carried and (item.equipped and "Equipped" or "In bags") or Trink:TravelItemLocation(rule)
    local sub = item.enchantName or item.setName
    if item.enchantName and item.setName then sub = item.enchantName .. " · " .. item.setName end
    local status
    if not disabled then
        if rule and rule.recoverOnBankOpen then status = "In bank - pickup queued"
        elseif not entry.carried then status = location
        elseif item.unbound and item.ambiguous then status = "Matching copies in bags"
        elseif item.pending then status = "Checking item..."
        elseif item.unusable then status = item.unusable end
    end
    local reason = not disabled and InactiveReason(item, rule, preview)
    row.reason = status or reason
    local dim = location == "Missing" or (not disabled and (status or reason))
    row.icon:SetAlpha(dim and .5 or 1)
    row.name:SetAlpha(dim and .58 or 1)
    row.name:SetText(Name(item))
    local bind = not disabled and not status and item.unbound
    row.bindButton:SetShown(bind or false)
    row.bindButton:SetEnabled(CanEdit())
    row.sub:SetText(not bind and (status or sub) or "")
    local ruleStart = 286 + nameExtra
    local right = width - (disabled and 144 or 132)
    row:SetWidth(width)
    row.trinket:SetLinkedItems(entry.trinkets)
    if badgeLeft then Anchor(row.trinket, row, badgeLeft, 11) end
    row.name:SetWidth((badgeLeft or ruleStart) - 110)
    row.sub:SetWidth((badgeLeft or ruleStart) - 110)
    Anchor(row.name, row, 103, (sub or status or bind) and 6 or 13)
    Anchor(row.sub, row, 103, 21)
    local condition, detail = Describe(item, rule)
    Anchor(row.rule, row, ruleStart, 0)
    row.rule:SetWidth(right - ruleStart - 4)
    row.condition:SetWidth(row.rule:GetWidth() - 4)
    row.detail:SetWidth(row.rule:GetWidth() - 4)
    Anchor(row.condition, row.rule, 0, detail and 6 or 13)
    Anchor(row.detail, row.rule, 0, 21)
    row.condition:SetText(condition)
    row.detail:SetText(detail or "")
    row.detail:SetTextColor(.84, .78, .64)
    row.bonus:SetShown(not disabled)
    row.autoBank:SetShown(disabled)
    row.location:SetShown(disabled)
    local saved = disabled and TrinkDB.travelItems[rule.gearKey]
    local canBank = CanEdit() and not item.unbound and not item.pending and not item.ambiguous
    row.store:SetShown(saved and saved.enabled == false and not saved.ignored
        and location == "In bags" and Trink:CharacterBankOpen() and canBank or false)
    if disabled then
        row.location:SetText(location)
        if location == "Missing" then row.location:SetTextColor(1, .35, .3)
        elseif location == "In bank" then row.location:SetTextColor(.45, .8, 1)
        else row.location:SetTextColor(.35, 1, .45) end
        row.autoBank:SetChecked(rule.autoStoreInBank ~= false)
        row.autoBank:SetEnabled(canBank)
        Anchor(row.location, row, right, 13)
        Anchor(row.store, row, right + 56, 8)
        Anchor(row.autoBank, row, width - 48, 9)
    else
        local _, bonus = Activity(item, rule)
        row.bonus:SetText(bonus)
        row.bonus:SetAlpha(dim and .58 or 1)
        Anchor(row.bonus, row, right, 13)
    end
    Anchor(row.remove, row, width - 22, 8)
    row:Show()
end

function Trink:CreateTravelRows(panel, content, ui)
    local rows = {}
    local restore = ui.Button(panel, "Add gear...", 118, 27, 0, 0, function(self)
        if not CanEdit() or not MenuUtil then return end
        MenuUtil.CreateContextMenu(self, function(_, root)
            root:CreateTitle("Add removed gear")
            if root.SetScrollMode then root:SetScrollMode(12 * 22) end
            for _, entry in ipairs(rows.ignored) do
                local item, rule = entry.item, entry.rule
                local label = "|T" .. (item.icon or 134400) .. ":16:16|t " .. Name(item)
                if item.enchantName then label = label .. " (" .. item.enchantName .. ")" end
                root:CreateButton(label, function()
                    if not CanEdit() or Trink:TravelGearRule(item) ~= rule then return end
                    if item.unbound then
                        local ok, reason = Trink:AddTravelGear(item.id, item.link, item.guid)
                        if not ok then ui.Message(reason) end
                        return
                    end
                    Trink.db.travelItems[rule.gearKey] = nil
                    SaveItem(item).secondCopy = rule.secondCopy
                    Trink:TravelChanged()
                end)
            end
        end)
    end)
    restore:ClearAllPoints()
    restore:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 142, 20)
    restore:Hide()
    rows.restore = restore
    function ui.CloseEditor()
        if rows.editor then rows.editor:Hide() end
    end
    function ui.Open(item)
        if panel.ruleEditor then panel.ruleEditor:Hide() end
        if not rows.editor then rows.editor = CreateGearEditor(panel, ui) end
        rows.editor:Open(item)
    end
    function ui.Remove(item)
        if not CanEdit() then return end
        local rule = Trink:TravelGearRule(item)
        ui.Confirm(item, Name(item), not rule or rule.enabled, function(disable)
            if not CanEdit() or Trink:TravelGearRule(item) ~= rule then return end
            ui.CloseEditor()
            if disable then SetActive(item, false, ui)
            else
                local key = rule and rule.gearKey or item.gearKey
                Trink.db.travelItems[key] = { gearKey = key, id = item.id, guid = item.guid,
                    key = item.key, secondCopy = rule and rule.secondCopy, ignored = true }
                Trink:TravelChanged()
            end
        end)
    end
    function rows:Render(entries, ignored, start, width, nameExtra, disabled, preview, badgeLeft)
        self.ignored = ignored
        restore:SetShown(ignored and #ignored > 0 or false)
        for i, entry in ipairs(entries) do
            local row = self[i]
            if not row then
                row = CreateFrame("Frame", nil, content)
                CreateRow(row, ui, i)
                self[i] = row
            end
            Anchor(row, content, 0, start + (i - 1) * 42)
            Display(row, entry, i, width, nameExtra, disabled, preview, badgeLeft)
        end
        for i = #entries + 1, #self do self[i]:Hide() end
    end
    return rows
end
