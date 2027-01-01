local addonName, Trink = ...

-- Outrider's Gloves also work without the Riding Skill enchant.
Trink.OUTRIDER_GLOVES = 287010
local GEAR = {
    [8] = { enchant = 464, location = "INVTYPE_FEET" },
    [10] = { enchant = 930, location = "INVTYPE_HAND" },
}
local GEAR_SLOTS = { 8, 10 }
local TRAVEL_SLOTS = { 15, 6, 8, 10, 2, 1, 5, 7, 12, 11 }
local RING_SLOTS = { 12, 11 }
local TRAVEL_LOCATIONS = { [15] = "INVTYPE_CLOAK", [6] = "INVTYPE_WAIST", [8] = "INVTYPE_FEET" }
local EXTRA_LOCATIONS = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [5] = "INVTYPE_CHEST",
    [7] = "INVTYPE_LEGS", [10] = "INVTYPE_HAND", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER" }
local SPRY, BELT, CLOAK = 18411, 7052, 273084
local BONUS = {
    clasp = 5, minor = 4, speed = 8, spry = 8, belt = 15, cloak = 33,
    carrot = 3, rose = 7, boots = 4, ridingSkill = 2, outrider = 5, gift = 10,
}
Trink.TRAVEL_BONUSES = BONUS
for _, entry in ipairs(Trink.TRAVEL_EXTRA) do BONUS[entry.key] = entry.bonus end
local RINGS = {
    { key = "clutch", id = 6693, name = "Agamaggan's Clutch", speed = 3,
        zones = { "The Barrens", "Thousand Needles", "Razorfen Kraul", "Razorfen Downs" } },
    { key = "roamer", id = 285089, name = "Swamp Roamer's Band", speed = 3, pair = true,
        zones = { "Dustwallow Marsh", "Swamp of Sorrows" } },
    { key = "nightskulker", id = 273820, name = "Nightskulker Ring", speed = 2,
        zones = { "Duskwood" } },
    { key = "seal", id = 6321, name = "Silverlaine's Family Seal", speed = 2,
        zones = { "Tirisfal Glades", "Silverpine Forest", "Shadowfang Keep" } },
    { key = "predaceous", id = 287043, name = "Predaceous Band", speed = 2, biome = "forest", pair = true },
}
Trink.TRAVEL_RINGS = RINGS
local ringByID = {}
for _, ring in ipairs(RINGS) do
    ringByID[ring.id] = ring
    BONUS[ring.key] = ring.speed
    ring.area = ring.zones and table.concat(ring.zones, ", ") or "Forest & Grassland"
end
local RUN_ENCHANT = { [911] = BONUS.minor, [8737] = BONUS.speed }
local enchants = { [911] = "Minor Speed", [8737] = "Speed", [464] = "Mithril Spurs", [930] = "Riding Skill" }
local travelSets = {}
for _, entry in ipairs(Trink.TRAVEL_EXTRA) do
    if entry.pieces then travelSets[entry.key] = entry end
end
local footCache, settledRide
local SPEED_TRINKETS = { [11122] = true, [274648] = true }
local VERIFY_DELAY = .8
local RETRY_DELAY = 4

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Gift of Galloping is a timed buff. Owning the consumable isn't enough.
function Trink:HasGalloping()
    return self:HasTravelAura(1289654)
end

local function LinkParts(link)
    link = Public(link)
    if type(link) ~= "string" then return nil end
    local key = link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)")
    if not key then return nil end
    local id, enchant = key:match("^item:(%d+):?(%d*)")
    return key, tonumber(id), tonumber(enchant) or 0
end

-- Match a physical piece across equipment, bags and bank. Keep the link key
-- for older clients, but never use an item ID to distinguish two copies.
local function GearGUID(bag, slot)
    if not (C_Item and C_Item.GetItemGUID and ItemLocation) then return end
    local location
    if bag ~= nil and ItemLocation.CreateFromBagAndSlot then
        location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    elseif bag == nil and ItemLocation.CreateFromEquipmentSlot then
        location = ItemLocation:CreateFromEquipmentSlot(slot)
    end
    if not location then return end
    local guid = Public(C_Item.GetItemGUID(location))
    if type(guid) == "string" and guid ~= "" then return guid end
end

Trink.ItemGUID = GearGUID

function Trink:TravelGearIdentity(link, bag, slot)
    local key = LinkParts(link)
    if not key then return end
    local guid = GearGUID(bag, slot)
    return guid or key, key, guid
end

local function Identify(item)
    item.guid = GearGUID(item.bag, item.bagSlot or item.slot)
    item.gearKey = item.guid or item.key
end

function Trink:InvalidateTravelGear()
    footCache, settledRide = nil, nil
    if self.movementState then self.movementState.gearChoice = nil end
end

local function CurrentLink(slot)
    if not GetInventoryItemLink then return nil end
    return Public(GetInventoryItemLink("player", slot))
end

local function EquippedLinkUnknown(slot, key)
    if key then return false end
    if not GetInventoryItemID then return true end
    local id = GetInventoryItemID("player", slot)
    if issecretvalue and issecretvalue(id) then return true end
    return id ~= nil
end

local function BagLink(bag, slot)
    if not (C_Container and C_Container.GetContainerItemLink) then return nil end
    return Public(C_Container.GetContainerItemLink(bag, slot))
end

local function BagSlots(bag)
    if not (C_Container and C_Container.GetContainerNumSlots) then return 0 end
    return Public(C_Container.GetContainerNumSlots(bag)) or 0
end

local function State()
    if type(TrinkDB) ~= "table" then return nil end
    local state = type(TrinkDB.ridingGearState) == "table" and TrinkDB.ridingGearState or {}
    state.managed = type(state.managed) == "table" and state.managed or {}
    state.suspended = type(state.suspended) == "table" and state.suspended or {}
    TrinkDB.ridingGearState = state
    return state
end

-- A bag can contain both a bound pair and an identical tradeable pair.
local function Bound(bag, slot, info)
    local bound = info and Public(info.isBound)
    if bound ~= nil then return bound end
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        return Public(C_Item.IsBound(ItemLocation:CreateFromBagAndSlot(bag, slot)))
    end
end

Trink.TravelItemBound = Bound

-- IsEquippableItem can describe the item type even on cloth-only characters.
local function CanWearLeather()
    if UnitClass then
        local _, class = UnitClass("player")
        class = Public(class)
        if not class or class == "WARLOCK" or class == "MAGE" or class == "PRIEST" then return false end
    end
    return true
end

local function CanWearOutriders()
    return CanWearLeather() and (not UnitLevel or (Public(UnitLevel("player")) or 0) >= 39)
end

-- An enchanted pair of ordinary vendor shoes may never soulbind. Only
-- accept a tradeable item if WoW explicitly reports no binding mechanic.
local function ItemRestrictions(link)
    if not C_Item.GetItemInfo then return end
    local _, _, _, _, level, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(link)
    return Public(bind), Public(level)
end

Trink.TravelItemRestrictions = ItemRestrictions

