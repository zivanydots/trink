local addonName, Trink = ...

-- Preserve the older clients' cycling order and compact editor labels.
local TYPE_CHOICES = {
    { value = "biome", label = "Biome", description = "In a specific biome" },
    { value = "dungeon", label = "Dungeon", description = "In a dungeon" },
    { value = "raid", label = "Raid", description = "In a raid" },
    { value = "pvp", label = "PvP", description = "PvP" },
    { value = "zone", label = "Zone", description = "In a specific zone" },
    { value = "argentdawn", label = "Argent Dawn", description = "In Argent Dawn areas" },
    { value = "places", label = "Specific places", description = "In a custom list of locations" },
    { value = "water", label = "While swimming", description = "While swimming" },
    { value = "cleanse", label = "Cleanse", description = "When a debuff can be removed" },
    { value = "movement", label = "Movement", description = "While running" },
    { value = "mounted", label = "Mounted", description = "While mounted" },
    { value = "target", label = "Target", description = "Targeting a creature type" },
    { value = "off", label = "Manual", description = "Manual" },
}
local TYPE_GROUPS = {
    { title = "Location", "biome", "zone", "dungeon", "raid", "argentdawn", "places" },
    { title = "Activity", "mounted", "movement", "water" },
    { title = "Combat", "target", "pvp", "cleanse" },
    { title = "Other", "off" },
}
local TYPE_LABELS = {}
for _, choice in ipairs(TYPE_CHOICES) do TYPE_LABELS[choice.value] = choice.description end
TYPE_LABELS.target = "Targeting a creature"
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
-- Both pickers and raid autocomplete use only raids open in WoW Forever.
local RAID_NAMES = {
    "Barrow Deeps", "Hyjal Summit", "Onyxia's Lair",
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
    Trink.ALL_BATTLEGROUNDS, "Alterac Valley", "Arathi Basin", "Darkspear Islands", "Warsong Gulch",
}
-- Older dropdowns saved names without categories. Recognise retired raids
-- without offering them in a new rule.
local INSTANCE_CATEGORIES = {
    ["molten core"] = "raid", ["blackwing lair"] = "raid", ["zul'gurub"] = "raid",
    ["ruins of ahn'qiraj"] = "raid", ["ahn'qiraj"] = "raid",
    ["naxxramas"] = "raid", ["scarlet enclave"] = "raid",
}
for _, category in ipairs({ "raid", "dungeon", "battleground" }) do
    local names = category == "raid" and RAID_NAMES
        or category == "dungeon" and DUNGEON_NAMES or BATTLEGROUND_NAMES
    for _, name in ipairs(names) do
        PLACE_CHOICES[category][#PLACE_CHOICES[category] + 1] = { value = name, label = name }
        INSTANCE_CATEGORIES[Trink.InstanceKey(name)] = category
    end
end
local function InstanceCategory(entry)
    local category = entry.instanceCategory
    if category == "dungeon" or category == "raid" or category == "battleground" then return category end
    return INSTANCE_CATEGORIES[Trink.InstanceKey(entry.instanceName)]
end
local ZONE_NAMES = {
    "Alterac Mountains", "Arathi Highlands", "Ashenvale", "Azshara",
    "Badlands", "Blasted Lands", "Burning Steppes", "Darkshore",
    "Darnassus", "Deadwind Pass", "Desolace", "Dun Morogh", "Durotar",
    "Duskwood", "Dustwallow Marsh", "Eastern Plaguelands",
    "Elwynn Forest", "Felwood", "Feralas", "Gates of Ahn'Qiraj", "Hillsbrad Foothills",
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
local PLACE_TABS = { "zone", "dungeon", "raid", "battleground" }
local PLACE_LABELS = { zone = "Zone", dungeon = "Dungeon", raid = "Raid", battleground = "Battleground" }
local PLACE_TYPES = { none = "zone", party = "dungeon", raid = "raid", pvp = "battleground" }
local SUMMARY_ORDER = { "raid", "dungeon", "battleground", "zone" }
local EXTRA_LABELS = { raid = "Raids", dungeon = "Dungeons",
    battleground = "Battlegrounds", zone = "Zones" }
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
local MIN_WINDOW_WIDTH = 766
local BASE_ROW_WIDTH = MIN_WINDOW_WIDTH - 94
local ROW_HEIGHT, ROW_STEP = 40, 42
local DROP_HINT_HEIGHT = 30
local TABS_TOP = 108
local GENERIC_TRINKET_ICON = "Interface\\Icons\\INV_Jewelry_Trinket_01"
local scanTooltip
local SetDefaultFromCursor, ShowMessage, FinishRowDrag, dragSource

local function RestrictedBar(bar)
    if not bar then return false end
    if issecretvalue(bar.currValue) or (bar.GetValue and issecretvalue(bar:GetValue())) then return true end
    if bar.GetMinMaxValues then
        local low, high = bar:GetMinMaxValues()
        return issecretvalue(low) or issecretvalue(high)
    end
    return false
end

-- Showing or hiding the paper doll can make Blizzard's status bars compare
-- restricted numbers in an addon call. Leave the sheet alone in that state.
local function BagsOnly()
    local taxi = UnitOnTaxi and UnitOnTaxi("player")
    if (issecretvalue and issecretvalue(taxi)) or taxi then return true end
    if not issecretvalue then return false end
    return (UnitHealth and issecretvalue(UnitHealth("player")))
        or (UnitHealthMax and issecretvalue(UnitHealthMax("player")))
        or (UnitPower and issecretvalue(UnitPower("player")))
        or (UnitPowerMax and issecretvalue(UnitPowerMax("player")))
        or RestrictedBar(PlayerFrameHealthBar or (PlayerFrame and PlayerFrame.healthbar))
        or RestrictedBar(PlayerFrameManaBar or (PlayerFrame and PlayerFrame.manabar))
end

local function OpenCharacterAndBags()
    if InCombatLockdown() then return end
    if BagsOnly() then
        if ToggleAllBags then ToggleAllBags()
        elseif IsBagOpen and IsBagOpen(0) and CloseAllBags then CloseAllBags()
        elseif OpenAllBags then OpenAllBags() end
        ShowMessage("Bags only for now. Use your character key to toggle the character sheet.")
        return
    end
    if CharacterFrame and CharacterFrame:IsShown() then
        if HideUIPanel then HideUIPanel(CharacterFrame)
        elseif ToggleCharacter then ToggleCharacter("PaperDollFrame") end
        if CloseAllBags then CloseAllBags() end
    else
        if ToggleCharacter then ToggleCharacter("PaperDollFrame") end
        if OpenAllBags then OpenAllBags() end
    end
end

local function TooltipAction(text, separate)
    if separate then GameTooltip:AddLine(" ", 1, 1, 1) end
    GameTooltip:AddLine(text, 1, 1, 1, true)
end

local function HideOwnedTooltip(owner)
    if GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
end

local function AddActionHint(widget, title, action)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or self:GetText(), 1, .82, 0)
        TooltipAction(type(action) == "function" and action(self) or action)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", HideOwnedTooltip)
    widget:HookScript("OnHide", HideOwnedTooltip)
end
Trink.AddActionHint = AddActionHint

-- Let scrollable children handle the wheel first. The window catches the
-- remaining input so scrolling over a gap cannot trigger a WoW binding.
function Trink:CaptureOptionsWheel(window)
    window:EnableMouseWheel(true)
    if not window:GetScript("OnMouseWheel") then
        window:SetScript("OnMouseWheel", function() end)
    end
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
    if not TrinkDB or not Trink:AutoTrinketsEnabled(TrinkDB) then return false end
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
    if not Trink:AutoTrinketsEnabled() then return "auto-off" end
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
    local state = BuffRagBadgeState(entry, defaultSlot)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(state == "active" and "Enabled in Buff Rag" or "Buff Rag link inactive", 1, .82, 0)
    if info.label then GameTooltip:AddLine(info.label, 1, 1, 1, true) end
    if state == "active" then
        GameTooltip:AddLine("Available on Buff Rag's self frame when equipped.", 1, 1, 1, true)
    else
        TooltipAction(state == "missing" and "Install Buff Rag to enable this integration."
            or state == "incompatible" and "Update Buff Rag to enable this integration."
            or state == "disabled" and "Enable Buff Rag to use this feature."
            or state == "row-off" and "Enable this trinket and save to activate this link."
            or state == "auto-off" and (Trink.db.enabled and "Turn on Auto-equip trinkets and save."
                or "Resume auto-equip to activate this link.")
            or state == "not-carried" and "Equip this trinket or keep it in your bags."
            or "Save your Trink changes to activate this link.")
    end
    GameTooltip:Show()
end

local function ShowLinkedItems(owner)
    local gear = owner.gear
    if not gear or dragSource then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(owner.heading, 1, .82, 0)
    local summary = gear.hint
    if not summary then
        if gear.state == "ready" then
            local count = 0
            for _, item in ipairs(gear) do
                if item.active then count = count + 1 end
            end
            local subject = owner.gearLink and "this gear" or count == 1 and "this trinket" or "these trinkets"
            if count < #gear then
                subject = count == 1 and "the highlighted item" or "the highlighted items"
            end
            summary = "Trink will equip " .. subject .. " with " .. gear.partner:gsub("|", "||") .. "."
        else
            summary = "Trink picks the fastest available combination."
        end
    end
    GameTooltip:AddLine(summary, 1, 1, 1, true)
    for _, item in ipairs(gear) do
        local icon = item.icon
        if issecretvalue and issecretvalue(icon) then icon = nil end
        local label = "|T" .. (icon or 134400) .. ":18:18|t " .. item.name:gsub("|", "||")
        if item.enchant then label = label .. " (" .. item.enchant .. ")" end
        if item.active then
            GameTooltip:AddDoubleLine(label, item.status, 1, 1, 1, .47, .93, .46)
        else
            GameTooltip:AddDoubleLine(label, item.status, .65, .65, .65, .65, .65, .65)
        end
    end
    GameTooltip:Show()
end

local function SetLinkedItems(badge, info)
    badge.gear, badge.gearState = info, info and info.state
    if not info then badge:Hide(); return end
    local ready = info.state == "ready"
    badge.icon:SetDesaturated(not ready)
    badge.icon:SetAlpha(ready and 1 or .6)
    badge:Show()
    if GameTooltip:GetOwner() == badge and GameTooltip:IsShown() then ShowLinkedItems(badge) end
end

local function LinkedBadge(parent, kind)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(18, 18)
    badge:SetFrameLevel(parent:GetFrameLevel() + 2)
    badge:EnableMouse(true)
    badge.gearLink = kind == "gear"
    -- INV_Boots_02 and Spell_Shadow_UnstableAfllictions.
    local iconID = badge.gearLink and 132536 or 136229
    -- The tooltip header enlarges inline textures. 22 here matches the rule editor's 28-unit icon.
    badge.heading = "|T" .. iconID .. ":22:22|t  " .. (badge.gearLink and "Travel Gear" or "Travel trinkets")
    badge.SetLinkedItems = SetLinkedItems
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetTexture(iconID)
    badge.icon:SetSize(16, 16)
    badge.icon:SetPoint("CENTER", badge, "CENTER")
    badge.icon:SetTexCoord(.055, .945, .055, .945)
    badge:SetScript("OnEnter", ShowLinkedItems)
    badge:SetScript("OnLeave", HideOwnedTooltip)
    badge:SetScript("OnHide", HideOwnedTooltip)
    badge:Hide()
    return badge
end

local function PaintTravelGearBadge(badge, id, travel, rule)
    badge:SetLinkedItems(travel and Trink:TravelBadgeStatus(travel, id, rule) or nil)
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
    if entry.environment == "off" then return end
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
                for _, visibleRow in ipairs(rows) do
                    if visibleRow:IsShown() and Trink.db.items[visibleRow.index] == winner then
                        HighlightIcon(visibleRow, true)
                        break
                    end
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

local WHEN_ON_COOLDOWN = "When on cooldown"

local function CooldownApplies(id, entry)
    if entry then return Trink:SupportsCooldownSwap(entry) end
    return Trink:HasUseEffect(id)
end

local function CooldownEnabled(db, id, entry)
    if entry then return entry.swapOnCooldown == true end
    return db.defaultCooldowns[id] == true
end

-- Both the rule editor and the default slot menu use these item options.
-- A default has an item ID but no conditional rule entry.
local ITEM_OPTIONS = {
    {
        key = "showMovementSpeed",
        label = "Show movement speed",
        hint = "Show your speed as a percentage on this trinket's icon.",
        applies = function(id) return Trink:IsSpeedTrinket(id) end,
        checked = function(db, id) return not db.hiddenSpeedItems[id] end,
        set = function(db, id, value)
            db.hiddenSpeedItems[id] = not value or nil
            Trink:UpdateBarSpeed()
        end,
    },
    {
        key = "cooldownReplacement",
        label = WHEN_ON_COOLDOWN,
        hint = "Trink swaps only out of combat, after the effect ends and while enough cooldown remains.",
        applies = CooldownApplies,
        checked = CooldownEnabled,
        set = function(db, id, value, entry)
            if entry then
                entry.swapOnCooldown = value or nil
                entry.restoreDefault = nil
                if not value then entry.restoreDefault = false end
            else
                db.defaultCooldowns[id] = value or nil
                if db.defaultRules[id] then db.defaultRules[id].restoreDefault = nil end
            end
        end,
    },
}

local KEEP_EQUIPPED = "Keep equipped"
local function ReplacementName(id)
    if not id then return "Let Trink choose" end
    local name = C_Item.GetItemNameByID(id)
    if issecretvalue and issecretvalue(name) then name = nil end
    return name or ("Item #" .. id)
end

-- Build the list only on demand. A passive trinket is a valid choice too.
local function ReplacementChoices(db, id, other)
    local choices, seen = {}, { [id] = true }
    if other then seen[other] = true end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for index = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = C_Container.GetContainerItemID(bag, index)
            if not (issecretvalue and issecretvalue(item)) and item and not seen[item]
                and Trink:IsTrinket(item) and Trink:CanUseBagTrinket(bag, index, item) then
                seen[item] = true
                choices[#choices + 1] = { value = item, label = ReplacementName(item) }
            end
        end
    end
    table.sort(choices, function(a, b) return a.label < b.label end)
    local saved = db.cooldownReplacements[id]
    if saved and not seen[saved] then
        -- Keep the saved choice visible while it is worn or stored elsewhere.
        local suffix = Trink:ItemAvailable(saved) and " (equipped)"
            or Trink:UnboundTrinket(saved) and " (unbound)" or " (not carried)"
        table.insert(choices, 1, { value = saved, label = ReplacementName(saved) .. suffix })
    end
    for _, choice in ipairs(choices) do
        choice.label = Trink:TrinketMenuLabel(choice.value, choice.label, true)
    end
    return choices
end

local function SetReplacement(db, id, choice)
    db.cooldownReplacements[id] = choice
    if Trink.editingOptions then
        Trink:UpdateSaveButton()
        if ruleEditor and ruleEditor:IsShown() and ruleEditor.itemID == id then ruleEditor:Refresh() end
    else
        if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
        Trink:Schedule(0)
    end
end

local function DefaultChoice(entry, slot, compact)
    if not entry then return end
    local defaults = Trink.db.defaults
    slot = slot or (entry.slotMode ~= "auto" and entry.slot or nil)
    if slot and defaults[slot] then
        local id = defaults[slot]
        return "Re-equip " .. Trink:TrinketMenuLabel(id, ReplacementName(id))
    end
    if not slot and (defaults[13] or defaults[14]) then
        if compact then return "Re-equip my default" end
        local labels = {}
        for s = 13, 14 do
            local id = defaults[s]
            if id then labels[#labels + 1] = Trink:TrinketMenuLabel(id, ReplacementName(id)) end
        end
        return "Re-equip " .. table.concat(labels, " or ")
    end
    if Trink:RestoreSlotDefault(entry) then return "Re-equip my default" end
end

local function EligibleLabel(id)
    return id and Trink:TrinketMenuLabel(id, ReplacementName(id)) or "None."
end

local function CooldownLabel(id, entry)
    if Trink:RestoreSlotDefault(entry) then return DefaultChoice(entry, nil, true) end
    if not CooldownEnabled(Trink.db, id, entry) then return KEEP_EQUIPPED end
    local replacement = Trink.db.cooldownReplacements[id]
    return Trink:TrinketMenuLabel(replacement, ReplacementName(replacement))
end

-- The picker shows the setting. Only hovers need to check the live loadout.
local function CooldownSentence(id, entry)
    local db = Trink.db
    local restore = Trink:RestoreSlotDefault(entry)
    if not restore and not CooldownEnabled(db, id, entry) then return end
    local preferred = restore and "default" or db.cooldownReplacements[id]
    local backup, slot = Trink:PreviewCooldownChoice(id, entry, preferred)
    local swap = "When on cooldown, Trink will swap to "
    if backup then return swap .. EligibleLabel(backup) .. "." end
    if slot then return end
    -- An inactive rule has no live replacement to preview yet.
    if restore then
        if entry.slotMode == "auto" then return "On cooldown, Trink will re-equip the slot's default if available." end
        preferred = db.defaults[entry.slot]
    end
    if preferred then return swap .. EligibleLabel(preferred) .. " if available." end
    if not restore then return "On cooldown, Trink will look for a matching trinket." end
end

local function AddCooldownHint(id, entry)
    if (entry and entry.environment == "off") or not CooldownApplies(id, entry) then return end
    local text = CooldownSentence(id, entry)
    if not text then return end
    GameTooltip:AddLine(text, 1, 1, 1, true)
    return true
end

local function DefaultChoiceHint(tooltip, entry)
    tooltip:AddLine("Once out of combat and the effect has ended, use this slot's default.", 1, 1, 1, true)
    for slot = 13, 14 do
        if entry.slotMode == "auto" or slot == entry.slot then
            local id = Trink.db.defaults[slot]
            tooltip:AddLine("Slot " .. (slot - 12) .. "   " .. (id and Trink:TrinketMenuLabel(id, ReplacementName(id))
                or "No default. Keep equipped."), 1, 1, 1, true)
        end
    end
end

local function ReplacementMenu(menu, db, id, other, canEdit, setting, entry, slot)
    local choices = ReplacementChoices(db, id, other)
    local default = DefaultChoice(entry, slot)
    local count = #choices + (setting and 2 or 1) + (default and 1 or 0)
    if count > 12 and menu.SetScrollMode then menu:SetScrollMode(12 * 22) end
    -- Both configuration menus opt in directly. The bar shortcut changes
    -- only the replacement for an already enabled rule or default.
    if setting then
        menu:CreateRadio(KEEP_EQUIPPED, function()
            return not setting.checked(db, id, entry) and not Trink:RestoreSlotDefault(entry)
        end, function()
            if not canEdit() then return end
            setting.set(db, id, false, entry)
            SetReplacement(db, id, nil)
        end)
    end
    if default then
        local option = menu:CreateRadio(default, function() return Trink:RestoreSlotDefault(entry) end, function()
            if not canEdit() then return end
            entry.swapOnCooldown, entry.restoreDefault = nil, true
            SetReplacement(db, id, nil)
        end)
        if option and option.SetTooltip then
            option:SetTooltip(function(tooltip) DefaultChoiceHint(tooltip, entry) end)
        end
    end
    local function AddChoice(choice)
        local option = menu:CreateRadio(choice.label, function()
            return not Trink:RestoreSlotDefault(entry) and (not setting or setting.checked(db, id, entry))
                and db.cooldownReplacements[id] == choice.value
        end, function()
            if not canEdit() then return end
            if setting then setting.set(db, id, true, entry)
            elseif entry then entry.swapOnCooldown, entry.restoreDefault = true, nil end
            SetReplacement(db, id, choice.value)
        end)
        if choice.value then
            Trink:SetTrinketMenuTooltip(option, choice.value)
        elseif option and option.SetTooltip then
            option:SetTooltip(function(tooltip)
                tooltip:AddLine("Trink checks matching rules first, then your slot's default.", 1, 1, 1, true)
                tooltip:AddLine("Swaps wait for combat and the active effect to end.", 1, 1, 1, true)
                local backup = canEdit() and Trink:PreviewCooldownChoice(id, entry)
                tooltip:AddLine("Currently eligible", 1, .82, 0)
                tooltip:AddLine(EligibleLabel(backup), 1, 1, 1)
            end)
        end
    end
    AddChoice({ label = ReplacementName(nil) })
    if #choices > 0 then
        menu:CreateTitle("Swap to...")
        for _, choice in ipairs(choices) do AddChoice(choice) end
    end
end

-- While a backup is worn, edit the original trinket's choice for this slot.
local function BarCooldownSource(slot)
    local db = Trink.db
    if not db or not Trink:AutoTrinketsEnabled(db) or not db.cooldownReplacements or Trink:OnUsePick(slot)
        or (db.suspend and db.suspend[slot]) then return end
    local id = GetInventoryItemID("player", slot)
    if (issecretvalue and issecretvalue(id)) or not id then return end
    local held = Trink.cooldownSwaps and Trink.cooldownSwaps[slot]
    if held and held.backup == id then id = held.id end
    if db.defaults[slot] == id and db.defaultCooldowns[id] and Trink:HasUseEffect(id) then
        return id, db.defaults[27 - slot]
    end
    for _, entry in ipairs(db.items) do
        if entry.id == id and entry.enabled and entry.environment ~= "off"
            and (entry.swapOnCooldown or Trink:RestoreSlotDefault(entry))
            and Trink:SupportsCooldownSwap(entry) then
            return id, nil, entry
        end
    end
end

function Trink:AddBarCooldownMenu(root, slot)
    local id, other, entry = BarCooldownSource(slot)
    if not id then return end
    local db = self.db
    if root.CreateDivider then root:CreateDivider() end
    root:CreateTitle(ReplacementName(id))
    ReplacementMenu(root:CreateButton(WHEN_ON_COOLDOWN), db, id, other, function()
        if InCombatLockdown() or self.db ~= db then return false end
        local current, _, source = BarCooldownSource(slot)
        return current == id and source == entry
    end, nil, entry, slot)
end

local function OpenDefaultMenu(preview)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local draft, slot, id = Trink.db, preview.slot, preview.itemID
    -- Menu callbacks can outlive the draft or the item they were opened for.
    local function canEdit()
        return not InCombatLockdown() and Trink.editingOptions and panel:IsShown()
            and Trink.db == draft and preview.itemID == id and draft.defaults[slot] == id
    end
    if not id or not canEdit() then return end
    ClearHoverPreview()
    HideOwnedTooltip(preview)
    local name = C_Item.GetItemNameByID(id)
    if issecretvalue and issecretvalue(name) then name = nil end
    MenuUtil.CreateContextMenu(preview, function(_, root)
        root:CreateTitle(name or ("Slot " .. (slot - 12)))
        local hasOptions = false
        for _, setting in ipairs(ITEM_OPTIONS) do
            local applies = setting.applies(id)
            if applies and setting.key == "cooldownReplacement" then
                ReplacementMenu(root:CreateButton(setting.label), draft, id, draft.defaults[27 - slot], canEdit, setting)
                hasOptions = true
            elseif applies then
                local function checked() return setting.checked(draft, id) end
                local option = root:CreateCheckbox(setting.label, checked, function()
                    if not canEdit() then return end
                    setting.set(draft, id, not checked())
                    Trink:UpdateSaveButton()
                end)
                if option and option.SetTooltip then
                    option:SetTooltip(function(tooltip)
                        tooltip:AddLine(setting.defaultHint or setting.hint, 1, 1, 1, true)
                    end)
                end
                hasOptions = true
            end
        end
        if hasOptions and root.CreateDivider then root:CreateDivider() end
        root:CreateButton("Clear slot", function()
            if canEdit() then Trink:SetDefault(slot, nil) end
        end)
    end)
end

local function MakeDropOutline(target)
    local outline = CreateFrame("Frame", nil, target)
    outline:SetAllPoints(target)
    outline:SetFrameLevel(target:GetFrameLevel() + 8)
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
    target.dropOutline = outline
end

local function BindButton(parent, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(128, 16)
    button:RegisterForClicks("LeftButtonUp")
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetAllPoints(button)
    label:SetJustifyH("LEFT")
    label:SetText("Equip once to bind")
    local function reset() label:SetTextColor(.45, .8, 1) end
    reset()
    button:SetScript("OnEnter", function() label:SetTextColor(1, .82, 0) end)
    button:SetScript("OnLeave", reset)
    button:SetScript("OnHide", reset)
    AddActionHint(button, "Equip once to bind",
        "Click to equip this item. Confirm the bind in WoW and Trink will put your original item back on.")
    button:SetScript("OnClick", function(self)
        if not self:IsShown() or dragSource or GetCursorInfo() then return end
        HideOwnedTooltip(self)
        onClick(self)
    end)
    button:Hide()
    return button
end

local function BindTrinket(id, slot)
    local item = id and Trink:UnboundTrinket(id)
    if not item then
        Trink:RefreshPanel()
        return
    end
    local _, reason = Trink:BindOnce(item, slot)
    ShowMessage(reason)
end

local function MakeDefaultPreview(parent, slot)
    local preview = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    preview.slot = slot
    preview:SetHeight(175)
    preview:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    preview:SetBackdropColor(.05, .05, .09, .98)
    preview:SetBackdropBorderColor(.55, .55, .6, 1)
    preview.bindButton = BindButton(preview, function() BindTrinket(preview.itemID, slot) end)
    preview.bindButton:SetPoint("BOTTOMLEFT", preview, "TOPLEFT", 52, 1)
    preview:EnableMouse(true)
    preview:SetScript("OnEnter", function(self)
        if dragSource or not self.itemID then return end
        PreviewDefaultPair(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Slot " .. (slot - 12) .. " default", 1, .82, 0)
        local hasSwap = AddCooldownHint(self.itemID)
        TooltipAction(BagsOnly() and "Left-click to toggle bags only."
            or "Left-click to toggle character sheet and bags.", hasSwap)
        TooltipAction("Right-click for trinket options.")
        TooltipAction("Drag to Active Trinkets or the other default slot.")
        GameTooltip:Show()
    end)
    preview:SetScript("OnLeave", function(self)
        ClearHoverPreview()
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    preview:SetScript("OnReceiveDrag", function() SetDefaultFromCursor(slot) end)
    preview:SetScript("OnMouseDown", function(self) self.dragged = nil end)
    preview:SetScript("OnMouseUp", function(self, button)
        if self.dragged or dragSource then
            self.dragged = nil
            if button == "LeftButton" then FinishRowDrag() end
            return
        end
        if GetCursorInfo() == "item" then SetDefaultFromCursor(slot)
        elseif button == "RightButton" then
            OpenDefaultMenu(self)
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
    preview.ride = LinkedBadge(preview, "gear")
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
    MakeDropOutline(preview)
    return preview
end

local function RefreshDefaultPreview(preview, id, travel)
    local changed = preview.itemID ~= id
    preview.itemID = id
    local unbound = id and Trink:UnboundTrinket(id) ~= nil
    preview.bindButton:SetShown(unbound or false)
    preview.available = not id or unbound or Trink:ItemAvailable(id)
    defaultLabels[preview.slot]:SetText("Slot " .. (preview.slot - 12) .. (preview.available and "" or " - Not carried"))
    preview:SetAlpha(preview.available and 1 or .55)
    preview.emptyLabel:SetShown(not id)
    preview.emptyButton:SetShown(not id)
    preview.scroll:SetShown(id ~= nil)
    preview.icon:SetTexture(id and (C_Item.GetItemIconByID(id) or GENERIC_TRINKET_ICON) or GENERIC_TRINKET_ICON)
    PaintBuffRagBadge(preview.link,
        id and BuffRagBadgeState({ id = id, enabled = true }, preview.slot) or nil)
    PaintTravelGearBadge(preview.ride, id, travel)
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

local function OptionsTab(parent, label, onClick)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(108, 22)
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
Trink.CreateOptionsTab = OptionsTab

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

local function SetSwitchState(toggle, enabled)
    toggle:SetChecked(enabled)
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

function Trink:CreateSwitch(parent)
    local toggle = CreateFrame("CheckButton", nil, parent)
    toggle:SetSize(56, 22)
    toggle:SetFrameLevel(parent:GetFrameLevel() + 10)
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
    toggle.SetState = SetSwitchState
    return toggle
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

ShowMessage = function(value)
    local target = ruleEditor and ruleEditor:IsShown() and ruleEditor.feedback or message
    SetFeedback(target, value)
end

function Trink:BankFeedback(value)
    ShowMessage(value)
end

local CopyTable = Trink.CopyConfig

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

local CONFIG_KEYS = { "autoTrinkets", "defaults", "defaultRules", "items", "ignoredTrinkets", "bindingTrinkets",
    "hiddenSpeedItems", "defaultCooldowns",
    "cooldownReplacements", "favourites", "travelRun", "travelSwim", "travelMount", "travelDelay", "travelItems" }

function Trink:TravelChanged(controlsOnly)
    if not controlsOnly then
        self:InvalidateTravelGear()
        self:InvalidateTravelBank()
    end
    self:RefreshPanel()
    self:Schedule(0)
end

function Trink:RefreshTravelPanel()
    if panel and panel:IsShown() and self.editingOptions and not InCombatLockdown() then
        self:RefreshPanel()
    end
end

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
    listView = "enabled"
    if scroll then scroll:SetVerticalScroll(0) end
    -- Seed the saved state before copying the editable draft. Reopening an
    -- intentionally empty slot (including after an upgrade) must stay empty.
    local defaults = TrinkDB.defaults
    local firstSetup = TrinkDB.firstOpenPending == true and not next(defaults)
        and (not next(TrinkDB.items) or TrinkDB.bankBeforeSetup)
    TrinkDB.firstOpenPending, TrinkDB.bankBeforeSetup = nil, nil
    if firstSetup then
        local listed = {}
        for _, entry in ipairs(TrinkDB.items) do listed[entry.id] = true end
        for _, slot in ipairs({ 13, 14 }) do
            local id = GetInventoryItemID("player", slot)
            if not (issecretvalue and issecretvalue(id)) and type(id) == "number"
                and id > 0 and not listed[id] and (slot == 13 or id ~= defaults[13]) then
                defaults[slot] = id
            end
        end
    end
    self:DiscoverTrinkets()
    local draft = {}
    TrinkDB.travelItems = TrinkDB.travelItems or {}
    TrinkDB.travelRun, TrinkDB.travelSwim = TrinkDB.travelRun == true, TrinkDB.travelSwim == true
    TrinkDB.travelDelay = self:MovementDelay(TrinkDB.travelDelay)
    for key, value in pairs(TrinkDB) do draft[key] = value end
    for _, key in ipairs(CONFIG_KEYS) do draft[key] = CopyTable(TrinkDB[key]) end
    draft.windowPosition = CopyTable(TrinkDB.windowPosition)
    self.db = draft
    self.editingOptions = true
    self:UpdateSaveButton()
end

function Trink:SaveOptions()
    if InCombatLockdown() or not self.editingOptions or self.bankTransfer then return false end
    self:TrackPriorityChanges(TrinkDB.items)
    for _, key in ipairs(CONFIG_KEYS) do TrinkDB[key] = CopyTable(self.db[key]) end
    TrinkDB.windowWidth, TrinkDB.windowHeight = self.db.windowWidth, self.db.windowHeight
    TrinkDB.windowPosition = CopyTable(self.db.windowPosition)
    self:UpdateSaveButton()
    self:RefreshPanel()
    if self.RefreshItemBadges then self:RefreshItemBadges() end
    if BuffRag and BuffRag.RequestRefresh then BuffRag:RequestRefresh("Trink saved settings") end
    if self:BankOpen() then self:StartBankQueue(true) end
    self:Schedule(0)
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
        if self.InvalidateTravelGear then self:InvalidateTravelGear() end
        if self.InvalidateTravelBank then self:InvalidateTravelBank() end
        if self.UpdateBarSpeed then self:UpdateBarSpeed() end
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

-- A single-location or single-target rule can use its existing saved data.
-- Only a combined rule needs a second, independent set of locations.
local function BattlegroundRule(entry)
    if entry.environment == "instance" and InstanceCategory(entry) == "battleground" then return entry end
    if Trink.PLAYER_TARGET_LABELS[entry.environment] then return entry.pvpBattleground end
end

local function RuleType(entry)
    if BIOME_LABELS[entry.environment] then return "biome" end
    if Trink.PLAYER_TARGET_LABELS[entry.environment] or BattlegroundRule(entry) then return "pvp" end
    if Trink.TARGET_LABELS[entry.environment] then return "target" end
    if entry.environment == "instance" then return InstanceCategory(entry) or "instance" end
    if entry.environment == "zone"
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

local function ChooseRuleType(button, entry, onSelect)
    local riding = Trink:IsRidingTrinket(entry.id)
    local allowed, choices = {}, {}
    for _, choice in ipairs(TYPE_CHOICES) do
        local key = choice.value
        if (key ~= "mounted" or riding or entry.environment == "mounted")
            and (key ~= "target" or not riding)
            and (key ~= "movement" or Trink.MOVEMENT_TRINKETS[entry.id])
            and (key ~= "cleanse" or entry.environment == "cleanse" or Trink:CleanseTypes(entry.id)) then
            allowed[key] = choice.description
            choices[#choices + 1] = choice
        end
    end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        return ChooseFromMenu(button, "Rule type", choices, RuleType(entry), onSelect)
    end
    if allowed.movement and entry.id == 260308 then allowed.movement = "While running or swimming" end
    MenuUtil.CreateContextMenu(button, function(_, root)
        local hasGroup = false
        for _, group in ipairs(TYPE_GROUPS) do
            local started = false
            for _, key in ipairs(group) do
                if allowed[key] then
                    if not started then
                        if hasGroup and root.CreateDivider then root:CreateDivider() end
                        root:CreateTitle(group.title)
                        started, hasGroup = true, true
                    end
                    root:CreateButton(allowed[key], function() onSelect(key) end)
                end
            end
        end
    end)
end

local function RevealLastActive()
    if listView ~= "enabled" then
        listView = "enabled"
        Trink:RefreshPanel()
    end
    local bottom = content:GetHeight() - panel.listViewportHeight
    if bottom > .5 then
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
        scroll:SetVerticalScroll(bottom)
    end
end

local function AddToActive(id, link, guid)
    local ok, reason = Trink:AddItem(id, link, guid)
    ShowMessage(reason or "Trinket added. Click Save to keep it.")
    if ok then RevealLastActive() end
    return ok
end

local function CursorItem(gear)
    local kind, id, link = GetCursorInfo()
    if (issecretvalue and (issecretvalue(kind) or issecretvalue(id))) or kind ~= "item" or not id then return end
    local location = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
    if issecretvalue and issecretvalue(location) then location = nil end
    local guid
    if location and C_Item.GetItemGUID and (not location.IsValid or location:IsValid()) then
        guid = C_Item.GetItemGUID(location)
    end
    if issecretvalue and issecretvalue(link) then link = nil end
    if issecretvalue and issecretvalue(guid) then guid = nil end
    -- Keep the physical identity, then return the item to its bag before
    -- checking its binding or rescanning gear. Leave invalid trinket drops alone.
    local returned = gear or ((link or guid) and Trink:IsTrinket(id))
    if returned then ClearCursor() end
    return id, link, guid, returned
end

local function AddFromCursor()
    local id, link, guid, returned = CursorItem(listView == "gear")
    if not id then return end
    if listView ~= "gear" then
        if AddToActive(id, link, guid) and not returned then ClearCursor() end
        return
    end
    local ok, reason, key = Trink:AddTravelGear(id, link, guid)
    ShowMessage(reason or (ok and "Gear added. Click Save to keep it."))
    if not ok or not key then return end
    for i, row in ipairs(panel.gearRows) do
        if row:IsShown() and row.gear.gearKey == key then
            local top = (i - 1) * ROW_STEP
            local bottom = top + ROW_STEP - panel.listViewportHeight
            if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
            scroll:SetVerticalScroll(math.max(bottom, math.min(top, scroll:GetVerticalScroll())))
            break
        end
    end
end

local function AssignDefault(slot, id, link, guid)
    local ok, reason, displaced = Trink:SetDefault(slot, id, link, guid)
    if displaced then
        if listView == "enabled" then RevealLastActive() end
        reason = ReplacementName(displaced) .. " moved to the bottom of Active Trinkets."
    end
    ShowMessage(reason or "")
    return ok
end

SetDefaultFromCursor = function(slot, captureEquipped)
    local id, link, guid, returned = CursorItem()
    if id then
        if AssignDefault(slot, id, link, guid) and not returned then ClearCursor() end
    elseif captureEquipped and not GetCursorInfo() then
        local equipped = GetInventoryItemID("player", slot)
        if issecretvalue and issecretvalue(equipped) then return end
        -- An equipped item may be a temporary override. Only an explicit drag
        -- should move a saved rule into a default slot.
        for _, entry in ipairs(Trink.db.items) do
            if entry.id == equipped then
                ShowMessage(entry.enabled and "Already in Active Trinkets. Drag its row here to move it to this slot."
                    or "Enable this trinket on the Disabled tab first.")
                return
            end
        end
        AssignDefault(slot, equipped)
    end
end

local function RuleCaption(entry, kind)
    -- Leave unrecognised saved instances intact until the player picks a category.
    if kind == "instance" then
        if entry.instanceName and entry.instanceName ~= "" then return entry.instanceName end
        return entry.instanceID and "Instance #" .. entry.instanceID or "Choose a rule"
    end
    if kind == "biome" and entry.mountedOnly then return "While mounted in a biome" end
    if kind == "movement" and entry.id == 260308 then return "While running or swimming" end
    return TYPE_LABELS[kind]
end

local function CanEditPlaces(entry)
    return entry.environment ~= "off" and not (entry.environment == "mounted" and entry.legacyRidingPlaces)
end

local function PlacesRestrictRule(entry)
    return entry.environment == "cleanse" or entry.environment == "movement"
        or Trink:RequiresEnvironment(entry)
end

-- Keep the saved signed list as the source of truth. An empty picker is
-- temporary until Add, so merely looking through the tabs can't edit a rule.
local function LocationMode(entry)
    local included, excluded
    for _, place in ipairs(entry.extraPlaces or {}) do
        if place.negative then excluded = true else included = true end
    end
    if included and excluded then return "mixed" end
    if excluded then return "exclude" end
    if included or entry.environment == "places" then return "include" end
    return "any"
end

local function LocationChoices(entry, mode, parkedPlaces)
    local player = Trink.PLAYER_TARGET_LABELS[entry.environment]
    local placesOnly = entry.environment == "places"
    local limits = placesOnly or PlacesRestrictRule(entry)
    local options = {}
    if not placesOnly then
        options[1] = { value = "any", label = "No extra locations" }
    end
    options[#options + 1] = { value = "include",
        label = player and "Only in selected zones" or limits and "Only in selected locations" or "Also in selected locations" }
    options[#options + 1] = { value = "exclude",
        label = player and "Except in selected zones" or "Except in selected locations" }
    if mode == "mixed" or #(parkedPlaces or entry.extraPlaces or {}) > 0 then
        options[#options + 1] = { value = "mixed", label = player and "Include and exclude zones" or "Include and exclude locations" }
    end
    return options
end

local biomeChoices = {}
local playerPlaces = { zone = PLACE_CHOICES.zone, dungeon = {}, raid = {}, battleground = {} }
local function PlaceChoices(entry)
    if Trink.PLAYER_TARGET_LABELS[entry.environment] then return playerPlaces end
    local biome = Trink:RequiredBiome(entry)
    if not biome then return PLACE_CHOICES end
    if not biomeChoices[biome] then
        local filtered = {}
        for _, category in ipairs(PLACE_TABS) do
            local options = {}
            for _, choice in ipairs(PLACE_CHOICES[category]) do
                if Trink:Environment(choice.value)[biome] then options[#options + 1] = choice end
            end
            filtered[category] = options
        end
        biomeChoices[biome] = filtered
    end
    return biomeChoices[biome]
end

local function ValidPlace(entry, category, name)
    if Trink.PLAYER_TARGET_LABELS[entry.environment] and category ~= "zone" then
        ShowMessage("Choose a zone for open-world PvP.")
        return false
    end
    if not category or not name or name == "" then
        ShowMessage("No supported location found here.")
        return false
    end
    local biome = Trink:RequiredBiome(entry)
    if not biome then return true end
    local choices = PlaceChoices(entry)
    if #choices[category] == 0 or not Trink:Environment(name)[biome] then
        ShowMessage("Choose a " .. BIOME_LABELS[biome]:lower() .. " area for this rule.")
        return false
    end
    -- A known place typed under the wrong tab would never match.
    local key = name:lower()
    for _, other in ipairs(PLACE_TABS) do
        if other ~= category then
            for _, choice in ipairs(choices[other]) do
                if choice.value:lower() == key then
                    ShowMessage("Select " .. PLACE_LABELS[other] .. " to add " .. name .. ".")
                    return false
                end
            end
        end
    end
    return true
end

local function CanSelectBiome(entry, biome)
    if Trink.REQUIRED_BIOMES[entry.id] == biome then
        for _, place in ipairs(entry.extraPlaces or {}) do
            if not Trink:Environment(place.name)[biome] then
                ShowMessage("Remove " .. place.name .. " before choosing " .. BIOME_LABELS[biome] .. ".")
                return false
            end
        end
    end
    return true
end

local function SetRuleType(entry, mode)
    if mode == "biome" then
        local biome = BIOME_LABELS[entry.environment] and entry.environment or "forest"
        if not CanSelectBiome(entry, biome) then return end
        entry.environment = biome
    elseif mode == "pvp" then
        entry.environment, entry.instanceCategory = "instance", "battleground"
        entry.instanceName, entry.instanceID = Trink.ALL_BATTLEGROUNDS, nil
        ShowMessage("")
    elseif mode == "target" then
        local recommended = Trink:RecommendedEnvironment(entry.id)
        entry.environment = RuleType(entry) == "target" and entry.environment
            or Trink.TARGET_LABELS[recommended] and recommended or Trink.TARGET_TYPES[1].key
    elseif mode == "dungeon" or mode == "raid" then
        if InstanceCategory(entry) ~= mode then
            entry.instanceName, entry.instanceID = nil, nil
        end
        entry.environment, entry.instanceCategory = "instance", mode
        if not entry.instanceID and (not entry.instanceName or entry.instanceName == "") then
            local _, _, _, _, instance, instanceID, instanceType = Trink:ReadEnvironment()
            if PLACE_TYPES[instanceType] == mode and instance ~= "" then
                entry.instanceName, entry.instanceID = instance, instanceID
            end
        end
        ShowMessage("")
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
    entry.extraClasses, entry.pvpBattleground = nil, nil
    local recommended = Trink:RecommendedEnvironment(entry.id)
    entry.customRule = recommended and entry.environment ~= recommended or nil
    entry.legacyRidingPlaces = nil
    if Trink:IsRidingTrinket(entry.id) and mode ~= "off" then entry.mountedOnly = true end
    Trink:BalanceRuleSlots()
    Trink:RefreshPanel()
    Trink:Schedule(0)
end

local function AddExtraPlace(entry, category, name, instanceID, negative)
    if not CanEditPlaces(entry)
        or not EXTRA_LABELS[category]
        or type(name) ~= "string" then return false end
    name = name:gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 80)
    if name == "" then ShowMessage("Enter or choose a place first."); return false end
    local key = string.lower(name)
    if key == Trink.ALL_BATTLEGROUNDS:lower() then
        if category ~= "battleground" then
            ShowMessage("Select the Battleground tab to add all battlegrounds.")
            return false
        end
        name, instanceID = Trink.ALL_BATTLEGROUNDS, nil
    end
    if not ValidPlace(entry, category, name) then return false end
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

local function MovementSummary(entry, forList)
    local label = Trink.MOVEMENT_TRINKETS[entry.id] or "Movement"
    if forList and entry.id == 260308 then label = "Running or swimming" end
    return label .. " (" .. Trink:MovementDelay(entry.movementDelay) .. "s)"
end

local CONFIGURE_RULE = "Configure rule..."

local function PlaceInSentence(name)
    if name and name:find(Trink.ALL_BATTLEGROUNDS, 1, true) == 1 then return name:lower() end
    return name
end

-- Group longer lists by location type. The rule editor shows every place.
local function PlaceSummary(places, excluded, compact)
    local counts, total, name, allBGs = {}, 0
    for _, place in ipairs(places) do
        if (place.negative == true) == excluded then
            total, name = total + 1, place.name
            counts[place.category] = (counts[place.category] or 0) + 1
            if place.category == "battleground" and place.name == Trink.ALL_BATTLEGROUNDS then allBGs = true end
        end
    end
    if total == 0 then return end
    if allBGs then
        local others = total - counts.battleground
        if others == 0 then return Trink.ALL_BATTLEGROUNDS end
        return Trink.ALL_BATTLEGROUNDS .. " + " .. others .. (others == 1 and " place" or " places")
    end
    if total == 1 and not compact then return name end
    local parts = {}
    for _, category in ipairs(SUMMARY_ORDER) do
        local count = counts[category]
        if count then
            local label = count == 1 and PLACE_LABELS[category] or EXTRA_LABELS[category]
            parts[#parts + 1] = count .. " " .. label:lower()
        end
    end
    if #parts > 2 or compact and #parts > 1 then return total .. " places" end
    return table.concat(parts, ", ")
end

local function PlayerClassText(entry, sentence)
    local first = Trink.PLAYER_TARGET_LABELS[entry.environment]
    local extra = entry.extraClasses
    if not extra then return first end
    if not sentence then
        if #extra == 1 then return first .. ", " .. Trink.PLAYER_TARGET_LABELS[extra[1]] end
        return (#extra + 1) .. " classes selected"
    end
    local names = { first }
    for _, key in ipairs(extra) do names[#names + 1] = Trink.PLAYER_TARGET_LABELS[key] end
    return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local function ConditionSummary(entry)
    local kind = RuleType(entry)
    if kind == "off" then return TYPE_LABELS.off end
    local included, excluded
    if CanEditPlaces(entry) and #(entry.extraPlaces or {}) > 0 then
        included = PlaceSummary(entry.extraPlaces, false)
        excluded = PlaceSummary(entry.extraPlaces, true, included ~= nil and included ~= Trink.ALL_BATTLEGROUNDS)
    end
    local title, detail
    local mountedDesert = entry.mountedOnly and Trink:RequiredBiome(entry) == "desert"
    if kind == "places" then
        title = included or (excluded and "All other places")
    elseif kind == "argentdawn" then title = "Argent Dawn areas"
    elseif mountedDesert then title = "Mounted in a desert"
    elseif kind == "biome" then title = BIOME_LABELS[entry.environment]
    elseif entry.pvpBattleground then title = "Battlegrounds & open-world PvP"
    elseif kind == "pvp" and entry.extraClasses then
        title = "Targeting " .. (#entry.extraClasses + 1) .. " enemy classes"
    elseif Trink.TARGET_SUMMARIES[entry.environment] then title = Trink.TARGET_SUMMARIES[entry.environment]
    elseif entry.environment == "instance" then
        title = entry.instanceName
        if (not title or title == "") and entry.instanceID then title = "Instance #" .. entry.instanceID end
    elseif kind == "zone" then title = entry.zoneName
    elseif kind == "water" then title = TYPE_LABELS.water
    elseif kind == "cleanse" then title = "Removable debuff"
    elseif kind == "movement" then title = MovementSummary(entry, true)
    elseif kind == "mounted" then title = "While mounted" end
    if not title or title == "" then
        title = CONFIGURE_RULE
    elseif entry.mountedOnly and kind ~= "mounted" and not mountedDesert then
        title = title .. " (mounted)"
    end
    if entry.pvpBattleground then
        -- A zone limit applies only to open-world targeting, never the map.
        if included and excluded then detail = "Open-world PvP in selected zones"
        elseif included then detail = "Open-world PvP in " .. included
        elseif excluded then detail = "Open-world PvP except in " .. excluded end
        return title, detail
    elseif included and kind ~= "places" then
        local prefix = PlacesRestrictRule(entry) and "Only in " or "Also in "
        if excluded and #included + #excluded > 23 then
            included = PlaceSummary(entry.extraPlaces, false, true)
        end
        detail = prefix .. PlaceInSentence(included)
    end
    if excluded then detail = (detail and detail .. " · " or "") .. "Excludes " .. PlaceInSentence(excluded) end
    return title, detail
end

local function LocationList(places, excluded)
    local names = {}
    for _, place in ipairs(places or {}) do
        if (place.negative == true) == excluded then names[#names + 1] = PlaceInSentence(place.name) end
    end
    if #names == 0 then return end
    if #names > 3 or #table.concat(names, " ") > 82 then
        return "the " .. #names .. (excluded and " excluded locations" or " selected locations")
    end
    if #names == 1 then return names[1] end
    local last = table.remove(names)
    return table.concat(names, ", ") .. " or " .. last
end

local function ManualHint(entry)
    if Trink:HasUseEffect(entry.id) then
        return "With this trinket in your bags, right-click a Trink button to equip it until used."
    end
    return "Equip this trinket yourself when you need it."
end

-- The editor and both rule tooltips share this sentence. Tooltips add the
-- current cooldown preview separately, without repeating targets or places.
local function RuleSentence(entry, name, cooldown)
    local kind = RuleType(entry)
    if kind == "off" then return ManualHint(entry) end
    local places = CanEditPlaces(entry) and entry.extraPlaces
    local included, excluded = LocationList(places, false), LocationList(places, true)
    local when
    local player = Trink.PLAYER_TARGET_LABELS[entry.environment]
    if player then
        when = entry.environment == "enemyPlayer" and "when targeting an enemy player"
            or "when targeting an enemy " .. PlayerClassText(entry, true)
        if not included then when = when .. " in open-world PvP" end
    elseif kind == "target" then
        when = Trink.TARGET_SUMMARIES[entry.environment]:gsub("^Targeting ", "when targeting ")
        if not included and not excluded then when = when .. " anywhere" end
    elseif kind == "movement" then
        local delay = Trink:MovementDelay(entry.movementDelay)
        when = (entry.id == 260308 and "after running or swimming" or "after running")
            .. " for " .. delay .. (delay == 1 and " second" or " seconds")
    elseif kind == "mounted" then when = "while mounted"
    elseif kind == "water" then when = "while swimming"
    elseif kind == "cleanse" then when = "when it can remove a debuff"
    elseif kind == "argentdawn" then when = "in Argent Dawn areas"
    elseif kind == "biome" then
        when = entry.environment == "desert" and "in a desert"
            or "in " .. BIOME_LABELS[entry.environment] .. " areas"
    elseif kind == "places" then
        if not included and not excluded then return "Add a location to equip " .. name .. "." end
        when = included and "in " .. included or "everywhere"
    else
        local place = kind == "zone" and entry.zoneName or entry.environment == "instance" and entry.instanceName
        if place and place ~= "" then when = "in " .. PlaceInSentence(place)
        elseif entry.environment == "instance" and entry.instanceID then when = "in instance #" .. entry.instanceID
        elseif included then when, included = "in " .. included, nil
        else return "Select a " .. (PLACE_LABELS[kind] or "location"):lower()
            .. " to equip " .. name .. "." end
    end
    if included and kind ~= "places" then
        if PlacesRestrictRule(entry) then
            when = when .. (kind == "biome" and " within " or " in ") .. included
        else
            when = when .. " or in " .. included
        end
    end
    if excluded then when = when .. " except in " .. excluded end
    if player then
        if included and not entry.pvpBattleground then when = when .. " (open-world PvP only)" end
        when = "before combat " .. when
        local bg = entry.pvpBattleground
        if bg then
            local map = PlaceInSentence(bg.instanceName) or "instance #" .. tostring(bg.instanceID)
            local additional, except = LocationList(bg.extraPlaces, false), LocationList(bg.extraPlaces, true)
            if additional then map = map .. " or in " .. additional end
            if except then map = map .. " except in " .. except end
            when = "in " .. map .. " or " .. when
        end
    end
    if entry.mountedOnly and kind ~= "mounted" then when = "while mounted " .. when end
    local sentence = "Equip " .. name .. " " .. when .. "."
    if Trink:IsRidingRule(entry) and entry.unequipOnTarget then
        sentence = sentence .. " Unequip when targeting an enemy."
    end
    if entry.swapOnCooldown and cooldown then
        local id = Trink.db.cooldownReplacements[entry.id]
        sentence = sentence .. (id and " On cooldown, swap to " .. ReplacementName(id) .. " if available."
            or " On cooldown, let Trink choose a replacement.")
    elseif cooldown and Trink:RestoreSlotDefault(entry) then
        local id = entry.slotMode ~= "auto" and Trink.db.defaults[entry.slot]
        sentence = sentence .. " After use, re-equip " .. (id and ReplacementName(id) or "the default for that slot") .. " if available."
    end
    return sentence
end

local function PaintRule(row)
    if row.ruleHovered then
        row.condition:SetTextColor(1, .82, 0)
        row.detail:SetTextColor(1, .86, .48)
    else
        if row.needsRule then row.condition:SetTextColor(.38, .78, 1)
        else row.condition:SetTextColor(1, 1, 1) end
        row.detail:SetTextColor(.78, .76, .69)
    end
end

-- Keep the rule's full layout width, but leave the space after its text draggable.
local function UpdateRuleHitArea(row)
    local textWidth = math.max(row.condition:GetUnboundedStringWidth(), row.detail:GetUnboundedStringWidth())
    row.rule:SetHitRectInsets(0, math.max(0, row.rule:GetWidth() - math.ceil(textWidth) - 4), 0, 0)
end

local function UpdateRuleSummary(row, entry)
    local title, detail = ConditionSummary(entry)
    if entry.recoverOnBankOpen and Trink:ItemLocation(entry.id) == "In bank" then
        detail = "In bank - pickup queued"
    end
    row.needsRule = title == CONFIGURE_RULE
    row.condition:SetText(title)
    row.condition:ClearAllPoints()
    row.condition:SetPoint("LEFT", row.rule, "LEFT", 0, detail and 7 or 0)
    row.detail:SetText(detail or "")
    row.detail:SetShown(detail ~= nil)
    PaintRule(row)
end

local function AddMountedTargetHelp()
    GameTooltip:AddLine("Restores your usual trinkets and riding gear when you target an enemy.", 1, 1, 1, true)
end

local function ShowConditionTooltip(owner, entry, editable)
    if not entry then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local kind = RuleType(entry)
    local mountedDesert = entry.mountedOnly and Trink:RequiredBiome(entry) == "desert"
    GameTooltip:SetText(kind == "water" and "Water" or kind == "cleanse" and "Cleanse"
        or mountedDesert and "Mounted"
        or kind == "movement" and "Movement" or kind == "biome" and "Biome"
        or kind == "target" and "Target" or kind == "pvp" and "PvP"
        or PLACE_LABELS[kind] or kind == "instance" and "Instance"
        or kind == "places" and "Specific places" or kind == "mounted" and "Mounted"
        or kind == "off" and TYPE_LABELS.off or "Argent Dawn areas", 1, .82, 0)
    GameTooltip:AddLine(RuleSentence(entry, ReplacementName(entry.id)), 1, 1, 1, true)
    if kind == "argentdawn" then
        GameTooltip:AddLine("Argent Dawn areas include Western Plaguelands, Eastern Plaguelands, Scholomance and Stratholme.", 1, 1, 1, true)
    elseif kind == "cleanse" and entry.id == 19141 then
        GameTooltip:AddLine("Luffa removes bleeds anywhere and poison or disease while swimming.", 1, 1, 1, true)
    end
    AddCooldownHint(entry.id, entry)
    if editable then
        TooltipAction(kind == "off" and "Click to add an auto-equip rule."
            or ConditionSummary(entry) == CONFIGURE_RULE
            and "Click to configure this rule." or "Click to edit this rule.", true)
    end
    GameTooltip:Show()
end

-- Rule-specific controls live together below the location picker.
local function RuleCheckbox(editor, caption, font)
    local check = CreateFrame("CheckButton", nil, editor, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check.caption = check:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    check.caption:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.caption:SetText(caption)
    check:SetHitRectInsets(0, -check.caption:GetStringWidth() - 2, 0, 0)
    return check
end

local function CreateMovementSlider(editor)
    local name = "TrinkMovementDelaySlider"
    local slider = CreateFrame("Slider", name, editor, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", editor, "TOPLEFT", 254, -64)
    slider:SetSize(216, 16)
    slider:SetMinMaxValues(1, Trink.MAX_MOVEMENT_DELAY)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local low, high = _G[name .. "Low"], _G[name .. "High"]
    if low then low:SetText("1s") end
    if high then high:SetText(Trink.MAX_MOVEMENT_DELAY .. "s") end
    local label = _G[name .. "Text"] or slider:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slider.caption = label
    label:ClearAllPoints()
    label:SetPoint("TOP", editor, "TOPLEFT", 362, -45)
    label:SetFontObject("GameFontNormalSmall")
    local function ShowDelay(seconds)
        label:SetText("Movement delay (" .. seconds .. "s)")
    end
    function slider:Sync(entry)
        local visible = entry.environment == "movement" and Trink.MOVEMENT_TRINKETS[entry.id] ~= nil
        self:SetShown(visible)
        if not visible then return end
        local seconds = Trink:MovementDelay(entry.movementDelay)
        self.syncing = true
        self:SetValue(seconds)
        self.syncing = nil
        ShowDelay(seconds)
    end
    slider:SetScript("OnValueChanged", function(self, value)
        if self.syncing or not editor:IsShown() or InCombatLockdown() then return end
        local entry = Trink.db.items[editor.index]
        if not entry or entry.environment ~= "movement" or not Trink.MOVEMENT_TRINKETS[entry.id] then return end
        local seconds = Trink:MovementDelay(value)
        if seconds == Trink:MovementDelay(entry.movementDelay) then return end
        entry.movementDelay = seconds
        ShowDelay(seconds)
        editor:RefreshSummary()
        -- Update only the edited row while dragging, without rescanning the bags.
        for _, row in ipairs(rows) do
            if row.index == editor.index then
                UpdateRuleSummary(row, entry)
                UpdateRuleHitArea(row)
                break
            end
        end
        Trink:UpdateSaveButton()
        Trink:Schedule()
    end)
    slider:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Movement delay", 1, .82, 0)
        GameTooltip:AddLine("How long you must keep moving before this trinket equips.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    slider:HookScript("OnHide", HideOwnedTooltip)
    slider:SetScript("OnLeave", HideOwnedTooltip)
    return slider
end

local function RuleValueButton(editor, maxWidth)
    local rule = CreateFrame("Button", nil, editor)
    rule:SetHeight(24)
    local text = rule:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", rule, "LEFT", 0, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    rule:SetFontString(text)
    rule.label = text
    -- Draw the dropdown arrow without relying on the client's font glyphs.
    for i = 0, 4 do
        local line = rule:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, .82, 0, 1)
        line:SetSize(9 - 2 * i, 1)
        line:SetPoint("CENTER", rule, "RIGHT", -8, 2 - i)
    end
    function rule:SetRuleValue(value)
        self:SetText(value)
        local width = math.min(maxWidth - 20, math.ceil(text:GetUnboundedStringWidth()))
        text:SetWidth(width)
        self:SetWidth(width + 20)
    end
    rule:SetScript("OnEnter", function() text:SetTextColor(1, .82, 0) end)
    local function WhiteText() text:SetTextColor(1, 1, 1) end
    WhiteText()
    rule:SetScript("OnLeave", WhiteText)
    rule:SetScript("OnHide", WhiteText)
    return rule
end

local function CanEditRule(editor, entry)
    return not InCombatLockdown() and Trink.editingOptions and editor:IsShown()
        and entry and entry.id == editor.itemID and Trink.db.items[editor.index] == entry
end

local function CreatePvPOptions(editor)
    editor.pvpBG = RuleCheckbox(editor, "Battlegrounds", "GameFontNormal")
    editor.pvpWorld = RuleCheckbox(editor, "Open-world PvP", "GameFontNormal")
    AddActionHint(editor.pvpBG, "Battlegrounds", "Equip this trinket when you enter a selected battleground.")
    AddActionHint(editor.pvpWorld, "Open-world PvP", "Equip this trinket before combat when you target an enemy player.")
    function editor:ResetPvP()
        self.parkedBG, self.parkedWorld, self.emptyPvP = nil, nil, nil
    end

    -- Keep unchecked choices in this editor only. The saved rule contains
    -- just the enabled branches, each with its own location list.
    local function toggle(check)
        local entry = Trink.db.items[editor.index]
        if not CanEditRule(editor, entry) or not check:IsShown()
            or (RuleType(entry) ~= "pvp" and editor.emptyPvP ~= entry) then
            check:SetChecked(entry and (check == editor.pvpBG and BattlegroundRule(entry) ~= nil
                or check == editor.pvpWorld and Trink.PLAYER_TARGET_LABELS[entry.environment] ~= nil))
            return
        end
        local bg = BattlegroundRule(entry)
        if bg == entry then
            bg = { instanceName = entry.instanceName, instanceID = entry.instanceID, extraPlaces = entry.extraPlaces }
        end
        local world = Trink.PLAYER_TARGET_LABELS[entry.environment] and {
            environment = entry.environment, extraClasses = entry.extraClasses, extraPlaces = entry.extraPlaces,
        }
        if check == editor.pvpBG then
            if check:GetChecked() then
                bg = editor.parkedBG or { instanceName = Trink.ALL_BATTLEGROUNDS, extraPlaces = {} }
            else
                editor.parkedBG, bg = bg, nil
            end
        elseif check:GetChecked() then
            world = editor.parkedWorld or { environment = "enemyPlayer", extraPlaces = {} }
        else
            editor.parkedWorld, world = world, nil
        end
        entry.extraClasses, entry.pvpBattleground = nil, nil
        entry.instanceName, entry.instanceID, entry.instanceCategory = nil, nil, nil
        editor.emptyPvP = nil
        if world then
            entry.environment, entry.extraClasses = world.environment, world.extraClasses
            entry.extraPlaces, entry.pvpBattleground = world.extraPlaces, bg
        elseif bg then
            entry.environment, entry.instanceCategory = "instance", "battleground"
            entry.instanceName, entry.instanceID, entry.extraPlaces = bg.instanceName, bg.instanceID, bg.extraPlaces
        else
            -- Allow swapping branches in either order without briefly enabling
            -- a rule the player didn't select.
            editor.emptyPvP = entry
            entry.environment, entry.extraPlaces = "off", {}
        end
        if check ~= editor.pvpBG or not world then editor:ResetLocationPicker() end
        SetFeedback(editor.feedback, "")
        Trink:BalanceRuleSlots()
        Trink:RefreshPanel()
        Trink:Schedule(0)
        editor:Refresh()
    end
    editor.pvpBG:SetScript("OnClick", toggle)
    editor.pvpWorld:SetScript("OnClick", toggle)
end

local function RuleResetLabel(entry)
    if Trink:RecommendedEnvironment(entry.id) then
        if entry.legacyRidingPlaces or not Trink:UsesRecommendedRule(entry) then
            return "Reset to recommended"
        end
    elseif entry.environment ~= "off" then
        return "Reset to Manual"
    end
end

local function CreateRuleReset(editor)
    local link = CreateFrame("Button", nil, editor)
    link:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -12, -42)
    link:SetSize(150, 18)
    local label = link:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("RIGHT", link, "RIGHT", 0, 0)
    label:SetTextColor(.38, .78, 1)
    link:SetFontString(label)
    link:SetScript("OnEnter", function() label:SetTextColor(1, 1, 1) end)
    local function ClearHighlight() label:SetTextColor(.38, .78, 1) end
    link:SetScript("OnLeave", ClearHighlight)
    link:SetScript("OnHide", ClearHighlight)
    link:SetScript("OnClick", function()
        local current = Trink.db.items[editor.index]
        if not CanEditRule(editor, current) or not RuleResetLabel(current) then return end
        editor.place:ClearFocus()
        local removed = Trink:ResetRecommendedRule(current)
        editor:ResetPvP()
        editor:ResetLocationPicker()
        ShowMessage("")
        if removed > 0 then
            ShowMessage("Reset the rule and removed non-" .. BIOME_LABELS[current.environment]:lower() .. " places.")
        end
        Trink:BalanceRuleSlots()
        Trink:Schedule(0)
        editor:Refresh()
        Trink:RefreshPanel()
    end)
    AddActionHint(link, nil, function()
        if Trink:RecommendedEnvironment(editor.itemID) then return "Restore this trinket's recommended rule." end
        return "Clear this trinket's rule and locations and return to Manual."
    end)
    editor.resetRule = link
end

local function HeadingTooltip(parent, heading, description, title)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetAllPoints(heading)
    hit:SetFrameLevel(parent:GetFrameLevel() + 2)
    hit:EnableMouse(true)
    hit.description = description
    hit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or heading:GetText(), 1, .82, 0)
        GameTooltip:AddLine(self.description, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", HideOwnedTooltip)
    hit:SetScript("OnHide", HideOwnedTooltip)
    return hit
end

local function OpenRuleEditor(row)
    local entry = Trink.db.items[row.index]
    if not entry then return end
    if panel.gearRows and panel.gearRows.editor then panel.gearRows.editor:Hide() end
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
        Trink:CaptureOptionsWheel(editor)
        editor:SetMovable(true)
        editor:RegisterForDrag("LeftButton")
        editor:SetScript("OnDragStart", function(self)
            if not InCombatLockdown() then self:StartMoving() end
        end)
        editor:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        editor:SetScript("OnHide", function(self)
            self:StopMovingOrSizing()
            self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
            if self.zoneSuggestions then self.zoneSuggestions:Hide() end
        end)
        editor:SetScript("OnEvent", function(self, _, id, success)
            if issecretvalue and (issecretvalue(id) or issecretvalue(success)) then return end
            if success and self:IsShown() and self.itemID == id then self:Refresh() end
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
        local ruleLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        ruleLabel:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -45)
        ruleLabel:SetText("Equip when")
        editor.ruleLabel = ruleLabel
        CreateRuleReset(editor)
        CreatePvPOptions(editor)
        editor.kind = RuleValueButton(editor, 216)
        editor.kind:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -62)
        editor.kind:SetScript("OnClick", function(self)
            local current = Trink.db.items[editor.index]
            if not CanEditRule(editor, current) then return end
            HideOwnedTooltip(self)
            ChooseRuleType(self, current, function(value)
                if not CanEditRule(editor, current) or value == (editor.emptyPvP == current and "pvp" or RuleType(current)) then return end
                editor:ResetPvP()
                SetRuleType(current, value)
                editor:ResetLocationPicker()
                editor:Refresh()
            end)
        end)
        AddActionHint(editor.kind, "Equip when", function()
            return editor.summary:GetText() .. "\nClick to choose a rule."
        end)
        local conditionLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        conditionLabel:SetPoint("TOPLEFT", editor, "TOPLEFT", 244, -45)
        editor.conditionLabel = conditionLabel
        editor.movementDelay = CreateMovementSlider(editor)
        local targetCheck = RuleCheckbox(editor, "Unequip when targeting enemy")
        editor.unequipOnTarget = targetCheck
        targetCheck:SetScript("OnClick", function(self)
            local current = Trink.db.items[editor.index]
            if not current or not Trink:IsRidingRule(current) or InCombatLockdown() then
                self:SetChecked(current and current.unequipOnTarget == true)
                return
            end
            current.unequipOnTarget = self:GetChecked() == true
            editor:RefreshSummary()
            Trink:UpdateSaveButton()
            Trink:Schedule(0)
        end)
        targetCheck:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.caption:GetText(), 1, .82, 0)
            AddMountedTargetHelp()
            GameTooltip:Show()
        end)
        targetCheck:SetScript("OnLeave", HideOwnedTooltip)
        targetCheck:HookScript("OnHide", HideOwnedTooltip)
        for _, setting in ipairs(ITEM_OPTIONS) do
            if setting.key == "cooldownReplacement" then
                editor.replacementLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                editor.replacementLabel:SetText(setting.label)
                local picker = RuleValueButton(editor, 320)
                editor.cooldownReplacement = picker
                picker:SetScript("OnClick", function(self)
                    local db, id = Trink.db, editor.itemID
                    local entry = db.items[editor.index]
                    local function canEdit()
                        return Trink.db == db and editor.itemID == id and CanEditRule(editor, entry)
                            and setting.applies(id, entry)
                    end
                    if not canEdit() or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
                    HideOwnedTooltip(self)
                    MenuUtil.CreateContextMenu(self, function(_, root)
                        root:CreateTitle(setting.label)
                        ReplacementMenu(root, db, id, nil, canEdit, setting, entry)
                    end)
                end)
                AddActionHint(picker, setting.label, function()
                    local current = Trink.db.items[editor.index]
                    if Trink:RestoreSlotDefault(current) and current.slotMode == "auto" then
                        return DefaultChoice(current) .. ".\n" .. setting.hint
                    end
                    return setting.hint
                end)
            else
                local check = RuleCheckbox(editor, setting.label)
                editor[setting.key] = check
                check:SetScript("OnClick", function(self)
                    local current = Trink.db.items[editor.index]
                    if not current or current.id ~= editor.itemID or InCombatLockdown()
                        or not setting.applies(current.id, current) then
                        self:SetChecked(current and setting.checked(Trink.db, current.id, current))
                        return
                    end
                    setting.set(Trink.db, current.id, self:GetChecked() == true, current)
                    Trink:UpdateSaveButton()
                end)
                AddActionHint(check, setting.label, setting.hint)
            end
        end
        editor.biome = RuleValueButton(editor, 236)
        editor.biome:SetPoint("TOPLEFT", editor, "TOPLEFT", 244, -62)
        editor.biome:SetScript("OnClick", function(self)
            local current = Trink.db.items[editor.index]
            if not self:IsShown() or not CanEditRule(editor, current) then return end
            local kind = RuleType(current)
            local player = Trink.PLAYER_TARGET_LABELS[current.environment]
            if player and MenuUtil and MenuUtil.CreateContextMenu then
                MenuUtil.CreateContextMenu(self, function(_, root)
                    root:CreateTitle("Enemy classes")
                    for _, option in ipairs(Trink.PLAYER_TARGET_TYPES) do
                        local key = option.key
                        root:CreateCheckbox(option.label, function()
                            return Trink:PlayerClassSelected(current, key)
                        end, function()
                            if not CanEditRule(editor, current) or not Trink.PLAYER_TARGET_LABELS[current.environment] then return end
                            if not Trink:TogglePlayerClass(current, key) then return end
                            Trink:BalanceRuleSlots()
                            Trink:RefreshPanel()
                            Trink:Schedule(0)
                            editor:Refresh()
                        end)
                        if key == "enemyPlayer" then root:CreateDivider() end
                    end
                end)
                return
            end
            local options = player and Trink.PLAYER_TARGET_TYPES
                or kind == "target" and Trink.TARGET_TYPES or Trink.BIOMES
            local choices = {}
            for _, option in ipairs(options) do
                choices[#choices + 1] = { value = option.key, label = option.label }
            end
            ChooseFromMenu(self, editor.conditionLabel:GetText(), choices, current.environment, function(value)
                if not self:IsShown() or not CanEditRule(editor, current)
                    or kind ~= RuleType(current) then return end
                if value == current.environment or (kind == "biome" and not CanSelectBiome(current, value)) then return end
                if player then current.extraClasses = nil end
                current.environment = value
                local recommended = Trink:RecommendedEnvironment(current.id)
                current.customRule = recommended and value ~= recommended or nil
                if Trink:IsRidingTrinket(current.id) then current.mountedOnly = true end
                current.legacyRidingPlaces = nil
                editor:ResetLocationPicker()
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
            self:SetText(current and current.zoneName or "")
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
            if not current or current.environment ~= "zone" or InCombatLockdown() then return end
            local _, _, zone, _, _, _, instanceType = Trink:ReadEnvironment()
            if instanceType ~= "none" or zone == "" then
                ShowMessage("Stand in an outdoor zone to capture it.")
                return
            end
            current.zoneName = zone
            Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
            editor:Refresh()
        end)
        AddActionHint(editor.here, "Here", "Select your current zone.")
        editor.pick = RuleValueButton(editor, 236)
        editor.pick:SetPoint("TOPLEFT", editor, "TOPLEFT", 244, -62)
        editor.pick:SetScript("OnClick", function(self)
            local current = Trink.db.items[editor.index]
            if not self:IsShown() or not CanEditRule(editor, current) then return end
            local bg = BattlegroundRule(current)
            local picker = bg or current
            local category = bg and "battleground" or InstanceCategory(current)
            if not category then return end
            ChooseFromMenu(self, EXTRA_LABELS[category], PLACE_CHOICES[category], picker.instanceName, function(value)
                if not self:IsShown() or not CanEditRule(editor, current)
                    or BattlegroundRule(current) ~= bg or picker.instanceName == value
                    or (not bg and RuleType(current) ~= category) then return end
                picker.instanceName, picker.instanceID = value, nil
                if picker == current then picker.instanceCategory = category end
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
        editor.extraHeading:SetText("Where")
        editor.extraHeadingHit = HeadingTooltip(editor, editor.extraHeading)
        editor.locationMode = RuleValueButton(editor, 330)
        function editor:ResetLocationPicker()
            self.mode, self.parkedPlaces, self.originalSigns = nil, nil, nil
            self.extraCategoryValue = "zone"
            self.extraPlace:ClearFocus()
            self.extraPlace:SetText("")
            self.extraNegative:SetChecked(false)
            self.pendingInstanceID = nil
            self.zoneSuggestions:Hide()
            self.tableScroll:SetVerticalScroll(0)
        end
        editor.locationMode:SetScript("OnClick", function(self)
            local current = Trink.db.items[editor.index]
            if not CanEditRule(editor, current) or not CanEditPlaces(current) then return end
            local mode, environment = editor.mode, current.environment
            ChooseFromMenu(self, "Where", LocationChoices(current, mode, editor.parkedPlaces), mode, function(value)
                if not CanEditRule(editor, current) or environment ~= current.environment
                    or editor.mode ~= mode or value == mode then return end
                -- No extra locations clears the draft list. Keep it available if the
                -- player switches back before leaving this editor.
                local places = editor.parkedPlaces or current.extraPlaces or {}
                if #places > 0 then
                    editor.parkedPlaces = value == "any" and places or nil
                    current.extraPlaces = value == "any" and {} or places
                    if LocationMode(current) == "mixed" and value ~= "mixed" then
                        editor.originalSigns = {}
                        for _, place in ipairs(places) do editor.originalSigns[place] = place.negative end
                    end
                    for _, place in ipairs(current.extraPlaces) do
                        if value ~= "mixed" then
                            place.negative = value == "exclude"
                        elseif editor.originalSigns and editor.originalSigns[place] ~= nil then
                            place.negative = editor.originalSigns[place]
                        end
                    end
                end
                editor.mode = value
                editor.extraNegative:SetChecked(false)
                editor.zoneSuggestions:Hide()
                if value == "any" then
                    editor.extraPlace:ClearFocus()
                    editor.extraPlace:SetText("")
                    editor.pendingInstanceID = nil
                end
                local hint = Trink.PLAYER_TARGET_LABELS[environment] and "Choose a zone and click Add."
                    or "Choose a location and click Add."
                SetFeedback(editor.feedback, value ~= "any" and #places == 0 and hint or "")
                if #places > 0 then
                    Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
                end
                editor:Refresh()
            end)
        end)
        editor.tabs = {}
        for _, category in ipairs(PLACE_TABS) do
            local tab = CreateFrame("Button", nil, editor)
            tab:SetHeight(22)
            tab.background = tab:CreateTexture(nil, "BACKGROUND")
            tab.background:SetAllPoints(tab)
            tab.background:SetColorTexture(.22, .21, .18, 1)
            tab.selected = tab:CreateTexture(nil, "ARTWORK")
            tab.selected:SetAllPoints(tab)
            tab.selected:SetColorTexture(.42, .04, .025, 1)
            tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            tab.label:SetPoint("CENTER", tab, "CENTER", 0, 0)
            tab:SetFontString(tab.label)
            tab:SetText(PLACE_LABELS[category])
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
            if not current or not CanEditPlaces(current) or InCombatLockdown() then return end
            local _, _, zone, _, instance, instanceID, instanceType = Trink:ReadEnvironment()
            local category = PLACE_TYPES[instanceType]
            local name = category == "zone" and zone or instance
            editor.zoneSuggestions:Hide()
            if not ValidPlace(current, category, name) then return end
            editor.extraCategoryValue = category
            editor.pendingInstanceID = category ~= "zone" and instanceID or nil
            editor.suppressSuggest = true
            editor.extraPlace:SetText(name)
            editor.suppressSuggest = false
            SetFeedback(editor.feedback, "")
            editor:Refresh()
        end)
        AddActionHint(editor.extraHere, "Here", "Select your current location.")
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
            local options = PlaceChoices(current)[category]
            if not options or #options == 0 then return end
            ChooseFromMenu(self, EXTRA_LABELS[category], options, nil, function(value)
                if not CanEditRule(editor, current) or not self:IsShown()
                    or editor.extraCategoryValue ~= category or PlaceChoices(current)[category] ~= options then return end
                editor.pendingInstanceID = nil
                editor.suppressSuggest = true
                editor.extraPlace:SetText(value)
                editor.suppressSuggest = false
                editor:UpdatePlaceControl()
            end)
        end)
        editor.add = Button(editor, "Add", 58, 24, 422, -163, function()
            local current = Trink.db.items[editor.index]
            if not CanEditRule(editor, current) or not editor.extraPlace:IsShown() then return end
            if AddExtraPlace(current, editor.extraCategoryValue,
                editor.extraPlace:GetText(), editor.pendingInstanceID,
                editor.mode == "exclude" or (editor.mode == "mixed" and editor.extraNegative:GetChecked())) then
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
        editor.extraNegative:SetPoint("TOPLEFT", editor, "TOPLEFT", 338, -164)
        editor.extraNegative:SetHitRectInsets(0, -54, 0, 0)
        editor.extraNegative:SetChecked(false)
        editor.extraNegativeLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        editor.extraNegativeLabel:SetPoint("LEFT", editor.extraNegative, "RIGHT", 2, 0)
        editor.extraNegativeLabel:SetText("Exclude")
        AddActionHint(editor.extraNegative, "Exclude", "Prevent this trinket from equipping in the selected location.")
        local suggestions = CreateFrame("Frame", nil, editor, "BackdropTemplate")
        Trink:CaptureOptionsWheel(suggestions)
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
            self.extraPlaceholder:SetText("Select " .. PLACE_LABELS[category] .. "...")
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
            local current = Trink.db.items[editor.index]
            local choices = current and PlaceChoices(current) or PLACE_CHOICES
            for _, choice in ipairs(choices[category] or {}) do
                names[#names + 1] = choice.value
            end
            if category ~= "raid" and current and choices == PLACE_CHOICES then
                if category == "zone" and current.zoneName then
                    names[#names + 1] = current.zoneName
                end
                for _, place in ipairs(current.extraPlaces or {}) do
                    if place.category == category then names[#names + 1] = place.name end
                end
            end
            if category == "zone" and choices == PLACE_CHOICES then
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
                row:SetWidth(input:GetWidth() - 4)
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
        editor.optionsDivider = editor:CreateTexture(nil, "OVERLAY")
        editor.optionsDivider:SetSize(468, 1)
        editor.optionsDivider:SetColorTexture(1, .82, 0, .35)
        editor.optionsHeading = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        editor.optionsHeading:SetText("Additional options")
        editor.summary = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        editor.summary:SetJustifyH("LEFT")
        editor.summary:SetWidth(468)
        editor.summary:SetWordWrap(true)
        editor.summaryHit = HeadingTooltip(editor, editor.summary)
        editor.summaryHit:SetScript("OnEnter", function(self)
            ShowConditionTooltip(self, Trink.db.items[editor.index])
        end)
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
        editor.done = Button(editor, "Done", 92, 22, 388, -465, function() editor:Hide() end)
        editor.feedback = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        editor.feedback:SetPoint("BOTTOMLEFT", editor, "BOTTOMLEFT", 12, 14)
        editor.feedback:SetWidth(360)
        editor.feedback:SetJustifyH("LEFT")
        editor.feedback:SetTextColor(1, .6, .42)
        AttachFeedbackFade(editor.feedback, editor)
        function editor:RefreshSummary()
            local current = Trink.db.items[self.index]
            if not current or not self.summaryY then return end
            self.summary:SetText(self.emptyPvP == current and "Choose a PvP option or leave PvP off for Manual."
                or RuleSentence(current, self.itemName, self.cooldownReplacement:IsShown()))
            local height = math.ceil(math.max(14, self.summary:GetStringHeight()))
            self.done:ClearAllPoints()
            self.done:SetPoint("TOPLEFT", self, "TOPLEFT", 388, -self.summaryY - height - 12)
            self:SetHeight(self.summaryY + height + 44)
        end
        function editor:RefreshTable()
            local current = Trink.db.items[self.index]
            local restricted = current and PlacesRestrictRule(current)
            local configured = {}
            if current and CanEditPlaces(current) then
                for index, place in ipairs(current.extraPlaces or {}) do
                    configured[#configured + 1] = { category = PLACE_LABELS[place.category],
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
                    row.action = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.action:SetPoint("LEFT", row, "LEFT", 340, 0)
                    row.action:SetWidth(68)
                    row.action:SetJustifyH("LEFT")
                    row:SetScript("OnEnter", function(self)
                        if not self.entry then return end
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(self.entry.category, 1, .82, 0)
                        GameTooltip:AddLine((self.entry.negative and "Exclude: " or "")
                            .. self.entry.value, 1, 1, 1, true)
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", HideOwnedTooltip)
                    row:SetScript("OnHide", HideOwnedTooltip)
                    row.remove = Button(row, "X", 22, 20, 410, -1, function()
                        local active = Trink.db.items[editor.index]
                        local selected = row.entry
                        if not CanEditRule(editor, active) or not selected then return end
                        table.remove(active.extraPlaces, selected.extraIndex)
                        if #active.extraPlaces > 0 then editor.mode = LocationMode(active) end
                        Trink:BalanceRuleSlots(); Trink:RefreshPanel(); Trink:Schedule(0)
                        editor:Refresh()
                    end)
                    self.placeRows[index] = row
                end
                row.entry = data
                row.category:SetText(data.category)
                row.place:SetText(#data.value > 32 and data.value:sub(1, 29) .. "..."
                    or data.value)
                if data.negative then
                    row.action:SetText("Exclude")
                    row.action:SetTextColor(1, .35, .3)
                elseif restricted then
                    row.action:SetText("Limit to")
                    row.action:SetTextColor(1, .82, 0)
                else
                    row.action:SetText("Equip")
                    row.action:SetTextColor(.3, 1, .35)
                end
                row:Show()
            end
            for index = #configured + 1, #self.placeRows do self.placeRows[index]:Hide() end
            self.tableBacking:SetShown(#configured > 0)
            self.tableContent:SetHeight(math.max(self.tableBacking:GetHeight() - 6,
                #configured * 22))
            if self.tableScroll.ScrollBar then self.tableScroll.ScrollBar:SetShown(#configured > 5) end
            self.tableScroll:SetVerticalScroll(math.min(self.tableScroll:GetVerticalScroll(),
                math.max(0, #configured * 22 - (self.tableBacking:GetHeight() - 6))))
        end
        function editor:Refresh()
            local current = Trink.db.items[self.index]
            if not current then self:Hide(); return end
            self.itemName = ReplacementName(current.id)
            self.title:SetText(self.itemName .. " — Equip rules")
            self.icon:SetTexture(C_Item.GetItemIconByID(current.id)
                or GENERIC_TRINKET_ICON)
            local kind = self.emptyPvP == current and "pvp" or RuleType(current)
            local pvp, bg = kind == "pvp", BattlegroundRule(current)
            local world = Trink.PLAYER_TARGET_LABELS[current.environment] ~= nil
            self.pvpBG:SetShown(pvp)
            self.pvpBG:SetChecked(bg ~= nil)
            self.pvpWorld:SetShown(pvp and (world or not Trink:IsRidingTrinket(current.id)))
            self.pvpWorld:SetChecked(world)
            local resetLabel = RuleResetLabel(current)
            if resetLabel then self.resetRule:SetText(resetLabel) end
            self.resetRule:SetShown(resetLabel ~= nil)
            self.kind:SetRuleValue(RuleCaption(current, kind))
            local choice = world and PlayerClassText(current) or BIOME_LABELS[current.environment]
                or Trink.TARGET_LABELS[current.environment]
            self.biome:SetShown(choice ~= nil)
            if choice then self.biome:SetRuleValue(choice) end
            self.conditionLabel:SetText(world and "Enemy classes" or kind == "target" and "Creature type" or kind == "biome" and "Biome"
                or PLACE_LABELS[kind] or "Location")
            self.conditionLabel:SetShown(choice ~= nil or PLACE_LABELS[kind] ~= nil)
            self.movementDelay:Sync(current)
            local riding = Trink:IsRidingRule(current)
            self.unequipOnTarget:SetShown(riding)
            self.unequipOnTarget:SetChecked(current.unequipOnTarget == true)
            local checks, pendingInfo = {}, false
            for _, setting in ipairs(ITEM_OPTIONS) do
                local control = self[setting.key]
                local applies = setting.applies(current.id, current)
                control:SetShown(applies == true)
                if control == self.cooldownReplacement then
                    self.replacementLabel:SetShown(applies == true)
                    if applies then
                        control:SetRuleValue(CooldownLabel(current.id, current))
                    end
                else
                    control:SetChecked(applies == true and setting.checked(Trink.db, current.id, current))
                    if applies then checks[#checks + 1] = control end
                end
                if applies == nil then pendingInfo = true end
            end
            if riding then checks[#checks + 1] = self.unequipOnTarget end
            if pendingInfo then self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            else self:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
            self.place:SetShown(kind == "zone")
            self.here:SetShown(kind == "zone")
            local hasPicker = bg ~= nil or (current.environment == "instance" and PLACE_LABELS[kind] ~= nil)
            self.pick:SetShown(hasPicker)
            if hasPicker then
                local picker = bg or current
                self.pick:SetRuleValue(picker.instanceName and picker.instanceName ~= ""
                    and picker.instanceName or picker.instanceID and "Instance #" .. picker.instanceID
                    or "Choose a " .. (bg and "battleground" or PLACE_LABELS[kind]:lower()))
            end
            if kind == "zone" and not self.place:HasFocus() then
                self.suppressSuggest = true
                self.place:SetText(current.zoneName or "")
                self.suppressSuggest = false
            end
            local choices = PlaceChoices(current)
            local visible = {}
            if CanEditPlaces(current) and (not pvp or world or #(current.extraPlaces or {}) > 0 or self.parkedPlaces) then
                for _, category in ipairs(PLACE_TABS) do
                    if #choices[category] > 0 then visible[#visible + 1] = category end
                end
            end
            local canChoose = #visible > 0
            self.mode = self.mode or LocationMode(current)
            local expanded = canChoose and self.mode ~= "any"
            local mixed = expanded and self.mode == "mixed"
            if not canChoose or not choices[self.extraCategoryValue] or #choices[self.extraCategoryValue] == 0
                or self.placeOptions ~= choices then
                self.extraCategoryValue = visible[1] or "zone"
                self.extraPlace:SetText("")
                self.extraNegative:SetChecked(false)
                self.pendingInstanceID = nil
                self.zoneSuggestions:Hide()
            end
            self.placeOptions = choices
            self.extraHeading:SetShown(canChoose)
            self.extraHeadingHit:SetShown(canChoose)
            self.locationMode:SetShown(canChoose)
            if canChoose then
                for _, option in ipairs(LocationChoices(current, self.mode)) do
                    if option.value == self.mode then self.locationMode:SetRuleValue(option.label) end
                end
                if world then
                    self.extraHeadingHit.description = "Choose which zones this rule applies in."
                elseif kind == "places" then
                    self.extraHeadingHit.description = "Choose where to equip this trinket. Exclusions take priority."
                elseif PlacesRestrictRule(current) then
                    self.extraHeadingHit.description = "Limit where this rule applies. The equip condition must still match."
                else
                    self.extraHeadingHit.description = "Add places where the trinket also equips or exclude places entirely."
                end
            end
            self.extraPlace:SetShown(expanded)
            self.extraHere:SetShown(expanded)
            self.add:SetShown(expanded)
            self.extraNegative:SetShown(mixed)
            self.extraNegativeLabel:SetShown(mixed)
            self:UpdatePlaceControl()
            for _, category in ipairs(PLACE_TABS) do
                local tab = self.tabs[category]
                local available = expanded and #choices[category] > 0
                local selected = available and self.extraCategoryValue == category
                tab:SetShown(available)
                tab.selected:SetShown(selected)
                tab:SetEnabled(available and not selected)
                tab.label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
            end
            local function Move(widget, x, y)
                widget:ClearAllPoints()
                widget:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
            end
            local legacyMount = current.mountedOnly and not Trink:IsRidingTrinket(current.id)
                and kind ~= "mounted" and kind ~= "off"
            self.removeMount:SetShown(legacyMount)
            local movement = self.movementDelay:IsShown()
            local cooldown = self.cooldownReplacement:IsShown()
            local hasOptions = movement or cooldown or #checks > 0 or legacyMount
            local y = 94
            self.topDivider:SetShown(pvp or canChoose or hasOptions)
            Move(self.topDivider, 12, y)
            if pvp then
                y = y + 8
                Move(self.pvpBG, 12, y)
                Move(self.pick, 170, y - 1)
                y = y + 30
                if self.pvpWorld:IsShown() and world then
                    Move(self.pvpWorld, 12, y)
                    y = y + 30
                    Move(self.conditionLabel, 36, y + 5)
                    Move(self.biome, 170, y - 1)
                    y = y + 25
                end
            else
                Move(self.conditionLabel, 244, 45)
                Move(self.biome, 244, 62)
                Move(self.pick, 244, 62)
            end
            if canChoose then
                self.extraHeading:SetFontObject(pvp and "GameFontNormalSmall" or "GameFontNormal")
                Move(self.extraHeading, pvp and 36 or 12, y + (pvp and 6 or 12))
                Move(self.locationMode, pvp and 170 or 149, y + (pvp and 0 or 6))
                y = y + (pvp and 32 or 38)
            end
            if expanded then
                for index, category in ipairs(visible) do
                    local left = math.floor((index - 1) * 472 / #visible)
                    self.tabs[category]:SetWidth(math.floor(index * 472 / #visible) - left - 4)
                    Move(self.tabs[category], 12 + left, y)
                end
                y = y + 30
                Move(self.extraHere, 12, y)
                Move(self.extraPlace, 80, y)
                self.extraPlace:SetWidth(mixed and 224 or 312)
                Move(self.extraPick, mixed and 304 or 392, y)
                Move(self.extraNegative, 338, y + 1)
                Move(self.add, 422, y)
                y = y + 32
                local count = #(current.extraPlaces or {})
                if count > 0 then
                    local tableHeight = 6 + math.min(5, count) * 22
                    self.tableBacking:SetHeight(tableHeight)
                    Move(self.tableBacking, 12, y)
                    y = y + tableHeight + 10
                end
            end
            self:RefreshTable()
            -- A legacy battleground's additional locations stay directly under
            -- its map, above the unchecked open-world option.
            if self.pvpWorld:IsShown() and not world then
                Move(self.pvpWorld, 12, y)
                y = y + 30
            end
            self.optionsDivider:SetShown((pvp or canChoose) and hasOptions)
            self.optionsHeading:SetShown(hasOptions)
            if hasOptions then
                Move(self.optionsDivider, 12, y)
                Move(self.optionsHeading, 12, y + 10)
                y = y + 30
                if cooldown then
                    Move(self.replacementLabel, 12, y + 6)
                    Move(self.cooldownReplacement, 149, y)
                    y = y + 28
                end
                if movement then
                    local slider = self.movementDelay
                    Move(slider, 254, y + 19)
                    slider.caption:ClearAllPoints()
                    slider.caption:SetPoint("TOP", self, "TOPLEFT", 362, -y)
                    if checks[1] then Move(checks[1], 12, y + 10) end
                    y = y + 50
                elseif #checks > 0 then
                    for i, check in ipairs(checks) do
                        Move(check, i == 1 and 12 or 244, y)
                    end
                    y = y + 26
                end
                if legacyMount then
                    Move(self.removeMount, 12, y)
                    y = y + 28
                end
                y = y + 6
            end
            Move(self.lowerDivider, 12, y)
            self.summaryY = y + 11
            Move(self.summary, 12, self.summaryY)
            self:RefreshSummary()
        end
        ruleEditor = editor
        panel.ruleEditor = editor
        editor:Hide()
    end
    ruleEditor:ResetPvP()
    ruleEditor:ResetLocationPicker()
    SetFeedback(ruleEditor.feedback, "")
    SetFeedback(message, "")
    ruleEditor.index = row.index
    ruleEditor.itemID = entry.id
    ruleEditor:Refresh()
    ruleEditor:Show()
    ruleEditor:Raise()
end

function Trink:OpenTravelTrinket(id)
    if not panel or not panel:IsShown() or InCombatLockdown() or self.bankTransfer then return end
    for index, entry in ipairs(self.db.items) do
        if id == entry.id then OpenRuleEditor({ index = index }); return end
    end
    for _, slot in ipairs({13, 14}) do
        if id == self.db.defaults[slot] then
            overrideTabs.enabled:GetScript("OnClick")(overrideTabs.enabled)
            OpenDefaultMenu(defaultPreviews[slot])
            return
        end
    end
    ShowMessage("Add " .. ReplacementName(id) .. " to Active Trinkets to edit its rule.")
end

local dragPreview, dragMarker, dragDestination

local function ContainsCursor(frame, cursorX, cursorY)
    local scale = frame:GetEffectiveScale()
    local x, y = cursorX / scale, cursorY / scale
    local left, top = frame:GetLeft(), frame:GetTop()
    return left and top and x >= left and x <= left + frame:GetWidth()
        and y <= top and y >= top - frame:GetHeight()
end

local function DefaultDragTarget(cursorX, cursorY)
    if listView ~= "enabled" or ContainsCursor(scroll, cursorX, cursorY) then return nil end
    for _, slot in ipairs({ 13, 14 }) do
        if ContainsCursor(defaultPreviews[slot], cursorX, cursorY) then return slot end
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
    if dragSource then
        local source = dragSource.frame
        source:SetAlpha(dragSource.slot and not source.available and .55 or 1)
        dragSource.owner:SetScript("OnUpdate", nil)
    end
    if listBacking then listBacking.dropOutline:Hide() end
    if dragPreview then dragPreview:Hide() end
    if dragMarker then dragMarker:Hide() end
    for _, slot in ipairs({ 13, 14 }) do
        local preview = defaultPreviews[slot]
        if preview and preview.dropOutline then preview.dropOutline:Hide() end
    end
    dragSource, dragDestination = nil, nil
end

local function UpdateRowDrag(_, elapsed)
    if not dragSource or InCombatLockdown() or not scroll:IsShown() or GetCursorInfo() then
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
        defaultPreviews[slot].dropOutline:SetShown(slot == targetSlot and slot ~= dragSource.slot)
    end
    if dragSource.slot then
        -- Defaults always append, including drops on the footer or empty list.
        dragDestination = not targetSlot and Trink:AutoTrinketsEnabled() and ContainsCursor(listBacking, cursorX, cursorY)
        listBacking.dropOutline:SetShown(dragDestination)
        return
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
        math.floor((content:GetTop() - y - (panel.trinketOffset or 0)) / ROW_STEP + .5)))
    local before = boundary + 1
    dragDestination = math.max(1, math.min(count, before - (dragSource.display < before and 1 or 0)))
    dragMarker:ClearAllPoints()
    dragMarker:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -boundary * ROW_STEP - (panel.trinketOffset or 0))
    dragMarker:SetWidth(content:GetWidth())
    dragMarker:Show()
end

local function BeginRowDrag(row, slot)
    if dragSource or InCombatLockdown() or GetCursorInfo() then return end
    local id = slot and row.itemID or Trink.db.items[row.index].id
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
    dragSource = { frame = row, owner = slot and row or row.item, id = id,
        slot = slot, index = row.index, display = row.displayIndex }
    dragPreview.icon:SetTexture(row.icon:GetTexture())
    dragPreview.name:SetText(slot and ReplacementName(id) or row.name:GetText())
    dragPreview:Show()
    row:SetAlpha(.6)
    ClearHoverPreview()
    GameTooltip:Hide()
    dragSource.owner:SetScript("OnUpdate", UpdateRowDrag)
    UpdateRowDrag(nil, 0)
end

FinishRowDrag = function()
    if not dragSource then return end
    UpdateRowDrag(nil, 0)
    if not dragSource then return end
    local from, to = dragSource, dragDestination
    local cursorX, cursorY = GetCursorPosition()
    local targetSlot = DefaultDragTarget(cursorX, cursorY)
    ClearRowDrag()
    if from.slot then
        if Trink.db.defaults[from.slot] ~= from.id then return end
        if to then AddToActive(from.id)
        elseif targetSlot and targetSlot ~= from.slot then AssignDefault(targetSlot, from.id) end
        return
    end
    local entry = Trink.db.items[from.index]
    if not entry or entry.id ~= from.id then return end
    if targetSlot then AssignDefault(targetSlot, entry.id)
    elseif to then Trink:MoveRule(from.index, VisibleIndices()[to]) end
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
        GameTooltip:SetText(direction == -1 and "Increase priority" or "Decrease priority", 1, .82, 0)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local ENABLED_LEFT, ITEM_LEFT, BADGE_LEFT = 36, 70, 242
local ITEM_WIDTH, RULE_LEFT, RULE_WIDTH = BADGE_LEFT - ITEM_LEFT - 6, 286, 240
local SLOT_LEFT = RULE_LEFT + RULE_WIDTH + 10
local PRIORITY_LEFT = SLOT_LEFT + 62
local AUTO_BANK_LEFT = SLOT_LEFT + 88

local function LayoutRow(row, delta, nameExtra, itemWidth)
    row:SetWidth(BASE_ROW_WIDTH + delta)
    row.item:SetWidth(itemWidth)
    row.name:SetWidth(itemWidth - 33)
    local ruleWidth = RULE_WIDTH + delta - nameExtra
    MoveRowControl(row.rule, row, RULE_LEFT + nameExtra, 0)
    row.rule:SetWidth(ruleWidth)
    row.condition:SetWidth(ruleWidth - 8)
    row.detail:SetWidth(ruleWidth - 8)
    UpdateRuleHitArea(row)
    local slotLeft = SLOT_LEFT + delta
    row.dragGap:SetWidth(slotLeft - (listView == "disabled" and 8 or 0) - ITEM_LEFT - itemWidth)
    MoveRowControl(row.slot, row, slotLeft, -8)
    row.bankLocation:ClearAllPoints()
    row.bankLocation:SetPoint("LEFT", row, "LEFT", slotLeft - 8, 0)
    MoveRowControl(row.bankStore, row, slotLeft + 48, -8)
    MoveRowControl(row.autoBank, row, AUTO_BANK_LEFT + delta, -9)
    MoveRowControl(row.up, row, PRIORITY_LEFT + delta, -8)
    MoveRowControl(row.down, row, PRIORITY_LEFT + 22 + delta, -8)
    MoveRowControl(row.remove, row, row:GetWidth() - row.remove:GetWidth(), -8)
end

local function ShowBankHint(owner, entry, location)
    if dragSource or not entry or (location ~= "In bank" and location ~= "Missing") then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if location == "Missing" then
        GameTooltip:SetText("Missing", 1, .82, 0)
        GameTooltip:AddLine("This trinket was not found in your bags, equipment or bank.", 1, 1, 1, true)
    elseif entry.recoverOnBankOpen then
        GameTooltip:SetText("Pickup queued", 1, .82, 0)
        GameTooltip:AddLine("This trinket will be retrieved on your next bank visit.", 1, 1, 1, true)
    else
        GameTooltip:SetText("In bank", 1, .82, 0)
        if Trink:CharacterBankOpen() then
            TooltipAction("Tick Enable to move this trinket to your bags.")
        elseif Trink:BankOpen() then
            TooltipAction("Open your character bank, then tick Enable.")
        else
            TooltipAction("Tick Enable and save to collect it on your next bank visit.")
        end
    end
    GameTooltip:Show()
end

local function MovePriority(row, step)
    local items = Trink.db.items
    local entry = items[row.index]
    if not entry or not entry.enabled or entry.environment == "off" then return end
    for target = row.index + step, step > 0 and #items or 1, step do
        local other = items[target]
        if other.enabled and other.environment ~= "off" then
            Trink:MoveRule(row.index, target, true)
            return
        end
    end
end

local function SetEntryEnabled(entry, enabled)
    entry.enabled = enabled
    if not enabled then entry.recoverOnBankOpen = nil end
    Trink:BalanceRuleSlots()
    Trink:RefreshPanel()
    Trink:Schedule(0)
end

-- Keep confirmations above the editor and block clicks on the list underneath.
local function CreatePanelPrompt(name, title)
    local shield = CreateFrame("Frame", nil, panel)
    shield:SetAllPoints(panel)
    shield:SetFrameStrata("FULLSCREEN_DIALOG")
    shield:SetFrameLevel(panel:GetFrameLevel() + 60)
    shield:EnableMouse(true)
    Trink:CaptureOptionsWheel(shield)
    shield:Hide()
    local prompt = CreateFrame("Frame", name, panel, "BasicFrameTemplateWithInset")
    Trink:CaptureOptionsWheel(prompt)
    prompt:SetSize(420, 150)
    prompt:SetPoint("CENTER", panel, "CENTER")
    prompt:SetFrameStrata("FULLSCREEN_DIALOG")
    prompt:SetFrameLevel(shield:GetFrameLevel() + 1)
    prompt:SetClampedToScreen(true)
    prompt.TitleText:SetText(title)
    local help = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    help:SetPoint("TOPLEFT", prompt, "TOPLEFT", 20, -42)
    help:SetPoint("TOPRIGHT", prompt, "TOPRIGHT", -20, -42)
    prompt.help = help
    function prompt:Action(label, x, action)
        local button = Button(self, label, 115, 26, x, -100, action)
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", x, 18)
        return button
    end
    local function cancel() prompt:Hide() end
    prompt.cancel = prompt:Action("Cancel", 284, cancel)
    prompt.CloseButton:SetScript("OnClick", cancel)
    prompt:SetScript("OnShow", function() shield:Show() end)
    prompt:SetScript("OnHide", function() shield:Hide() end)
    prompt:Hide()
    return prompt
end

local function RequestRemoval(index, gear, gearName, gearEnabled, gearAction)
    if InCombatLockdown() or not Trink.editingOptions or not panel:IsShown()
        or (savePrompt and savePrompt:IsShown()) then return end
    if Trink.bankTransfer then ShowMessage("Wait for the bank transfer to finish."); return end
    local entry = gear or Trink.db.items[index]
    if not entry then return end
    if not Trink.removePrompt then
        local prompt = CreatePanelPrompt("TrinkRemovePrompt", "Remove from Trink")
        local function confirm(disable)
            if not prompt:IsShown() then return end
            local target, position, action = prompt.entry, prompt.index, prompt.gearAction
            prompt:Hide()
            if action then action(disable); return end
            if InCombatLockdown() or not Trink.editingOptions or not panel:IsShown()
                or not target or Trink.db.items[position] ~= target then return end
            if Trink.bankTransfer then ShowMessage("Wait for the bank transfer to finish."); return end
            if ruleEditor and ruleEditor:IsShown() then
                if ruleEditor.itemID == target.id then
                    ruleEditor:Hide()
                elseif not disable and ruleEditor.index > position then
                    ruleEditor.index = ruleEditor.index - 1
                end
            end
            if disable then SetEntryEnabled(target, false)
            else Trink:RemoveItem(position) end
        end
        prompt.remove = prompt:Action("Remove", 20, function() confirm(false) end)
        prompt.disable = prompt:Action("Disable", 152, function() confirm(true) end)
        prompt:HookScript("OnHide", function(self) self.entry, self.index, self.gearAction = nil, nil, nil end)
        Trink.removePrompt = prompt
    end
    local prompt = Trink.removePrompt
    if prompt:IsShown() then return end
    prompt.entry, prompt.index, prompt.gearAction = entry, index, gearAction
    local enabled = gear and gearEnabled or not gear and entry.enabled
    prompt.help:SetText("Remove " .. (gearName or ReplacementName(entry.id)) .. " from Trink"
        .. (enabled and " or disable it and keep its settings?" or "?"))
    prompt.disable:SetShown(enabled)
    prompt:SetWidth(enabled and 420 or 288)
    prompt.cancel:ClearAllPoints()
    prompt.cancel:SetPoint("BOTTOMLEFT", prompt, "BOTTOMLEFT", enabled and 284 or 152, 18)
    prompt:Show()
end

local function ShowRowDragHint(owner)
    if dragSource or InCombatLockdown() or GetCursorInfo() then return end
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", 6, 10)
    GameTooltip:SetText(listView == "disabled" and "Drag to reorder."
        or "Drag to reorder or move to a default slot.", 1, 1, 1)
    GameTooltip:Show()
end

local function MakeRow(index)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(BASE_ROW_WIDTH, ROW_HEIGHT)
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
    row.item:SetSize(ITEM_WIDTH, ROW_HEIGHT)
    row.item:SetPoint("LEFT", row, "LEFT", ITEM_LEFT, 0)
    row.item:EnableMouse(true)
    row.item:SetScript("OnEnter", function(self)
        if dragSource or (row.link and row.link:IsShown() and row.link:IsMouseOver())
            or (row.ride and row.ride:IsShown() and row.ride:IsMouseOver()) then return end
        local entry = Trink.db.items[row.index]
        if entry and entry.enabled then PreviewConditionalPair(row, entry) end
        ShowRowDragHint(self)
    end)
    row.item:SetScript("OnLeave", function(self)
        HideOwnedTooltip(self)
        if row.item:IsMouseOver() or row.iconHit and row.iconHit:IsMouseOver() then return end
        ClearHoverPreview()
    end)
    -- The space past the name sits behind badges and the rule's text.
    row.dragGap = CreateFrame("Frame", nil, row)
    row.dragGap:SetPoint("TOPLEFT", row.item, "TOPRIGHT")
    row.dragGap:SetHeight(ROW_HEIGHT)
    row.dragGap:EnableMouse(true)
    row.dragGap:SetScript("OnEnter", ShowRowDragHint)
    row.dragGap:SetScript("OnLeave", HideOwnedTooltip)
    for _, area in ipairs({ row.item, row.dragGap }) do
        area:SetScript("OnHide", HideOwnedTooltip)
        area:RegisterForDrag("LeftButton")
        area:SetScript("OnDragStart", row:GetScript("OnDragStart"))
        area:SetScript("OnDragStop", FinishRowDrag)
        area:SetScript("OnMouseUp", row:GetScript("OnMouseUp"))
    end
    row:SetScript("OnHide", function()
        if dragSource and dragSource.frame == row then ClearRowDrag() end
        if hoverSource == row then ClearHoverPreview() end
    end)
    row.number = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.number:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.number:SetWidth(21)
    row.number:SetJustifyH("RIGHT")
    row.icon = row.item:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", row.item, "LEFT", 0, 0)
    row.item:SetHitRectInsets(row.icon:GetWidth(), 0, 0, 0)
    row.hoverGlow = MakeHoverGlow(row.item, row.icon, 28)
    row.iconHit = CreateFrame("Frame", nil, row.item)
    row.iconHit:SetSize(28, 28)
    row.iconHit:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
    row.iconHit:SetFrameLevel(row.item:GetFrameLevel() + 1)
    row.iconHit:EnableMouse(true)
    row.iconHit:SetScript("OnEnter", function(self)
        if dragSource then return end
        local entry = Trink.db.items[row.index]
        if not entry then return end
        if entry.enabled and hoverSource ~= row then PreviewConditionalPair(row, entry) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        Trink:SetTrinketDetails(GameTooltip, entry.id)
        AddCooldownHint(entry.id, entry)
        if not entry.enabled then
            GameTooltip:AddLine("Disabled — " .. row.bankLocation:GetText(), 1, 1, 1, true)
        elseif entry.recoverOnBankOpen then
            GameTooltip:AddLine("Pickup queued for your next bank visit.", 1, 1, 1, true)
        elseif row.unbound then
            GameTooltip:AddLine("Bind this trinket to start using it.", 1, 1, 1, true)
        elseif not row.available then
            GameTooltip:AddLine("Not carried. Equip this trinket or keep it in your bags.", 1, 1, 1, true)
        end
        if row.backup then
            local label = entry.slotMode == "auto" and "Backup"
                or "Backup for Slot " .. (entry.slot - 12)
            GameTooltip:AddLine(label .. " — used when higher priority trinkets are unavailable.",
                1, 1, 1, true)
        elseif entry.enabled and row.available and entry.environment == "off" then
            TooltipAction(ManualHint(entry))
        end
        GameTooltip:Show()
    end)
    row.iconHit:SetScript("OnHide", HideOwnedTooltip)
    row.iconHit:SetScript("OnLeave", function(self)
        HideOwnedTooltip(self)
        if not row.item:IsMouseOver() then ClearHoverPreview() end
    end)
    row.iconHit:RegisterForDrag("LeftButton")
    row.iconHit:SetScript("OnDragStart", function() BeginRowDrag(row) end)
    row.iconHit:SetScript("OnDragStop", FinishRowDrag)
    row.iconHit:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    row.name = row.item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.item, "LEFT", 33, 0)
    row.name:SetJustifyH("LEFT")
    row.bindButton = BindButton(row.item, function()
        local entry = Trink.db.items[row.index]
        if entry and entry.enabled then
            BindTrinket(entry.id, entry.slotMode == "fixed" and entry.slot or nil)
        end
    end)
    row.bindButton:SetPoint("TOPLEFT", row.item, "TOPLEFT", 33, -19)
    row.link = CreateFrame("Frame", nil, row)
    row.link:SetSize(18, 18)
    row.link:SetFrameLevel(row.item:GetFrameLevel() + 2)
    row.link:EnableMouse(true)
    row.link.text = row.link:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.link.text:SetAllPoints(row.link)
    row.link.text:SetText("BR")
    row.link.text:SetJustifyH("LEFT")
    row.link:SetScript("OnEnter", function(self)
        ShowBuffRagBadgeTooltip(self, Trink.db.items[row.index])
    end)
    row.link:SetScript("OnLeave", HideOwnedTooltip)
    row.link:SetScript("OnHide", HideOwnedTooltip)
    row.ride = LinkedBadge(row, "gear")
    row.ride:SetPoint("TOPLEFT", row.item, "TOPRIGHT", 6, -11)
    row.ride:SetFrameLevel(row.item:GetFrameLevel() + 2)

    row.enabled = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.enabled:SetSize(22, 22)
    row.enabled:SetPoint("TOPLEFT", row, "TOPLEFT", ENABLED_LEFT, -9)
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
        SetEntryEnabled(entry, self:GetChecked() == true)
    end)
    row.enabled:SetScript("OnEnter", function(self)
        local entry = Trink.db.items[row.index]
        if entry and not row.available then ShowBankHint(self, entry, Trink:ItemLocation(entry.id)) end
    end)
    row.enabled:SetScript("OnLeave", HideOwnedTooltip)
    row.enabled:SetScript("OnHide", HideOwnedTooltip)
    row.enabled:HookScript("OnClick", HideOwnedTooltip)
    row.bankLocation = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.bankLocation:SetWidth(54)
    row.bankLocation:SetJustifyH("LEFT")
    local locationHit = CreateFrame("Frame", nil, row)
    row.bankLocationHit = locationHit
    locationHit:SetAllPoints(row.bankLocation)
    locationHit:EnableMouse(true)
    locationHit:RegisterForDrag("LeftButton")
    locationHit:SetScript("OnDragStart", row:GetScript("OnDragStart"))
    locationHit:SetScript("OnDragStop", FinishRowDrag)
    locationHit:SetScript("OnMouseUp", row:GetScript("OnMouseUp"))
    locationHit:SetScript("OnEnter", function(self)
        ShowBankHint(self, Trink.db.items[row.index], row.bankLocation:GetText())
    end)
    locationHit:SetScript("OnLeave", HideOwnedTooltip)
    locationHit:SetScript("OnHide", HideOwnedTooltip)
    row.bankStore = Button(row, "Store", 38, 24, SLOT_LEFT + 48, -8, function()
        local ok, reason = Trink:StoreDisabledItem(row.index)
        ShowMessage(reason or (ok and "Stored trinket in bank."))
    end)
    AddActionHint(row.bankStore, "Store in bank", "Move this trinket into your character bank.")
    row.autoBank = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.autoBank:SetSize(22, 22)
    row.autoBank:SetScript("OnClick", function(self)
        local entry = Trink.db.items[row.index]
        if not entry or InCombatLockdown() then
            self:SetChecked(entry and entry.autoStoreInBank ~= false)
            return
        end
        entry.autoStoreInBank = self:GetChecked() == true
        Trink:RefreshPanel()
    end)
    AddActionHint(row.autoBank, "Auto-bank", "Automatically store this trinket when you visit your character bank.")
    -- Both lines share a click target. Dragging must not open the editor on release.
    local rule = CreateFrame("Button", nil, row)
    row.rule = rule
    rule:SetFrameLevel(row.dragGap:GetFrameLevel() + 1)
    rule:SetHeight(ROW_HEIGHT)
    rule:RegisterForClicks("LeftButtonUp")
    rule:RegisterForDrag("LeftButton")
    row.condition = rule:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.condition:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "")
    row.condition:SetJustifyH("LEFT")
    row.condition:SetWordWrap(false)
    row.detail = rule:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
    row.detail:SetPoint("LEFT", rule, "LEFT", 0, -7)
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)
    local function LeaveRule(self)
        row.ruleHovered = nil
        PaintRule(row)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    rule:SetScript("OnEnter", function(self)
        if dragSource then return end
        row.ruleHovered = true
        PaintRule(row)
        ShowConditionTooltip(self, Trink.db.items[row.index], true)
    end)
    rule:SetScript("OnLeave", LeaveRule)
    rule:SetScript("OnHide", LeaveRule)
    rule:SetScript("OnMouseDown", function(self) self.dragged = nil end)
    rule:SetScript("OnDragStart", function(self)
        self.dragged = true
        LeaveRule(self)
        BeginRowDrag(row)
    end)
    rule:SetScript("OnDragStop", FinishRowDrag)
    rule:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishRowDrag() end
    end)
    rule:SetScript("OnClick", function(self)
        if self.dragged or dragSource or InCombatLockdown() then return end
        LeaveRule(self)
        OpenRuleEditor(row)
    end)
    row.slot = Button(row, "Auto", 56, 24, SLOT_LEFT, -8, function(self)
        local entry = Trink.db.items[row.index]
        if not entry or not entry.enabled or entry.environment == "off" or InCombatLockdown() then return end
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
            GameTooltip:SetText("Auto slot", 1, .82, 0)
            GameTooltip:AddLine("Uses either slot. Prefers to replace a passive trinket. Ties go to Slot 2.", 1, 1, 1, true)
        else
            GameTooltip:SetText("Uses Slot " .. (entry.slot - 12) .. " only", 1, .82, 0)
            TooltipAction("Select Auto to allow either slot.")
        end
        if row.plannedSlot then
            GameTooltip:AddLine("Planned for Slot " .. (row.plannedSlot - 12) .. ".", 1, 1, 1, true)
        elseif row.unbound then
            GameTooltip:AddLine("Bind this trinket to activate its rule.", 1, 1, 1, true)
        elseif not row.available then
            GameTooltip:AddLine("Not carried. This rule is inactive.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    row.slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.manualSlot = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.manualSlot:SetPoint("CENTER", row.slot, "CENTER", 0, 0)
    row.manualSlot:SetText("—")
    row.up = ReorderArrow(row, PRIORITY_LEFT, -1, function() MovePriority(row, -1) end)
    row.down = ReorderArrow(row, PRIORITY_LEFT + 22, 1, function() MovePriority(row, 1) end)
    row.remove = Button(row, "X", 22, 24, BASE_ROW_WIDTH - 22, -8, function()
        HideOwnedTooltip(row.remove)
        RequestRemoval(row.index)
    end)
    row.remove:SetScript("OnEnter", function(self)
        local entry = Trink.db.items[row.index]
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Remove from Trink", 1, .82, 0)
        GameTooltip:AddLine(ReplacementName(entry.id) .. " will not be deleted.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.remove:SetScript("OnLeave", HideOwnedTooltip)
    row.remove:SetScript("OnHide", HideOwnedTooltip)
    rows[index] = row
    return row
end

local function LayoutPanel()
    local width = panel:GetWidth()
    panel.banner:SetWidth(width - 8)
    local tabWidth = (width - 48 - 8) / 3
    for index, view in ipairs({ "enabled", "gear", "disabled" }) do
        local tab = overrideTabs[view]
        tab:ClearAllPoints()
        tab:SetSize(tabWidth, 24)
        tab:SetPoint("TOPLEFT", panel, "TOPLEFT", 24 + (index - 1) * (tabWidth + 4), -TABS_TOP)
    end
    local cardWidth = (width - 60) / 2
    for slot, preview in pairs(defaultPreviews) do
        preview:SetWidth(cardWidth)
        preview:ClearAllPoints()
        preview:SetPoint("TOPLEFT", panel, "TOPLEFT", slot == 13 and 24 or 36 + cardWidth, -TABS_TOP - 76)
        local label = defaultLabels[slot]
        if label then
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", panel, "TOPLEFT", slot == 13 and 24 or 36 + cardWidth, -TABS_TOP - 60)
        end
    end
    defaultDivider:SetWidth(width - 48)
    overrideDivider:SetWidth(width - 48)
    PositionSectionDivider(defaultDivider, 24, -TABS_TOP - 52)
    Trink:RefreshPanel()
end

local function UpdateListHint(itemCount, viewportHeight, hint)
    emptyLabel:SetShown(hint ~= nil)
    if not hint then return end
    emptyLabel:SetText(hint)
    emptyLabel:ClearAllPoints()
    if itemCount == 0 then
        emptyLabel:SetPoint("CENTER", listBacking, "CENTER", 0, 0)
        emptyLabel:SetSize(content:GetWidth(), viewportHeight)
    else
        emptyLabel:SetPoint("BOTTOM", listBacking, "BOTTOM", 0, 6)
        emptyLabel:SetSize(content:GetWidth(), DROP_HINT_HEIGHT)
    end
end

local function LayoutLowerSection(itemCount, hint, showFeatures, gearRows, ignored)
    local gear = listView == "gear"
    local disabled = listView == "disabled"
    local totalsHeight = 0
    local dividerY = -TABS_TOP - 29
    if gear then
        if not panel.travel then
            panel.travel = Trink:CreateLoadoutTravel(panel)
            panel.travel.header:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -TABS_TOP - 29)
            panel.travel.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 64)
        end
        panel.travel.header:Show()
        panel.travel.footer:Show()
        totalsHeight = panel.travel:Refresh(panel:GetWidth() - 48) + 8
        showFeatures = Trink:LinkTravelTrinkets(gearRows, panel.travel.gear, panel.travel.preview)
        dividerY = dividerY - panel.travel.header:GetHeight()
    elseif panel.travel then
        panel.travel.header:Hide()
        panel.travel.footer:Hide()
    end
    if not gear and not disabled then
        dividerY = -TABS_TOP - 110 - panel.defaultHeight
        overrideHeading:ClearAllPoints()
        overrideHeading:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, dividerY + 23)
    end
    overrideDivider:SetShown(not disabled)
    PositionSectionDivider(overrideDivider, 24, dividerY)
    overrideBlocker:ClearAllPoints()
    overrideBlocker:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, dividerY - 2)
    overrideBlocker:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -20, 64)
    local top = dividerY - 35
    local rowCount = itemCount + #gearRows
    local footer = hint and rowCount > 0 and DROP_HINT_HEIGHT or 0
    local viewportHeight = math.max(1, panel:GetHeight() + top - 70 - footer - totalsHeight)
    panel.trinketOffset = disabled and itemCount > 0 and 28 or 0
    local gearStart = panel.trinketOffset + itemCount * ROW_STEP
    local gearOffset = gearStart + (disabled and #gearRows > 0 and 28 or 0)
    local listHeight = gearOffset + #gearRows * ROW_STEP
    local needsScroll = listHeight > viewportHeight + .5
    local extraWidth = panel:GetWidth() - MIN_WINDOW_WIDTH
    local spare = needsScroll and 0 or 27
    local delta, nameExtra = extraWidth + spare, math.floor(extraWidth * 2 / 3) + spare
    -- An empty badge column gives its width to names without moving Equip when.
    local itemWidth = ITEM_WIDTH + nameExtra + (showFeatures and 0 or RULE_LEFT - BADGE_LEFT)
    panel.featureHeading:SetShown(showFeatures)
    panel.featureHeadingHit:SetShown(showFeatures)
    for _, header in ipairs(headerLabels) do
        local extra = header.move == "name" and nameExtra or header.move == "full" and delta or 0
        local offset = disabled and header.bankOffset or 0
        if header.bankTitle then
            header.label:SetText(disabled and header.bankTitle or gear and header.title == "Slot" and "Bonus" or header.title)
        elseif header.title == "Trinket" then
            header.label:SetText(gear and "Equipment" or disabled and "Item" or "Trinket")
        end
        if header.title == "Priority" then header.label:SetShown(not gear) end
        if gear and header.title == "Slot" then offset = BASE_ROW_WIDTH - 132 - SLOT_LEFT end
        header.label:ClearAllPoints()
        header.label:SetPoint(disabled and header.bankAnchor or "TOPLEFT", panel, "TOPLEFT",
            header.x + extra + offset, dividerY - 11)
    end
    listBacking:ClearAllPoints()
    listBacking:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, top + 5)
    listBacking:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -23, 64 + totalsHeight)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 25, top)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", needsScroll and -55 or -28, 70 + footer + totalsHeight)
    if scroll.ScrollBar then scroll.ScrollBar:SetShown(needsScroll) end
    content:SetWidth(BASE_ROW_WIDTH + delta)
    content:SetHeight(math.max(viewportHeight, listHeight))
    panel.listViewportHeight = viewportHeight
    local limit = math.max(0, listHeight - viewportHeight)
    if not needsScroll or scroll:GetVerticalScroll() > limit then scroll:SetVerticalScroll(limit) end
    UpdateListHint(rowCount, viewportHeight, hint)
    panel.trinketsTitle:SetShown(panel.trinketOffset > 0)
    panel.trinketsTitle:SetText("Trinkets (" .. itemCount .. ")")
    panel.gearTitle:SetShown(gearOffset > gearStart)
    panel.gearTitle:SetText("Travel Gear (" .. #gearRows .. ")")
    panel.gearTitle:ClearAllPoints()
    panel.gearTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -gearStart - 6)
    for index = 1, itemCount do
        local row = rows[index]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -panel.trinketOffset - (index - 1) * ROW_STEP)
        LayoutRow(row, delta, nameExtra, itemWidth)
    end
    panel.gearRows:Render(gearRows, gear and ignored or nil, gearOffset, BASE_ROW_WIDTH + delta,
        nameExtra, disabled, gear and panel.travel.preview, gear and showFeatures and BADGE_LEFT + nameExtra)
end

local function ApplyWindowSize(width, height, anchor)
    local scale = panel:GetEffectiveScale()
    local maxWidth = (UIParent:GetWidth() - 20) / scale
    local maxHeight = (UIParent:GetHeight() - 20) / scale
    width = math.floor(math.min(maxWidth, math.max(MIN_WINDOW_WIDTH, tonumber(width) or MIN_WINDOW_WIDTH)) + .5)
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
    if self.removePrompt and self.removePrompt:IsShown() then self.removePrompt:Hide(); return end
    if self.bankTransfer then ShowMessage("Wait for the bank transfer to finish."); return end
    if not self:OptionsDirty() then self:FinishOptions(false); return end
    if not savePrompt then
        local prompt = CreatePanelPrompt("TrinkSavePrompt", "Unsaved Trink settings")
        prompt.help:SetText("Save your changes before closing?")
        prompt.save = prompt:Action("Save", 20, function() self:FinishOptions(true) end)
        prompt.discard = prompt:Action("Don't save", 152, function() self:FinishOptions(false) end)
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
    local trinkets = listView == "enabled"
    local gear = listView == "gear"
    local enabled = self:AutoTrinketsEnabled()
    autoToggle:SetShown(trinkets)
    autoToggle:SetState(self.db.autoTrinkets ~= false)
    autoToggle:SetEnabled(self.db.enabled)
    overrideHeading:SetShown(trinkets)
    panel.overrideHeadingHit:SetShown(trinkets)
    local tableActive = listView == "disabled" or (gear and self.db.enabled) or (trinkets and enabled)
    local sectionAlpha = tableActive and 1 or .4
    overrideHeading:SetAlpha(sectionAlpha)
    overrideDivider:SetAlpha(sectionAlpha)
    for _, header in ipairs(headerLabels) do header.label:SetAlpha(sectionAlpha) end
    listBacking:SetAlpha(sectionAlpha)
    scroll:SetAlpha(sectionAlpha)
    overrideBlocker:SetShown(not tableActive)
    panel.defaultHeading:SetShown(trinkets)
    panel.defaultHeadingHit:SetShown(trinkets)
    defaultDivider:SetShown(trinkets)
    panel.portrait:SetTexture(self.db.defaults[13]
        and (C_Item.GetItemIconByID(self.db.defaults[13]) or GENERIC_TRINKET_ICON)
        or GENERIC_TRINKET_ICON)
    local activeGear, disabledGear, ignored = self:TravelRows()
    local travel = trinkets and { rows = activeGear }
    local naturalHeight = 0
    for _, slot in ipairs({ 13, 14 }) do
        defaultLabels[slot]:SetShown(trinkets)
        defaultPreviews[slot]:SetShown(trinkets)
        defaultDropTargets[slot]:SetShown(trinkets)
        if trinkets then
            local id = self.db.defaults[slot]
            naturalHeight = math.max(naturalHeight,
                RefreshDefaultPreview(defaultPreviews[slot], id, travel))
        end
    end
    local defaultHeight = math.max(110, math.min(175, math.ceil(naturalHeight + 24)))
    if trinkets and panel.defaultHeight ~= defaultHeight then
        panel.defaultHeight = defaultHeight
        for _, slot in ipairs({ 13, 14 }) do
            local preview = defaultPreviews[slot]
            preview:SetHeight(defaultHeight)
            preview.scroll:SetHeight(defaultHeight - 20)
            RefreshDefaultPreview(preview, self.db.defaults[slot], travel)
        end
    end
    local visible = VisibleIndices()
    local disabled = listView == "disabled"
    local bankOpen = disabled and self:CharacterBankOpen()
    local locations = disabled and {}
    local activeCount, hasBanked = 0, false
    for index, entry in ipairs(self.db.items) do
        if entry.enabled then
            activeCount = activeCount + 1
        elseif disabled then
            locations[index] = self:ItemLocation(entry.id)
            if locations[index] == "In bank" then hasBanked = true end
        end
    end
    local gearRows = gear and activeGear or disabled and disabledGear or {}
    local counts = { enabled = activeCount, gear = #activeGear, disabled = #self.db.items - activeCount + #disabledGear }
    for view, button in pairs(overrideTabs) do
        local selected = view == listView
        button:SetText(button.caption .. " (" .. counts[view] .. ")")
        button.selected:SetShown(selected)
        button:SetEnabled(not selected)
        button.label:SetTextColor(1, selected and .82 or 1, selected and 0 or 1)
    end
    local hint
    if not disabled then
        hint = "Drag and drop an item to add it manually."
    elseif #visible == 0 and #gearRows == 0 then
        hint = "No disabled items."
    elseif #gearRows > 0 then
        for _, entry in ipairs(gearRows) do
            if not entry.carried and self:TravelItemLocation(entry.rule) == "In bank" then
                hasBanked = true
                break
            end
        end
        if hasBanked then
            hint = bankOpen and "Enable an item to retrieve it from the bank."
                or "Enable an item and save to retrieve it on your next bank visit."
        end
    elseif hasBanked then
        hint = bankOpen and "Enable a trinket to retrieve it from the bank."
            or self:BankOpen() and "Switch to your character bank to retrieve trinkets."
            or "Enable a trinket and save to retrieve it on your next bank visit."
    end
    local showFeatures = false
    local planned = self.CurrentRulePlan and self:CurrentRulePlan() or {}
    local seen = {}
    local primary = self.RuleGroupPrimary and self:RuleGroupPrimary()
    for displayIndex, index in ipairs(visible) do
        local entry = self.db.items[index]
        local row = rows[displayIndex] or MakeRow(displayIndex)
        row.index, row.displayIndex = index, displayIndex
        local group = self:RuleGroupKey(entry)
        local slotKey = group and (group .. ":slot" .. entry.slot)
        local location = locations and locations[index]
        row.unbound = self:UnboundTrinket(entry.id) ~= nil
        row.available = location == "Equipped" or location == "In bags"
            or (not disabled and not row.unbound and self:ItemAvailable(entry.id))
        local bind = not disabled and row.unbound
        row.bindButton:SetShown(bind)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.item, "LEFT", 33, bind and 7 or 0)
        row.name:SetWordWrap(not bind)
        if primary then
            row.backup = entry.enabled and row.available and group
                and primary[entry] ~= true or false
        else
            row.backup = entry.enabled and row.available and slotKey and seen[slotKey] == true or false
            if entry.enabled and row.available and slotKey then seen[slotKey] = true end
        end
        row:Show()
        local dim = not row.unbound and (disabled and location == "Missing" or not disabled and not row.available)
        local alpha = dim and .4 or row.backup and .65 or 1
        row.item:SetAlpha(alpha)
        row.number:SetAlpha(alpha)
        row.number:SetText(displayIndex .. ".")
        row.icon:SetTexture(C_Item.GetItemIconByID(entry.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(ReplacementName(entry.id))
        PaintBuffRagBadge(row.link, not disabled and BuffRagBadgeState(entry) or nil)
        PaintTravelGearBadge(row.ride, entry.id, travel, entry)
        local ridingBadge = row.ride:IsShown()
        showFeatures = showFeatures or ridingBadge or row.link:IsShown()
        row.link:ClearAllPoints()
        row.link:SetPoint("TOPLEFT", row.ride, "TOPLEFT", ridingBadge and 20 or 0, 0)
        row.ride:SetAlpha(row.available and entry.enabled and 1 or .55)
        row.enabled:SetChecked(entry.enabled)
        row.enabled:SetEnabled(not InCombatLockdown()
            and not (self.bankTransfer and self.bankTransfer.entry == entry))
        row.plannedSlot = planned[13] == entry and 13 or planned[14] == entry and 14 or nil
        row.slot:SetText(entry.slotMode == "auto" and "Auto" or "Slot " .. (entry.slot - 12))
        UpdateRuleSummary(row, entry)
        row.bankLocation:SetShown(disabled)
        row.bankLocationHit:SetShown(location == "In bank" or location == "Missing")
        if disabled then
            row.bankLocation:SetText(location)
            if location == "Missing" then row.bankLocation:SetTextColor(1, .35, .3)
            elseif location == "In bank" then row.bankLocation:SetTextColor(.45, .8, 1)
            else row.bankLocation:SetTextColor(.35, 1, .45) end
        end
        local canStore = bankOpen and location == "In bags" and not row.unbound
            and not self.bankTransfer and not InCombatLockdown()
        row.bankStore:SetShown(canStore)
        row.bankStore:SetEnabled(canStore)
        row.autoBank:SetShown(disabled)
        row.autoBank:SetChecked(entry.autoStoreInBank ~= false)
        row.autoBank:SetEnabled(not row.unbound and not InCombatLockdown()
            and not (self.bankTransfer and self.bankTransfer.entry == entry))
        local automatic = not disabled and entry.environment ~= "off"
        row.manualSlot:SetShown(not disabled and not automatic)
        row.slot:SetShown(automatic)
        row.up:SetShown(automatic)
        row.down:SetShown(automatic)
    end
    for index = #visible + 1, #rows do rows[index]:Hide() end
    LayoutLowerSection(#visible, hint, showFeatures, gearRows, ignored)
    self:UpdateSaveButton()
    if self.RefreshItemBadges then self:RefreshItemBadges() end
end

-- Keep these builders separate so each stays below WoW's 60-upvalue limit.
local function CreatePanelFrame(db)
    panel = CreateFrame("Frame", "TrinkOptions", UIParent, "BasicFrameTemplateWithInset")
    panel.rows = rows
    panel:SetSize(tonumber(db.windowWidth) or MIN_WINDOW_WIDTH, tonumber(db.windowHeight) or 720)
    panel:SetScale(.9)
    local position = db.windowPosition
    if position and position.point then
        panel:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        panel:SetPoint("CENTER")
    end
    panel:SetClampedToScreen(true)
    -- Keep the list below the rule editor and settings even when the list is raised.
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:Hide()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata(addonName, "Version")
        or GetAddOnMetadata and GetAddOnMetadata(addonName, "Version") or "0.2.63"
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
        GameTooltip:SetText("Trink Settings", 1, .82, 0)
        GameTooltip:Show()
    end)
    settingsButton:SetScript("OnLeave", function()
        settingsIcon:SetAlpha(.8)
        GameTooltip:Hide()
    end)
    panel.settingsButton = settingsButton
    panel:EnableMouse(true)
    Trink:CaptureOptionsWheel(panel)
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
        if Trink.barSettingsWindow and not Trink.resumePanelAfterCombat and not InCombatLockdown() then
            Trink.barSettingsWindow:Hide()
        end
        if Trink.removePrompt then Trink.removePrompt:Hide() end
        if ruleEditor then ruleEditor:Hide() end
        if panel.gearRows and panel.gearRows.editor then panel.gearRows.editor:Hide() end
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
end

local function CreateDefaultSlots()
    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -TABS_TOP - 35)
    heading:SetText("Default trinkets")
    panel.defaultHeading = heading
    panel.defaultHeadingHit = HeadingTooltip(panel, heading,
        "Equipped when no auto-equip rule applies.")
    defaultDivider = SectionDivider(panel, 24, -TABS_TOP - 52)
    for _, slot in ipairs({ 13, 14 }) do
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetText("Slot " .. (slot - 12))
        defaultLabels[slot] = label
        local preview = MakeDefaultPreview(panel, slot)
        preview:RegisterForDrag("LeftButton")
        preview:SetScript("OnDragStart", function(self)
            if not self.itemID then return end
            self.dragged = true
            BeginRowDrag(self, slot)
        end)
        preview:SetScript("OnDragStop", FinishRowDrag)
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
end

local function CreateLoadoutList()
    message = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    message:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 50)
    message:SetWidth(720)
    message:SetJustifyH("LEFT")
    message:SetTextColor(1, .6, .42)
    AttachFeedbackFade(message, panel)
    panel.message = message

    overrideHeading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    overrideHeading:SetText("Auto-equip trinkets")
    panel.overrideHeadingHit = HeadingTooltip(panel, overrideHeading,
        "More specific rules take priority. Trink uses your defaults when no rule applies.")
    overrideDivider = SectionDivider(panel, 24, -TABS_TOP - 29)
    panel.overrideDivider = overrideDivider
    for _, tab in ipairs({ { "enabled", "Active Trinkets" }, { "gear", "Active Travel Gear" }, { "disabled", "Disabled" } }) do
        local view = tab[1]
        local button = OptionsTab(panel, tab[2], function()
            if InCombatLockdown() then return end
            ClearRowDrag()
            ClearHoverPreview()
            if ruleEditor then ruleEditor:Hide() end
            if panel.gearRows and panel.gearRows.editor then panel.gearRows.editor:Hide() end
            listView = view
            scroll:SetVerticalScroll(0)
            Trink:RefreshPanel()
        end)
        button.caption = tab[2]
        overrideTabs[view] = button
    end
    panel.overrideTabs = overrideTabs
    panel.autoLabel = overrideHeading
    autoToggle = Trink:CreateSwitch(panel)
    autoToggle:SetPoint("LEFT", overrideHeading, "RIGHT", 12, 0)
    autoToggle:SetScript("OnClick", function(self)
        if InCombatLockdown() or not self:IsEnabled() then
            self:SetState(Trink.db.autoTrinkets ~= false)
            return
        end
        Trink.db.autoTrinkets = self:GetChecked() == true
        Trink:RefreshPanel()
        Trink:Schedule(0)
    end)
    AddActionHint(autoToggle, "Auto-equip trinkets", "Turn automatic trinket swaps on or off. Travel gear has its own switch.")
    panel.autoToggle = autoToggle
    local headers = {
        { "#", 30 }, { "Active", 25 + ENABLED_LEFT - 11, nil, "Enable", width = 44 },
        { "Trinket", 25 + ITEM_LEFT + 33 }, { "+", 25 + BADGE_LEFT, "name", width = 18 },
        { "Equip when", 25 + RULE_LEFT, "name" },
        { "Slot", 25 + SLOT_LEFT, "full", "Location", -8 },
        { "Priority", 25 + PRIORITY_LEFT, "full", "Auto-bank", AUTO_BANK_LEFT + 11 - PRIORITY_LEFT, "TOP" },
    }
    for _, header in ipairs(headers) do
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetText(header[1])
        if header.width then
            label:SetWidth(header.width)
            label:SetJustifyH("CENTER")
        end
        if header[1] == "+" then
            panel.featureHeading = label
            panel.featureHeadingHit = HeadingTooltip(panel, label,
                "Hover over icons for more information", "Extra features")
        end
        headerLabels[#headerLabels + 1] = { label = label, title = header[1], x = header[2],
            move = header[3], bankTitle = header[4], bankOffset = header[5], bankAnchor = header[6] }
    end

    listBacking = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    listBacking:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    listBacking:SetBackdropColor(.065, .065, .065, 1)
    listBacking:SetBackdropBorderColor(.27, .24, .19, 1)
    MakeDropOutline(listBacking)

    scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(BASE_ROW_WIDTH, 1)
    scroll:SetScrollChild(content)
    panel.trinketsTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.trinketsTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -6)
    panel.gearTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.gearRows = Trink:CreateTravelRows(panel, content, {
        Button = Button, Check = RuleCheckbox, Divider = SectionDivider, Value = RuleValueButton,
        Choose = ChooseFromMenu, Hint = AddActionHint, Message = ShowMessage, BindButton = BindButton,
        LinkedBadge = LinkedBadge,
        places = PLACE_CHOICES, categories = PLACE_TABS, labels = PLACE_LABELS,
        Confirm = function(...) RequestRemoval(nil, ...) end,
    })
    emptyLabel = listBacking:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    emptyLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
    emptyLabel:SetTextColor(.93, .78, .42)
    emptyLabel:SetJustifyH("CENTER")
    emptyLabel:SetJustifyV("MIDDLE")
    local dropTarget = CreateFrame("Frame", nil, panel)
    panel.listDropTarget = dropTarget
    dropTarget:SetAllPoints(listBacking)
    dropTarget:SetFrameLevel(scroll:GetFrameLevel() + 20)
    dropTarget:EnableMouse(false)
    dropTarget:SetScript("OnReceiveDrag", AddFromCursor)
    dropTarget:SetScript("OnMouseDown", AddFromCursor)
    dropTarget:SetScript("OnUpdate", function(self)
        local kind = GetCursorInfo()
        local enabled = kind == "item" and not InCombatLockdown() and
            (listView == "gear" and Trink.db.enabled or Trink:AutoTrinketsEnabled())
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
        GameTooltip:SetText(Trink.db.enabled and "Auto-equip trinkets is off" or "Auto-equip paused", 1, .82, 0)
        TooltipAction(Trink.db.enabled and "Turn on the switch above to edit the table."
            or "Right click the minimap icon or type /trink on to resume.")
        GameTooltip:Show()
    end)
    overrideBlocker:SetScript("OnLeave", function() GameTooltip:Hide() end)
    overrideBlocker:Hide()
    panel.overrideBlocker = overrideBlocker
end

function Trink:CreatePanel()
    if panel then return end
    CreatePanelFrame(self.db)
    CreateDefaultSlots()
    CreateLoadoutList()

    local where = Button(panel, "Where am I?", 110, 27, 24, -685, function() Trink:Where() end)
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
        GameTooltip:SetText("Drag to resize Trink", 1, .82, 0)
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
