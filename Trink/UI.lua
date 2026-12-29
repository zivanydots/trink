local addonName, Trink = ...

local TYPE_CHOICES = {
    { value = "biome", label = "Biome" },
    { value = "instance", label = "Dungeon / raid / BG" },
    { value = "zone", label = "Zone" },
    { value = "argentdawn", label = "Argent Dawn" },
    { value = "places", label = "Specific places" },
    { value = "water", label = "Water" },
    { value = "cleanse", label = "Cleanse" },
    { value = "movement", label = "Movement" },
    { value = "mounted", label = "Mounted" },
    { value = "off", label = "No rule" },
}
local SLOT_CHOICES = {
    { value = "auto", label = "Auto" },
    { value = 13, label = "Slot 1" },
    { value = 14, label = "Slot 2" },
}
local PLACE_CHOICES = {
    raid = {},
    dungeon = {},
    battleground = {},
}
-- English instance names for exact matching. Keep planned raids available so
-- a saved rule can be prepared before their release.
local RAID_NAMES = {
    "Barrow Deeps", "Hyjal Summit", "Onyxia's Lair", "Molten Core",
    "Blackwing Lair", "Zul'Gurub", "Ruins of Ahn'Qiraj",
    "Temple of Ahn'Qiraj", "Naxxramas", "Scarlet Enclave",
}
local DUNGEON_NAMES = {
    "Alcaz Prison", "Blackfathom Deeps", "Blackmaw Hold",
    "Blackrock Depths", "Blackrock Spire", "City of Dalaran",
    "Deadmines", "Dire Maul", "Excavation Site: Wetlands",
    "Gnomeregan", "Karazhan Crypts", "Krol'dok Stronghold",
    "Maraudon", "Ragefire Chasm", "Razorfen Downs", "Razorfen Kraul",
    "Ruins of Lordaeron", "Scarlet Monastery", "Scholomance",
    "Shadowfang Keep", "The Stockade", "Stratholme",
    "The Drowned City", "The Hall of Thanes", "The Shaper's Terrace",
    "The Temple of Atal'Hakkar", "Uldaman", "Wailing Caverns", "Zul'Farrak",
}
local BATTLEGROUND_NAMES = {
    "Alterac Valley", "Arathi Basin", "Darkspear Islands", "Warsong Gulch",
}
for _, category in ipairs({ "raid", "dungeon", "battleground" }) do
    local names = category == "raid" and RAID_NAMES
        or category == "dungeon" and DUNGEON_NAMES or BATTLEGROUND_NAMES
    for _, name in ipairs(names) do
        PLACE_CHOICES[category][#PLACE_CHOICES[category] + 1] = { value = name, label = name }
    end
end
PLACE_CHOICES.instance = {}
for _, category in ipairs({ "dungeon", "raid", "battleground" }) do
    for _, choice in ipairs(PLACE_CHOICES[category]) do
        PLACE_CHOICES.instance[#PLACE_CHOICES.instance + 1] = choice
    end
end
local ZONE_NAMES = {
    "Alterac Mountains", "Arathi Highlands", "Ashenvale", "Azshara",
    "Badlands", "Blasted Lands", "Burning Steppes", "Darkshore",
    "Darnassus", "Deadwind Pass", "Desolace", "Dun Morogh", "Durotar",
    "Duskwood", "Dustwallow Marsh", "Eastern Plaguelands",
    "Elwynn Forest", "Felwood", "Feralas", "Hillsbrad Foothills",
    "Ironforge", "Loch Modan", "Moonglade", "Mount Hyjal", "Mulgore",
    "Orgrimmar", "Redridge Mountains", "Searing Gorge", "Silithus",
    "Riverglades", "Shen'dralas", "Silverpine Forest",
    "Stonetalon Mountains", "Stormwind City",
    "Stranglethorn Vale", "Swamp of Sorrows", "Tanaris", "Teldrassil",
    "The Barrens", "The Hinterlands", "Thousand Needles", "Thunder Bluff",
    "Tirisfal Glades", "Undercity", "Un'Goro Crater",
    "Western Plaguelands", "Westfall", "Wetlands", "Winterspring",
    "Zephras Isle",
}
table.sort(ZONE_NAMES)
PLACE_CHOICES.zone = {}
for _, name in ipairs(ZONE_NAMES) do
    PLACE_CHOICES.zone[#PLACE_CHOICES.zone + 1] = { value = name, label = name }
end
local EXTRA_CHOICES = {
    { value = "raid", label = "Raid" },
    { value = "dungeon", label = "Dungeon" },
    { value = "battleground", label = "Battleground" },
    { value = "zone", label = "Zone" },
}
local EXTRA_LABELS = { raid = "Raids", dungeon = "Dungeons",
    battleground = "Battlegrounds", zone = "Zones" }
local RIDING_TRINKETS = { [11122] = true, [274648] = true }
local BIOME_LABELS = {}
for _, biome in ipairs(Trink.BIOMES) do BIOME_LABELS[biome.key] = biome.label end

local panel, scroll, content, message, autoToggle, saveButton, emptyLabel
local ruleEditor
local savePrompt
local overrideHeading, overrideDivider, overrideBlocker, defaultDivider, listBacking
local overrideTabs = {}
local listView = "enabled"
local defaultButtons, defaultPreviews, defaultDropTargets, defaultLabels, rows, headerLabels = {}, {}, {}, {}, {}, {}
local hoverSource, hoverTargets = nil, {}
local ROW_HEIGHT, ROW_STEP = 40, 42
local HEADER_SHIFT = 64
local GENERIC_TRINKET_ICON = "Interface\\Icons\\INV_Jewelry_Trinket_01"
local scanTooltip
local SetDefaultFromCursor

local function OpenCharacterAndBags()
    if CharacterFrame and CharacterFrame:IsShown() then
        if HideUIPanel then HideUIPanel(CharacterFrame)
        elseif ToggleCharacter then ToggleCharacter("PaperDollFrame") end
        if CloseAllBags then CloseAllBags() end
    else
        if ToggleCharacter then ToggleCharacter("PaperDollFrame") end
        if OpenAllBags then OpenAllBags() end
    end
end

local function ShowItemTooltip(owner, id)
    if not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
end

local function MakeHeaderPortrait(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(76, 76)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", -12, 12)
    frame:SetFrameLevel(parent:GetFrameLevel() + 3)
    local function circle(size, layer, r, g, b)
        local texture = frame:CreateTexture(nil, layer)
        texture:SetSize(size, size)
        texture:SetPoint("CENTER")
        texture:SetColorTexture(r, g, b, 1)
        local mask = frame:CreateMaskTexture(nil, "OVERLAY")
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(texture)
        texture:AddMaskTexture(mask)
    end
    circle(76, "BACKGROUND", .66, .51, .25)
    circle(71, "BORDER", .06, .06, .06)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(70, 70)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(.055, .945, .055, .945)
    local mask = frame:CreateMaskTexture(nil, "OVERLAY")
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    return icon
end

local function CleanseInfo(id)
    return TrinkCleanse and type(TrinkCleanse.Get) == "function"
        and TrinkCleanse.Get(id) or nil
end

local function SavedBuffRagRuleEnabled(id)
    if not TrinkDB or TrinkDB.enabled == false then return false end
    for _, saved in ipairs(TrinkDB.items or {}) do
        if saved.id == id and saved.enabled ~= false then return true end
    end
    return false
end

local function BuffRagBadgeState(entry, defaultSlot)
    if not entry or not CleanseInfo(entry.id) then return nil end
    if not BuffRag then return "missing" end
    if type(BuffRag.TrinkCleanseCandidates) ~= "function"
        and not (not defaultSlot and entry.id == 19141
            and type(BuffRag.TrinkLuffaSlot) == "function") then
        return "incompatible"
    end
    if not BuffRag.db or not BuffRag.db.enabled then return "disabled" end
    if not defaultSlot and not entry.enabled then return "row-off" end
    if not Trink.db.enabled then return "auto-off" end
    if not Trink:ItemAvailable(entry.id) then return "not-carried" end
    if defaultSlot then
        if not TrinkDB or not TrinkDB.defaults or TrinkDB.defaults[defaultSlot] ~= entry.id then
            return "unsaved"
        end
    elseif not SavedBuffRagRuleEnabled(entry.id) then return "unsaved" end
    return "active"
end

local function PaintBuffRagBadge(badge, state)
    badge.badgeState = state
    badge:SetShown(state ~= nil)
    badge.text:SetTextColor(state == "active" and 1 or .55,
        state == "active" and .82 or .55, state == "active" and 0 or .55, 1)
end

local function ShowBuffRagBadgeTooltip(owner, entry, defaultSlot)
    if not entry then return end
    local info = CleanseInfo(entry.id)
    if not info then return end
    local name = C_Item.GetItemNameByID(entry.id) or ("item " .. entry.id)
    local ability = info.label or "debuff cleanse"
    local subject = name .. " (" .. ability .. ")"
    local state = BuffRagBadgeState(entry, defaultSlot)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if state == "active" then
        GameTooltip:SetText("Enabled in Buff Rag")
        local detail = info.control
            and ("When equipped, Buff Rag adds " .. subject .. " to your self frame. Use its icon in or out of combat when you need to break movement or control effects.")
            or ("When equipped, Buff Rag adds " .. subject .. " to your self frame. Its icon appears in combat and after combat while a matching debuff remains.")
        GameTooltip:AddLine(detail, .8, .8, .8, true)
    else
        GameTooltip:SetText("Buff Rag link inactive")
        local detail = state == "missing" and "Install and enable Buff Rag to add " .. subject .. " to your self frame."
            or state == "incompatible" and "Update Buff Rag to a Trink-compatible version to add " .. subject .. " to your self frame."
            or state == "disabled" and "Enable Buff Rag to add " .. subject .. " to your self frame."
            or state == "row-off" and "Enable this Trink row and save to add " .. subject .. " to Buff Rag's self frame."
            or state == "auto-off" and "Turn on conditional trinkets and save to add " .. subject .. " to Buff Rag's self frame."
            or state == "not-carried" and "Keep this trinket in your bags or equipped to make its Buff Rag link available."
            or "Save your Trink changes to add " .. subject .. " to Buff Rag's self frame."
        GameTooltip:AddLine(detail, .8, .8, .8, true)
    end
    GameTooltip:Show()
end

local function PaintRidingGearBadge(badge, id, sourceEnabled)
    badge.sourceID = id
    badge.sourceEnabled = sourceEnabled ~= false
    badge:SetShown(id and RIDING_TRINKETS[id] == true or false)
    if not id or not RIDING_TRINKETS[id] then return end
    local state = Trink.RidingGearStatus and Trink:RidingGearStatus() or "none"
    local r, g, b = .55, .55, .55
    if state == "some" then r, g, b = 1, .7, .15
    elseif state == "all" then r, g, b = 1, .82, 0 end
    badge.text:SetTextColor(r, g, b, 1)
    badge.gearState = state
end

local function ShowRidingGearTooltip(owner)
    local _, count, total, details
    if Trink.RidingGearStatus then
        _, count, total, details = Trink:RidingGearStatus()
    end
    count, total, details = count or 0, total or 2, details or {}
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("Riding gear: " .. count .. "/" .. total .. " loaded")
    local function line(slot, icon, label)
        local found = details[slot]
        local status
        if found then
            local name = found.name or (found.id and C_Item.GetItemNameByID(found.id)) or "Riding item"
            local safeName = tostring(name):gsub("|", "||")
            status = "|cff1eff00" .. safeName .. "|r"
                .. (found.equipped and " (equipped)" or " (in bags)")
        else
            status = "Not found"
        end
        GameTooltip:AddLine(icon .. "  " .. label .. "\n          " .. status, .8, .8, .8, true)
    end
    line(10, "|TInterface\\Icons\\spell_holy_greaterheal:28:28:0:-6|t", "Enchant Gloves - Riding Skill")
    GameTooltip:AddLine(" ", .8, .8, .8)
    line(8, "|TInterface\\Icons\\ability_rogue_sprint:28:28:0:-6|t", "Mithril Spurs")
    GameTooltip:AddLine(" ", .8, .8, .8)
    GameTooltip:AddLine("Riding gear equips with this trinket while mounted.", .8, .8, .8, true)
    GameTooltip:Show()
end

local function MakeHoverGlow(parent, icon, size)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetSize(size, size)
    glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    glow:SetFrameLevel(parent:GetFrameLevel() + 2)
    glow:EnableMouse(false)
    glow.edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = glow:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 1, 1, 1)
        edge:SetBlendMode("ADD")
        if side == "TOP" then
            edge:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
            edge:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
            edge:SetHeight(2)
        elseif side == "BOTTOM" then
            edge:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
            edge:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
            edge:SetHeight(2)
        elseif side == "LEFT" then
            edge:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
            edge:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
            edge:SetWidth(2)
        else
            edge:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
            edge:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
            edge:SetWidth(2)
        end
        glow.edges[#glow.edges + 1] = edge
    end
    glow:Hide()
    return glow
end

local function ClearHoverPreview()
    for _, target in ipairs(hoverTargets) do target.glow:Hide() end
    hoverTargets = {}
    hoverSource = nil
    if Trink.ClearBarPreview then Trink:ClearBarPreview() end
end

local function HighlightIcon(widget, winner)
    if not widget or not widget.hoverGlow then return end
    local glow = widget.hoverGlow
    local r, g, b = 1, .82, 0
    if not winner then r, g, b = .65, .65, .65 end
    for _, edge in ipairs(glow.edges) do edge:SetColorTexture(r, g, b, 1) end
    glow:Show()
    hoverTargets[#hoverTargets + 1] = { glow = glow, winner = winner }
end

local function PreviewDefaultPair(source)
    if InCombatLockdown() then return end
    ClearHoverPreview()
    hoverSource = source
    local items = {}
    for _, slot in ipairs({ 13, 14 }) do
        local id = Trink.db.defaults[slot]
        items[slot] = id and Trink:ItemAvailable(id) and id or GetInventoryItemID("player", slot)
    end
    if Trink.ShowBarPreview then Trink:ShowBarPreview(items, false) end
end

local function PreviewConditionalPair(row, entry)
    if InCombatLockdown() then return end
    ClearHoverPreview()
    hoverSource = row
    local plan, items
    if Trink.PreviewRulePair then plan, items = Trink:PreviewRulePair(entry) end
    local selected = false
    local hasWinner = plan and (plan[13] or plan[14])
    if plan then
        for _, slot in ipairs({ 13, 14 }) do
            local winner = plan[slot]
            if winner then
                if winner == entry then selected = true end
                for index, candidate in ipairs(Trink.db.items) do
                    if candidate == winner then HighlightIcon(rows[index], true); break end
                end
            elseif hasWinner and items and Trink.db.defaults[slot] == items[slot]
                and Trink:ItemAvailable(items[slot]) then
                -- A conditional winner can pair with a default trinket. Show
                -- both members of the planned duo, including that fallback.
                HighlightIcon(defaultPreviews[slot], true)
            end
        end
    end
    if not selected then
        HighlightIcon(row, false)
    end
    if items then
        if Trink.ShowBarPreview then Trink:ShowBarPreview(items) end
    end
    row.previewSelected = selected
    return selected
end

local function ItemTooltipLines(id)
    local data = C_TooltipInfo and C_TooltipInfo.GetItemByID and C_TooltipInfo.GetItemByID(id)
    if data and data.lines and #data.lines > 0 then
        local lastVisible = 0
        for index, line in ipairs(data.lines) do
            -- Preserve internal section spacing, but do not let trailing
            -- blank TooltipInfo records create a false scroll range.
            local left = type(line.leftText) == "string" and line.leftText:match("%S")
            local right = type(line.rightText) == "string" and line.rightText:match("%S")
            if left or right then lastVisible = index end
        end
        if lastVisible > 0 then
            local visible = {}
            for index = 1, lastVisible do visible[index] = data.lines[index] end
            return visible
        end
    end
    local lines = {}
    if GameTooltip then
        -- Older clients can supply the same rendered lines via a hidden tooltip.
        if not scanTooltip then
            scanTooltip = CreateFrame("GameTooltip", "TrinkItemScanTooltip", UIParent, "GameTooltipTemplate")
        end
        scanTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        scanTooltip:ClearLines()
        scanTooltip:SetHyperlink("item:" .. id)
        for index = 1, scanTooltip:NumLines() do
            local leftRegion = _G["TrinkItemScanTooltipTextLeft" .. index]
            local rightRegion = _G["TrinkItemScanTooltipTextRight" .. index]
            local left = leftRegion and leftRegion:GetText()
            if left and left ~= "" then
                local r, g, b = leftRegion:GetTextColor()
                lines[#lines + 1] = {
                    leftText = left, rightText = rightRegion and rightRegion:GetText(),
                    leftColor = { r = r, g = g, b = b },
                }
            end
        end
        scanTooltip:Hide()
    end
    if #lines == 0 then
        lines[1] = { leftText = C_Item.GetItemNameByID(id) or ("Item #" .. id) }
        lines[2] = { leftText = "Item details are loading." }
    end
    return lines
end

local function MakeDefaultPreview(parent, slot)
    local preview = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    preview.slot = slot
    preview:SetSize(380, 175)
    preview:SetPoint("TOPLEFT", parent, "TOPLEFT", slot == 13 and 24 or 416, -100 - HEADER_SHIFT)
    preview:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    preview:SetBackdropColor(.05, .05, .09, .98)
    preview:SetBackdropBorderColor(.55, .55, .6, 1)
    preview:EnableMouse(true)
    preview:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        PreviewDefaultPair(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Slot " .. (slot - 12) .. " default")
        GameTooltip:AddLine("Left click to open and close character sheet and bags", .8, .8, .8, true)
        GameTooltip:AddLine("Right click to unload", .8, .8, .8, true)
        GameTooltip:Show()
    end)
    preview:SetScript("OnLeave", function(self)
        ClearHoverPreview()
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    preview:SetScript("OnReceiveDrag", function() SetDefaultFromCursor(slot) end)
    preview:SetScript("OnMouseUp", function(_, button)
        if GetCursorInfo() == "item" then SetDefaultFromCursor(slot)
        elseif button == "RightButton" and Trink.db.defaults[slot] then
            Trink:SetDefault(slot, nil)
            GameTooltip:Hide()
        elseif button == "LeftButton" then
            if Trink.db.defaults[slot] then OpenCharacterAndBags()
            else SetDefaultFromCursor(slot, true) end
        end
    end)
    preview:SetScript("OnMouseWheel", function(self, delta)
        if not self.itemID then return end
        local range = math.max(0, self.scrollChild:GetHeight() - self.scroll:GetHeight())
        self.scroll:SetVerticalScroll(math.max(0, math.min(range,
            self.scroll:GetVerticalScroll() - delta * 28)))
    end)
    preview:EnableMouseWheel(true)
    preview.icon = preview:CreateTexture(nil, "OVERLAY")
    preview.icon:SetSize(44, 44)
    preview.icon:SetPoint("TOPRIGHT", preview, "TOPRIGHT", -12, -12)
    preview.icon:SetTexCoord(.055, .945, .055, .945)
    preview.icon:SetTexture(GENERIC_TRINKET_ICON)
    preview.hoverGlow = MakeHoverGlow(preview, preview.icon, 44)
    preview.link = CreateFrame("Frame", nil, preview)
    preview.link:SetSize(18, 18)
    preview.link:SetPoint("TOPRIGHT", preview.icon, "TOPLEFT", -6, -6)
    preview.link:SetFrameLevel(preview:GetFrameLevel() + 2)
    preview.link:EnableMouse(true)
    preview.link.text = preview.link:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    preview.link.text:SetAllPoints(preview.link)
    preview.link.text:SetText("BR")
    preview.link:SetScript("OnEnter", function(self)
        ShowBuffRagBadgeTooltip(self, { id = preview.itemID, enabled = true }, slot)
    end)
    preview.link:SetScript("OnLeave", function() GameTooltip:Hide() end)
    preview.link:Hide()
    preview.ride = CreateFrame("Frame", nil, preview)
    preview.ride:SetSize(18, 18)
    preview.ride:SetPoint("TOPRIGHT", preview.icon, "TOPLEFT", -6, -6)
    preview.ride:SetFrameLevel(preview:GetFrameLevel() + 2)
    preview.ride:EnableMouse(true)
    preview.ride.text = preview.ride:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    preview.ride.text:SetAllPoints(preview.ride)
    preview.ride.text:SetText("RG")
    preview.ride:SetScript("OnEnter", ShowRidingGearTooltip)
    preview.ride:SetScript("OnLeave", function() GameTooltip:Hide() end)
    preview.ride:Hide()
    preview.emptyLabel = preview:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    preview.emptyLabel:SetPoint("TOP", preview, "TOP", 0, -31)
    preview.emptyLabel:SetText("Drop a trinket here")
    preview.emptyButton = CreateFrame("Button", nil, preview, "UIPanelButtonTemplate")
    preview.emptyButton:SetSize(190, 30)
    preview.emptyButton:SetPoint("CENTER", preview, "CENTER", 0, 0)
    preview.emptyButton:SetText("Load equipped trinket")
    preview.emptyButton.dropHandled = false
    preview.emptyButton:SetScript("OnClick", function(self)
        if self.dropHandled then self.dropHandled = false; return end
        SetDefaultFromCursor(slot, true)
    end)
    local function DropOnButton(self)
        self.dropHandled = true
        SetDefaultFromCursor(slot)
        C_Timer.After(0, function() self.dropHandled = false end)
    end
    preview.emptyButton:SetScript("OnReceiveDrag", DropOnButton)
    preview.emptyButton:SetScript("OnMouseUp", function(self)
        if GetCursorInfo() == "item" then DropOnButton(self) end
    end)
    preview.scroll = CreateFrame("ScrollFrame", nil, preview, "UIPanelScrollFrameTemplate")
    preview.scroll:SetSize(300, 155)
    preview.scroll:SetPoint("TOPLEFT", preview, "TOPLEFT", 12, -10)
    preview.scroll.scrollBarHideable = true
    preview.scroll:EnableMouse(false)
    preview.scrollChild = CreateFrame("Frame", nil, preview.scroll)
    preview.scrollChild:SetSize(300, 1)
    preview.scroll:SetScrollChild(preview.scrollChild)
    if preview.scroll.ScrollBar then
        local bar = preview.scroll.ScrollBar
        bar:ClearAllPoints()
        bar:SetWidth(16)
        -- The template's arrow buttons extend beyond the slider itself.
        -- Leave room above and below the slider for the visible controls.
        bar:SetPoint("TOPRIGHT", preview.icon, "BOTTOMRIGHT", 0, -24)
        bar:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -12, 28)
        bar:Hide()
    end
    preview.lines = {}
    local outline = CreateFrame("Frame", nil, preview)
    outline:SetAllPoints(preview)
    outline:SetFrameLevel(preview:GetFrameLevel() + 8)
    outline:EnableMouse(false)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = outline:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, .82, 0, 1)
        if side == "TOP" then
            edge:SetPoint("TOPLEFT", outline, "TOPLEFT", 0, 0)
            edge:SetPoint("TOPRIGHT", outline, "TOPRIGHT", 0, 0)
            edge:SetHeight(2)
        elseif side == "BOTTOM" then
            edge:SetPoint("BOTTOMLEFT", outline, "BOTTOMLEFT", 0, 0)
            edge:SetPoint("BOTTOMRIGHT", outline, "BOTTOMRIGHT", 0, 0)
            edge:SetHeight(2)
        elseif side == "LEFT" then
            edge:SetPoint("TOPLEFT", outline, "TOPLEFT", 0, 0)
            edge:SetPoint("BOTTOMLEFT", outline, "BOTTOMLEFT", 0, 0)
            edge:SetWidth(2)
        else
            edge:SetPoint("TOPRIGHT", outline, "TOPRIGHT", 0, 0)
            edge:SetPoint("BOTTOMRIGHT", outline, "BOTTOMRIGHT", 0, 0)
            edge:SetWidth(2)
        end
    end
    outline:Hide()
    preview.dropOutline = outline
    return preview
end

local function RefreshDefaultPreview(preview, id)
    local changed = preview.itemID ~= id
    preview.itemID = id
    preview.available = not id or Trink:ItemAvailable(id)
    preview:SetAlpha(preview.available and 1 or .55)
    preview.emptyLabel:SetShown(not id)
    preview.emptyButton:SetShown(not id)
    preview.scroll:SetShown(id ~= nil)
    preview.icon:SetTexture(id and (C_Item.GetItemIconByID(id) or GENERIC_TRINKET_ICON) or GENERIC_TRINKET_ICON)
    PaintBuffRagBadge(preview.link,
        id and BuffRagBadgeState({ id = id, enabled = true }, preview.slot) or nil)
    PaintRidingGearBadge(preview.ride, id, true)
    preview.ride:ClearAllPoints()
    if preview.link:IsShown() then
        preview.ride:SetPoint("TOPRIGHT", preview.link, "TOPLEFT", -2, 0)
    else
        preview.ride:SetPoint("TOPRIGHT", preview.icon, "TOPLEFT", -6, -6)
    end
    if not id then
        if preview.scroll.ScrollBar then preview.scroll.ScrollBar:Hide() end
        return 0
    end
    local lines = ItemTooltipLines(id)
    for index, data in ipairs(lines) do
        local line = preview.lines[index]
        if not line then
            line = {
                left = preview.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
                right = preview.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
            }
            line.left:SetJustifyH("LEFT")
            line.right:SetJustifyH("RIGHT")
            preview.lines[index] = line
        end
        line.left:SetShown(true)
        local right = type(data.rightText) == "string" and data.rightText ~= "" and data.rightText or nil
        line.right:SetShown(right ~= nil)
        line.left:SetText(data.leftText or "")
        line.right:SetText(right or "")
        local color = data.leftColor
        if color and color.r then line.left:SetTextColor(color.r, color.g, color.b, color.a or 1)
        elseif index == 1 then line.left:SetTextColor(1, .82, 0, 1)
        else line.left:SetTextColor(1, 1, 1, 1) end
        color = data.rightColor
        if color and color.r then line.right:SetTextColor(color.r, color.g, color.b, color.a or 1)
        else line.right:SetTextColor(1, 1, 1, 1) end
    end
    for index = #lines + 1, #preview.lines do
        preview.lines[index].left:Hide()
        preview.lines[index].right:Hide()
    end
    local function Arrange(width)
        preview.scroll:SetWidth(width)
        preview.scrollChild:SetWidth(width)
        local top = 0
        for index, data in ipairs(lines) do
            local line = preview.lines[index]
            local right = type(data.rightText) == "string" and data.rightText ~= ""
            line.left:SetWidth(right and width * .62 or width)
            line.right:SetWidth(width * .34)
            line.left:ClearAllPoints()
            line.left:SetPoint("TOPLEFT", preview.scrollChild, "TOPLEFT", 0, -top)
            line.right:ClearAllPoints()
            line.right:SetPoint("TOPRIGHT", preview.scrollChild, "TOPRIGHT", 0, -top)
            local height = math.max(line.left:GetStringHeight(), line.right:GetStringHeight())
            if height <= 0 then height = 12 end
            top = top + height + (index < #lines and 2 or 0)
        end
        return top
    end
    local natural = Arrange(preview:GetWidth() - 80)
    local overflow = natural + 2 > preview.scroll:GetHeight()
    preview.scrollChild:SetHeight(math.max(preview.scroll:GetHeight(), natural + 2))
    if preview.scroll.ScrollBar then preview.scroll.ScrollBar:SetShown(overflow) end
    if changed then preview.scroll:SetVerticalScroll(0) end
    return natural
end

local function Button(parent, label, width, height, x, y, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

local function OptionsTab(parent, label, width, height, x, y, onClick)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(width, height)
    tab:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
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
    tab:SetScript("OnClick", onClick)
    return tab
end

local function SectionDivider(parent, x, y)
    local line = parent:CreateTexture(nil, "OVERLAY")
    line:SetSnapToPixelGrid(false)
    line:SetTexelSnappingBias(0)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    line:SetHeight(1)
    line:SetColorTexture(1, .82, 0, .35)
    return line
end

local function PositionSectionDivider(line, x, y)
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local scale = line:GetEffectiveScale()
        line:SetHeight(PixelUtil.GetNearestPixelSize(1, scale, 1))
        x = PixelUtil.GetNearestPixelSize(x, scale)
        y = PixelUtil.GetNearestPixelSize(y, scale)
    end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
end

local function RoundTexture(parent, layer, diameter)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetSize(diameter, diameter)
    local mask = parent:CreateMaskTexture(nil, "OVERLAY")
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    return texture
end

local function PaintAutoSwitch(toggle, enabled)
    if not toggle then return end
    local red, green, blue = enabled and .55 or .25, enabled and .055 or .25, enabled and .035 or .25
    for _, texture in ipairs(toggle.fill) do texture:SetColorTexture(red, green, blue, 1) end
    toggle.thumbBorder:ClearAllPoints()
    toggle.thumbBorder:SetPoint("CENTER", toggle, "CENTER", enabled and 17 or -17, 0)
    toggle.thumb:ClearAllPoints()
    toggle.thumb:SetPoint("CENTER", toggle, "CENTER", enabled and 17 or -17, 0)
    toggle.stateLabel:ClearAllPoints()
    toggle.stateLabel:SetPoint("CENTER", toggle, "CENTER", enabled and -10 or 10, 0)
    toggle.stateLabel:SetText(enabled and "ON" or "OFF")
end

local function SetFeedback(target, value)
    if not target then return end
    local content = value or ""
    target:SetText(content)
    target:SetAlpha(content ~= "" and 1 or 0)
    target.expiresAt = content ~= "" and GetTime() + 5 or nil
    if target.fadeDriver then target.fadeDriver:SetShown(content ~= "") end
end

local function AttachFeedbackFade(target, parent)
    local driver = CreateFrame("Frame", nil, parent)
    driver:SetScript("OnUpdate", function()
        local remaining = (target.expiresAt or 0) - GetTime()
        if remaining <= 0 then
            SetFeedback(target, "")
        elseif remaining < 1 then
            target:SetAlpha(remaining)
        end
    end)
    driver:Hide()
    target.fadeDriver = driver
    SetFeedback(target, "")
end

local function ShowMessage(value)
    local target = ruleEditor and ruleEditor:IsShown() and ruleEditor.feedback or message
    SetFeedback(target, value)
end

function Trink:BankFeedback(value)
    ShowMessage(value)
end

local function CopyTable(source)
    if type(source) ~= "table" then return source end
    local result = {}
    for key, value in pairs(source) do result[key] = CopyTable(value) end
    return result
end

local function SameValue(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not SameValue(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local CONFIG_KEYS = { "enabled", "defaults", "items" }

function Trink:OptionsDirty()
    if not self.editingOptions then return false end
    for _, key in ipairs(CONFIG_KEYS) do
        if not SameValue(self.db[key], TrinkDB[key]) then return true end
    end
    return false
end

function Trink:UpdateSaveButton()
    if saveButton then saveButton:SetEnabled(self.editingOptions and not InCombatLockdown()
        and not self.bankTransfer and self:OptionsDirty()) end
end

function Trink:BeginOptions()
    if self.editingOptions then return end
    local draft = {}
    for key, value in pairs(TrinkDB) do draft[key] = value end
    for _, key in ipairs(CONFIG_KEYS) do draft[key] = CopyTable(TrinkDB[key]) end
    draft.windowPosition = CopyTable(TrinkDB.windowPosition)
    self.db = draft
    self.editingOptions = true
    self:UpdateSaveButton()
end

function Trink:SaveOptions()
    if InCombatLockdown() or not self.editingOptions or self.bankTransfer then return false end
    for _, key in ipairs(CONFIG_KEYS) do TrinkDB[key] = CopyTable(self.db[key]) end
    TrinkDB.windowWidth, TrinkDB.windowHeight = self.db.windowWidth, self.db.windowHeight
    TrinkDB.windowPosition = CopyTable(self.db.windowPosition)
    self:UpdateSaveButton()
    self:RefreshPanel()
    if self.RefreshItemBadges then self:RefreshItemBadges() end
    if BuffRag and BuffRag.RequestRefresh then BuffRag:RequestRefresh("Trink saved settings") end
    if self:BankOpen() then self:StartBankQueue(true) end
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r Settings saved.")
    return true
end

function Trink:FinishOptions(save)
    if InCombatLockdown() then return false end
    if save and not self:SaveOptions() then return false end
    if self.editingOptions then
        -- Window placement persists even when rule edits are discarded, as in Buff Rag.
        TrinkDB.windowWidth, TrinkDB.windowHeight = self.db.windowWidth, self.db.windowHeight
        TrinkDB.windowPosition = CopyTable(self.db.windowPosition)
        self.db = TrinkDB
        self.editingOptions = false
    end
    self.resumePanelAfterCombat = nil
    self.resumeClosePromptAfterCombat = nil
    if savePrompt then savePrompt:Hide() end
    self.finishingOptions = true
    if panel and panel:IsShown() then panel:Hide() end
    self.finishingOptions = nil
    self:Schedule(0)
    if self.RefreshItemBadges then self:RefreshItemBadges() end
    return true
end

local function RuleType(entry)
    if BIOME_LABELS[entry.environment] then return "biome" end
    if entry.environment == "instance" or entry.environment == "zone"
        or entry.environment == "argentdawn" or entry.environment == "places"
        or entry.environment == "water" or entry.environment == "cleanse"
        or entry.environment == "movement" or entry.environment == "mounted" then return entry.environment end
    return "off"
end

local function ChooseFromMenu(button, title, options, current, onSelect)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(button, function(_, root)
            if #options > 12 and root.SetScrollMode then root:SetScrollMode(12 * 22) end
            root:CreateTitle(title)
            for _, option in ipairs(options) do
                root:CreateButton(option.label, function() onSelect(option.value) end)
            end
        end)
        return
    end
    -- Older clients without the menu API can still cycle through choices.
    local index = button.menuCycleOptions == options and button.menuCycleIndex or 0
    if current then
        for i, option in ipairs(options) do
            if option.value == current then index = i; break end
        end
    end
    index = index % #options + 1
    button.menuCycleOptions, button.menuCycleIndex = options, index
    onSelect(options[index].value)
end

local function AddFromCursor()
    local kind, id = GetCursorInfo()
    if kind ~= "item" then return end
    local ok, reason = Trink:AddItem(id)
    ShowMessage(reason or "Added a rule. Choose where it applies and which slot it replaces.")
    if ok then
        ClearCursor()
        listView = "enabled"
        Trink:RefreshPanel()
    end
end

SetDefaultFromCursor = function(slot, captureEquipped)
    local kind, id = GetCursorInfo()
    local ok, reason
    if kind == "item" then
        ok, reason = Trink:SetDefault(slot, id)
        if ok then ClearCursor() end
    elseif captureEquipped then
        ok, reason = Trink:SetDefault(slot, GetInventoryItemID("player", slot))
    end
    ShowMessage(reason or "")
end

local function SetRuleType(entry, mode)
    if mode == "biome" then
        if not BIOME_LABELS[entry.environment] then entry.environment = "forest" end
    elseif mode == "instance" then
        entry.environment = "instance"
        if not entry.instanceName or entry.instanceName == "" then
            local _, _, _, _, instance, instanceID = Trink:ReadEnvironment()
            if instance ~= "" then entry.instanceName, entry.instanceID = instance, instanceID end
        end
        ShowMessage("Choose a dungeon, raid or battleground from the list.")
    elseif mode == "zone" then
        entry.environment = "zone"
        if not entry.zoneName or entry.zoneName == "" then
            local _, _, zone, _, _, _, instanceType = Trink:ReadEnvironment()
            if instanceType == "none" and zone ~= "" then entry.zoneName = zone end
        end
        ShowMessage("Type a zone name or use Here.")
    else
        entry.environment = mode
    end
    if RIDING_TRINKETS[entry.id] and mode ~= "off" then entry.mountedOnly = true end
    Trink:BalanceRuleSlots()
    Trink:RefreshPanel()
    Trink:Schedule(0)
end

local function AddExtraPlace(entry, category, name, instanceID, negative)
    if entry.environment == "off" or entry.environment == "mounted"
        or not EXTRA_LABELS[category]
        or type(name) ~= "string" then return false end
    name = name:gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 80)
    if name == "" then ShowMessage("Enter or choose a place first."); return false end
    local key = string.lower(name)
    if not negative and entry.environment == "argentdawn" and
        ((category == "zone" and (key == "western plaguelands" or key == "eastern plaguelands"))
        or (category == "dungeon" and (key == "scholomance" or key == "stratholme"))) then
        ShowMessage(name .. " is already in Argent Dawn areas.")
        return false
    end
    entry.extraPlaces = entry.extraPlaces or {}
    for _, place in ipairs(entry.extraPlaces) do
        if place.category == category and string.lower(place.name) == key then
            ShowMessage(name .. " is already selected.")
            return false
        end
    end
    if #entry.extraPlaces >= 12 then ShowMessage("A rule can have up to 12 extra places."); return false end
    entry.extraPlaces[#entry.extraPlaces + 1] = {
        category = category, name = name, instanceID = instanceID,
        negative = negative == true,
    }
    Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
    return true
end

local function InstanceCategory(entry)
    if EXTRA_LABELS[entry.instanceCategory] then return EXTRA_LABELS[entry.instanceCategory] end
    local name = string.lower(entry.instanceName or "")
    for _, category in ipairs({ "raid", "dungeon", "battleground" }) do
        for _, choice in ipairs(PLACE_CHOICES[category]) do
            if string.lower(choice.value) == name then return EXTRA_LABELS[category] end
        end
    end
    return "Dungeons / raids / BGs"
end

local function MovementSummary(entry)
    return (Trink.MOVEMENT_TRINKETS[entry.id] or "Movement")
        .. " (" .. Trink:MovementDelay(Trink.db.movementDelay) .. "s)"
end

local function ConditionSummary(entry)
    local kind = RuleType(entry)
    local parts = {}
    if kind == "argentdawn" then parts[1] = "Argent Dawn areas"
    elseif kind == "biome" then parts[1] = BIOME_LABELS[entry.environment]
    elseif kind == "instance" then parts[1] = InstanceCategory(entry)
    elseif kind == "zone" then parts[1] = "Zones"
    elseif kind == "water" then parts[1] = "Swimming and submerged"
    elseif kind == "cleanse" then parts[1] = "Removable debuff"
    elseif kind == "movement" then parts[1] = MovementSummary(entry)
    elseif kind == "mounted" then parts[1] = "Mounted" end
    local found, excluded = {}, false
    if kind ~= "off" then
        for _, place in ipairs(entry.extraPlaces or {}) do
            if place.negative then excluded = true
            else found[place.category] = true end
        end
    end
    for _, choice in ipairs(EXTRA_CHOICES) do
        local label = EXTRA_LABELS[choice.value]
        if found[choice.value] and parts[1] ~= label then parts[#parts + 1] = label end
    end
    local summary = #parts > 0 and table.concat(parts, ", ")
        or kind == "places" and (excluded and "All other places" or "Select places")
        or "Select a rule type"
    if #parts > 3 or (#parts > 2 and entry.mountedOnly) then
        summary = parts[1] .. ", " .. parts[2] .. " +" .. (#parts - 2)
    end
    if entry.mountedOnly and kind ~= "mounted" and kind ~= "off" then
        summary = summary .. " (mounted)"
    end
    if excluded and summary ~= "All other places" then
        summary = summary .. " (excludes)"
    end
    return summary
end

local function ShowConditionTooltip(owner, entry)
    if not entry then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local kind = RuleType(entry)
    GameTooltip:SetText(kind == "water" and "Water" or kind == "cleanse" and "Cleanse"
        or kind == "movement" and "Movement" or ConditionSummary(entry))
    if kind == "argentdawn" then
        for _, name in ipairs({ "Western Plaguelands", "Eastern Plaguelands",
            "Scholomance", "Stratholme" }) do GameTooltip:AddLine(name, .8, .8, .8) end
    elseif kind == "biome" then GameTooltip:AddLine(BIOME_LABELS[entry.environment], .8, .8, .8)
    elseif kind == "instance" then GameTooltip:AddLine(entry.instanceName or "Select a place", .8, .8, .8)
    elseif kind == "zone" then GameTooltip:AddLine(entry.zoneName or "Select a place", .8, .8, .8)
    elseif kind == "water" then GameTooltip:AddLine("Swimming and submerged", .8, .8, .8)
    elseif kind == "movement" then
        GameTooltip:AddLine(MovementSummary(entry), 1, 1, 1)
        GameTooltip:AddLine("Out of combat and unmounted. Stops after 1.5s at rest.", .8, .8, .8)
        if entry.id == 2820 then
            GameTooltip:AddLine("Running only. Click to use after the equip cooldown.", .8, .8, .8)
            GameTooltip:AddLine("Trink swaps back after the boost ends.", .8, .8, .8)
        end
        GameTooltip:AddLine("Change the delay in Settings > Button Bar.", .8, .8, .8)
    elseif kind == "cleanse" then
        if entry.id == 19141 then
            GameTooltip:AddLine("Bleed anywhere", .8, .8, .8)
            GameTooltip:AddLine("Poison and Disease while swimming or submerged", .8, .8, .8)
        else
            local info = CleanseInfo(entry.id)
            GameTooltip:AddLine(info and info.label or "Removable debuff", .8, .8, .8)
        end
        GameTooltip:AddLine("Equips out of combat for lasting debuffs.", 1, 1, 1)
        GameTooltip:AddLine("Checks the " .. Trink.CLEANSE_EQUIP_DELAY .. "-second equip delay and cooldown.", .8, .8, .8)
        GameTooltip:AddLine("Click to use. Trink swaps back when clear.", .8, .8, .8)
        if #(entry.extraPlaces or {}) > 0 then
            GameTooltip:AddLine("Location limits", 1, .82, 0)
        end
    elseif kind == "mounted" then GameTooltip:AddLine("While mounted", .8, .8, .8) end
    if kind ~= "off" then
        for _, choice in ipairs(EXTRA_CHOICES) do
            local printed = false
            for _, place in ipairs(entry.extraPlaces or {}) do
                if place.category == choice.value then
                    if not printed then GameTooltip:AddLine(EXTRA_LABELS[choice.value], 1, .82, 0); printed = true end
                    GameTooltip:AddLine((place.negative and "Except: " or "") .. place.name,
                        .8, .8, .8)
                end
            end
        end
    end
    GameTooltip:Show()
end

local function OpenRuleEditor(row)
    local entry = Trink.db.items[row.index]
    if not entry then return end
    if not ruleEditor then
        local editor = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        editor:SetSize(492, 330)
        editor:SetScale(.9)
        editor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        editor:SetClampedToScreen(true)
        editor:SetFrameStrata("DIALOG")
        editor:SetToplevel(true)
        editor:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        editor:SetBackdropColor(.07, .07, .07, 1)
        editor:SetBackdropBorderColor(.44, .37, .23, 1)
        editor:EnableMouse(true)
        editor:SetMovable(true)
        editor:RegisterForDrag("LeftButton")
        editor:SetScript("OnDragStart", function(self)
            if not InCombatLockdown() then self:StartMoving() end
        end)
        editor:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        editor:SetScript("OnHide", function(self)
            self:StopMovingOrSizing()
            if self.zoneSuggestions then self.zoneSuggestions:Hide() end
        end)
        local title = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", editor, "TOPLEFT", 48, -14)
        title:SetWidth(400)
        title:SetJustifyH("LEFT")
        editor.title = title
        editor.icon = editor:CreateTexture(nil, "ARTWORK")
        editor.icon:SetSize(28, 28)
        editor.icon:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -8)
        editor.CloseButton = Button(editor, "X", 22, 22, 462, -7, function() editor:Hide() end)
        local ruleLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ruleLabel:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -45)
        ruleLabel:SetText("Main rule")
        editor.ruleLabel = ruleLabel
        editor.kind = Button(editor, "Choose type", 216, 24, 12, -62, function(self)
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            local choices = {}
            for _, choice in ipairs(TYPE_CHOICES) do
                if (choice.value ~= "mounted" or RIDING_TRINKETS[current.id]
                    or current.environment == "mounted")
                    and (choice.value ~= "movement" or Trink.MOVEMENT_TRINKETS[current.id])
                    and (choice.value ~= "cleanse" or current.environment == "cleanse"
                        or Trink:CleanseTypes(current.id)) then
                    choices[#choices + 1] = choice
                end
            end
            ChooseFromMenu(self, "Rule type", choices, RuleType(current), function(value)
                SetRuleType(current, value)
                editor:Refresh()
            end)
        end)
        local conditionLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        conditionLabel:SetPoint("TOPLEFT", editor, "TOPLEFT", 244, -45)
        conditionLabel:SetText("Selection")
        editor.conditionLabel = conditionLabel
        editor.biome = Button(editor, "Forest & Grassland", 236, 24, 244, -62, function(self)
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            local choices = {}
            for _, biome in ipairs(Trink.BIOMES) do
                choices[#choices + 1] = { value = biome.key, label = biome.label }
            end
            ChooseFromMenu(self, "Biome", choices, current.environment, function(value)
                current.environment = value
                if RIDING_TRINKETS[current.id] then current.mountedOnly = true end
                Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
                editor:Refresh()
            end)
        end)
        editor.place = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        editor.place:SetSize(176, 24)
        editor.place:SetPoint("TOPLEFT", editor, "TOPLEFT", 244, -62)
        editor.place:SetAutoFocus(false)
        editor.place:SetMaxLetters(80)
        editor.place:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        editor.place:SetScript("OnEscapePressed", function(self)
            local current = Trink.db.items[editor.index]
            self:SetText(current and (current.environment == "zone" and current.zoneName
                or current.instanceName) or "")
            self:ClearFocus()
        end)
        editor.place:SetScript("OnEditFocusLost", function(self)
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            local value = self:GetText()
            if current.environment == "zone" and value ~= (current.zoneName or "") then
                current.zoneName = value
            else return end
            Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
            editor:Refresh()
        end)
        editor.here = Button(editor, "Here", 50, 24, 430, -62, function()
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            local _, _, zone, _, instance, instanceID, instanceType = Trink:ReadEnvironment()
            if current.environment == "zone" and instanceType == "none" and zone ~= "" then
                current.zoneName = zone
            elseif current.environment == "instance" and instance ~= "" then
                current.instanceName, current.instanceID = instance, instanceID
                current.instanceCategory = instanceType == "raid" and "raid"
                    or instanceType == "pvp" and "battleground" or "dungeon"
            else
                ShowMessage(current.environment == "zone" and "Stand in an outdoor zone to capture it."
                    or "Enter a dungeon, raid or battleground to capture it.")
                return
            end
            Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
            editor:Refresh()
        end)
        editor.pick = Button(editor, "Choose dungeon, raid or BG", 236, 24, 244, -62, function(self)
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            ChooseFromMenu(self, "Dungeon, raid or battleground", PLACE_CHOICES.instance,
                current.instanceName, function(value)
                current.instanceName, current.instanceID, current.instanceCategory = value, nil, nil
                Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
                editor:Refresh()
            end)
        end)
        local topDivider = editor:CreateTexture(nil, "OVERLAY")
        topDivider:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -128)
        topDivider:SetSize(468, 1)
        topDivider:SetColorTexture(1, .82, 0, .35)
        editor.topDivider = topDivider
        editor.extraHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        editor.extraHeading:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -138)
        editor.extraHeading:SetText("Also use in")
        editor.tabs = {}
        for index, choice in ipairs(EXTRA_CHOICES) do
            local category = choice.value
            local tab = CreateFrame("Button", nil, editor)
            tab:SetSize(114, 22)
            tab:SetPoint("TOPLEFT", editor, "TOPLEFT", 12 + (index - 1) * 118, -161)
            tab.background = tab:CreateTexture(nil, "BACKGROUND")
            tab.background:SetAllPoints(tab)
            tab.background:SetColorTexture(.22, .21, .18, 1)
            tab.selected = tab:CreateTexture(nil, "ARTWORK")
            tab.selected:SetAllPoints(tab)
            tab.selected:SetColorTexture(.42, .04, .025, 1)
            tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            tab.label:SetPoint("CENTER", tab, "CENTER", 0, 0)
            tab:SetFontString(tab.label)
            tab:SetText(choice.label)
            local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints(tab)
            highlight:SetColorTexture(1, 1, 1, .07)
            tab:SetHighlightTexture(highlight)
            tab:SetScript("OnClick", function()
                editor.extraCategoryValue = category
                editor.extraPlace:SetText("")
                editor.pendingInstanceID = nil
                editor.zoneSuggestions:Hide()
                SetFeedback(editor.feedback, "")
                editor:Refresh()
            end)
            editor.tabs[category] = tab
        end
        editor.extraPlace = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        editor.extraPlace:SetSize(224, 24)
        editor.extraPlace:SetPoint("TOPLEFT", editor, "TOPLEFT", 80, -163)
        editor.extraPlace:SetAutoFocus(false)
        editor.extraPlace:SetMaxLetters(80)
        editor.extraPlaceholder = editor.extraPlace:CreateFontString(nil, "OVERLAY",
            "GameFontDisableSmall")
        editor.extraPlaceholder:SetPoint("LEFT", editor.extraPlace, "LEFT", 5, 0)
        editor.extraPlace:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        editor.extraPlace:SetScript("OnEscapePressed", function(self)
            self:SetText("")
            editor.pendingInstanceID = nil
            editor.zoneSuggestions:Hide()
            self:ClearFocus()
        end)
        editor.extraHere = Button(editor, "Here", 60, 24, 12, -163, function()
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            local _, _, zone, _, instance, instanceID, instanceType = Trink:ReadEnvironment()
            local category = instanceType == "raid" and "raid"
                or instanceType == "party" and "dungeon"
                or instanceType == "pvp" and "battleground" or "zone"
            if category ~= editor.extraCategoryValue then
                ShowMessage("Use Here while in "
                    .. (editor.extraCategoryValue == "zone" and "an outdoor zone."
                        or "a " .. editor.extraCategoryValue .. "."))
                return
            end
            local name = category == "zone" and zone or instance
            if name == "" then return end
            editor.pendingInstanceID = category ~= "zone" and instanceID or nil
            editor.suppressSuggest = true
            editor.extraPlace:SetText(name)
            editor.suppressSuggest = false
            SetFeedback(editor.feedback, "")
            editor:UpdatePlaceControl()
        end)
        editor.extraPick = Button(editor, "v", 24, 24, 304, -163, function(self)
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            if editor.extraPlace:GetText() ~= "" then
                editor.extraPlace:SetText("")
                editor.pendingInstanceID = nil
                editor.zoneSuggestions:Hide()
                editor:UpdatePlaceControl()
                return
            end
            local category = editor.extraCategoryValue
            local options = PLACE_CHOICES[category]
            if not options then return end
            ChooseFromMenu(self, EXTRA_LABELS[category], options, nil, function(value)
                editor.pendingInstanceID = nil
                editor.suppressSuggest = true
                editor.extraPlace:SetText(value)
                editor.suppressSuggest = false
                editor:UpdatePlaceControl()
            end)
        end)
        editor.add = Button(editor, "Add", 58, 24, 340, -163, function()
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            if AddExtraPlace(current, editor.extraCategoryValue,
                editor.extraPlace:GetText(), editor.pendingInstanceID,
                editor.extraNegative:GetChecked()) then
                editor.extraPlace:SetText("")
                editor.pendingInstanceID = nil
                editor.extraNegative:SetChecked(false)
                editor.zoneSuggestions:Hide()
                SetFeedback(editor.feedback, "")
                editor:Refresh()
            end
        end)
        editor.extraNegative = CreateFrame("CheckButton", nil, editor, "UICheckButtonTemplate")
        editor.extraNegative:SetSize(22, 22)
        editor.extraNegative:SetPoint("TOPLEFT", editor, "TOPLEFT", 406, -164)
        editor.extraNegative:SetChecked(false)
        editor.extraNegativeLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        editor.extraNegativeLabel:SetPoint("LEFT", editor.extraNegative, "RIGHT", 2, 0)
        editor.extraNegativeLabel:SetText("Exclude")
        local suggestions = CreateFrame("Frame", nil, editor, "BackdropTemplate")
        suggestions:SetSize(298, 8)
        suggestions:SetFrameLevel(editor:GetFrameLevel() + 15)
        suggestions:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        suggestions:SetBackdropColor(.06, .06, .06, 1)
        suggestions:SetBackdropBorderColor(.44, .37, .23, 1)
        suggestions:Hide()
        editor.zoneSuggestions = suggestions
        editor.zoneSuggestionRows = {}
        function editor:UpdatePlaceControl()
            local hasText = self.extraPlace:GetText() ~= ""
            local category = self.extraCategoryValue
            self.extraPlaceholder:SetText(category == "raid" and "Select Raid..."
                or category == "dungeon" and "Select Dungeon..."
                or category == "battleground" and "Select Battleground..."
                or "Type a zone...")
            self.extraPlaceholder:SetShown(self.extraPlace:IsShown() and not hasText)
            self.extraPick:SetText(hasText and "X" or "v")
            self.extraPick:SetShown(self.extraPlace:IsShown())
        end
        local function SuggestPlaces(input)
            if editor.suppressSuggest or not input:IsShown() then return end
            local query = (input:GetText() or ""):lower():gsub("^%s+", "")
            if query == "" then suggestions:Hide(); return end
            local names, seen, starts, contains = {}, {}, {}, {}
            local category = input == editor.place and "zone" or editor.extraCategoryValue
            if category == "zone" then
                for _, name in ipairs(ZONE_NAMES) do names[#names + 1] = name end
            else
                for _, choice in ipairs(PLACE_CHOICES[category] or {}) do
                    names[#names + 1] = choice.value
                end
            end
            local current = Trink.db.items[editor.index]
            if current then
                if category == "zone" and current.zoneName then
                    names[#names + 1] = current.zoneName
                end
                for _, place in ipairs(current.extraPlaces or {}) do
                    if place.category == category then names[#names + 1] = place.name end
                end
            end
            if category == "zone" then
                local zone = GetZoneText and GetZoneText()
                if zone and zone ~= "" then names[#names + 1] = zone end
            end
            for _, name in ipairs(names) do
                local key = name:lower()
                if not seen[key] then
                    seen[key] = true
                    if key:find(query, 1, true) == 1 then
                        starts[#starts + 1] = name
                    elseif key:find(query, 1, true) then
                        contains[#contains + 1] = name
                    end
                end
            end
            table.sort(starts)
            table.sort(contains)
            local matches = {}
            for _, group in ipairs({ starts, contains }) do
                for _, name in ipairs(group) do
                    if #matches < 6 then matches[#matches + 1] = name end
                end
            end
            suggestions:ClearAllPoints()
            suggestions:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -2)
            suggestions:SetWidth(input:GetWidth())
            suggestions:SetHeight(math.max(1, #matches) * 22 + 6)
            editor.suggestionInput = input
            for index = 1, 6 do
                local row = editor.zoneSuggestionRows[index]
                if not row then
                    row = CreateFrame("Button", nil, suggestions)
                    row:SetSize(220, 22)
                    row:SetPoint("TOPLEFT", suggestions, "TOPLEFT", 2, -3 - (index - 1) * 22)
                    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
                    highlight:SetAllPoints(row)
                    highlight:SetColorTexture(1, .82, 0, .15)
                    row:SetHighlightTexture(highlight)
                    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
                    row:SetScript("OnClick", function(self)
                        editor.suppressSuggest = true
                        editor.suggestionInput:SetText(self.name)
                        editor.suppressSuggest = false
                        editor.pendingInstanceID = nil
                        suggestions:Hide()
                        editor.suggestionInput:ClearFocus()
                        editor:UpdatePlaceControl()
                    end)
                    editor.zoneSuggestionRows[index] = row
                end
                row.name = matches[index]
                row:SetShown(matches[index] ~= nil)
                if matches[index] then row.label:SetText(matches[index]) end
            end
            suggestions:SetShown(#matches > 0)
        end
        editor.place:SetScript("OnTextChanged", function(self) SuggestPlaces(self) end)
        editor.extraPlace:SetScript("OnTextChanged", function(self, userInput)
            if userInput then editor.pendingInstanceID = nil end
            editor:UpdatePlaceControl()
            SuggestPlaces(self)
        end)
        editor.removeMount = Button(editor, "Remove mount condition", 160, 24, 320, -245, function()
            local current = Trink.db.items[editor.index]
            if not current or InCombatLockdown() then return end
            current.mountedOnly = false
            Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
            editor:Refresh()
        end)
        local lowerDivider = editor:CreateTexture(nil, "OVERLAY")
        lowerDivider:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -284)
        lowerDivider:SetSize(468, 1)
        lowerDivider:SetColorTexture(1, .82, 0, .35)
        editor.lowerDivider = lowerDivider
        local configuredHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        configuredHeading:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -296)
        configuredHeading:SetText("Configured conditions")
        editor.configuredHeading = configuredHeading
        local categoryHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        categoryHeading:SetPoint("TOPLEFT", editor, "TOPLEFT", 20, -320)
        categoryHeading:SetText("Category")
        editor.categoryHeading = categoryHeading
        local placeHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        placeHeading:SetPoint("TOPLEFT", editor, "TOPLEFT", 142, -320)
        placeHeading:SetText("Place or condition")
        editor.placeHeading = placeHeading
        editor.negativeHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        editor.negativeHeading:SetPoint("TOPLEFT", editor, "TOPLEFT", 352, -320)
        editor.negativeHeading:SetText("Exclude")
        local tableBacking = CreateFrame("Frame", nil, editor, "BackdropTemplate")
        tableBacking:SetSize(468, 116)
        tableBacking:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -338)
        tableBacking:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        tableBacking:SetBackdropColor(.04, .04, .04, 1)
        tableBacking:SetBackdropBorderColor(.27, .24, .19, 1)
        editor.tableBacking = tableBacking
        editor.tableScroll = CreateFrame("ScrollFrame", nil, tableBacking, "UIPanelScrollFrameTemplate")
        editor.tableScroll:SetPoint("TOPLEFT", tableBacking, "TOPLEFT", 4, -3)
        editor.tableScroll:SetPoint("BOTTOMRIGHT", tableBacking, "BOTTOMRIGHT", -24, 3)
        editor.tableContent = CreateFrame("Frame", nil, editor.tableScroll)
        editor.tableContent:SetSize(438, 110)
        editor.tableScroll:SetScrollChild(editor.tableContent)
        editor.placeRows = {}
        editor.emptyPlaces = editor.tableContent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        editor.emptyPlaces:SetPoint("TOPLEFT", editor.tableContent, "TOPLEFT", 10, -12)
        editor.emptyPlaces:SetText("No conditions configured.")
        editor.done = Button(editor, "Done", 92, 22, 388, -465, function() editor:Hide() end)
        editor.feedback = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        editor.feedback:SetPoint("BOTTOMLEFT", editor, "BOTTOMLEFT", 12, 14)
        editor.feedback:SetWidth(360)
        editor.feedback:SetJustifyH("LEFT")
        editor.feedback:SetTextColor(1, .6, .42)
        AttachFeedbackFade(editor.feedback, editor)
        function editor:RefreshTable()
            local current = Trink.db.items[self.index]
            local kind = current and RuleType(current) or "off"
            local configured = {}
            if kind ~= "off" and kind ~= "places" then
                local category = kind == "argentdawn" and "Argent Dawn"
                    or kind == "biome" and "Biome"
                    or kind == "instance" and InstanceCategory(current)
                    or kind == "zone" and "Zone"
                    or kind == "cleanse" and "Cleanse"
                    or kind == "movement" and "Movement"
                    or kind == "water" and "Water" or "Mounted"
                if category == "Dungeons / raids / BGs" then category = "Instance" end
                local value = kind == "argentdawn" and "Argent Dawn areas"
                    or kind == "biome" and BIOME_LABELS[current.environment]
                    or kind == "instance" and current.instanceName
                    or kind == "zone" and current.zoneName
                    or kind == "cleanse" and "Removable debuff"
                    or kind == "movement" and MovementSummary(current)
                    or kind == "water" and "Swimming and submerged" or "While mounted"
                configured[#configured + 1] = { category = category,
                    value = value and value ~= "" and value or "Select a place",
                    base = true, negative = false }
            end
            if kind ~= "off" and kind ~= "mounted" then
                for index, place in ipairs(current.extraPlaces or {}) do
                    configured[#configured + 1] = { category = EXTRA_LABELS[place.category],
                        value = place.name, extraIndex = index,
                        negative = place.negative == true }
                end
            end
            self.configured = configured
            for index, data in ipairs(configured) do
                local row = self.placeRows[index]
                if not row then
                    row = CreateFrame("Frame", nil, self.tableContent)
                    row:SetSize(438, 22)
                    row:SetPoint("TOPLEFT", self.tableContent, "TOPLEFT", 0, -(index - 1) * 22)
                    local tint = row:CreateTexture(nil, "BACKGROUND")
                    tint:SetAllPoints(row)
                    tint:SetColorTexture(1, .82, 0, index % 2 == 0 and .045 or 0)
                    row.category = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    row.category:SetPoint("LEFT", row, "LEFT", 8, 0)
                    row.category:SetWidth(112)
                    row.category:SetJustifyH("LEFT")
                    row.place = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.place:SetPoint("LEFT", row, "LEFT", 130, 0)
                    row.place:SetWidth(208)
                    row.place:SetJustifyH("LEFT")
                    row.negative = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.negative:SetPoint("LEFT", row, "LEFT", 340, 0)
                    row.negative:SetWidth(55)
                    row.negative:SetJustifyH("LEFT")
                    row:SetScript("OnEnter", function(self)
                        if not self.entry then return end
                        local active = Trink.db.items[editor.index]
                        if self.entry.base and active and (RuleType(active) == "argentdawn"
                            or RuleType(active) == "cleanse" or RuleType(active) == "movement") then
                            ShowConditionTooltip(self, active)
                            return
                        end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(self.entry.category)
                        GameTooltip:AddLine((self.entry.negative and "Exclude: " or "")
                            .. self.entry.value, .8, .8, .8, true)
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    row.remove = Button(row, "X", 22, 20, 410, -1, function()
                        local active = Trink.db.items[editor.index]
                        local selected = row.entry
                        if not active or not selected or InCombatLockdown() then return end
                        if selected.base then
                            active.environment = #(active.extraPlaces or {}) > 0 and "places" or "off"
                        else
                            table.remove(active.extraPlaces, selected.extraIndex)
                        end
                        Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
                        editor:Refresh()
                    end)
                    self.placeRows[index] = row
                end
                row.entry = data
                row.category:SetText(data.category)
                row.place:SetText(#data.value > 32 and data.value:sub(1, 29) .. "..."
                    or data.value)
                row.negative:SetText(data.negative and "Yes" or "")
                row:Show()
            end
            for index = #configured + 1, #self.placeRows do self.placeRows[index]:Hide() end
            self.emptyPlaces:SetShown(#configured == 0)
            self.tableContent:SetHeight(math.max(self.tableBacking:GetHeight() - 6,
                #configured * 22))
            if self.tableScroll.ScrollBar then self.tableScroll.ScrollBar:SetShown(#configured > 5) end
            self.tableScroll:SetVerticalScroll(math.min(self.tableScroll:GetVerticalScroll(),
                math.max(0, #configured * 22 - (self.tableBacking:GetHeight() - 6))))
        end
        function editor:Refresh()
            local current = Trink.db.items[self.index]
            if not current then self:Hide(); return end
            self.title:SetText((C_Item.GetItemNameByID(current.id) or ("Item #" .. current.id))
                .. " conditional rules")
            self.icon:SetTexture(C_Item.GetItemIconByID(current.id)
                or GENERIC_TRINKET_ICON)
            local kind = RuleType(current)
            self.kind:SetText(kind == "biome" and "Biome" or kind == "instance" and "Dungeon/raid/BG"
                or kind == "zone" and "Zone" or kind == "argentdawn" and "Argent Dawn"
                or kind == "places" and "Specific places"
                or kind == "cleanse" and "Cleanse"
                or kind == "movement" and "Movement"
                or kind == "water" and "Water" or kind == "mounted" and "Mounted" or "No rule")
            self.biome:SetShown(kind == "biome")
            if kind == "biome" then self.biome:SetText(BIOME_LABELS[current.environment]) end
            self.conditionLabel:SetShown(kind == "biome" or kind == "zone" or kind == "instance")
            self.place:SetShown(kind == "zone")
            self.here:SetShown(kind == "zone")
            self.pick:SetShown(kind == "instance")
            if kind == "instance" then
                self.pick:SetText(current.instanceName and current.instanceName ~= ""
                    and current.instanceName or "Choose dungeon, raid or BG")
            end
            if kind == "zone" and not self.place:HasFocus() then
                self.suppressSuggest = true
                self.place:SetText(current.zoneName or "")
                self.suppressSuggest = false
            end
            local canAdd = kind ~= "off" and kind ~= "mounted"
            local isZone = self.extraCategoryValue == "zone"
            self.extraPlace:SetShown(canAdd)
            self.extraHere:SetShown(canAdd)
            self.add:SetShown(canAdd)
            self.extraNegative:SetShown(canAdd)
            self.extraNegativeLabel:SetShown(canAdd)
            self:UpdatePlaceControl()
            if not canAdd then self.zoneSuggestions:Hide() end
            for _, choice in ipairs(EXTRA_CHOICES) do
                local tab = self.tabs[choice.value]
                local selected = self.extraCategoryValue == choice.value
                tab.selected:SetShown(selected)
                tab:SetEnabled(canAdd and not selected)
                tab.label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
            end
            self.extraHeading:SetText(kind == "places" and "Use in"
                or (kind == "cleanse" or kind == "movement") and "Limit to" or "Also use in")
            local legacyMount = current.mountedOnly and not RIDING_TRINKETS[current.id]
                and kind ~= "mounted" and kind ~= "off"
            self.removeMount:SetShown(legacyMount)
            local function Move(widget, x, y)
                widget:ClearAllPoints()
                widget:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
            end
            local topY = 100
            Move(self.topDivider, 12, topY)
            Move(self.extraHeading, 12, topY + 10)
            for index, choice in ipairs(EXTRA_CHOICES) do
                Move(self.tabs[choice.value], 12 + (index - 1) * 118, topY + 33)
            end
            Move(self.extraHere, 12, topY + 63)
            Move(self.extraPlace, 80, topY + 63)
            Move(self.extraPick, 304, topY + 63)
            Move(self.add, 340, topY + 63)
            Move(self.extraNegative, 406, topY + 64)
            local lowerY = topY + 98 + (legacyMount and 32 or 0)
            Move(self.removeMount, 320, lowerY - 30)
            Move(self.lowerDivider, 12, lowerY)
            Move(self.configuredHeading, 12, lowerY + 12)
            Move(self.categoryHeading, 20, lowerY + 36)
            Move(self.placeHeading, 142, lowerY + 36)
            Move(self.negativeHeading, 352, lowerY + 36)
            local count = kind ~= "off" and kind ~= "places" and 1 or 0
            if canAdd then count = count + #(current.extraPlaces or {}) end
            local tableHeight = 6 + math.max(1, math.min(5, count)) * 22
            self.tableBacking:SetHeight(tableHeight)
            Move(self.tableBacking, 12, lowerY + 54)
            Move(self.done, 388, lowerY + 54 + tableHeight + 8)
            self:SetHeight(lowerY + 54 + tableHeight + 38)
            self:RefreshTable()
        end
        ruleEditor = editor
        panel.ruleEditor = editor
        editor:Hide()
    end
    if ruleEditor.index ~= row.index then
        ruleEditor.extraCategoryValue = "raid"
        ruleEditor.extraPlace:SetText("")
        ruleEditor.extraNegative:SetChecked(false)
        ruleEditor.pendingInstanceID = nil
    end
    SetFeedback(ruleEditor.feedback, "")
    SetFeedback(message, "")
    ruleEditor.index = row.index
    ruleEditor:Refresh()
    ruleEditor:Show()
end

local dragPreview, dragMarker, dragSource, dragSourceDisplay, dragDestination, dragRow

local function DefaultDragTarget(cursorX, cursorY)
    local scrollScale = scroll:GetEffectiveScale()
    local scrollX, scrollY = cursorX / scrollScale, cursorY / scrollScale
    local scrollLeft, scrollTop = scroll:GetLeft(), scroll:GetTop()
    if scrollLeft and scrollTop and scrollX >= scrollLeft
        and scrollX <= scrollLeft + scroll:GetWidth()
        and scrollY <= scrollTop and scrollY >= scrollTop - scroll:GetHeight() then
        return nil
    end
    for _, slot in ipairs({ 13, 14 }) do
        local preview = defaultPreviews[slot]
        local scale = preview:GetEffectiveScale()
        local x, y = cursorX / scale, cursorY / scale
        local left, top = preview:GetLeft(), preview:GetTop()
        if left and top and x >= left and x <= left + preview:GetWidth()
            and y <= top and y >= top - preview:GetHeight() then return slot end
    end
    return nil
end

local function VisibleIndices()
    local indices = {}
    for index, entry in ipairs(Trink.db.items) do
        if (entry.enabled and "enabled" or "disabled") == listView then
            indices[#indices + 1] = index
        end
    end
    return indices
end
local function ClearRowDrag()
    if dragRow then
        dragRow:SetAlpha(1)
        dragRow.item:SetScript("OnUpdate", nil)
    end
    if dragPreview then dragPreview:Hide() end
    if dragMarker then dragMarker:Hide() end
    for _, slot in ipairs({ 13, 14 }) do
        local preview = defaultPreviews[slot]
        if preview and preview.dropOutline then preview.dropOutline:Hide() end
    end
    dragSource, dragSourceDisplay, dragDestination, dragRow = nil, nil, nil, nil
end

local function UpdateRowDrag(_, elapsed)
    if not dragSource or InCombatLockdown() or not scroll:IsShown() then
        ClearRowDrag()
        return
    end
    local cursorX, cursorY = GetCursorPosition()
    local parentScale = UIParent:GetEffectiveScale()
    dragPreview:ClearAllPoints()
    dragPreview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
        cursorX / parentScale + 14, cursorY / parentScale - 12)
    local scale = scroll:GetEffectiveScale()
    local x, y = cursorX / scale, cursorY / scale
    local left, top = scroll:GetLeft(), scroll:GetTop()
    dragDestination = nil
    dragMarker:Hide()
    local targetSlot = DefaultDragTarget(cursorX, cursorY)
    for _, slot in ipairs({ 13, 14 }) do
        defaultPreviews[slot].dropOutline:SetShown(slot == targetSlot)
    end
    if targetSlot then return end
    if not left or not top or x < left or x > left + scroll:GetWidth()
        or y > top or y < top - scroll:GetHeight() then return end
    local delta = y > top - 20 and -1 or (y < top - scroll:GetHeight() + 20 and 1 or 0)
    if delta ~= 0 and (elapsed or 0) > 0 then
        local maximum = math.max(0, content:GetHeight() - scroll:GetHeight())
        scroll:SetVerticalScroll(math.max(0, math.min(maximum,
            scroll:GetVerticalScroll() + delta * 200 * elapsed)))
    end
    local count = #VisibleIndices()
    local boundary = math.max(0, math.min(count,
        math.floor((content:GetTop() - y) / ROW_STEP + .5)))
    local before = boundary + 1
    dragDestination = math.max(1, math.min(count, before - (dragSourceDisplay < before and 1 or 0)))
    dragMarker:ClearAllPoints()
    dragMarker:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -boundary * ROW_STEP)
    dragMarker:SetWidth(content:GetWidth())
    dragMarker:Show()
end

local function BeginRowDrag(row)
    if InCombatLockdown() or GetCursorInfo() then return end
    if not dragPreview then
        dragPreview = CreateFrame("Frame", nil, UIParent)
        dragPreview:SetFrameStrata("TOOLTIP")
        dragPreview:SetSize(220, ROW_HEIGHT - 2)
        dragPreview:EnableMouse(false)
        local background = dragPreview:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(.09, .08, .05, .95)
        local edge = dragPreview:CreateTexture(nil, "BORDER")
        edge:SetPoint("BOTTOMLEFT")
        edge:SetPoint("BOTTOMRIGHT")
        edge:SetHeight(2)
        edge:SetColorTexture(1, .82, 0, 1)
        dragPreview.icon = dragPreview:CreateTexture(nil, "ARTWORK")
        dragPreview.icon:SetSize(28, 28)
        dragPreview.icon:SetPoint("LEFT", dragPreview, "LEFT", 6, 0)
        dragPreview.name = dragPreview:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dragPreview.name:SetPoint("LEFT", dragPreview, "LEFT", 40, 0)
        dragPreview.name:SetWidth(172)
        dragPreview.name:SetJustifyH("LEFT")
        dragMarker = CreateFrame("Frame", nil, content)
        dragMarker:SetFrameLevel(scroll:GetFrameLevel() + 30)
        dragMarker:SetHeight(2)
        dragMarker:EnableMouse(false)
        local line = dragMarker:CreateTexture(nil, "OVERLAY")
        line:SetAllPoints()
        line:SetColorTexture(1, .82, 0, 1)
    end
    dragSource, dragSourceDisplay, dragRow = row.index, row.displayIndex, row
    dragPreview.icon:SetTexture(row.icon:GetTexture())
    dragPreview.name:SetText(row.name:GetText())
    dragPreview:Show()
    row:SetAlpha(.6)
    GameTooltip:Hide()
    row.item:SetScript("OnUpdate", UpdateRowDrag)
    UpdateRowDrag(nil, 0)
end

local function FinishRowDrag()
    if not dragSource then return end
    UpdateRowDrag(nil, 0)
    local from, to = dragSource, dragDestination
    local cursorX, cursorY = GetCursorPosition()
    local targetSlot = DefaultDragTarget(cursorX, cursorY)
    local destinationIndex = to and VisibleIndices()[to]
    ClearRowDrag()
    if targetSlot then
        local entry = Trink.db.items[from]
        if entry then
            local ok, reason = Trink:SetDefault(targetSlot, entry.id)
            ShowMessage(reason or (ok and "Moved trinket to default slot. Previous default is disabled in the list."))
        end
    elseif destinationIndex then Trink:MoveRule(from, destinationIndex) end
end

local function MoveRowControl(control, row, x, y)
    control:ClearAllPoints()
    control:SetPoint("TOPLEFT", row, "TOPLEFT", x, y)
end

local function ReorderArrow(row, x, direction, move)
    local button = Button(row, "", 18, 24, x, -8, move)
    local sign = direction == -1 and 1 or -1
    local function stroke(dx, dy, width, height, angle)
        local texture = button:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(1, .82, 0, 1)
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
        texture:SetPoint("CENTER", button, "CENTER", dx, dy * sign)
        texture:SetSize(width, height)
        if angle then texture:SetRotation(angle * sign) end
    end
    stroke(0, -1, 1, 8)
    stroke(-2, 1, 6, 1, math.pi / 4)
    stroke(2, 1, 6, 1, -math.pi / 4)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(direction == -1 and "Move up" or "Move down")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local function LayoutRow(row)
    local delta = panel:GetWidth() - 820 + (panel.listExtra or 0)
    local nameExtra = math.floor(delta / 2)
    local locationExtra = delta - nameExtra
    local enabledLeft = 162 + nameExtra
    row:SetWidth(panel:GetWidth() - 94 + (panel.listExtra or 0))
    row.item:SetWidth(160 + nameExtra)
    row.name:SetWidth(98 + nameExtra)
    MoveRowControl(row.enabled, row, enabledLeft, -9)
    MoveRowControl(row.link, row, enabledLeft + 28, -11)
    MoveRowControl(row.kind, row, 230 + nameExtra, -8)
    row.condition:ClearAllPoints()
    row.condition:SetPoint("LEFT", row, "LEFT", 335 + nameExtra, 0)
    row.condition:SetWidth(245 + locationExtra)
    MoveRowControl(row.argentDawn, row, 332 + nameExtra, 0)
    row.argentDawn:SetWidth(240 + locationExtra)
    MoveRowControl(row.slot, row, 590 + delta, -8)
    row.bankLocation:ClearAllPoints()
    row.bankLocation:SetPoint("LEFT", row, "LEFT", 582 + delta, 0)
    MoveRowControl(row.bankStore, row, 638 + delta, -8)
    MoveRowControl(row.autoBank, row, 678 + delta, -9)
    MoveRowControl(row.up, row, 652 + delta, -8)
    MoveRowControl(row.down, row, 677 + delta, -8)
    MoveRowControl(row.remove, row, 702 + delta, -8)
end

local function MakeRow(index)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(726, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((index - 1) * ROW_STEP))
    row.index = index
    row:EnableMouse(true)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function() BeginRowDrag(row) end)
    row:SetScript("OnDragStop", FinishRowDrag)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(row)
    background:SetColorTexture(1, .82, 0, index % 2 == 0 and .055 or 0)
    local divider = row:CreateTexture(nil, "BACKGROUND")
    divider:SetHeight(1)
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    divider:SetColorTexture(.25, .22, .17, 1)
    row.item = CreateFrame("Frame", nil, row)
    row.item:SetSize(160, ROW_HEIGHT)
    row.item:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.item:EnableMouse(true)
    row.item:SetScript("OnEnter", function(self)
        if row.link and row.link:IsShown() and row.link:IsMouseOver() then return end
        local entry = Trink.db.items[row.index]
        if entry and entry.enabled then PreviewConditionalPair(row, entry) end
    end)
    row.item:SetScript("OnLeave", function()
        if row.item:IsMouseOver() or row.iconHit and row.iconHit:IsMouseOver() then return end
        ClearHoverPreview()
        if row.link and row.link:IsShown() and row.link:IsMouseOver() then return end
        GameTooltip:Hide()
    end)
    row.item:RegisterForDrag("LeftButton")
    row.item:SetScript("OnDragStart", function() BeginRowDrag(row) end)
    row.item:SetScript("OnDragStop", FinishRowDrag)
    row.item:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    row:SetScript("OnHide", function()
        if dragRow == row then ClearRowDrag() end
        if hoverSource == row then ClearHoverPreview() end
    end)
    row.number = row.item:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.number:SetPoint("LEFT", row.item, "LEFT", 3, 0)
    row.number:SetWidth(21)
    row.number:SetJustifyH("RIGHT")
    row.icon = row.item:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", row.item, "LEFT", 29, 0)
    row.hoverGlow = MakeHoverGlow(row.item, row.icon, 28)
    row.iconHit = CreateFrame("Frame", nil, row.item)
    row.iconHit:SetSize(28, 28)
    row.iconHit:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
    row.iconHit:SetFrameLevel(row.item:GetFrameLevel() + 1)
    row.iconHit:EnableMouse(true)
    row.iconHit:SetScript("OnEnter", function(self)
        local entry = Trink.db.items[row.index]
        if not entry then return end
        local selected = hoverSource == row and row.previewSelected
        if entry.enabled and hoverSource ~= row then selected = PreviewConditionalPair(row, entry) end
        ShowItemTooltip(self, entry.id)
        if not entry.enabled then
            GameTooltip:AddLine("Disabled. Location: " .. Trink:ItemLocation(entry.id) .. ".",
                .85, .75, .45, true)
        elseif not row.available then
            GameTooltip:AddLine("Not carried: this rule is inactive until the trinket is in your bags or equipped.",
                .85, .65, .45, true)
        end
        if row.backup then
            local label = entry.slotMode == "auto" and "Backup"
                or "Backup for Slot " .. (entry.slot - 12)
            GameTooltip:AddLine(label .. ": used if earlier matching trinkets are unavailable.",
                .85, .75, .45, true)
        elseif not selected and entry.environment == "off" then
            GameTooltip:AddLine("Choose a condition to preview a trinket pair.", .8, .72, .5, true)
        end
        GameTooltip:Show()
    end)
    row.iconHit:SetScript("OnLeave", function()
        GameTooltip:Hide()
        if not row.item:IsMouseOver() then ClearHoverPreview() end
    end)
    row.iconHit:RegisterForDrag("LeftButton")
    row.iconHit:SetScript("OnDragStart", function() BeginRowDrag(row) end)
    row.iconHit:SetScript("OnDragStop", FinishRowDrag)
    row.iconHit:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    row.name = row.item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.item, "LEFT", 62, 0)
    row.name:SetWidth(98)
    row.name:SetJustifyH("LEFT")
    row.link = CreateFrame("Frame", nil, row)
    row.link:SetSize(18, 18)
    row.link:SetPoint("TOPLEFT", row, "TOPLEFT", 162, -11)
    row.link:SetFrameLevel(row.item:GetFrameLevel() + 2)
    row.link:EnableMouse(true)
    row.link.text = row.link:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.link.text:SetAllPoints(row.link)
    row.link.text:SetText("BR")
    row.link.text:SetJustifyH("LEFT")
    row.link:SetScript("OnEnter", function(self)
        ShowBuffRagBadgeTooltip(self, Trink.db.items[row.index])
    end)
    row.link:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.ride = CreateFrame("Frame", nil, row)
    row.ride:SetSize(18, 18)
    row.ride:SetPoint("TOPLEFT", row.link, "TOPLEFT", 0, 0)
    row.ride:SetFrameLevel(row.item:GetFrameLevel() + 2)
    row.ride:EnableMouse(true)
    row.ride.text = row.ride:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.ride.text:SetAllPoints(row.ride)
    row.ride.text:SetText("RG")
    row.ride.text:SetJustifyH("LEFT")
    row.ride:SetScript("OnEnter", ShowRidingGearTooltip)
    row.ride:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.ride:Hide()

    row.enabled = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.enabled:SetSize(22, 22)
    row.enabled:SetPoint("TOPLEFT", row, "TOPLEFT", 162, -9)
    row.enabled:SetScript("OnClick", function(self)
        local entry = Trink.db.items[row.index]
        if not entry then return end
        if InCombatLockdown() then self:SetChecked(entry.enabled); return end
        if self:GetChecked() and Trink:ItemLocation(entry.id) == "In bank" then
            if Trink:BankOpen() then
                self:SetChecked(false)
                local _, reason = Trink:RecoverDisabledItem(row.index)
                ShowMessage(reason)
            else
                entry.enabled = true
                entry.recoverOnBankOpen = true
                Trink:BalanceRuleSlots()
                Trink:RefreshPanel()
                Trink:Schedule(0)
                ShowMessage("Pickup queued. Save, then open your character bank.")
            end
            return
        end
        if self:GetChecked() and not Trink:CanEnableItem(entry.id) then
            self:SetChecked(false)
            ShowMessage(Trink:ItemLocation(entry.id) == "In bank"
                and "Open the bank to enable this trinket."
                or "Bring this trinket into your bags to enable it.")
            return
        end
        entry.enabled = self:GetChecked() == true
        if not entry.enabled then entry.recoverOnBankOpen = nil end
        Trink:BalanceRuleSlots()
        Trink:RefreshPanel()
        Trink:Schedule(0)
    end)
    row.enabled:SetScript("OnEnter", function(self)
        local entry = Trink.db.items[row.index]
        if not entry or Trink:ItemLocation(entry.id) ~= "In bank" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(entry.recoverOnBankOpen and "Pickup queued" or "Retrieve from bank")
        GameTooltip:AddLine(entry.recoverOnBankOpen
            and "This trinket will move into your bags when you open your character bank."
            or "Enable now to queue pickup, or open your character bank to retrieve it immediately.",
            .8, .8, .8, true)
        GameTooltip:Show()
    end)
    row.enabled:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.kind = Button(row, "Choose type", 95, 24, 230, -8, function(self)
        if InCombatLockdown() then return end
        OpenRuleEditor(row)
    end)
    row.bankLocation = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.bankLocation:SetPoint("LEFT", row, "LEFT", 582, 0)
    row.bankLocation:SetWidth(54)
    row.bankLocation:SetJustifyH("LEFT")
    row.bankStore = Button(row, "Store", 38, 24, 638, -8, function()
        local ok, reason = Trink:StoreDisabledItem(row.index)
        ShowMessage(reason or (ok and "Stored trinket in bank."))
    end)
    row.bankStore:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Store in bank")
        GameTooltip:AddLine("Open your bank and put the trinket in your bags, then click Store.",
            .8, .8, .8, true)
        GameTooltip:Show()
    end)
    row.bankStore:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.autoBank = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.autoBank:SetSize(22, 22)
    row.autoBank:SetPoint("TOPLEFT", row, "TOPLEFT", 678, -9)
    row.autoBank:SetScript("OnClick", function(self)
        local entry = Trink.db.items[row.index]
        if not entry or InCombatLockdown() then
            self:SetChecked(entry and entry.autoStoreInBank ~= false)
            return
        end
        entry.autoStoreInBank = self:GetChecked() == true
        Trink:RefreshPanel()
    end)
    row.autoBank:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Auto-store in bank")
        GameTooltip:AddLine("Store this disabled trinket when you open your character bank. Save to keep this choice.",
            .8, .8, .8, true)
        GameTooltip:Show()
    end)
    row.autoBank:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.condition = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.condition:SetPoint("LEFT", row, "LEFT", 335, 0)
    row.condition:SetWidth(245)
    row.condition:SetJustifyH("LEFT")
    row.argentDawn = CreateFrame("Frame", nil, row)
    row.argentDawn:SetSize(240, ROW_HEIGHT)
    row.argentDawn:SetPoint("TOPLEFT", row, "TOPLEFT", 332, 0)
    row.argentDawn:EnableMouse(true)
    row.argentDawn:SetScript("OnEnter", function(self)
        ShowConditionTooltip(self, Trink.db.items[row.index])
    end)
    row.argentDawn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.argentDawn:RegisterForDrag("LeftButton")
    row.argentDawn:SetScript("OnDragStart", function() BeginRowDrag(row) end)
    row.argentDawn:SetScript("OnDragStop", FinishRowDrag)
    row.argentDawn:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    row.slot = Button(row, "Auto", 56, 24, 590, -8, function(self)
        local entry = Trink.db.items[row.index]
        if not entry or InCombatLockdown() then return end
        local selected = entry.slotMode == "auto" and "auto" or entry.slot
        ChooseFromMenu(self, "Slot assignment", SLOT_CHOICES, selected, function(value)
            Trink:SetRuleSlot(row.index, value)
        end)
    end)
    row.slot:SetScript("OnEnter", function(self)
        local entry = Trink.db.items[row.index]
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if entry.slotMode == "auto" then
            GameTooltip:SetText("Auto slot")
            GameTooltip:AddLine("Order chooses the winning trinkets. Auto keeps an equipped winner in its current slot when possible, then fills the other slot.", .8, .8, .8, true)
        else
            GameTooltip:SetText("Pinned to Slot " .. (entry.slot - 12))
            GameTooltip:AddLine("This trinket prefers the selected slot. Change to Auto to let Trink place it.", .8, .8, .8, true)
        end
        if row.plannedSlot then
            GameTooltip:AddLine("Currently planned for Slot " .. (row.plannedSlot - 12) .. ".", 1, .82, 0, true)
        elseif not row.available then
            GameTooltip:AddLine("Not carried, so this rule is inactive.", .8, .65, .45, true)
        end
        GameTooltip:Show()
    end)
    row.slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.up = ReorderArrow(row, 652, -1, function()
        local indices = VisibleIndices()
        if row.displayIndex > 1 then Trink:MoveRule(row.index, indices[row.displayIndex - 1]) end
    end)
    row.down = ReorderArrow(row, 677, 1, function()
        local indices = VisibleIndices()
        if row.displayIndex < #indices then Trink:MoveRule(row.index, indices[row.displayIndex + 1]) end
    end)
    row.remove = Button(row, "X", 22, 24, 702, -8, function()
        if InCombatLockdown() then return end
        table.remove(Trink.db.items, row.index)
        Trink:BalanceRuleSlots()
        Trink:RefreshPanel(); Trink:Schedule(0)
    end)
    LayoutRow(row)
    rows[index] = row
    return row
end

local function LayoutPanel()
    local width = panel:GetWidth()
    panel.banner:SetWidth(width - 8)
    local cardWidth = (width - 60) / 2
    for slot, preview in pairs(defaultPreviews) do
        preview:SetWidth(cardWidth)
        preview:ClearAllPoints()
        preview:SetPoint("TOPLEFT", panel, "TOPLEFT", slot == 13 and 24 or 36 + cardWidth, -100 - HEADER_SHIFT)
        local label = defaultLabels[slot]
        if label then
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", panel, "TOPLEFT", slot == 13 and 24 or 36 + cardWidth, -84 - HEADER_SHIFT)
        end
    end
    defaultDivider:SetWidth(width - 90)
    overrideDivider:SetWidth(width - 90)
    PositionSectionDivider(defaultDivider, 24, -65 - HEADER_SHIFT)
    Trink:RefreshPanel()
end

local function UpdateDropHint(itemCount, viewportHeight)
    local blankTop = math.max(0, itemCount * ROW_STEP - (scroll:GetVerticalScroll() or 0))
    local blankHeight = viewportHeight - blankTop
    emptyLabel:SetShown(blankHeight >= 30 and (listView == "enabled" or itemCount == 0))
    if blankHeight >= 30 then
        emptyLabel:ClearAllPoints()
        emptyLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -itemCount * ROW_STEP)
        emptyLabel:SetSize(content:GetWidth(), blankHeight)
    end
end

local function LayoutLowerSection(itemCount)
    local saved = 175 - (panel.defaultHeight or 175)
    local function move(region, x, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y + saved)
    end
    move(overrideHeading, 24, -298 - HEADER_SHIFT)
    move(overrideTabs.enabled, 270, -294 - HEADER_SHIFT)
    move(overrideTabs.disabled, 386, -294 - HEADER_SHIFT)
    PositionSectionDivider(overrideDivider, 24, -326 - HEADER_SHIFT + saved)
    overrideBlocker:ClearAllPoints()
    overrideBlocker:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -328 - HEADER_SHIFT + saved)
    overrideBlocker:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -20, 64)
    local top = -364 - HEADER_SHIFT + saved
    local viewportHeight = math.max(1, panel:GetHeight() + top - 70)
    local needsScroll = itemCount * ROW_STEP > viewportHeight + .5
    panel.listExtra = needsScroll and 0 or 27
    local delta = panel:GetWidth() - 820 + panel.listExtra
    local nameExtra = math.floor(delta / 2)
    for _, header in ipairs(headerLabels) do
        local extra = header.move == "name" and nameExtra or header.move == "full" and delta or 0
        local offset = listView == "disabled" and (header.x == 615 and -8
            or header.x == 677 and 16 or 0) or 0
        move(header.label, header.x + extra + offset, -340 - HEADER_SHIFT)
    end
    listBacking:ClearAllPoints()
    listBacking:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -359 - HEADER_SHIFT + saved)
    listBacking:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -23, 64)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 25, top)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", needsScroll and -55 or -28, 70)
    if scroll.ScrollBar then scroll.ScrollBar:SetShown(needsScroll) end
    content:SetWidth(panel:GetWidth() - 94 + panel.listExtra)
    content:SetHeight(math.max(viewportHeight, itemCount * ROW_STEP))
    panel.listViewportHeight = viewportHeight
    if not needsScroll then scroll:SetVerticalScroll(0) end
    UpdateDropHint(itemCount, viewportHeight)
    for _, row in ipairs(rows) do LayoutRow(row) end
end

local function ApplyWindowSize(width, height, anchor)
    local scale = panel:GetEffectiveScale()
    local maxWidth = (UIParent:GetWidth() - 20) / scale
    local maxHeight = (UIParent:GetHeight() - 20) / scale
    width = math.floor(math.max(math.min(820, maxWidth), math.min(maxWidth, tonumber(width) or 820)) + .5)
    height = math.floor(math.max(math.min(600, maxHeight), math.min(maxHeight, tonumber(height) or 720)) + .5)
    panel:SetSize(width, height)
    Trink.db.windowWidth, Trink.db.windowHeight = width, height
    if anchor then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", anchor.left / scale, anchor.top / scale)
        local point, _, relativePoint, x, y = panel:GetPoint()
        Trink.db.windowPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
    end
    LayoutPanel()
end

function Trink:RequestPanelClose()
    if InCombatLockdown() or not panel or not panel:IsShown() then return end
    if self.bankTransfer then ShowMessage("Wait for the bank transfer to finish."); return end
    if not self:OptionsDirty() then self:FinishOptions(false); return end
    if not savePrompt then
        local shield = CreateFrame("Frame", nil, panel)
        shield:SetAllPoints(panel)
        shield:SetFrameStrata("FULLSCREEN_DIALOG")
        shield:SetFrameLevel(panel:GetFrameLevel() + 60)
        shield:EnableMouse(true)
        shield:Hide()
        local prompt = CreateFrame("Frame", "TrinkSavePrompt", panel, "BasicFrameTemplateWithInset")
        prompt:SetSize(420, 150)
        prompt:SetPoint("CENTER", panel, "CENTER")
        prompt:SetFrameStrata("FULLSCREEN_DIALOG")
        prompt:SetFrameLevel(shield:GetFrameLevel() + 1)
        prompt:SetClampedToScreen(true)
        prompt.TitleText:SetText("Unsaved Trink settings")
        local help = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        help:SetPoint("TOPLEFT", prompt, "TOPLEFT", 20, -42)
        help:SetWidth(380)
        help:SetText("Save your changes before closing?")
        local function promptButton(label, x, action)
            local button = Button(prompt, label, 115, 26, x, -100, action)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", prompt, "BOTTOMLEFT", x, 18)
            return button
        end
        prompt.save = promptButton("Save", 20, function() self:FinishOptions(true) end)
        prompt.discard = promptButton("Don't save", 152, function() self:FinishOptions(false) end)
        prompt.cancel = promptButton("Cancel", 284, function() prompt:Hide() end)
        prompt.CloseButton:SetScript("OnClick", function() prompt:Hide() end)
        prompt:SetScript("OnShow", function() shield:Show() end)
        prompt:SetScript("OnHide", function() shield:Hide() end)
        prompt:Hide()
        self.savePrompt = prompt
        savePrompt = prompt
    end
    savePrompt:Show()
end

function Trink:HidePanelForCombat()
    if not panel or not panel:IsShown() then return end
    self.resumePanelAfterCombat = true
    self.resumeClosePromptAfterCombat = savePrompt and savePrompt:IsShown() or false
    if savePrompt then savePrompt:Hide() end
    panel:Hide()
    GameTooltip:Hide()
end

function Trink:RestorePanelAfterCombat()
    if InCombatLockdown() or not self.resumePanelAfterCombat then return end
    local prompt = self.resumeClosePromptAfterCombat
    self.resumePanelAfterCombat = nil
    self.resumeClosePromptAfterCombat = nil
    if panel then panel:Show() end
    if prompt then self:RequestPanelClose() end
end

function Trink:RefreshPanel()
    if not panel or not panel:IsShown() or not self.db then return end
    autoToggle:SetChecked(self.db.enabled)
    PaintAutoSwitch(autoToggle, self.db.enabled)
    local tableActive = self.db.enabled or listView == "disabled"
    local sectionAlpha = tableActive and 1 or .4
    overrideHeading:SetAlpha(sectionAlpha)
    overrideDivider:SetAlpha(sectionAlpha)
    for _, header in ipairs(headerLabels) do header.label:SetAlpha(sectionAlpha) end
    listBacking:SetAlpha(sectionAlpha)
    scroll:SetAlpha(sectionAlpha)
    overrideBlocker:SetShown(not tableActive)
    panel.portrait:SetTexture(self.db.defaults[13]
        and (C_Item.GetItemIconByID(self.db.defaults[13]) or GENERIC_TRINKET_ICON)
        or GENERIC_TRINKET_ICON)
    local naturalHeight = 0
    for _, slot in ipairs({ 13, 14 }) do
        local id = self.db.defaults[slot]
        defaultLabels[slot]:SetText("Slot " .. (slot - 12)
            .. (id and not self:ItemAvailable(id) and " - Not carried" or ""))
        naturalHeight = math.max(naturalHeight,
            RefreshDefaultPreview(defaultPreviews[slot], id))
    end
    local defaultHeight = math.max(110, math.min(175, math.ceil(naturalHeight + 24)))
    if panel.defaultHeight ~= defaultHeight then
        panel.defaultHeight = defaultHeight
        for _, slot in ipairs({ 13, 14 }) do
            local preview = defaultPreviews[slot]
            preview:SetHeight(defaultHeight)
            preview.scroll:SetHeight(defaultHeight - 20)
            RefreshDefaultPreview(preview, self.db.defaults[slot])
        end
    end
    local visible = VisibleIndices()
    local activeCount = 0
    for _, entry in ipairs(self.db.items) do
        if entry.enabled then activeCount = activeCount + 1 end
    end
    for view, button in pairs(overrideTabs) do
        local selected = view == listView
        button:SetText((view == "enabled" and "Enabled" or "Disabled") .. " ("
            .. (view == "enabled" and activeCount or #self.db.items - activeCount) .. ")")
        button.selected:SetShown(selected)
        button:SetEnabled(not selected)
        button.label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
    end
    for _, header in ipairs(headerLabels) do
        if header.x == 615 then header.label:SetText(listView == "enabled" and "Slot" or "Location")
        elseif header.x == 677 then header.label:SetText(listView == "enabled" and "Order" or "Auto-store") end
    end
    emptyLabel:SetText(listView == "enabled" and "Drag and drop a trinket to add."
        or "No disabled trinkets.")
    LayoutLowerSection(#visible)
    local planned = self.CurrentRulePlan and self:CurrentRulePlan() or {}
    local seen = {}
    local primary = self.RuleGroupPrimary and self:RuleGroupPrimary()
    for displayIndex, index in ipairs(visible) do
        local entry = self.db.items[index]
        local row = rows[displayIndex] or MakeRow(displayIndex)
        row.index, row.displayIndex = index, displayIndex
        local kind = RuleType(entry)
        local group = self:RuleGroupKey(entry)
        local slotKey = group and (group .. ":slot" .. entry.slot)
        row.available = self:ItemAvailable(entry.id)
        if primary then
            row.backup = entry.enabled and row.available and group
                and primary[entry] ~= true or false
        else
            row.backup = entry.enabled and row.available and slotKey and seen[slotKey] == true or false
            if entry.enabled and row.available and slotKey then seen[slotKey] = true end
        end
        row:Show()
        row.item:SetAlpha(not row.available and .4 or not entry.enabled and .5 or row.backup and .65 or 1)
        row.number:SetText(displayIndex .. ".")
        row.icon:SetTexture(C_Item.GetItemIconByID(entry.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(C_Item.GetItemNameByID(entry.id) or ("Item #" .. entry.id))
        local badgeState = BuffRagBadgeState(entry)
        PaintBuffRagBadge(row.link, badgeState)
        local ridingBadge = RIDING_TRINKETS[entry.id] == true
        PaintRidingGearBadge(row.ride, entry.id, entry.enabled)
        row.ride:ClearAllPoints()
        row.ride:SetPoint("TOPLEFT", row.enabled, "TOPRIGHT", 4, -2)
        row.link:ClearAllPoints()
        row.link:SetPoint("TOPLEFT", row.enabled, "TOPRIGHT", ridingBadge and 24 or 4, -2)
        row.ride:SetAlpha(row.available and entry.enabled and 1 or .55)
        row.name:SetWidth(row.item:GetWidth() - 62)
        row.enabled:SetChecked(entry.enabled)
        row.enabled:SetEnabled(not InCombatLockdown()
            and not (self.bankTransfer and self.bankTransfer.entry == entry))
        row.plannedSlot = planned[13] == entry and 13 or planned[14] == entry and 14 or nil
        row.kind:SetText(kind == "biome" and "Biome" or kind == "instance" and "Dungeon/raid"
            or kind == "zone" and "Zone"
            or kind == "argentdawn" and "Argent Dawn"
            or kind == "places" and "Places"
            or kind == "cleanse" and "Cleanse"
            or kind == "movement" and "Movement"
            or kind == "water" and "Water" or kind == "mounted" and "Mounted" or "Choose type")
        row.slot:SetText(entry.slotMode == "auto" and "Auto" or "Slot " .. (entry.slot - 12))
        row.condition:SetText(entry.recoverOnBankOpen and self:ItemLocation(entry.id) == "In bank"
                and "In bank - pickup queued" or ConditionSummary(entry))
        row.bankLocation:SetText(self:ItemLocation(entry.id))
        row.bankLocation:SetShown(listView == "disabled")
        row.bankStore:SetShown(listView == "disabled")
        row.autoBank:SetShown(listView == "disabled")
        row.autoBank:SetChecked(entry.autoStoreInBank ~= false)
        row.autoBank:SetEnabled(not InCombatLockdown()
            and not (self.bankTransfer and self.bankTransfer.entry == entry))
        row.argentDawn:SetShown(true)
        row.slot:SetShown(listView == "enabled")
        row.up:SetShown(listView == "enabled")
        row.down:SetShown(listView == "enabled")
        if listView == "disabled" then
            row.bankStore:SetEnabled(self:BankOpen() and not self.bankTransfer
                and self:ItemLocation(entry.id) == "In bags"
                and not InCombatLockdown())
        end
        row.kind:SetEnabled(true)
    end
    for index = #visible + 1, #rows do rows[index]:Hide() end
    self:UpdateSaveButton()
    if self.RefreshItemBadges then self:RefreshItemBadges() end
end

local function HeadingTooltip(parent, heading, title, description)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetAllPoints(heading)
    hit:SetFrameLevel(parent:GetFrameLevel() + 2)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(description, .8, .8, .8, true)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return hit
end

function Trink:CreatePanel()
    if panel then return end
    panel = CreateFrame("Frame", "TrinkOptions", UIParent, "BasicFrameTemplateWithInset")
    panel.rows = rows
    panel:SetSize(tonumber(self.db.windowWidth) or 820, tonumber(self.db.windowHeight) or 720)
    panel:SetScale(.9)
    local position = self.db.windowPosition
    if position and position.point then
        panel:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        panel:SetPoint("CENTER")
    end
    panel:SetClampedToScreen(true)
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:Hide()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata(addonName, "Version")
        or GetAddOnMetadata and GetAddOnMetadata(addonName, "Version") or "0.2.49"
    panel.TitleText:SetText("Trink v" .. version)
    -- Match Buff Rag's fully opaque options backing.
    local backing = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    backing:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -1)
    backing:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 2)
    backing:SetColorTexture(.04, .04, .04, 1)
    local banner = panel:CreateTexture(nil, "ARTWORK")
    banner:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -28)
    banner:SetSize(panel:GetWidth() - 8, 72)
    banner:SetColorTexture(.16, .16, .16, .95)
    panel.banner = banner
    local wordmark = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    wordmark:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 40, "OUTLINE")
    wordmark:SetText("Trink")
    wordmark:SetTextColor(1, .82, 0)
    wordmark:SetPoint("CENTER", banner, "CENTER", 0, 9)
    wordmark:SetShadowColor(0, 0, 0, 1)
    wordmark:SetShadowOffset(2, -2)
    local credit = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credit:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    credit:SetText("By Zivany Dots")
    credit:SetPoint("TOP", wordmark, "BOTTOM", 0, -1)
    credit:SetJustifyH("CENTER")
    credit:SetShadowColor(0, 0, 0, 1)
    credit:SetShadowOffset(1, -1)
    panel.portrait = MakeHeaderPortrait(panel)
    local settingsButton = CreateFrame("Button", nil, panel)
    settingsButton:SetSize(24, 24)
    settingsButton:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -13, 7)
    local settingsIcon = settingsButton:CreateTexture(nil, "ARTWORK")
    settingsIcon:SetAllPoints()
    settingsIcon:SetAtlas("OptionsIcon-Brown")
    settingsIcon:SetAlpha(.8)
    settingsButton:SetScript("OnClick", function() Trink:ToggleBarSettings() end)
    settingsButton:SetScript("OnEnter", function(self)
        settingsIcon:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Trink button settings")
        GameTooltip:Show()
    end)
    settingsButton:SetScript("OnLeave", function()
        settingsIcon:SetAlpha(.8)
        GameTooltip:Hide()
    end)
    panel.settingsButton = settingsButton
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        Trink.db.windowPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
    end)
    panel:SetScript("OnHide", function(self)
        GameTooltip:Hide()
        if ruleEditor then ruleEditor:Hide() end
        self:StopMovingOrSizing()
        if self.StopResizing then self:StopResizing() end
        ClearRowDrag()
        ClearHoverPreview()
        if savePrompt then savePrompt:Hide() end
        if Trink.editingOptions and not Trink.resumePanelAfterCombat
            and not Trink.finishingOptions and not InCombatLockdown() then
            Trink:FinishOptions(false)
        end
    end)
    panel:SetScript("OnShow", function()
        if InCombatLockdown() then panel:Hide(); return end
        SetFeedback(message, "")
        Trink:BeginOptions()
        Trink:RefreshPanel()
    end)
    panel:SetScript("OnUpdate", function()
        if #hoverTargets == 0 then return end
        local pulse = .2 + .8 * ((math.sin(GetTime() * 8) + 1) / 2)
        for _, target in ipairs(hoverTargets) do
            target.glow:SetAlpha(target.winner and pulse or .45)
        end
    end)
    panel.CloseButton:SetScript("OnClick", function() Trink:RequestPanelClose() end)

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -47 - HEADER_SHIFT)
    heading:SetText("Default trinkets")
    panel.defaultHeadingHit = HeadingTooltip(panel, heading, "Default trinkets",
        "Set your default trinkets to equip when no conditions are met.")
    defaultDivider = SectionDivider(panel, 24, -65 - HEADER_SHIFT)
    for _, slot in ipairs({ 13, 14 }) do
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", panel, "TOPLEFT", slot == 13 and 24 or 416, -84 - HEADER_SHIFT)
        label:SetText("Slot " .. (slot - 12))
        defaultLabels[slot] = label
        local preview = MakeDefaultPreview(panel, slot)
        defaultPreviews[slot] = preview
        defaultButtons[slot] = preview.emptyButton
        local dropTarget = CreateFrame("Frame", nil, panel)
        dropTarget:SetAllPoints(preview)
        dropTarget:SetFrameLevel(panel:GetFrameLevel() + 40)
        dropTarget:EnableMouse(false)
        dropTarget:SetScript("OnReceiveDrag", function() SetDefaultFromCursor(slot) end)
        dropTarget:SetScript("OnMouseUp", function() SetDefaultFromCursor(slot) end)
        dropTarget:SetScript("OnUpdate", function(self)
            local kind = GetCursorInfo()
            local enabled = kind == "item" and not InCombatLockdown()
            if self.dropEnabled ~= enabled then
                self.dropEnabled = enabled
                self:EnableMouse(enabled)
            end
        end)
        defaultDropTargets[slot] = dropTarget
    end
    message = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    message:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 50)
    message:SetWidth(720)
    message:SetJustifyH("LEFT")
    message:SetTextColor(1, .6, .42)
    AttachFeedbackFade(message, panel)
    panel.message = message

    overrideHeading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    overrideHeading:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -298 - HEADER_SHIFT)
    overrideHeading:SetText("Conditional trinket overrides")
    panel.overrideHeadingHit = HeadingTooltip(panel, overrideHeading, "Conditional trinket overrides",
        "Add additional trinkets and set their conditions for equipping. Dimmed items are backups and higher order takes priority.")
    overrideDivider = SectionDivider(panel, 24, -326 - HEADER_SHIFT)
    panel.overrideDivider = overrideDivider
    for _, tab in ipairs({ { "enabled", "Enabled", 270 }, { "disabled", "Disabled", 386 } }) do
        local view = tab[1]
        local button = OptionsTab(panel, tab[2], 108, 22, tab[3], -294 - HEADER_SHIFT, function()
            if InCombatLockdown() then return end
            listView = view
            scroll:SetVerticalScroll(0)
            Trink:RefreshPanel()
        end)
        overrideTabs[view] = button
    end
    panel.overrideTabs = overrideTabs
    local function makeAutoToggle()
    local toggle = CreateFrame("CheckButton", nil, panel)
    toggle:SetSize(56, 22)
    toggle:SetFrameLevel(panel:GetFrameLevel() + 10)
    local function capsule(layer, height, centerWidth, r, g, b)
        local parts = {}
        local center = toggle:CreateTexture(nil, layer)
        center:SetSize(centerWidth, height)
        center:SetPoint("CENTER")
        center:SetColorTexture(r, g, b, 1)
        parts[#parts + 1] = center
        for _, x in ipairs({ -centerWidth / 2, centerWidth / 2 }) do
            local cap = RoundTexture(toggle, layer, height)
            cap:SetPoint("CENTER", toggle, "CENTER", x, 0)
            cap:SetColorTexture(r, g, b, 1)
            parts[#parts + 1] = cap
        end
        return parts
    end
    capsule("BORDER", 22, 34, .04, .04, .04)
    toggle.fill = capsule("ARTWORK", 20, 34, .55, .055, .035)
    toggle.thumbBorder = RoundTexture(toggle, "OVERLAY", 20)
    toggle.thumbBorder:SetColorTexture(.08, .08, .08, 1)
    toggle.thumb = RoundTexture(toggle, "OVERLAY", 18)
    toggle.thumb:SetColorTexture(.96, .94, .87, 1)
    toggle.stateLabel = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    toggle.stateLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    toggle.stateLabel:SetTextColor(1, .88, .4)
    return toggle
    end
    autoToggle = makeAutoToggle()
    autoToggle:SetPoint("RIGHT", overrideDivider, "RIGHT", 42, 5)
    autoToggle:SetScript("OnClick", function(self)
        if InCombatLockdown() then
            self:SetChecked(Trink.db.enabled)
            PaintAutoSwitch(autoToggle, Trink.db.enabled)
            return
        end
        SlashCmdList.TRINK(self:GetChecked() and "on" or "off")
    end)
    autoToggle:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Automatic trinket swaps")
        GameTooltip:AddLine("Turn conditional trinket overrides on or off.", .8, .8, .8, true)
        GameTooltip:Show()
    end)
    autoToggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.autoToggle = autoToggle
    local headers = {
        { "#", 30 }, { "Trinket", 87 }, { "Enabled", 187, "name" }, { "Rule", 254, "name" },
        { "Location / Activity", 360, "name" },
        { "Slot", 615, "full" }, { "Order", 677, "full" },
    }
    for _, header in ipairs(headers) do
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", panel, "TOPLEFT", header[2], -340 - HEADER_SHIFT)
        label:SetText(header[1])
        headerLabels[#headerLabels + 1] = { label = label, x = header[2], move = header[3] }
    end

    listBacking = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    listBacking:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -359 - HEADER_SHIFT)
    listBacking:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -23, 64)
    listBacking:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    listBacking:SetBackdropColor(.065, .065, .065, 1)
    listBacking:SetBackdropBorderColor(.27, .24, .19, 1)

    scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 25, -364 - HEADER_SHIFT)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -55, 70)
    scroll.scrollBarHideable = true
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(726, 1)
    scroll:SetScrollChild(content)
    emptyLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    emptyLabel:SetText("Drag and drop a trinket to add.")
    emptyLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 14, "")
    emptyLabel:SetJustifyH("CENTER")
    emptyLabel:SetJustifyV("MIDDLE")
    scroll:HookScript("OnVerticalScroll", function()
        UpdateDropHint(#VisibleIndices(), panel.listViewportHeight or scroll:GetHeight())
    end)
    scroll:HookScript("OnSizeChanged", function()
        UpdateDropHint(#VisibleIndices(), panel.listViewportHeight or scroll:GetHeight())
    end)

    local dropTarget = CreateFrame("Frame", nil, panel)
    dropTarget:SetAllPoints(scroll)
    dropTarget:SetFrameLevel(scroll:GetFrameLevel() + 20)
    dropTarget:EnableMouse(false)
    dropTarget:SetScript("OnReceiveDrag", AddFromCursor)
    dropTarget:SetScript("OnMouseDown", AddFromCursor)
    dropTarget:SetScript("OnUpdate", function(self)
        local kind = GetCursorInfo()
        local enabled = kind == "item" and Trink.db.enabled and not InCombatLockdown()
        if self.dropEnabled ~= enabled then
            self.dropEnabled = enabled
            self:EnableMouse(enabled)
        end
    end)
    overrideBlocker = CreateFrame("Frame", nil, panel)
    overrideBlocker:SetFrameLevel(dropTarget:GetFrameLevel() + 30)
    autoToggle:SetFrameLevel(overrideBlocker:GetFrameLevel() + 1)
    overrideBlocker:EnableMouse(true)
    overrideBlocker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Conditional overrides are off")
        GameTooltip:AddLine("Turn on the switch above to edit the table.", .8, .8, .8, true)
        GameTooltip:Show()
    end)
    overrideBlocker:SetScript("OnLeave", function() GameTooltip:Hide() end)
    overrideBlocker:Hide()
    panel.overrideBlocker = overrideBlocker

    local where = Button(panel, "Where am I?", 110, 27, 24, -685, function() Trink:Status() end)
    where:ClearAllPoints()
    where:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 20)
    saveButton = Button(panel, "Save", 150, 27, 630, -685, function() Trink:SaveOptions() end)
    saveButton:ClearAllPoints()
    saveButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 20)
    panel.saveButton = saveButton
    local grip = CreateFrame("Button", nil, panel)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, 1)
    local artwork = grip:CreateTexture(nil, "OVERLAY")
    artwork:SetAllPoints()
    artwork:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Drag to resize Trink")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function panel:StopResizing()
        self.resizeStart = nil
        grip:SetScript("OnUpdate", nil)
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or InCombatLockdown() then return end
        local x, y = GetCursorPosition()
        local scale = panel:GetEffectiveScale()
        panel.resizeStart = {
            x = x, y = y, width = panel:GetWidth(), height = panel:GetHeight(), scale = scale,
            left = panel:GetLeft() * scale, top = panel:GetTop() * scale,
        }
        grip:SetScript("OnUpdate", function()
            if InCombatLockdown() or not panel:IsShown()
                or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then
                panel:StopResizing()
                return
            end
            local start = panel.resizeStart
            local cursorX, cursorY = GetCursorPosition()
            ApplyWindowSize(start.width + (cursorX - start.x) / start.scale,
                start.height + (start.y - cursorY) / start.scale, start)
        end)
    end)
    grip:SetScript("OnMouseUp", function() panel:StopResizing() end)
    ApplyWindowSize(panel:GetWidth(), panel:GetHeight())
    panel:Hide()
end

function Trink:TogglePanel()
    if InCombatLockdown() then return end
    self:CreatePanel()
    if panel:IsShown() then self:RequestPanelClose() else panel:Show() end
end