local function Candidate(slot, link, bag, bagSlot, discover)
    local gear = GEAR[slot]
    local key, id, enchant = LinkParts(link)
    local outrider = slot == 10 and id == Trink.OUTRIDER_GLOVES
    if not gear or not id or (enchant ~= gear.enchant and not outrider) then return nil end
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, location = C_Item.GetItemInfoInstant(id)
    if Public(location) ~= gear.location then return nil end
    if bag ~= nil and C_Item.IsEquippableItem
        and Public(C_Item.IsEquippableItem(link)) == false then return nil end
    local requireBound, unbound, pending
    if bag ~= nil then
        if outrider and not CanWearOutriders() then return nil end
        local bind, required = ItemRestrictions(link)
        if required and UnitLevel and (Public(UnitLevel("player")) or 0) < required then return nil end
        local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, bagSlot))
        local bound = Bound(bag, bagSlot, info)
        requireBound = outrider or bind ~= 0
        if requireBound and bound ~= true then
            pending = bound == nil or (bind == nil and C_Item.GetItemInfo ~= nil)
            unbound = not pending
            -- Manual registration needs the bag location, but neither live
            -- riding selection nor restoration may equip an unbound copy.
            if not discover then return nil, outrider and unbound end
        end
    end
    local name = C_Item.GetItemNameByID and Public(C_Item.GetItemNameByID(id))
        or link:match("%[([^%]]+)%]") or ("Item #" .. id)
    return {
        slot = slot, link = link, key = key, id = id, name = name,
        icon = C_Item.GetItemIconByID and Public(C_Item.GetItemIconByID(id)) or nil,
        equipped = bag == nil, bag = bag, bagSlot = bagSlot, unbound = unbound, pending = pending,
        outrider = outrider, enchanted = enchant == gear.enchant, enchant = enchant, requireBound = requireBound,
    }, outrider and unbound
end

-- The Speed and Minor Speed enchants affect running. Only the
-- inherent bonus on Spry Boots also works in water. None add to the Clasp.
local function FootCandidate(link, bag, bagSlot, waiting, equippedSlot)
    local key, id, enchant = LinkParts(link)
    local ring = ringByID[id]
    local extra = Trink.TRAVEL_ITEMS[id]
    local finger = ring or (extra and extra.slot == 12)
    local slot = finger and (equippedSlot or 12) or extra and extra.slot or id == BELT and 6 or id == CLOAK and 15
        or (id == SPRY or RUN_ENCHANT[enchant]) and 8
    if not slot or not (C_Item and C_Item.GetItemInfoInstant) then return end
    local _, _, _, location, _, _, armor = C_Item.GetItemInfoInstant(id)
    location = Public(location)
    if not location and waiting then
        waiting[id] = true
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    end
    local expected = TRAVEL_LOCATIONS[slot] or EXTRA_LOCATIONS[slot]
    if slot == 16 then expected = id == 284101 and "INVTYPE_WEAPONMAINHAND" or "INVTYPE_2HWEAPON" end
    if not location or (location ~= expected and not (slot == 5 and location == "INVTYPE_ROBE")
        and not (id == 284101 and location == "INVTYPE_WEAPON")) then return end
    local unbound, pending, requireBound
    if bag ~= nil then
        if C_Item.IsEquippableItem and Public(C_Item.IsEquippableItem(link)) == false then return end
        local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, bagSlot))
        local bind, required = ItemRestrictions(link)
        requireBound = bind ~= 0
        if requireBound then
            local bound = Bound(bag, bagSlot, info)
            if bound ~= true then
                pending = bound == nil or (bind == nil and C_Item.GetItemInfo ~= nil)
                unbound = not pending
            end
        end
        required = required or (extra and extra.level) or (id == BELT and 30 or id == CLOAK and 17)
        local level = UnitLevel and Public(UnitLevel("player"))
        if required and (not level or level < required) then return end
        armor = id == SPRY and 2 or extra and extra.armor or Public(armor)
        if slot == 8 and armor and armor > 1 then
            if not UnitClass then return end
            local _, class = UnitClass("player")
            class = Public(class)
            if not class or class == "PRIEST" or class == "WARLOCK" or class == "MAGE" then return end
            if armor >= 3 and (class == "ROGUE" or class == "DRUID") then return end
            if armor == 4 and (class ~= "WARRIOR" and class ~= "PALADIN" or (level or 0) < 40) then return end
            if armor == 3 and (class == "HUNTER" or class == "SHAMAN") and (level or 0) < 40 then return end
        end
    end
    local unusable
    if slot == 16 and bag ~= nil and Trink.TravelWeaponTrained and not Trink:TravelWeaponTrained(id) then
        unusable = "You need training with this weapon."
    end
    return {
        slot = slot, id = id, key = key, link = link, bag = bag, bagSlot = bagSlot, unusable = unusable,
        equipped = bag == nil, requireBound = requireBound, unbound = unbound, pending = pending,
        enchant = enchant, ring = ring, travelKey = extra and extra.key or id == SPRY and "spry" or nil,
        name = C_Item.GetItemNameByID and Public(C_Item.GetItemNameByID(id))
            or link:match("%[([^%]]+)%]") or ("Item #" .. id),
        icon = C_Item.GetItemIconByID and Public(C_Item.GetItemIconByID(id)),
        bonus = ring and ring.speed or id == CLOAK and BONUS.cloak or id == BELT and BONUS.belt
            or id == SPRY and BONUS.spry or RUN_ENCHANT[enchant] or 0,
    }
end

-- Discovery describes physical items. A pair of enchanted Spry Boots is
-- still one item, even when it helps with three different activities.
local function Describe(item, riding)
    Identify(item)
    local extra = Trink.TRAVEL_ITEMS[item.id]
    if item.ring then
        item.travelKey, item.run, item.area = item.ring.key, item.ring.speed, item.ring.area
    elseif extra then
        local source = travelSets[extra.key] or extra
        item[extra.mode], item.area = source.bonus, source.area
        if extra.set then item.setName = source.name end
    elseif item.id == SPRY then
        item.run, item.swim = BONUS.spry, BONUS.spry
    elseif item.id == BELT then
        item.travelKey, item.swim = "belt", BONUS.belt
    elseif item.id == CLOAK then
        item.travelKey, item.swim = "cloak", BONUS.cloak
    end
    item.enchantName = enchants[item.enchant]
    local speed = RUN_ENCHANT[item.enchant]
    if speed then
        item.travelKey = item.travelKey or (item.enchant == 911 and "minor" or "speed")
        if item.travelKey == "grovewalker" or item.travelKey == "froststride" then
            item.run = item.run + speed
        else
            item.run = math.max(item.run or 0, speed)
        end
    end
    if riding then
        item.ridingItem, item.outrider, item.enchanted = true, riding.outrider, riding.enchanted
        local key = riding.outrider and "outrider" or item.slot == 8 and "boots" or "ridingSkill"
        item.travelKey = item.travelKey or key
        if item.travelKey == "wintersaber" then
            item.mounted = item.mounted + BONUS.ridingSkill
        else
            item.mounted = math.max(item.mounted or 0, BONUS[key])
        end
    end
end

local function TravelItem(link, id, enchant, bag, bagSlot, equipped, waiting)
    local item = FootCandidate(link, bag, bagSlot, waiting, equipped)
    local slot = enchant == 464 and 8 or (enchant == 930 or id == Trink.OUTRIDER_GLOVES) and 10
    local riding, unbound
    if slot then riding, unbound = Candidate(slot, link, bag, bagSlot, true) end
    item = item or riding
    if item then Describe(item, riding) end
    return item, unbound
end

local function ScanInventory()
    local inventory = { items = {}, waiting = {}, slots = {} }
    local byIdentity = {}
    local function Read(link, bag, bagSlot, equipped)
        local key, id, enchant = LinkParts(link)
        if equipped then inventory.slots[equipped] = key end
        if not id then return end
        local item, unbound = TravelItem(link, id, enchant, bag, bagSlot, equipped, inventory.waiting)
        if unbound then inventory.unboundOutrider = true end
        if not item then return end
        if item.pending then inventory.waiting[id] = true end
        if item.unusable and item.slot == 16 then inventory.untrained = true end
        local other = byIdentity[item.gearKey]
        if other then item.ambiguous, other.ambiguous = true, true end
        byIdentity[item.gearKey] = item
        inventory.items[#inventory.items + 1] = item
    end
    for _, slot in ipairs(TRAVEL_SLOTS) do Read(CurrentLink(slot), nil, nil, slot) end
    Read(CurrentLink(16), nil, nil, 16)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, BagSlots(bag) do Read(BagLink(bag, slot), bag, slot) end
    end
    return inventory
end

Trink.TravelRuleFields = { "id", "gearKey", "key", "guid", "name", "icon", "link", "enchant",
    "enchantName", "area", "setName", "slot", "travelKey" }

function Trink:WriteTravelRule(item, rule)
    for _, key in ipairs(self.TravelRuleFields) do rule[key] = item[key] end
    rule.bonuses = { run = item.run, swim = item.swim, mounted = item.mounted }
    return rule
end

function Trink:TravelGearRule(item)
    local rules = self.db and self.db.travelItems
    if not rules then return end
    local rule = rules[item.gearKey] or rules[item.key]
    if rule then return rule end
    -- When the client temporarily hides a GUID, don't let a disabled
    -- duplicate become a new automatic candidate.
    if not item.guid then
        for _, saved in pairs(rules) do
            if saved.key == item.key and saved.guid then return saved end
        end
    end
end

-- A different enchant can change what a piece does. Identical bonuses on
-- duplicate copies use one physical item, including when that item is banked.
-- The two stackable bands get a second slot only after an explicit drop.
local function Variant(item, key, second)
    local id, enchant = item.id, item.enchant
    if not id or enchant == nil then
        local _, linkID, linkEnchant = LinkParts(item.key or key)
        id, enchant = id or linkID, enchant or linkEnchant
    end
    if not id then return key end
    if ringByID[id] and ringByID[id].pair then return id .. (second and ":second" or ":first") end
    return id .. ":" .. (enchant or 0)
end

local function SavedCopies(rules)
    local saved, keys = {}, {}
    for key, rule in pairs(rules or {}) do
        local variant = Variant(rule, key, rule.secondCopy)
        local previous = saved[variant]
        -- Older settings can contain several copies. Resolve those consistently
        -- for discovery, disabled rows and banking, regardless of bag order.
        if not previous or (previous.ignored and not rule.ignored)
            or (previous.ignored == rule.ignored and key < keys[variant]) then
            saved[variant], keys[variant] = rule, key
        end
    end
    return saved
end

function Trink:TravelCopyRule(item, second)
    return SavedCopies(self.db.travelItems)[Variant(item, item.gearKey, second)]
end

function Trink:IsPrimaryTravelRule(entry)
    local chosen = self:TravelCopyRule(entry, entry.secondCopy)
    return not chosen or chosen == entry
end

local function CopyRank(item)
    if item.equipped then return 4 end
    if item.pending then return 1 end
    if item.unbound then return 2 end
    return 3
end

local function PrimaryCopies(self, items)
    local saved = SavedCopies(self.db and self.db.travelItems)
    local selected, visible = {}, {}
    for _, item in ipairs(items) do
        local rule = self:TravelGearRule(item)
        local variant = Variant(item, item.gearKey, rule and rule.secondCopy)
        if (not saved[variant] or saved[variant] == rule) and (not rule or not rule.guid or rule.guid == item.guid) then
            local index = selected[variant] or #visible + 1
            local best = visible[index]
            if not best or CopyRank(item) > CopyRank(best)
                or (CopyRank(item) == CopyRank(best) and item.gearKey < best.gearKey) then
                visible[index], selected[variant] = item, index
            end
        end
    end
    return visible
end

-- A bank scan only proposes disabled rules. It must never put a banked
-- item in the movement snapshot or enable a second copy of a running ring.
function Trink:NewBankTravelItems(tabs, waiting)
    local rules, candidates, ids = {}, {}, {}
    if not (tabs and C_Container and C_Item and C_Item.GetItemInfoInstant) then return rules end
    local seen, links, uncertain, identities = {}, {}, {}, {}
    local function Reserve(db)
        for key, entry in pairs(db and db.travelItems or {}) do
            seen[key], seen[Variant(entry, key)] = true, true
        end
    end
    Reserve(self.db)
    if self.db ~= TrinkDB then Reserve(TrinkDB) end
    local function Inspect(bag, slot)
        local link = BagLink(bag, slot)
        local key, id, enchant = LinkParts(link)
        if not id and C_Container.GetContainerItemID then id = Public(C_Container.GetContainerItemID(bag, slot)) end
        if type(id) ~= "number" then return end
        local known = ringByID[id] or self.TRAVEL_ITEMS[id] or id == SPRY or id == CLOAK
            or id == BELT or id == self.OUTRIDER_GLOVES
        if key and not known and not enchants[enchant] then return end
        local _, _, _, location = C_Item.GetItemInfoInstant(id)
        location = Public(location)
        if not key and not known and location and location ~= "INVTYPE_FEET" and location ~= "INVTYPE_HAND" then return end
        if not key or not location or (C_Item.IsItemDataCachedByID and Public(C_Item.IsItemDataCachedByID(id)) == false) then
            waiting[id], uncertain[id] = true, true
            return
        end
        links[key] = (links[key] or 0) + 1
        local item = TravelItem(link, id, enchant, bag, slot)
        if not item then return end
        identities[item.gearKey] = (identities[item.gearKey] or 0) + 1
        if item.unbound or item.unusable then return end
        if item.pending then waiting[id] = true; return end
        if seen[item.gearKey] or seen[Variant(item)] then return end
        ids[id] = true
        candidates[#candidates + 1] = item
    end
    for _, bag in ipairs(tabs) do
        if type(bag) == "number" then
            for slot = 1, BagSlots(bag) do Inspect(bag, slot) end
        end
    end
    if #candidates == 0 then return rules end

    -- Check the live slots independently of the cached planner. A bank can
    -- open before that cache has received its first inventory update.
    local function Carried(bag, slot)
        local link
        if bag then link = BagLink(bag, slot) else link = CurrentLink(slot) end
        local key, id, enchant = LinkParts(link)
        if not id then
            if bag and C_Container.GetContainerItemID then id = Public(C_Container.GetContainerItemID(bag, slot))
            elseif not bag and GetInventoryItemID then id = Public(GetInventoryItemID("player", slot)) end
            if ids[id] then waiting[id], uncertain[id] = true, true end
            return
        end
        if not ids[id] then return end
        links[key] = (links[key] or 0) + 1
        -- A tradeable spare isn't an active alternative. Still count its
        -- hyperlink so a link-only bank match can't identify the wrong copy.
        local item = bag and TravelItem(link, id, enchant, bag, slot)
        if item then
            seen[item.gearKey] = true
            if item.unbound then return end
            if item.pending then waiting[id] = true end
        end
        seen[Variant({ id = id, enchant = enchant })] = true
    end
    for _, slot in ipairs(TRAVEL_SLOTS) do Carried(nil, slot) end
    Carried(nil, 16)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, BagSlots(bag) do Carried(bag, slot) end
    end
    for _, item in ipairs(PrimaryCopies(self, candidates)) do
        if not seen[Variant(item)] and not seen[item.gearKey] and not uncertain[item.id]
            and identities[item.gearKey] == 1 and (item.guid or links[item.key] == 1) then
            rules[#rules + 1] = self:WriteTravelRule(item, { enabled = false, autoStoreInBank = true })
        end
    end
    return rules
end

local function Excluded(rule, zone, subzone, instance)
    if not rule then return false end
    if rule.enabled == false or rule.ignored then return true end
    local include = rule.include and next(rule.include)
    local places = include and rule.include or rule.exclude
    if not places or not next(places) then return false end
    local matches = (zone and places[zone:lower()]) or (subzone and places[subzone:lower()])
        or (instance and places[instance:lower()])
    if include then return not matches end
    return matches
end

-- Gear edits, area changes and target changes only change the selection.
-- Reuse the physical snapshot until an actual inventory event invalidates it.
function Trink:FootGearStatus()
    local motion = self.movementState
    local targeted = motion and motion.targetBlocked and motion.keepTravelGear or false
    local rules = self.db and self.db.travelItems
    local zone, subzone, instance
    if rules and next(rules) then zone, subzone, instance = self.TravelArea(rules) end
    if footCache and footCache.rules == rules and footCache.targeted == targeted
        and footCache.ruleZone == zone and footCache.ruleSubzone == subzone and footCache.ruleInstance == instance then
        return footCache
    end
    local inventory = footCache and footCache.inventory or ScanInventory()
    local found = { inventory = inventory, options = {}, waiting = inventory.waiting, untrained = inventory.untrained,
        rings = {}, slots = inventory.slots, runBoots = {}, extra = {}, riding = { [8] = {}, [10] = {} },
        rules = rules, targeted = targeted, ruleZone = zone, ruleSubzone = subzone, ruleInstance = instance }
    settledRide = nil
    found.ringSlots = found.slots
    found.options.ringSlots, found.options.slots = found.ringSlots, found.slots
    found.options.runBoots = found.runBoots
    local function consider(item)
        local rule = self:TravelGearRule(item)
        local excluded = Excluded(rule, zone, subzone, instance)
        local blocked = targeted and (not rule or rule.unequipOnTarget ~= false)
        item.skipRun = not item.run or excluded or blocked or (rule and rule.run == false)
        item.skipSwim = not item.swim or excluded or blocked or (rule and rule.swim == false)
        item.skipMounted = not item.mounted or excluded or (rule and rule.mounted == false)
        if item.skipMounted and item.mounted then found.restrictedMounted = true end
        if item.skipRun and item.skipSwim and item.skipMounted then return end
        if item.ridingItem and not item.skipMounted and not item.unbound and not item.pending then
            local gear = found.riding[item.slot]
            gear[#gear + 1] = item
        end
        local function record(key)
            local current = found.options[key]
            if not current or ((current.unbound or current.pending) and not (item.unbound or item.pending)) then
                found.options[key] = item
            end
        end
        local extra = Trink.TRAVEL_ITEMS[item.id]
        if extra and ((extra.mode == "run" and not item.skipRun) or (extra.mode == "mounted" and not item.skipMounted)) then
            if extra.set then
                local set = found.options[extra.key]
                if not set then
                    set = { pieces = {}, count = 0, icon = item.icon }
                    found.options[extra.key] = set
                end
                local previous = set.pieces[item.id]
                if not previous then set.count = set.count + 1 end
                if not previous or previous.unbound or previous.pending then set.pieces[item.id] = item end
            else record(extra.key) end
            if not item.unbound and not item.pending and not item.unusable then
                found.extra[#found.extra + 1] = item
                found[extra.mode .. "Extras"] = true
            end
        end
        if item.ring then
            record(item.ring.key)
            if not item.unbound and not item.pending then
                local first = found.options[item.ring.key]
                if item.ring.pair and first ~= item and not first.second then first.second = item end
                found.rings[#found.rings + 1] = item
            end
            return
        end
        if item.id == BELT then record("belt")
        elseif item.id == CLOAK then record("cloak")
        elseif item.id == SPRY then record("spry") end
        if not item.skipRun then
            if item.enchant == 911 then record("minor")
            elseif item.enchant == 8737 then record("speed") end
        end
        if item.unbound or item.pending then return end
        if item.slot == 8 and not item.skipRun then
            found.runBoots[#found.runBoots + 1] = item
            if item.bonus > 0 and (not found.run or item.bonus > found.run.bonus) then found.run = item end
        end
        if item.skipSwim then return end
        if item.id == CLOAK then
            found.cloak = found.cloak or item
        elseif (item.id == BELT or item.id == SPRY) and (not found.swim or item.bonus > found.swim.bonus) then
            found.swim = item
        end
    end
    found.discovered = PrimaryCopies(self, inventory.items)
    for _, item in ipairs(found.discovered) do
        item.second = nil
        consider(item)
    end
    footCache = found
    return found
end

function Trink:DiscoverTravelGear()
    return self:FootGearStatus().discovered
end

-- Cursor links can be the only way to distinguish two pairs with different
-- enchants. Without a link or GUID, even an ordinary copy makes a drop unsafe.
function Trink:TravelGearFromBag(id, link, guid)
    if issecretvalue and (issecretvalue(id) or issecretvalue(link) or issecretvalue(guid)) then
        return nil, "Trink can't identify this item yet."
    end
    local key = LinkParts(link)
    id = tonumber(id)
    if not id or (link and not key) then return nil, "Drag an item from your bags." end
    local foundBag, foundSlot
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, BagSlots(bag) do
            local itemKey, itemID = LinkParts(BagLink(bag, slot))
            if not itemKey and C_Container.GetContainerItemID
                and Public(C_Container.GetContainerItemID(bag, slot)) == id then
                return nil, "Checking item. Try again in a moment."
            end
            if itemID == id and (not key or itemKey == key) and (not guid or GearGUID(bag, slot) == guid) then
                if foundBag then return nil, "Trink can't tell these copies apart." end
                foundBag, foundSlot = bag, slot
            end
        end
    end
    if not foundBag then return nil, "Drag an item from your bags." end
    self:InvalidateTravelGear()
    for _, item in ipairs(self:FootGearStatus().inventory.items) do
        if item.bag == foundBag and item.bagSlot == foundSlot and item.id == id then
            if item.ambiguous then return nil, "Trink can't tell these copies apart." end
            if item.pending then return nil, "Checking item. Try again in a moment." end
            if item.unusable then return nil, item.unusable end
            if item.unbound and ItemRestrictions(item.link) ~= 2 then
                return nil, "Equip this item yourself before adding it."
            end
            return item
        end
    end
    return nil, "Drop travel gear you can wear. See the Gear guide for ideas."
end

-- The gear preview and the two lists use the same activity links.
Trink.TRAVEL_TRINKETS = {
    { id = 11122, key = "carrot", mounted = true },
    { id = 274648, key = "rose", mounted = true },
    { id = 260308, key = "clasp", run = true, swim = true },
    { id = 2820, key = "watch", run = true, useBonus = 40 },
    { id = 278975, key = "inverted", run = true, useBonus = 200 },
}

function Trink:TravelGearStatus(reuse)
    -- Opening the tab also picks up links that weren't available at login.
    if not reuse then footCache = nil end
    local foot = self:FootGearStatus()
    local _, _, _, riding = self:RidingGearStatus(foot)
    local options = foot.options
    local skill = riding.ridingSkill
    if riding.outrider and riding.outrider.enchanted and (riding.outrider.equipped or not skill) then
        skill = riding.outrider
    end
    local first, second = Public(GetInventoryItemID("player", 13)), Public(GetInventoryItemID("player", 14))
    local function Carried(id)
        if first == id or second == id then return { equipped = true } end
        local count = C_Item.GetItemCount and Public(C_Item.GetItemCount(id, false))
        if type(count) == "number" then
            if count > 0 then return { equipped = false } end
        elseif self.ItemAvailable and self:ItemAvailable(id) then
            return { equipped = false }
        end
    end
    local gear = {
        ringSlots = foot.ringSlots, runBoots = foot.runBoots, run = foot.run, swim = foot.swim, boots = riding[8], gloves = riding[10],
        minor = options.minor, speed = options.speed, spry = options.spry,
        belt = options.belt, cloak = options.cloak, ridingSkill = skill,
        outrider = riding.outrider or (riding.unboundOutrider and { unbound = true } or nil),
        showLeather = CanWearLeather(), showOutrider = riding.showOutrider, waiting = foot.waiting,
        gift = self:HasGalloping() and {} or nil,
    }
    for _, link in ipairs(self.TRAVEL_TRINKETS) do gear[link.key] = Carried(link.id) end
    for _, ring in ipairs(RINGS) do gear[ring.key] = options[ring.key] end
    for _, entry in ipairs(Trink.TRAVEL_EXTRA) do gear[entry.key] = options[entry.key] end
    return gear
end

-- Only slots with identifiable originals can be borrowed. Keep equal-speed
-- rings in place and reserve an original's own finger when areas change.
local function RunningRings(options, slots, enabled, state, inactive)
    local zone, subzone, instance = Trink.TravelArea(options)
    -- Reuse the live plan across aura updates. Gear changes clear footCache,
    -- and a new activity replaces the table of manual slot overrides.
    local cached = state and footCache and slots == footCache.slots and footCache
    if cached and cached.ringPlan and cached.zone == zone and cached.subzone == subzone
        and cached.instance == instance and cached.overrides == state.suspended then
        return cached.ringPlan
    end
    local plan, free, eligible = {}, {}, {}
    for _, slot in ipairs(RING_SLOTS) do
        local managed = state and state.managed[slot]
        if (not slots or slots[slot]) and not (state and state.suspended[slot] == "run")
            and (not managed or managed.targetKey == slots[slot]) then
            free[#free + 1] = slot
        end
    end
    local function Include(ring, item)
        if not item or item.pending or item.unbound or not (enabled or item.equipped) then return end
        if item.equipped and slots and not slots[item.slot] then return end
        if item.equipped and state and state.suspended[item.slot] == "run" then return end
        local score = ring.speed * 2 + (item.equipped and 1 or 0)
        local index = #eligible + 1
        while index > 1 and eligible[index - 1].score < score do index = index - 1 end
        table.insert(eligible, index, { item = item, key = ring.key, score = score })
    end
    for _, ring in ipairs(RINGS) do
        local item = options[ring.key]
        if item then
            local matches = ring.biome and Trink:Environment(zone, subzone, instance)[ring.biome]
            if ring.zones then
                for _, name in ipairs(ring.zones) do
                    if zone == name or instance == name then matches = true; break end
                end
            end
            if matches then
                Include(ring, item)
                Include(ring, item.second)
            elseif inactive then
                inactive[ring.key] = "location"
            end
        end
    end
    while #eligible > #free do table.remove(eligible) end
    for _, slot in ipairs(free) do
        for index, entry in ipairs(eligible) do
            if entry.item.equipped and entry.item.slot == slot then
                plan[slot] = table.remove(eligible, index)
                break
            end
        end
    end
    for _, slot in ipairs(free) do
        local managed = state and state.managed[slot]
        if not plan[slot] and managed then
            for index, entry in ipairs(eligible) do
                if entry.item.key == managed.baselineKey then
                    plan[slot] = table.remove(eligible, index)
                    break
                end
            end
        end
    end
    for _, slot in ipairs(free) do
        if not plan[slot] and #eligible > 0 then plan[slot] = table.remove(eligible, 1) end
    end
    if cached then
        cached.ringPlan, cached.overrides = plan, state.suspended
        cached.zone, cached.subzone, cached.instance = zone, subzone, instance
    end
    return plan
end
Trink.PlanTravelRings = RunningRings

-- Reuse plans between equipment events. Targeting, zoning and toggling an
-- activity may change the plan even when nothing in the bags has moved.
local function LivePlan(found, state, mode, clasp, carrot, rose)
    local zone = GetZoneText and Public(GetZoneText())
    local sub = GetSubZoneText and Public(GetSubZoneText())
    local instance = GetInstanceInfo and Public(GetInstanceInfo())
    local last = found.plan
    if last and last.mode == mode and last.clasp == clasp and last.carrot == carrot and last.rose == rose
        and last.zone == zone and last.sub == sub and last.instance == instance
        and last.overrides == state.suspended then return last end
    local gear = found.options
    if mode == "run" then
        last = Trink:PlanRunning(gear, true, clasp, state)
    else
        if not found.ridingReady then
            local _, _, _, details = Trink:RidingGearStatus(found)
            gear.boots, gear.outrider, gear.ridingSkill = details[8], details.outrider, details.ridingSkill
            found.ridingReady = true
        end
        last = Trink:PlanRiding(gear, true, carrot, rose, state)
    end
    last.mode, last.clasp, last.carrot, last.rose = mode, clasp, carrot, rose
    last.zone, last.sub, last.instance, last.overrides = zone, sub, instance, state.suspended
    found.plan = last
    return last
end

function Trink:TravelGearChoice(environment)
    local mode = self.movementState and self.movementState.gearActivity
    local clasp = not not (environment.movement and environment.movement[260308])
    if not mode and clasp then
        -- If the Clasp has a shorter delay, avoid a temporary trinket swap
        -- while waiting for faster gear. ActiveKey still enforces the delay.
        if environment.rawWater and self.db.travelSwim then mode = "swim"
        elseif not environment.rawWater and self.db.travelRun then mode = "run" end
    end
    if not mode then
        -- A player may already wear faster boots as part of their normal gear.
        -- Don't count gear that is about to be restored as a permanent bonus.
        if not clasp then return end
        local state = State()
        if not environment.rawWater and state and not next(state.managed) then
            local found = self:FootGearStatus()
            if found.runExtras then return self:PlanRunning(found.options, false, true, state) end
        end
        for slot in pairs(TRAVEL_LOCATIONS) do
            if not state.managed[slot] then
                local item = FootCandidate(CurrentLink(slot))
                if item and item.bonus > BONUS.clasp and (item.id == SPRY
                    or (slot == 8 and not environment.rawWater)
                    or (slot ~= 8 and environment.rawWater)) then return item end
            end
        end
        return
    end
    local found, state = self:FootGearStatus(), State()
    if mode == "run" and found.runExtras and state then
        return LivePlan(found, state, mode, clasp)
    end
    local function usable(item)
        if not item or not state or (not item.equipped and state.suspended[item.slot] == mode) then return end
        -- Require an identifiable original so the exact item can be restored.
        if not LinkParts(CurrentLink(item.slot)) then return end
        if item.equipped then
            if LinkParts(CurrentLink(item.slot)) ~= item.key then return end
        elseif LinkParts(BagLink(item.bag, item.bagSlot)) ~= item.key then return end
        return item
    end
    if mode == "swim" and environment.rawWater then
        local cloak = usable(found.cloak)
        if cloak then return cloak end
    end
    return usable(found[mode])
end

-- Keep the swap decision and the speed tooltip on the same bonus rules.
function Trink:RidingBonuses(first, second, spurs, zone, subzone, instance)
    local carrot = (first == 11122 or second == 11122) and BONUS.carrot or 0
    local desert = (first == 274648 or second == 274648) and self.Environment
        and self:Environment(zone, subzone, instance).desert
    local rose, boots = desert and BONUS.rose or 0, spurs and BONUS.boots or 0
    return carrot + rose + boots, rose, carrot, boots
end

local function BonusBeforeGloves(spurs)
    local first = GetInventoryItemID and Public(GetInventoryItemID("player", 13))
    local second = GetInventoryItemID and Public(GetInventoryItemID("player", 14))
    local zone, subzone, instance
    if first == 274648 or second == 274648 then
        zone = GetZoneText and Public(GetZoneText())
        subzone = GetSubZoneText and Public(GetSubZoneText())
        instance = GetInstanceInfo and Public(GetInstanceInfo())
    end
    if spurs == nil then
        local _, _, enchant = LinkParts(CurrentLink(8))
        spurs = enchant == GEAR[8].enchant
    end
    return Trink:RidingBonuses(first, second, spurs, zone, subzone, instance)
end

local function GloveSpeed(base, outrider, enchanted)
    -- A Riding Skill enchant can only contribute to the conventional bonus.
    return math.max(outrider and BONUS.outrider or 0, base + (enchanted and BONUS.ridingSkill or 0))
end

-- Compare what the player carries, independent of live trinket rule priority.
-- Changing a switch only recalculates this preview from the open tab's snapshot.
local function Included(gear, inactive, key, id)
    if not gear[key] then return false end
    local db = Trink.db
    if gear[key].equipped then return true end
    if not Trink:AutoTrinketsEnabled() then inactive[key] = "trinketsOff"; return false end
    if db.defaults[13] == id or db.defaults[14] == id then return true end
    for _, entry in ipairs(db.items) do
        if entry.id == id then
            if not entry.enabled then inactive[key] = "disabled"
            elseif entry.environment == "off" then inactive[key] = "manual"
            else return true end
            return false
        end
    end
    inactive[key] = "unconfigured"
    return false
end

local function Selected(plan)
    local keys = {}
    if plan then
        for _, item in pairs(plan.slots) do
            if item.gearKey then keys[item.gearKey] = true end
        end
    end
    return keys
end

-- Only compute the on-foot plans if the panel needs them.
function Trink:RidingBonusPreview(gear, settings)
    local inactive = {}
    local carrot = Included(gear, inactive, "carrot", 11122) and BONUS.carrot or 0
    local roseBonus = Included(gear, inactive, "rose", 274648) and BONUS.rose or 0
    local mounted = self:PlanRiding(gear, settings.travelMount, carrot, 0, nil, inactive)
    local desert = gear.rose and self:PlanRiding(gear, settings.travelMount, carrot, roseBonus, nil, inactive)
    return {
        inactive = inactive, mounted = mounted, desert = desert,
        selected = { mounted = Selected(mounted), desert = Selected(desert) },
    }
end

function Trink:TravelBonusPreview(gear, settings, preview)
    preview = preview or self:RidingBonusPreview(gear, settings)
    local clasp = Included(gear, preview.inactive, "clasp", 260308)
    local function Ready(item, enabled)
        return item and not item.unbound and not item.pending and (item.equipped or enabled)
    end
    local function Fastest(enabled, ...)
        local best = clasp and "clasp"
        for i = 1, select("#", ...) do
            local key = select(i, ...)
            if Ready(gear[key], enabled) and not gear[key].skipSwim
                and (not best or BONUS[key] > BONUS[best]
                    or (BONUS[key] == BONUS[best] and gear[key].equipped)) then best = key end
        end
        return best
    end
    local run = self:PlanRunning(gear, settings.travelRun, clasp, nil, preview.inactive)
    local swim = Fastest(settings.travelSwim, "cloak", "belt", "spry")
    preview.rings, preview.extra = run.rings, run.extra
    preview.run, preview.runTotal, preview.swim = run.best, run.total, swim
    preview.selected.run, preview.selected.swim = Selected(run), {}
    if swim and gear[swim].gearKey then preview.selected.swim[gear[swim].gearKey] = true end
    return preview
end

function Trink:RidingGearCandidates(slot, base, snapshot)
    local found, unbound = {}, false
    if not GEAR[slot] then return found end
    if slot == 10 and not base then base = BonusBeforeGloves() end
    local function Include(item)
        if not snapshot then
            local rule = self:TravelGearRule(item)
            if rule and (rule.mounted == false or Excluded(rule, Trink.TravelArea(rule))) then return end
        end
        local best = found[1]
        if slot == 10 and best and GloveSpeed(base, item.outrider, item.enchanted)
            > GloveSpeed(base, best.outrider, best.enchanted) then
            table.insert(found, 1, item)
        else
            found[#found + 1] = item
        end
    end
    if snapshot then
        for _, item in ipairs(snapshot.riding[slot]) do Include(item) end
        return found, snapshot.inventory.unboundOutrider
    end
    local candidates = {}
    local function Read(item, needsBinding)
        if needsBinding then unbound = true end
        if not item then return end
        Identify(item)
        candidates[#candidates + 1] = item
    end
    Read(Candidate(slot, CurrentLink(slot)))
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for bagSlot = 1, BagSlots(bag) do
            Read(Candidate(slot, BagLink(bag, bagSlot), bag, bagSlot))
        end
    end
    for _, item in ipairs(PrimaryCopies(self, candidates)) do Include(item) end
    return found, unbound
end

function Trink:RidingGearStatus(snapshot)
    local count, details = 0, {}
    for _, slot in ipairs(GEAR_SLOTS) do
        local base = slot == 10 and BonusBeforeGloves(details[8] ~= nil)
        local candidates, unbound = self:RidingGearCandidates(slot, base, snapshot)
        details[slot] = candidates[1]
        if details[slot] then count = count + 1 end
        if slot == 10 then
            -- Show each usable pair once, even when Outrider's are enchanted.
            details.showOutrider = CanWearOutriders()
            for _, item in ipairs(candidates) do
                if item.outrider and not details.outrider then details.outrider = item end
                if not item.outrider and item.enchanted and not details.ridingSkill then
                    details.ridingSkill = item
                end
            end
            details.unboundOutrider = unbound and not details.outrider
        end
    end
    return count == 2 and "all" or count == 1 and "some" or "none", count, 2, details
end

local function FindBagKey(key, guid)
    if not key then return nil end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for bagSlot = 1, BagSlots(bag) do
            local link = BagLink(bag, bagSlot)
            local itemKey, id = LinkParts(link)
            if itemKey == key then
                if guid and C_Item.GetItemGUID and ItemLocation and ItemLocation.CreateFromBagAndSlot then
                    if guid == GearGUID(bag, bagSlot) then
                        return { link = link, key = key, guid = guid, bag = bag, bagSlot = bagSlot }
                    end
                elseif id ~= Trink.OUTRIDER_GLOVES then
                    local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, bagSlot))
                    -- On older clients with no binding APIs the exact link of
                    -- the previously equipped item is our only evidence.
                    if Bound(bag, bagSlot, info) == true or ItemRestrictions(link) == 0
                        or not (C_Container.GetContainerItemInfo or C_Item.IsBound or C_Item.GetItemInfo) then
                        return { link = link, key = key, bag = bag, bagSlot = bagSlot }
                    end
                else
                    -- An identical unbound pair can appear before the original.
                    local gloves = Candidate(10, link, bag, bagSlot)
                    if gloves then return gloves end
                end
            end
        end
    end
end

local function OnTaxi()
    if not UnitOnTaxi then return false end
    local taxi = UnitOnTaxi("player")
    if issecretvalue and issecretvalue(taxi) then return true end
    return taxi == true
end

local function ActiveKey()
    if not Trink.db or not IsMounted or not GetInventoryItemID then return nil, true end
    local mounted = IsMounted()
    if issecretvalue and issecretvalue(mounted) then return nil, true end
    if Trink.db.enabled == false then return nil end
    local motion = Trink.movementState
    if mounted ~= true then return motion and motion.gearActivity end
    if Trink.db.travelMount == false then return nil end
    -- Riding gear is shared. Another speed trinket can still be equipped
    -- while a Mounted rule has paused for a potential pull.
    if motion and motion.pauseGear then return nil end
    local first = GetInventoryItemID("player", 13)
    local second = GetInventoryItemID("player", 14)
    if issecretvalue and (issecretvalue(first) or issecretvalue(second)) then return nil, true end
    if not (SPEED_TRINKETS[first] or SPEED_TRINKETS[second]) then
        if not Trink.db.travelMount or (motion and motion.targetBlocked) then return nil end
        return "mounted"
    end
    if motion and motion.standaloneMounted and motion.targetBlocked then return nil end
    return tostring(first or "") .. ":" .. tostring(second or "")
end

local function CursorOccupied()
    if not GetCursorInfo then return true end
    local kind = GetCursorInfo()
    if issecretvalue and issecretvalue(kind) then return true end
    return kind ~= nil
end

function Trink:CanSwapGear(weaponPlan)
    if InCombatLockdown() or OnTaxi() or Trink:PlayerUnavailable(weaponPlan)
        or Trink.pending or Trink.ridingGearPending then return false end
    if CursorOccupied() or not (C_Container and C_Container.PickupContainerItem)
        or not EquipCursorItem or not GetInventoryItemLink then return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then return false end
    return true
end

local function RecoverPending(state)
    local pending = state.pending
    if type(pending) ~= "table" then return true end
    if not GetInventoryItemLink then return false end
    local currentLink = CurrentLink(pending.slot)
    local currentKey = LinkParts(currentLink)
    -- Equipment can be briefly present before its hyperlink is populated on
    -- login. Keep the saved baseline until that item can be identified.
    if EquippedLinkUnknown(pending.slot, currentKey) then return false end
    if currentKey == pending.targetKey then
        if pending.action == "equip" then
            state.managed[pending.slot] = {
                targetKey = pending.targetKey,
                baselineLink = pending.baselineLink,
                baselineKey = pending.baselineKey,
                baselineGUID = pending.baselineGUID,
            }
        elseif pending.action == "restore" then
            state.managed[pending.slot] = nil
        end
    end
    state.pending = nil
    return true
end

function Trink:VerifyRidingGearSwap()
    local pending = self.ridingGearPending
    if not pending then return end
    self.ridingGearPending = nil
    footCache, settledRide = nil, nil
    local state = State()
    if not state then return end
    if not RecoverPending(state) then
        self.ridingGearPending = pending
        C_Timer.After(VERIFY_DELAY, function()
            if Trink.ridingGearPending == pending then Trink:VerifyRidingGearSwap() end
        end)
        return
    end
    local currentKey = LinkParts(CurrentLink(pending.slot))
    if currentKey == pending.targetKey then
        local _, id = LinkParts(CurrentLink(pending.slot))
        self:QueueSwapReport(pending.action, pending.slot, id, CurrentLink(pending.slot))
    else
        self.ridingGearRetryAt = GetTime() + RETRY_DELAY
    end
    if self.recheckAfterGear then
        self.recheckAfterGear = nil
        self:Evaluate()
    end
    self:EvaluateRidingGear(self.movementState and (self.movementState.watchMounted or self.movementState.gearDelay))
end

-- Start with a verified bag slot and put any displaced item back in that slot.
-- The caller tracks and verifies the resulting equipment change.
function Trink:EquipFromBag(slot, candidate)
    C_Container.PickupContainerItem(candidate.bag, candidate.bagSlot)
    local kind, itemID = GetCursorInfo()
    if Public(kind) ~= "item" or (candidate.id and Public(itemID) ~= candidate.id) then
        if CursorOccupied() and ClearCursor then ClearCursor() end
        return false
    end
    EquipCursorItem(slot)
    if CursorOccupied() then
        C_Container.PickupContainerItem(candidate.bag, candidate.bagSlot)
        if CursorOccupied() and ClearCursor then ClearCursor() end
    end
    return not CursorOccupied()
end

local function TrySwap(slot, candidate, action, baselineLink)
    if not Trink:CanSwapGear() or not candidate or candidate.bag == nil then return false end
    if LinkParts(BagLink(candidate.bag, candidate.bagSlot)) ~= candidate.key then return false end
    if candidate.guid and candidate.guid ~= GearGUID(candidate.bag, candidate.bagSlot) then return false end
    local info = C_Container.GetContainerItemInfo
        and C_Container.GetContainerItemInfo(candidate.bag, candidate.bagSlot)
    info = Public(info)
    if type(info) == "table" and Public(info.isLocked) == true then return false end
    if (candidate.outrider or candidate.requireBound) and Bound(candidate.bag, candidate.bagSlot, info) ~= true then return false end
    local state = State()
    if not state then return false end
    local pending = {
        action = action, slot = slot, targetKey = candidate.key,
        baselineLink = baselineLink, baselineKey = LinkParts(baselineLink),
    }
    if action == "equip" then
        local managed = state.managed[slot]
        if managed then pending.baselineGUID = managed.baselineGUID
        else pending.baselineGUID = GearGUID(nil, slot) end
    end
    Trink.ridingGearPending = pending
    state.pending = pending
    if not Trink:EquipFromBag(slot, candidate) then
        Trink.ridingGearPending, state.pending = nil, nil
        return false
    end
    footCache, settledRide = nil, nil
    C_Timer.After(VERIFY_DELAY, function()
        if Trink.ridingGearPending == pending then Trink:VerifyRidingGearSwap() end
    end)
    return true
end

function Trink:RestoreTravelCloak()
    local state = State()
    local managed = state and state.managed[15]
    local key, id = LinkParts(CurrentLink(15))
    if managed and id == CLOAK and key == managed.targetKey then
        if self.ridingGearRetryAt and GetTime() < self.ridingGearRetryAt then return end
        local original = FindBagKey(managed.baselineKey, managed.baselineGUID)
        return original and TrySwap(15, original, "restore")
    end
end

local function RidingUpgrade(slot, id, enchant)
    if slot == 8 then
        if enchant == GEAR[8].enchant then return end
        local boots = Trink:RidingGearCandidates(slot)[1]
        if boots and BonusBeforeGloves(true) < BONUS.outrider then
            -- Without Carrot, plain Outrider's Gloves can beat Spurs alone.
            local gloves = Trink:RidingGearCandidates(10, BONUS.boots)[1]
            if gloves and gloves.outrider and not gloves.enchanted then return end
        end
        return boots
    end

    -- Compare against the actual boots after any swap or manual override.
    -- Skip scanning bags on every aura update when already at maximum speed.
    local base = BonusBeforeGloves()
    local worn = GloveSpeed(base, id == Trink.OUTRIDER_GLOVES, enchant == GEAR[10].enchant)
    if worn == GloveSpeed(base, true, true) then return end
    local gloves = Trink:RidingGearCandidates(10, base)[1]
    if gloves and GloveSpeed(base, gloves.outrider, gloves.enchanted) > worn then return gloves end
end

function Trink:EvaluateRidingGear(continueSwap)
    local state = State()
    if not state or self.bindingSwap or self.ridingGearPending or self.pending or (self.scheduled and not continueSwap)
        or InCombatLockdown() or OnTaxi() or self:PlayerUnavailable() then return end
    if self.ridingGearRetryAt and GetTime() < self.ridingGearRetryAt then return end
    if not RecoverPending(state) then return end
    local activeKey, unknown = ActiveKey()
    if unknown then return end
    if state.activeKey ~= activeKey then
        state.activeKey = activeKey
        state.suspended = {}
        settledRide = nil
    end
    if not activeKey and not next(state.managed) then return end
    local foot = activeKey == "run" or activeKey == "swim"
    local choice = foot and self.movementState.gearChoice
    -- Bag/equipment events invalidate the result. An aura or an idle
    -- one-second tick should not repeatedly scan for missing riding gear.
    local ride = activeKey and not foot and self.db.travelMount
    local base, rose, carrot
    if ride then base, rose, carrot = BonusBeforeGloves(false) end
    local rings, plan
    if activeKey == "run" and self.db.travelRun then
        local found = self:FootGearStatus()
        if found.runExtras then
            local clasp = Public(GetInventoryItemID("player", 13)) == 260308
                or Public(GetInventoryItemID("player", 14)) == 260308
            plan = LivePlan(found, state, "run", clasp)
        elseif #found.rings > 0 then
            rings = RunningRings(found.options, found.ringSlots, true, state)
        end
    elseif ride then
        local found = self:FootGearStatus()
        if found.mountedExtras or found.restrictedMounted then
            plan = LivePlan(found, state, "mounted", false, carrot, rose)
        elseif settledRide == base then return end
    end
    if state.managed[16] and not (plan and plan.slots[16]) and self.RestoreTravelWeapon
        and self:RestoreTravelWeapon() then return end
    for _, slot in ipairs(TRAVEL_SLOTS) do
        local currentLink = CurrentLink(slot)
        local currentKey, id, enchant = LinkParts(currentLink)
        local managed = state.managed[slot]
        if managed and EquippedLinkUnknown(slot, currentKey) then return end
        if managed and currentKey ~= managed.targetKey then
            -- A player or another addon changed this slot. Do not undo it.
            state.managed[slot] = nil
            managed = nil
            if activeKey then state.suspended[slot] = activeKey end
            if slot == 11 or slot == 12 then footCache = nil end
        end
        local riding = activeKey and not foot and not plan and GEAR[slot]
        local chosen = plan and plan.slots[slot] or (rings and rings[slot] and rings[slot].item)
            or (not plan and choice and choice.slot == slot and choice)
        if riding and currentKey and state.suspended[slot] ~= activeKey then
            chosen = RidingUpgrade(slot, id, enchant)
        end
        if chosen and currentKey and currentKey ~= chosen.key and state.suspended[slot] ~= activeKey then
            -- A direct change from speed boots to Spurs must keep the original pair.
            local baseline = managed and managed.baselineLink or currentLink
            local action = managed and chosen.key == managed.baselineKey and "restore" or "equip"
            if action == "restore" and managed.baselineGUID then
                chosen = FindBagKey(managed.baselineKey, managed.baselineGUID)
            end
            TrySwap(slot, chosen, action, baseline)
            return
        elseif managed and not chosen and (not riding or (slot == 8 and enchant ~= GEAR[8].enchant)) then
            local original = FindBagKey(managed.baselineKey, managed.baselineGUID)
            if original then
                TrySwap(slot, original, "restore")
                return
            end
        end
    end
    if self.UpdateTravelWeapon and plan and plan.slots[16] and self:UpdateTravelWeapon(plan.slots[16], activeKey, state) then
        footCache, settledRide = nil, nil
        return
    end
    if ride and not plan then settledRide = base end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        footCache, settledRide = nil, nil
        State()
        frame:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE",
            "PLAYER_UNGHOST", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP",
            "PLAYER_REGEN_ENABLED", "UNIT_AURA", "GET_ITEM_INFO_RECEIVED", "SPELLS_CHANGED" }) do
            frame:RegisterEvent(name)
        end
        C_Timer.NewTicker(1, function() Trink:EvaluateRidingGear() end)
    else
        -- The temporary binding equip and restoration aren't manual overrides.
        if Trink.bindingSwap then
            if event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE_DELAYED" then
                Trink:InvalidateTravelGear()
            end
            return
        end
        if event == "SPELLS_CHANGED" then
            if not (footCache and footCache.untrained) then return end
            footCache, settledRide = nil, nil
            if Trink.RefreshTravelPanel then Trink:RefreshTravelPanel() end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            local id, success = ...
            if not (footCache and footCache.waiting[Public(id)] and Public(success)) then return end
            footCache, settledRide = nil, nil
            if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
            if Trink.RefreshTravelPanel then Trink:RefreshTravelPanel() end
            return
        end
        if event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE_DELAYED"
            or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LEVEL_UP" then
            footCache, settledRide = nil, nil
            if Trink.RefreshTravelPanel then Trink:RefreshTravelPanel() end
        end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            local slot = ...
            if issecretvalue and issecretvalue(slot) then return end
            local pending = Trink.ridingGearPending
            local confirmed = false
            if pending and slot == pending.slot
                and LinkParts(CurrentLink(slot)) == pending.targetKey then
                Trink:VerifyRidingGearSwap()
                confirmed = true
            end
            local state = State()
            if not confirmed and (TRAVEL_LOCATIONS[slot] or EXTRA_LOCATIONS[slot])
                and state and not Trink.ridingGearPending
                and state.activeKey and state.activeKey == ActiveKey() then
                state.suspended[slot] = state.activeKey
            end
        elseif event == "UNIT_AURA" and ... ~= "player" then
            return
        end
        Trink:EvaluateRidingGear()
    end
end)
