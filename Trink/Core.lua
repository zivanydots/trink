local addonName, Trink = ...

local LUFFA = 19141
-- A required biome filters the picker and must still match in every added place.
-- Suggested biomes alone allow additional locations outside that biome.
Trink.REQUIRED_BIOMES = { [274648] = "desert" }
local SUGGESTED = { [LUFFA] = "cleanse", [17744] = "cleanse",
    [270226] = "forest", [270275] = "forest", [270276] = "forest",
    [12846] = "argentdawn", [13209] = "argentdawn", [19812] = "argentdawn",
    [11122] = "mounted", [260308] = "movement" }
for id, key in pairs(Trink.TARGET_TRINKETS) do SUGGESTED[id] = key end
local VALID_ENVIRONMENTS = { off = true, water = true, cleanse = true, movement = true, mounted = true, instance = true,
    zone = true, argentdawn = true, places = true }
for _, biome in ipairs(Trink.BIOMES) do VALID_ENVIRONMENTS[biome.key] = true end
for key in pairs(Trink.TARGET_LABELS) do VALID_ENVIRONMENTS[key] = true end
local SLOTS = { 13, 14 }
local SECOND_SLOT_FIRST = { 14, 13 }
local REPORT_SLOTS = { 13, 14, 8, 10, 6, 15, 11, 12, 1, 2, 5, 7, 16, 17 }
local WATER_EXIT_GRACE = 1.2
local EXTRA_CATEGORIES = { raid = "raid", dungeon = "party",
    battleground = "pvp", zone = "none" }
Trink.ALL_BATTLEGROUNDS = "All battlegrounds"

function Trink:AutoTrinketsEnabled(db)
    db = db or self.db
    return db ~= nil and db.enabled == true and db.autoTrinkets ~= false
end

function Trink:RecommendedEnvironment(id)
    return self.REQUIRED_BIOMES[id] or SUGGESTED[id]
end

Trink.RIDING_TRINKETS = { [11122] = true, [274648] = true }

function Trink:IsRidingTrinket(id)
    return self.RIDING_TRINKETS[id] == true
end

function Trink:IsSpeedTrinket(id)
    return self:IsRidingTrinket(id) or self.MOVEMENT_TRINKETS[id] ~= nil
end

local function TargetSetting(id, saved)
    -- Older builds only stored checked boxes. Keep explicit opt-outs from now on.
    if Trink:IsRidingTrinket(id) then return saved ~= false end
    return saved == true or nil
end

function Trink:IsRidingRule(entry)
    return entry.environment == "mounted" or (entry.environment ~= "off"
        and entry.mountedOnly and self:IsRidingTrinket(entry.id))
end

function Trink:UsesRecommendedRule(entry)
    if entry.customRule or not entry.environment or entry.environment ~= self:RecommendedEnvironment(entry.id) then
        return false
    end
    if entry.environment == "mounted" then return true end
    return self:IsRidingTrinket(entry.id) == (entry.mountedOnly == true)
end

-- Unlocking the picker alone must not change how existing locations match.
function Trink:RequiredBiome(entry)
    local biome = self.REQUIRED_BIOMES[entry.id]
    if biome and entry.environment == biome and not entry.legacyRidingPlaces
        and (entry.mountedOnly or not self:IsRidingTrinket(entry.id)) then
        return biome
    end
end

function Trink:RequiresEnvironment(entry)
    return self.TARGET_LABELS[entry.environment] ~= nil
        or (entry.environment == "mounted" and not entry.legacyRidingPlaces)
        or self:RequiredBiome(entry) ~= nil
end

function Trink:ResetRecommendedRule(entry)
    local recommended = self:RecommendedEnvironment(entry.id) or "off"
    entry.environment = recommended
    entry.extraClasses, entry.pvpBattleground = nil, nil
    entry.mountedOnly = self:IsRidingTrinket(entry.id) and recommended ~= "mounted"
    entry.customRule, entry.legacyRidingPlaces = nil, nil
    entry.zoneName, entry.instanceName, entry.instanceID, entry.instanceCategory = nil, nil, nil, nil
    if recommended == "off" then
        -- A Manual reset must not leave dormant places for the next custom rule.
        entry.extraPlaces = {}
        return 0
    end
    -- Only clean up incompatible places on an explicit reset of the draft.
    local removed = 0
    local biome = self:RequiredBiome(entry)
    if biome and entry.extraPlaces then
        for index = #entry.extraPlaces, 1, -1 do
            if not self:Environment(entry.extraPlaces[index].name)[biome] then
                table.remove(entry.extraPlaces, index)
                removed = removed + 1
            end
        end
    end
    return removed
end

local function InstanceKey(name)
    local key = string.lower(name or ""):gsub("^the%s+", "")
    if key == "sunken temple" then return "temple of atal'hakkar" end
    if key == "temple of ahn'qiraj" or key == "ahn'qiraj temple" then
        return "ahn'qiraj"
    end
    if key == "stormwind stockade" then return "stockade" end
    return key
end
Trink.InstanceKey = InstanceKey

local function ZoneKey(name)
    if type(name) ~= "string" then return "" end
    local key = string.lower(name):gsub("^%s+", ""):gsub("%s+$", "")
    if key == "wpl" then return "western plaguelands" end
    if key == "epl" then return "eastern plaguelands" end
    return key
end

-- Within a BG, fill named map choices first, then use the general BG pair.
local SPECIES, CREATURE, NAMED_BG, INSTANCE = -2, -1, 0, 1
local function IsInstancePriority(priority)
    return priority == NAMED_BG or priority == INSTANCE
end

local function InstancePriority(name, id, instanceType, instance, instanceID)
    if name == Trink.ALL_BATTLEGROUNDS then
        if instanceType == "pvp" then return INSTANCE end
    elseif (id and id == instanceID) or (name and name ~= "" and InstanceKey(name) == InstanceKey(instance)) then
        return instanceType == "pvp" and NAMED_BG or INSTANCE
    end
end

local function PlacePriority(place, environment, instance, instanceID)
    if EXTRA_CATEGORIES[place.category] ~= environment.instanceType then return end
    if place.category == "zone" then
        if ZoneKey(place.name) == ZoneKey(environment.zoneName) then return 2 end
    else
        return InstancePriority(place.name, place.instanceID, environment.instanceType, instance, instanceID)
    end
end

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. message)
end

local function Equipped(slot)
    return GetInventoryItemID("player", slot)
end

local function OnTaxi()
    local flying = UnitOnTaxi and UnitOnTaxi("player")
    if issecretvalue and issecretvalue(flying) then return true end
    return flying == true
end

function Trink:PlayerUnavailable(weaponPlan)
    if self.bindingSwap and self.bindingSwap ~= weaponPlan then return true end
    if self.worldExitAt or self.looting or self.bankTransfer or (self.weaponPending and self.weaponPending ~= weaponPlan) then return true end
    -- The default loot frame can still be visible when LOOT_CLOSED fires.
    if LootFrame and LootFrame:IsShown() then
        self.waitingForLootFrame = true
        return true
    end
    local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
    if issecretvalue and issecretvalue(dead) then return true end
    if self:IsFeigning() then
        local ghost = UnitIsGhost and UnitIsGhost("player")
        local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
        if issecretvalue and (issecretvalue(ghost) or issecretvalue(fighting)) then return true end
        return InCombatLockdown() or ghost == true or fighting == true
    end
    return dead and true or false
end

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- A bound copy and a tradeable copy can share an item ID. Check the physical
-- slot, including when a planned equip is finally sent to the client.
local function BagBinding(bag, slot, id)
    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    if issecretvalue and (issecretvalue(info) or (info and issecretvalue(info.isBound))) then
        return "pending"
    end
    local bound = info and info.isBound
    if bound == nil and Trink.TravelItemBound then bound = Trink.TravelItemBound(bag, slot, info) end
    if bound == true then return "bound" end
    local bind = Trink.TravelItemRestrictions and Trink.TravelItemRestrictions(id)
    if bind == 0 then return "free" end
    if bound == false and bind == (Enum and Enum.ItemBind and Enum.ItemBind.OnEquip or 2) then return "unbound" end
    if bound == false or bind or (C_Item.IsBound and ItemLocation) then return "pending" end
    -- Older clients without binding information can still use existing rules.
    -- Never add an item automatically without positive evidence it is bound.
    return "unknown"
end

local function SafeToMove(bag, slot, id)
    local state = BagBinding(bag, slot, id)
    return state ~= "unbound" and state ~= "pending"
end

-- Follow an explicitly chosen BoE or the original soulbound trinket through
-- bag sorts and bank transfers. Never substitute a spare for a banked item.
local function SelectedCopy(bag, slot, id)
    local db = Trink.db or TrinkDB
    local selected = db and db.bindingTrinkets and db.bindingTrinkets[id]
    local guid = selected and selected.guid or db and db.trinketCopies and db.trinketCopies[id]
    return not guid or (Trink.ItemGUID and Trink.ItemGUID(bag, slot) == guid)
end

function Trink:CanUseBagTrinket(bag, slot, id)
    return SafeToMove(bag, slot, id) and SelectedCopy(bag, slot, id)
end

local function InBags(itemID, includeUnbound, checkCopies)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return false end
    local firstBag, firstSlot, count = nil, nil, 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            if Public(C_Container.GetContainerItemID(bag, slot)) == itemID then
                count = count + 1
                if not firstBag and SelectedCopy(bag, slot, itemID)
                    and (includeUnbound or SafeToMove(bag, slot, itemID)) then
                    firstBag, firstSlot = bag, slot
                end
                if firstBag and (not checkCopies or count > 1) then return true, firstBag, firstSlot, count > 1 end
            end
        end
    end
    return firstBag ~= nil, firstBag, firstSlot
end

-- Keep the selected copy stable through bag sorting. Never guess between
-- identical unbound items when the cursor didn't identify one of them.
local function UnboundCopy(id, link, guid)
    if not (C_Container and C_Container.GetContainerItemLink and Trink.TravelGearIdentity) then return end
    local found
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            if Public(C_Container.GetContainerItemID(bag, slot)) == id then
                local current = Public(C_Container.GetContainerItemLink(bag, slot))
                local _, _, currentGUID = Trink:TravelGearIdentity(current, bag, slot)
                if (guid and guid == currentGUID) or (not guid and (not link or link == current)) then
                    local state = BagBinding(bag, slot, id)
                    if state == "pending" or (state == "unbound" and not current) then
                        return nil, "Checking item. Try again in a moment."
                    elseif state == "unbound" then
                        if found then return nil, "Trink can't tell these copies apart." end
                        found = {id = id, link = current, guid = currentGUID, bag = bag, bagSlot = slot}
                    end
                end
            end
        end
    end
    return found
end

function Trink:UnboundTrinket(id)
    local selected = id and self.db.bindingTrinkets and self.db.bindingTrinkets[id]
    if type(selected) ~= "table" then return end
    return UnboundCopy(id, selected.link, selected.guid)
end

local function TrackDrop(db, id, link, guid)
    local selected = db.bindingTrinkets and db.bindingTrinkets[id]
    local known = selected and selected.guid or db.trinketCopies and db.trinketCopies[id]
    if guid and known and guid ~= known and not (db.ignoredTrinkets and db.ignoredTrinkets[id]) then
        return false, "Trink already has a copy of this trinket."
    end
    if not selected or link or guid then
        local item, reason = UnboundCopy(id, Public(link), Public(guid))
        if reason then return false, reason end
        if item then
            if not selected and not (db.ignoredTrinkets and db.ignoredTrinkets[id])
                and Trink:ItemAvailable(id) then return false, "Trink already has a copy of this trinket." end
            db.bindingTrinkets = db.bindingTrinkets or {}
            db.bindingTrinkets[id] = {guid = item.guid, link = not item.guid and item.link or nil}
        end
    end
    if db.ignoredTrinkets then db.ignoredTrinkets[id] = nil end
    return true
end

local function ItemName(id, fallback)
    local name = C_Item.GetItemNameByID(id)
    if issecretvalue and issecretvalue(name) then name = nil end
    return name or fallback or ("item " .. id)
end

local function ChatItemLink(slot, id, savedLink, fallback)
    local link = savedLink
    if issecretvalue and issecretvalue(link) then link = nil end
    if type(link) ~= "string" then
        local currentID = GetInventoryItemID("player", slot)
        if not (issecretvalue and issecretvalue(currentID)) and currentID == id then
            link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        elseif C_Item.GetItemInfo then
            local _, itemLink = C_Item.GetItemInfo(id)
            link = itemLink
        end
        if issecretvalue and issecretvalue(link) then link = nil end
    end
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
    local key = type(link) == "string" and link:match("^(item:[^|]+)")
    return "|cffffffff|H" .. (key or "item:" .. id) .. "|h[" .. ItemName(id, fallback) .. "]|h|r"
end

function Trink:FlushSwapReport(serial)
    if serial ~= self.swapReportSerial or not self.swapReport then return end
    if self.db and self.db.showSwapReports == false then self.swapReport = nil; return end
    if self.EvaluateRidingGear then self:EvaluateRidingGear() end
    if self.pending or self.ridingGearPending or self.weaponPending or self.scheduled then
        C_Timer.After(.2, function() self:FlushSwapReport(serial) end)
        return
    end
    local equipped, restored = {}, {}
    for _, slot in ipairs(REPORT_SLOTS) do
        local change = self.swapReport[slot]
        if change then
            local list = change.action == "restore" and restored or equipped
            list[#list + 1] = ChatItemLink(slot, change.id, change.link)
        end
    end
    self.swapReport = nil
    local parts = {}
    if #equipped > 0 then parts[#parts + 1] = "Equipped " .. table.concat(equipped, ", ") end
    if #restored > 0 then
        parts[#parts + 1] = (#equipped > 0 and "restored " or "Restored ")
            .. table.concat(restored, ", ")
    end
    if #parts > 0 then Print(table.concat(parts, "; ") .. ".") end
end

function Trink:QueueSwapReport(action, slot, id, link)
    if action == "restore" and self.deferredGearStore and self.deferredGearStore[slot] then
        self:StoreRestoredGear(slot, link)
    end
    if not id or (self.db and self.db.showSwapReports == false) then return end
    self.swapReport = self.swapReport or {}
    self.swapReport[slot] = { action = action, id = id, link = link }
    self.swapReportSerial = (self.swapReportSerial or 0) + 1
    local serial = self.swapReportSerial
    C_Timer.After(.2, function() self:FlushSwapReport(serial) end)
end

function Trink:PendingSwapComplete()
    local pending = self.pending
    if not pending then return false end
    if pending.move then
        return Equipped(pending.to) == pending.item and not Equipped(pending.from)
    end
    if pending.swap then
        return Equipped(13) == pending.items[13] and Equipped(14) == pending.items[14]
    end
    return Equipped(pending.slot) == pending.item
end

function Trink:ItemAvailable(id)
    return type(id) == "number" and
        (Equipped(13) == id or Equipped(14) == id or InBags(id)) or false
end

function Trink:BankOpen()
    return (BankFrame and BankFrame.IsShown and BankFrame:IsShown()) or self.bankOpen == true
end

local function CharacterBankType()
    return Enum and Enum.BankType and Enum.BankType.Character or 0
end

local function CharacterBankTabs()
    if not (C_Bank and C_Bank.FetchPurchasedBankTabIDs) then return nil end
    local tabs = C_Bank.FetchPurchasedBankTabIDs(CharacterBankType())
    return type(tabs) == "table" and tabs or nil
end

local function BagCount(id)
    local count = 0
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return 0 end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if Public(C_Container.GetContainerItemID(bag, slot)) == id then count = count + 1 end
        end
    end
    return count
end

local function BankItemSlot(id)
    local tabs = CharacterBankTabs()
    if not tabs or not C_Container or not C_Container.GetContainerNumSlots
        or not C_Container.GetContainerItemID then return nil end
    for _, bag in ipairs(tabs) do
        if type(bag) == "number" then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if Public(C_Container.GetContainerItemID(bag, slot)) == id
                    and Trink:CanUseBagTrinket(bag, slot, id) then return bag, slot end
            end
        end
    end
    return nil
end

local function FreeGeneralSlot(bags)
    if not (C_Container and C_Container.GetContainerNumFreeSlots) then return nil end
    local known = false
    for _, bag in ipairs(bags) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if type(free) == "number" then
            known = true
            if free > 0 and (family == nil or family == 0) then return true end
        end
    end
    if known then return false end
    return nil
end

local function CarriedBagSpace()
    local bags = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do bags[#bags + 1] = bag end
    return FreeGeneralSlot(bags)
end
Trink.HasTravelBagSpace = CarriedBagSpace

function Trink:CharacterBankOpen()
    if not self:BankOpen() then return false, "Open your bank first." end
    if BankFrame and BankFrame.GetActiveBankType
        and BankFrame:GetActiveBankType() ~= CharacterBankType() then
        return false, "Switch to your character bank first."
    end
    return true
end

local function CharacterBankReady(self)
    local open, reason = self:CharacterBankOpen()
    if not open then return false, reason end
    if not (C_Container and C_Container.UseContainerItem
        and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID
        and C_Container.GetContainerNumFreeSlots) then
        return false, "Bank transfer is unavailable on this client."
    end
    local tabs = CharacterBankTabs()
    if not tabs or #tabs == 0 then return false, "Character bank tabs are unavailable." end
    return true, tabs
end

function Trink:ItemLocation(id)
    if Equipped(13) == id or Equipped(14) == id then return "Equipped" end
    if InBags(id, true) then return "In bags" end
    if type(id) == "number" and C_Item and C_Item.GetItemCount then
        local count = C_Item.GetItemCount(id, true)
        if type(Public(count)) == "number" and count > BagCount(id) then return "In bank" end
    end
    if self:BankOpen() and BankItemSlot(id) then return "In bank" end
    return "Missing"
end

function Trink:CanEnableItem(id)
    local location = self:ItemLocation(id)
    return location == "Equipped" or location == "In bags"
        or (location == "In bank" and self:BankOpen())
end

-- Travel items can have the same item ID with different enchants. Resolve all
-- tracked instances together, once per inventory update. A fresh lookup is
-- mandatory before moving anything, even if the row still looks current.
local travelInventory
function Trink:InvalidateTravelBank()
    travelInventory = nil
end

local function TravelInventory(self)
    local entries = self.db and self.db.travelItems
    local open = self:CharacterBankOpen()
    if travelInventory and travelInventory.entries == entries and travelInventory.open == open then
        return travelInventory
    end
    local snapshot = { entries = entries, open = open, bank = {}, items = {}, uncertain = {} }
    travelInventory = snapshot
    if not entries or not next(entries) or not self.TravelGearIdentity or not C_Container
        or not C_Container.GetContainerItemID or not C_Container.GetContainerNumSlots then return snapshot end
    local ids, copies = {}, {}
    for _, entry in pairs(entries) do
        if not entry.ignored and entry.id then ids[entry.id] = true end
    end
    if not next(ids) then return snapshot end
    local function Record(id, bag, slot, where)
        if (issecretvalue and issecretvalue(id)) or not ids[id] then return end
        local link
        if bag == nil then
            link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        elseif C_Container.GetContainerItemLink then
            link = C_Container.GetContainerItemLink(bag, slot)
        end
        local gearKey, key, guid = self:TravelGearIdentity(link, bag, slot)
        if not key then snapshot.uncertain[id] = true; return end
        copies[key] = (copies[key] or 0) + 1
        -- A GUID can become available after an earlier link-only observation.
        -- Still count every matching link when testing for ambiguity.
        local entry = entries[gearKey] or entries[key]
        if not entry or entry.ignored or entry.id ~= id or entry.guid and entry.guid ~= guid then return end
        if not entry.guid and entry.key ~= key then return end
        if entry.key and entry.key:match("^item:%d+:%d*") ~= key:match("^item:%d+:%d*") then return end
        local index = entry.gearKey
        if not index then return end
        local found = snapshot.items[index]
        if found then
            found.ambiguous = true
            if where == "Equipped" then found.location = where end
            return
        end
        snapshot.items[index] = {
            location = where, bag = bag, bagSlot = slot, id = id, gearKey = index,
            key = key, guid = guid,
        }
    end
    local function Scan(bag, where)
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            Record(C_Container.GetContainerItemID(bag, slot), bag, slot, where)
        end
    end
    for slot = 1, 17 do Record(Equipped(slot), nil, slot, "Equipped") end
    for bag = 0, NUM_BAG_SLOTS or 4 do Scan(bag, "In bags") end
    if open then
        for _, bag in ipairs(CharacterBankTabs() or {}) do
            if type(bag) == "number" then Scan(bag, "In bank") end
        end
    end
    local known = TrinkDB.travelBanked or {}
    for gearKey, found in pairs(snapshot.items) do
        if not entries[gearKey].guid and (copies[found.key] > 1 or snapshot.uncertain[found.id]) then
            found.ambiguous = true
        end
        if not found.ambiguous then
            known[gearKey] = found.location == "In bank" or nil
            if known[gearKey] and (not self.IsPrimaryTravelRule or self:IsPrimaryTravelRule(entries[gearKey])) then
                snapshot.bank[#snapshot.bank + 1] = found
            end
        end
    end
    TrinkDB.travelBanked = known
    return snapshot
end

function Trink:TravelBankSlots()
    if not self:CharacterBankOpen() then return {} end
    return TravelInventory(self).bank
end

function Trink:TravelItemLocation(entry)
    local snapshot = TravelInventory(self)
    local found = snapshot.items[entry.gearKey]
    if found then return found.location end
    if not snapshot.open and TrinkDB.travelBanked and TrinkDB.travelBanked[entry.gearKey] then
        local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(entry.id, true)
        if not (issecretvalue and issecretvalue(count)) and count == 0 then return "Missing" end
        return "In bank"
    end
    return "Missing"
end

-- An everyday item can be sitting in a bag only because Trink borrowed
-- its slot. Keep it there for restoration, including both weapon hands.
local function ReservedGear(item)
    local function Weapon(saved)
        if not saved or saved.id ~= item.id then return false end
        return not saved.guid or not item.guid or saved.guid == item.guid
    end
    local state = TrinkDB.ridingGearState
    for _, managed in pairs(state and state.managed or {}) do
        if managed.baselineGUID and item.guid then
            if managed.baselineGUID == item.guid then return true end
        elseif managed.baselineKey == item.key then return true end
        if Weapon(managed.main) or Weapon(managed.off) or Weapon(managed.request) then return true end
    end
    local last = TrinkDB.fishingWeapons or {}
    return Weapon(last[16]) or Weapon(last[17]) or Weapon(TrinkDB.fishingMain)
        or Weapon(TrinkDB.fishingOff) or Weapon(TrinkDB.interruptedFishingMain)
end

local function TransferGear(self, entry, direction, queued)
    if self.bankTransfer then return false, "Wait for the current bank transfer." end
    if not entry or entry.ignored or not self.db.travelItems or self.db.travelItems[entry.gearKey] ~= entry
        or (self.IsPrimaryTravelRule and not self:IsPrimaryTravelRule(entry))
        or not (entry.enabled == false or queued and direction == "recover" and entry.recoverOnBankOpen) then
        return false, "Choose disabled travel gear."
    end
    if InCombatLockdown() or OnTaxi() or self:PlayerUnavailable() or self.pending or self.ridingGearPending
        or (TrinkDB.ridingGearState and TrinkDB.ridingGearState.pending)
        or (UnitCastingInfo and UnitCastingInfo("player")) or (UnitChannelInfo and UnitChannelInfo("player"))
        or (GetCursorInfo and GetCursorInfo()) then return false, "Wait until you can move gear safely." end
    local ready, tabs = CharacterBankReady(self)
    if not ready then return false, tabs end
    self:InvalidateTravelBank()
    local item = TravelInventory(self).items[entry.gearKey]
    local store = direction == "store"
    if not item or item.ambiguous or item.location ~= (store and "In bags" or "In bank") then
        return false, "Couldn't identify that exact item."
    end
    if store and ReservedGear(item) then return false, "Trink needs this item to restore your gear." end
    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(item.bag, item.bagSlot)
    if (issecretvalue and issecretvalue(info)) or (C_Container.GetContainerItemInfo and not info)
        or (info and ((issecretvalue and issecretvalue(info.isLocked))
        or info.isLocked)) then return false, "Wait for this item to unlock." end
    if store and not SafeToMove(item.bag, item.bagSlot, item.id) then
        return false, "Bind this item before storing it in the bank."
    end
    if store then
        if not FreeGeneralSlot(tabs) then return false, "No available space in your character bank." end
    elseif not CarriedBagSpace() then return false, "No available space in your bags." end
    self:StartBankTransfer(direction, entry.gearKey, entry)
    local ok = pcall(C_Container.UseContainerItem, item.bag, item.bagSlot, nil, CharacterBankType(), false)
    if not ok then
        self.bankTransfer = nil
        return false, "The bank blocked that transfer. Try again."
    end
    self:InvalidateTravelBank()
    if self.RefreshPanel then self:RefreshPanel() end
    return true, "Bank transfer requested."
end

function Trink:StoreDisabledGear(entry)
    return TransferGear(self, entry, "store")
end

function Trink:RecoverDisabledGear(entry, queued)
    return TransferGear(self, entry, "recover", queued)
end

function Trink:StoreDisabledItem(index)
    if self.bindingSwap then return false, "Wait for Trink to restore your item." end
    if InCombatLockdown() then return false, "Use the bank outside combat." end
    if GetCursorInfo and GetCursorInfo() then return false, "Clear the cursor before storing a trinket." end
    if self.bankTransfer then return false, "Wait for the current bank transfer." end
    local entry = self.db.items[index]
    if not entry or entry.enabled then return false, "Disable this trinket first." end
    local ready, tabs = CharacterBankReady(self)
    if not ready then return false, tabs end
    if Equipped(13) == entry.id or Equipped(14) == entry.id or BankItemSlot(entry.id) then
        return false, "Trink already has a copy equipped or in the bank."
    end
    local bankSpace = FreeGeneralSlot(tabs)
    if bankSpace == nil then return false, "Bank space is unavailable. Reopen your bank." end
    if not bankSpace then return false, "Your character bank is full." end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if Public(C_Container.GetContainerItemID(bag, slot)) == entry.id
                and self:CanUseBagTrinket(bag, slot, entry.id) then
                self:StartBankTransfer("store", index, entry)
                local ok = pcall(C_Container.UseContainerItem, bag, slot, nil,
                    CharacterBankType(), false)
                if not ok then
                    self.bankTransfer = nil
                    return false, "The bank blocked that transfer. Try again."
                end
                if self.RefreshPanel then self:RefreshPanel() end
                return true, "Bank transfer requested."
            end
        end
    end
    return false, "Move this trinket from equipment to your bags first."
end

local function ClearQueuedRecovery(index, entry)
    entry.recoverOnBankOpen = nil
    local entries = type(index) == "string" and TrinkDB.travelItems or TrinkDB.items
    local saved = entries and entries[index]
    if saved and saved.id == entry.id then saved.recoverOnBankOpen = nil end
end

local function QueuedGear(self, action)
    local entry = self.db.travelItems and self.db.travelItems[action.gearKey]
    if not entry or entry.ignored then return end
    local location = self:TravelItemLocation(entry)
    if action.direction == "store" then
        if entry.enabled == false and entry.autoStoreInBank ~= false and location == "In bags" then
            return self:StoreDisabledGear(entry)
        end
    elseif entry.enabled and entry.recoverOnBankOpen then
        if location == "In bank" then return self:RecoverDisabledGear(entry, true) end
        if location == "In bags" or location == "Equipped" then ClearQueuedRecovery(action.gearKey, entry) end
    end
end

function Trink:ContinueBankQueue()
    local queue = self.autoBankQueue
    if not queue or self.bankTransfer or not self:BankOpen() then return end
    while #queue > 0 do
        local ready, tabs = CharacterBankReady(self)
        if not ready then
            self.autoBankQueue = nil
            self.bankQueueChecked = false
            return
        end
        local bagSpace, bankSpace = CarriedBagSpace(), FreeGeneralSlot(tabs)
        local preferred = bagSpace == false and bankSpace ~= false and "store"
            or bankSpace == false and bagSpace ~= false and "recover" or nil
        local position = 1
        if preferred then
            for candidate, action in ipairs(queue) do
                if action.direction == preferred then position = candidate; break end
            end
        end
        local action = table.remove(queue, position)
        local ok, reason
        if action.gearKey then
            ok, reason = QueuedGear(self, action)
        else
            local index
            for candidate, entry in ipairs(self.db.items) do
                if entry == action.entry then index = candidate; break end
            end
            local entry = index and self.db.items[index]
            local location = entry and self:ItemLocation(entry.id)
            if entry and action.direction == "store" and entry.enabled == false
                and entry.autoStoreInBank ~= false and location == "In bags"
                and self.db.defaults[13] ~= entry.id and self.db.defaults[14] ~= entry.id then
                local needed = true
                for otherIndex, other in ipairs(self.db.items) do
                    if otherIndex ~= index and other.id == entry.id and other.enabled then
                        needed = false
                        break
                    end
                end
                if needed then ok, reason = self:StoreDisabledItem(index) end
            elseif action.direction == "recover" and entry and entry.enabled and entry.recoverOnBankOpen then
                if location == "In bags" or location == "Equipped" then
                    ClearQueuedRecovery(action.savedIndex, entry)
                elseif location == "In bank" then
                    ok, reason = self:RecoverDisabledItem(index, true)
                end
            end
        end
        if ok then
            self.bankTransfer.autoBank = action.direction
            return
        end
        self.autoBankError = self.autoBankError or reason
    end
    self.autoBankQueue = nil
    if self.BankFeedback then
        if self.autoBankError then self:BankFeedback(self.autoBankError)
        elseif self.autoBankStored and self.autoBankStored > 0 then
            self:BankFeedback("Stored " .. self.autoBankStored .. " disabled item"
                .. (self.autoBankStored == 1 and "" or "s") .. " in your bank.")
        end
    end
end

-- Saving at the bank can disable a piece while Trink is still wearing it.
-- Only an actual restoration of its borrowed slot can trigger this deposit.
-- Manual equipment changes and ordinary equipped items never trigger it.
function Trink:StoreRestoredGear(slot, link)
    local deferred = self.deferredGearStore
    local action = deferred[slot]
    deferred[slot] = nil
    if not link or link ~= action.original then return end
    local attempts = 0
    local function Ready()
        if self.deferredGearStore ~= deferred or not self:CharacterBankOpen() or InCombatLockdown()
            or (self.editingOptions and self:OptionsDirty()) then return end
        if self.pending or self.ridingGearPending or self.weaponPending or self.bankTransfer then
            attempts = attempts + 1
            if attempts < 12 then C_Timer.After(.25, Ready) end
            return
        end
        self:InvalidateTravelBank()
        self.autoBankQueue = self.autoBankQueue or {}
        table.insert(self.autoBankQueue, action)
        self:ContinueBankQueue()
    end
    C_Timer.After(.25, Ready)
end

function Trink:StartBankQueue(force)
    if not self.db or self.bindingSwap or not self:BankOpen() or InCombatLockdown()
        or (self.bankQueueChecked and not force) then return end
    if self.editingOptions and self:OptionsDirty() then return end
    local ready = CharacterBankReady(self)
    if not ready then return end
    self:InvalidateTravelBank()
    self.deferredGearStore = {}
    self.bankQueueChecked = true
    local stores, recovers, seen = {}, {}, {}
    for index, entry in ipairs(self.db.items) do
        if entry.autoStoreInBank ~= false and entry.enabled == false
            and type(entry.id) == "number" and not seen[entry.id]
            and self:ItemLocation(entry.id) == "In bags" and InBags(entry.id) then
            stores[#stores + 1] = { direction = "store", entry = entry }
            seen[entry.id] = true
        end
        if entry.enabled and entry.recoverOnBankOpen then
            recovers[#recovers + 1] = { direction = "recover", entry = entry,
                savedIndex = index }
        end
    end
    for gearKey, entry in pairs(self.db.travelItems or {}) do
        if not entry.ignored and entry.gearKey == gearKey
            and (not self.IsPrimaryTravelRule or self:IsPrimaryTravelRule(entry)) then
            if entry.enabled == false and entry.autoStoreInBank ~= false then
                local item = TravelInventory(self).items[gearKey]
                if item and not item.ambiguous then
                    -- A restore can already be visible in bags before its
                    -- equipment event arrives. Wait for the same confirmation.
                    local pending = self.ridingGearPending
                    local slot = item.location == "Equipped" and item.bagSlot
                        or item.location == "In bags" and pending and pending.action == "restore" and pending.slot
                    local state = TrinkDB.ridingGearState
                    local managed = slot and state and state.managed and state.managed[slot]
                    local weapon = managed and managed.current
                    if managed and (managed.targetKey == item.key or (weapon and weapon.id == item.id and
                        (weapon.guid and weapon.guid == item.guid or not weapon.guid and weapon.link and weapon.link == entry.link))) then
                        self.deferredGearStore[slot] = {
                            direction = "store", gearKey = gearKey,
                            original = managed.baselineLink or (managed.main and managed.main.link),
                        }
                    elseif item.location == "In bags" and SafeToMove(item.bag, item.bagSlot, item.id) then
                        stores[#stores + 1] = { direction = "store", gearKey = gearKey }
                    end
                end
            elseif entry.enabled and entry.recoverOnBankOpen then
                recovers[#recovers + 1] = { direction = "recover", gearKey = gearKey }
            end
        end
    end
    local queue = {}
    for _, action in ipairs(recovers) do queue[#queue + 1] = action end
    for _, action in ipairs(stores) do queue[#queue + 1] = action end
    self.autoBankStored = 0
    self.autoBankError = nil
    if #queue == 0 then return end
    self.autoBankQueue = queue
    self:ContinueBankQueue()
end

function Trink:RecoverDisabledItem(index, queued)
    if self.bindingSwap then return false, "Wait for Trink to restore your item." end
    if InCombatLockdown() then return false, "Use the bank outside combat." end
    if GetCursorInfo and GetCursorInfo() then return false, "Clear the cursor before retrieving a trinket." end
    if self.bankTransfer then return false, "Wait for the current bank transfer." end
    local entry = self.db.items[index]
    if not entry or (entry.enabled and not (queued and entry.recoverOnBankOpen)) then
        return false, "Choose a banked trinket." end
    local ready, reason = CharacterBankReady(self)
    if not ready then return false, reason end
    local bag, slot = BankItemSlot(entry.id)
    if not bag then return false, "Trinket not found in your character bank." end
    local bagSpace = CarriedBagSpace()
    if bagSpace == nil then return false, "Bag space is unavailable. Reopen your bags." end
    if not bagSpace then return false, "Your bags are full." end
    self:StartBankTransfer("recover", index, entry)
    local ok = pcall(C_Container.UseContainerItem, bag, slot, nil,
        CharacterBankType(), false)
    if not ok then
        self.bankTransfer = nil
        return false, "The bank blocked that transfer. Try again."
    end
    if self.RefreshPanel then self:RefreshPanel() end
    return true, "Moving trinket into your bags..."
end

function Trink:StartBankTransfer(direction, index, entry)
    local transfer = { direction = direction, index = index, entry = entry,
        db = self.db, id = entry.id, before = type(index) == "number" and BagCount(entry.id) }
    self.bankTransfer = transfer
    C_Timer.After(3, function()
        if self.bankTransfer ~= transfer then return end
        self:CheckBankTransfer()
        if self.bankTransfer == transfer then
            self.bankTransfer = nil
            if transfer.autoBank then self.autoBankQueue = nil end
            if self.BankFeedback then self:BankFeedback("Bank transfer did not complete. Check your bank and bags.") end
            if self.RefreshPanel then self:RefreshPanel() end
        end
    end)
end

function Trink:CheckBankTransfer()
    local transfer = self.bankTransfer
    if not transfer then return end
    self:InvalidateTravelBank()
    local gear = type(transfer.index) == "string"
    if gear then
        local item = TravelInventory(self).items[transfer.index]
        if not item or item.ambiguous or item.location ~= (transfer.direction == "store" and "In bank" or "In bags") then return end
    else
        local count = BagCount(transfer.id)
        if transfer.direction == "store" and count >= transfer.before then return end
        if transfer.direction == "recover" and count <= transfer.before then return end
    end
    self.bankTransfer = nil
    if gear and transfer.direction == "recover" then
        local entry = self.db.travelItems and self.db.travelItems[transfer.index]
        if entry and not entry.ignored and (entry == transfer.entry or entry.recoverOnBankOpen) then
            entry.enabled = true
            ClearQueuedRecovery(transfer.index, entry)
            self:InvalidateTravelGear()
            self:Schedule(0)
            if self.BankFeedback then self:BankFeedback("Travel gear moved into your bags.") end
        end
    elseif transfer.direction == "recover" then
        local present = false
        if self.db == transfer.db then
            for _, entry in ipairs(self.db.items) do
                if entry == transfer.entry then present = true; break end
            end
        end
        if present then
            transfer.entry.enabled = true
            ClearQueuedRecovery(transfer.index, transfer.entry)
            self:BalanceRuleSlots()
            self:Schedule(0)
            if self.BankFeedback then self:BankFeedback(transfer.autoBank
                and "Queued trinket moved into bags." or "Trinket moved into bags and enabled.") end
        end
    elseif transfer.autoBank then
        self.autoBankStored = (self.autoBankStored or 0) + 1
    elseif self.BankFeedback then self:BankFeedback(gear and "Travel gear stored in bank." or "Trinket stored in bank.") end
    if self.RefreshPanel then self:RefreshPanel() end
    if self.autoBankQueue then self:ContinueBankQueue() end
end

function Trink:IsTrinket(id)
    id = tonumber(id)
    if not id or id <= 0 or id > 2147483647 or id ~= math.floor(id) then return false end
    local _, _, _, equipLocation = C_Item.GetItemInfoInstant(id)
    return Public(equipLocation) == "INVTYPE_TRINKET"
end

local function NormalizePlaces(places)
    local result = {}
    for _, place in ipairs(type(places) == "table" and places or {}) do
        if #result >= 12 then break end
        if type(place) == "table" and EXTRA_CATEGORIES[place.category]
            and type(place.name) == "string" and place.name ~= "" then
            result[#result + 1] = {
                category = place.category, name = place.name:sub(1, 80),
                instanceID = type(place.instanceID) == "number" and place.instanceID or nil,
                negative = place.negative == true,
            }
        end
    end
    return result
end

-- A player rule only opts into battlegrounds through this explicit second
-- condition. Old instance fields and extra places can outlive a rule change.
local function NormalizeBattleground(bg)
    if type(bg) ~= "table" then return end
    local name, id = bg.instanceName, bg.instanceID
    if type(name) ~= "string" or not name:find("%S") then name = nil end
    if type(id) ~= "number" or id <= 0 or id ~= math.floor(id) then id = nil end
    if not name and not id then return end
    return { instanceName = name and name:sub(1, 80), instanceID = id,
        extraPlaces = NormalizePlaces(bg.extraPlaces) }
end

function Trink:NormalizeItems(items, migrateCommission)
    local result = {}
    if type(items) ~= "table" then return result end
    -- Keep later rules even if a saved list has a gap in its numeric keys.
    local indices = {}
    for index in pairs(items) do
        if type(index) == "number" and index >= 1 and index == math.floor(index) then
            indices[#indices + 1] = index
        end
    end
    table.sort(indices)
    for _, index in ipairs(indices) do
        local entry = items[index]
        local id = type(entry) == "table" and tonumber(entry.id)
        if id and id > 0 and id <= 2147483647 and id == math.floor(id) then
            local environment = entry.environment
            -- Convert the old suggested WPL row once. Later user-selected
            -- WPL-only Zone rows must remain possible after this migration.
            if migrateCommission and id == 12846 and environment == "zone"
                and ZoneKey(entry.zoneName) == "western plaguelands" then
                environment = "argentdawn"
            end
            local restoreDefault
            if type(entry.restoreDefault) == "boolean" then restoreDefault = entry.restoreDefault end
            local primary, extraClasses = self:NormalizePlayerClasses(environment, entry.extraClasses)
            result[#result + 1] = {
                id = id,
                slot = entry.slot == 13 and 13 or 14,
                -- Rows saved before Auto existed retain their chosen slot.
                slotMode = entry.slotMode == "auto" and "auto" or "fixed",
                environment = VALID_ENVIRONMENTS[primary] and primary or "off",
                extraClasses = extraClasses,
                pvpBattleground = self.PLAYER_TARGET_LABELS[primary] and NormalizeBattleground(entry.pvpBattleground),
                customRule = entry.customRule == true or nil,
                legacyRidingPlaces = entry.legacyRidingPlaces == true or nil,
                movementDelay = self.MOVEMENT_TRINKETS[id] and self:MovementDelay(entry.movementDelay) or nil,
                unequipOnTarget = TargetSetting(id, entry.unequipOnTarget),
                swapOnCooldown = entry.swapOnCooldown == true or nil,
                restoreDefault = restoreDefault,
                enabled = entry.enabled ~= false,
                autoStoreInBank = entry.autoStoreInBank ~= false,
                recoverOnBankOpen = entry.recoverOnBankOpen == true or nil,
                mountedOnly = entry.mountedOnly == true or
                    (entry.mountedOnly == nil and self:IsRidingTrinket(id)
                        and self.REQUIRED_BIOMES[id] ~= nil and entry.environment == self.REQUIRED_BIOMES[id]),
                instanceName = type(entry.instanceName) == "string" and entry.instanceName:sub(1, 80) or nil,
                instanceID = type(entry.instanceID) == "number" and entry.instanceID or nil,
                instanceCategory = EXTRA_CATEGORIES[entry.instanceCategory]
                    and entry.instanceCategory or nil,
                zoneName = type(entry.zoneName) == "string" and entry.zoneName:sub(1, 80) or nil,
                extraPlaces = NormalizePlaces(entry.extraPlaces),
            }
        end
    end
    return result
end

local function InstanceGroupKey(entry)
    local name = InstanceKey(entry.instanceName)
    if name ~= "" then return name end
    if entry.instanceID then return "#" .. entry.instanceID end
end

function Trink:RuleGroupKey(entry)
    if not entry or entry.environment == "off" or not VALID_ENVIRONMENTS[entry.environment] then return nil end
    local area = entry.environment
    if entry.extraClasses then
        area = area .. ":" .. table.concat(entry.extraClasses, ",")
    elseif area == "cleanse" then
        -- Different cleansers match different debuffs. One isn't a backup
        -- for another just because they share an activity label.
        area = area .. ":" .. entry.id
    elseif area == "places" then
        local keys = {}
        for _, place in ipairs(entry.extraPlaces or {}) do
            if not place.negative then
                keys[#keys + 1] = place.category .. ":" .. string.lower(place.name)
            end
        end
        if #keys == 0 then
            local hasExclusion = false
            for _, place in ipairs(entry.extraPlaces or {}) do
                if place.negative then hasExclusion = true; break end
            end
            if not hasExclusion then return nil end
            keys[1] = "all"
        end
        table.sort(keys)
        area = area .. ":" .. table.concat(keys, ",")
    elseif area == "instance" then
        local name = InstanceGroupKey(entry)
        if not name then return nil end
        area = area .. ":" .. name
    elseif area == "zone" then
        local name = ZoneKey(entry.zoneName)
        if name == "" then return nil end
        area = area .. ":" .. name
    end
    local bg = self.PLAYER_TARGET_LABELS[entry.environment] and entry.pvpBattleground
    local bgKey = bg and InstanceGroupKey(bg)
    if bgKey then
        local places = {}
        for _, place in ipairs(bg.extraPlaces or {}) do
            places[#places + 1] = (place.negative and "-" or "+") .. place.category .. ":" .. string.lower(place.name)
        end
        table.sort(places)
        area = area .. ":bg:" .. bgKey .. ":" .. table.concat(places, ",")
    end
    local exclusions, limits = {}, {}
    for _, place in ipairs(entry.extraPlaces or {}) do
        if place.negative then
            exclusions[#exclusions + 1] = place.category .. ":" .. string.lower(place.name)
        elseif self:RequiresEnvironment(entry) then
            limits[#limits + 1] = place.category .. ":" .. string.lower(place.name)
        end
    end
    if #limits > 0 then
        table.sort(limits)
        area = area .. ":only:" .. table.concat(limits, ",")
    end
    if #exclusions > 0 then
        table.sort(exclusions)
        area = area .. ":except:" .. table.concat(exclusions, ",")
    end
    local mounted = entry.environment == "mounted" or entry.mountedOnly
    return area .. (mounted and ":mounted" or ":any")
end

function Trink:BalanceRuleSlots(preserveEntry)
    local groups = {}
    for _, entry in ipairs(self.db.items) do
        local key = self:RuleGroupKey(entry)
        if key and entry.enabled and entry.slotMode ~= "auto" then
            local pair = groups[key] or {}
            groups[key] = pair
            if #pair < 2 then pair[#pair + 1] = entry end
        end
    end
    local edges = {}
    local function link(left, right)
        edges[left] = edges[left] or {}
        edges[right] = edges[right] or {}
        edges[left][#edges[left] + 1] = right
        edges[right][#edges[right] + 1] = left
    end
    for _, pair in pairs(groups) do
        if #pair == 2 then link(pair[1], pair[2]) end
    end
    -- Mounted-only rules overlap every area rule with Mount ticked. For each
    -- area, pair the first two applicable mounted rows in table order. Areas
    -- themselves remain independent (for example, Desert and Forest).
    for key in pairs(groups) do
        if key ~= "mounted:mounted" and key:sub(-8) == ":mounted" then
            local pair = {}
            for _, entry in ipairs(self.db.items) do
                if entry.enabled and entry.slotMode ~= "auto" and (entry.environment == "mounted"
                    or self:RuleGroupKey(entry) == key) then
                    pair[#pair + 1] = entry
                    if #pair == 2 then break end
                end
            end
            if #pair == 2 then link(pair[1], pair[2]) end
        end
    end

    -- Keep the slot the user clicked while satisfying any overlapping pairs.
    -- Following rows in a condition remain ordered backups.
    local visited = {}
    for _, first in ipairs(self.db.items) do
        if edges[first] and not visited[first] then
            local component, queue = {}, { first }
            visited[first] = true
            local head = 1
            while queue[head] do
                local entry = queue[head]
                head = head + 1
                component[#component + 1] = entry
                for _, neighbor in ipairs(edges[entry]) do
                    if not visited[neighbor] then
                        visited[neighbor] = true
                        queue[#queue + 1] = neighbor
                    end
                end
            end
            local anchor = first
            for _, entry in ipairs(component) do
                if entry == preserveEntry then anchor = entry; break end
            end
            local slots, pending = { [anchor] = anchor.slot }, { anchor }
            head = 1
            while pending[head] do
                local entry = pending[head]
                head = head + 1
                local opposite = slots[entry] == 13 and 14 or 13
                for _, neighbor in ipairs(edges[entry]) do
                    if not slots[neighbor] then
                        slots[neighbor] = opposite
                        pending[#pending + 1] = neighbor
                    end
                end
            end
            for _, entry in ipairs(component) do entry.slot = slots[entry] end
        end
    end
end

function Trink:SetRuleSlot(index, slot)
    if InCombatLockdown() or (slot ~= "auto" and slot ~= 13 and slot ~= 14) then return false end
    local entry = self.db.items[index]
    if not entry then return false end
    if slot == "auto" then
        entry.slotMode = "auto"
        self:BalanceRuleSlots()
    else
        entry.slotMode = "fixed"
        entry.slot = slot
        self:BalanceRuleSlots(entry)
    end
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true
end

local function NewRule(id)
    local recommended = Trink:RecommendedEnvironment(id) or "off"
    return {
        id = id, slot = 14, slotMode = "auto",
        environment = recommended, enabled = true,
        unequipOnTarget = TargetSetting(id),
        movementDelay = Trink.MOVEMENT_TRINKETS[id] and Trink:MovementDelay() or nil,
        autoStoreInBank = true, mountedOnly = Trink:IsRidingTrinket(id) and recommended ~= "mounted",
    }
end

local function CopyTable(source)
    if type(source) ~= "table" then return source end
    local result = {}
    for key, value in pairs(source) do result[key] = CopyTable(value) end
    return result
end
Trink.CopyConfig = CopyTable

-- A default doesn't participate in rule matching. Keep its previous rule
-- separately so that moving it back restores the player's choices.
local function AppendActive(db, id)
    local entry
    for _, slot in ipairs(SLOTS) do
        if db.defaults[slot] == id then
            db.defaults[slot] = nil
            entry = db.defaultRules[id] or NewRule(id)
            db.defaultRules[id] = nil
            entry.enabled = true
            entry.recoverOnBankOpen = Trink:ItemLocation(id) == "In bank" or nil
            entry.swapOnCooldown = db.defaultCooldowns[id] or nil
            db.defaultCooldowns[id] = nil
            break
        end
    end
    db.items[#db.items + 1] = entry or NewRule(id)
end

function Trink:AddItem(id, link, guid)
    if InCombatLockdown() then return false, "Edit the list outside combat." end
    if self.bankTransfer then return false, "Wait for the current bank transfer." end
    if not self:IsTrinket(id) then return false, "Drop a trinket from your bags." end
    id = tonumber(id)
    for _, entry in ipairs(self.db.items) do
        if entry.id == id then return false, "That trinket is already in the list." end
    end
    local ok, reason = TrackDrop(self.db, id, link, guid)
    if not ok then return false, reason end
    AppendActive(self.db, id)
    self:BalanceRuleSlots()
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true
end

-- X forgets the item. Moving a row to a default slot keeps its settings.
function Trink:RemoveItem(index)
    local db = self.db
    if InCombatLockdown() or not self.editingOptions or not db.items[index] then return false end
    local id = table.remove(db.items, index).id
    db.ignoredTrinkets = db.ignoredTrinkets or {}
    db.ignoredTrinkets[id] = true
    if db.bindingTrinkets then db.bindingTrinkets[id] = nil end
    db.favourites[id] = nil
    db.hiddenSpeedItems[id] = nil
    db.defaultCooldowns[id] = nil
    db.cooldownReplacements[id] = nil
    for source, backup in pairs(db.cooldownReplacements) do
        if backup == id then db.cooldownReplacements[source] = nil end
    end
    self:BalanceRuleSlots()
    self:RefreshPanel()
    self:Schedule(0)
    return true
end

-- Discovery must respect both unsaved changes and the saved loadout.
local function KnownTrinkets(db, saved)
    local seen, tracked = {}, {}
    local function exclude(config)
        for _, id in pairs(config.defaults) do seen[id], tracked[id] = true, true end
        for _, entry in ipairs(config.items) do seen[entry.id], tracked[entry.id] = true, true end
        for id in pairs(config.ignoredTrinkets or {}) do seen[id] = true end
    end
    exclude(db)
    if saved ~= db then exclude(saved) end
    return seen, tracked
end

local function AddDiscoveredRule(db, saved, id, enabled)
    local entry = NewRule(id)
    entry.enabled = enabled
    db.items[#db.items + 1] = entry
    if saved ~= db then saved.items[#saved.items + 1] = CopyTable(entry) end
end

-- Discover only confirmed soulbound trinkets. Append to both copies while
-- editing so new loot neither dirties a draft nor rolls back the player's edits.
function Trink:DiscoverTrinkets()
    local db = self.db
    if not db or db.firstOpenPending or not C_Container or not C_Container.GetContainerItemID
        or not C_Container.GetContainerNumSlots then return 0 end
    if InCombatLockdown() or self.worldExitAt or self.bankTransfer or self.bindingSwap then
        self.discoveryPending = true
        return 0
    end
    self.discoveryPending = nil
    local saved = self.editingOptions and TrinkDB or db
    local seen, tracked = KnownTrinkets(db, saved)
    local waiting, added = {}, 0
    local copies = saved.trinketCopies or {}
    saved.trinketCopies, db.trinketCopies = copies, copies
    for id in pairs(copies) do
        if not tracked[id] then copies[id] = nil end
    end
    local worn, carried = {}, {}
    local function clearBoundSelection(config, id, guid)
        local selected = config.bindingTrinkets and config.bindingTrinkets[id]
        if selected and selected.guid == guid then
            copies[id], config.bindingTrinkets[id] = guid, nil
        end
    end
    local function boundCopy(id, guid)
        if not guid then return end
        clearBoundSelection(db, id, guid)
        if saved ~= db then clearBoundSelection(saved, id, guid) end
        if not carried[id] or guid == copies[id] then carried[id] = guid end
    end
    for slot = 13, 14 do
        local id = Public(Equipped(slot))
        if id and not worn[id] then
            worn[id] = slot
            if tracked[id] and self.ItemGUID then
                local guid = self.ItemGUID(nil, slot)
                copies[id] = guid or copies[id]
                boundCopy(id, guid)
            end
        end
    end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            local id = Public(C_Container.GetContainerItemID(bag, slot))
            if tracked[id] and not worn[id] and self.ItemGUID and BagBinding(bag, slot, id) == "bound" then
                boundCopy(id, self.ItemGUID(bag, slot))
            elseif type(id) == "number" and not seen[id] then
                local _, _, _, location = C_Item.GetItemInfoInstant(id)
                if not Public(location) then
                    if not waiting[id] and not (self.discoveryWaiting and self.discoveryWaiting[id])
                        and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
                    waiting[id] = true
                elseif location == "INVTYPE_TRINKET" then
                    local state = BagBinding(bag, slot, id)
                    if state == "bound" then
                        seen[id] = true
                        if self.ItemGUID then
                            copies[id] = worn[id] and self.ItemGUID(nil, worn[id])
                                or self.ItemGUID(bag, slot)
                        end
                        AddDiscoveredRule(db, saved, id, true)
                        added = added + 1
                    elseif state == "pending" then
                        waiting[id] = true
                    end
                else
                    seen[id] = true
                end
            end
        end
    end
    for id, guid in pairs(carried) do
        -- Replace a lost copy only when the client can rule out a second
        -- copy in the bank. A manually selected BoE remains pinned.
        if not copies[id] or (guid ~= copies[id] and C_Item.GetItemCount
            and Public(C_Item.GetItemCount(id, true)) == 1) then copies[id] = guid end
    end
    self.discoveryWaiting = next(waiting) and waiting or nil
    if added > 0 then
        if self.RefreshItemBadges then self:RefreshItemBadges() end
        self:Schedule(0)
    end
    return added
end

-- Bank discovery is read-only. New rows go to Disabled, so finding them
-- never queues a withdrawal or makes them candidates for an equipment swap.
function Trink:DiscoverBankItems()
    local db = self.db
    if not db or not self:CharacterBankOpen() or not C_Container or not C_Container.GetContainerNumSlots
        or not C_Container.GetContainerItemID then return 0 end
    if InCombatLockdown() or self.worldExitAt or self.bankTransfer or self.bindingSwap then
        self.bankDiscoveryPending = true
        return 0
    end
    self.bankDiscoveryPending = nil
    local tabs = CharacterBankTabs()
    if not tabs or #tabs == 0 then return 0 end
    local saved = self.editingOptions and TrinkDB or db
    local seen = KnownTrinkets(db, saved)
    local candidates, byID = {}, {}
    local waiting, added = {}, 0
    for _, slot in ipairs(SLOTS) do
        local id = Public(Equipped(slot))
        if id then seen[id] = true end
    end
    local function inspect(bag, slot)
        local id = Public(C_Container.GetContainerItemID(bag, slot))
        if type(id) ~= "number" or seen[id] then return end
        local _, _, _, location = C_Item.GetItemInfoInstant(id)
        if not Public(location) then waiting[id] = true; return end
        if location ~= "INVTYPE_TRINKET" then seen[id] = true; return end
        local state = BagBinding(bag, slot, id)
        if state == "pending" then waiting[id] = true; return end
        if state ~= "bound" then return end
        seen[id] = true
        candidates[#candidates + 1] = id
        byID[id] = { guid = self.ItemGUID and self.ItemGUID(bag, slot) }
    end
    for _, bag in ipairs(tabs) do
        if type(bag) == "number" then
            for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do inspect(bag, slot) end
        end
    end
    -- The bank can open before the first bag scan. Prefer a carried copy
    -- and never confuse a tradeable spare with a bound copy in the bank.
    if #candidates > 0 then
        for bag = 0, NUM_BAG_SLOTS or 4 do
            for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
                local id = Public(C_Container.GetContainerItemID(bag, slot))
                if byID[id] then
                    local state = BagBinding(bag, slot, id)
                    if state == "pending" then waiting[id] = true end
                    if state ~= "unbound" or not byID[id].guid then byID[id] = nil end
                end
            end
        end
        for _, id in ipairs(candidates) do
            if byID[id] then
                if db.firstOpenPending and not next(db.items) then db.bankBeforeSetup = true end
                db.trinketCopies[id] = byID[id].guid
                AddDiscoveredRule(db, saved, id, false)
                added = added + 1
            end
        end
    end
    local gear = self.NewBankTravelItems and self:NewBankTravelItems(tabs, waiting) or {}
    for _, rule in ipairs(gear) do
        local key = rule.gearKey
        db.travelItems[key] = rule
        if saved ~= db then saved.travelItems[key] = CopyTable(rule) end
        saved.travelBanked[key] = true
        added = added + 1
    end
    if #gear > 0 then
        self:InvalidateTravelBank()
        self:InvalidateTravelGear()
    end
    local previous = self.bankDiscoveryWaiting
    self.bankDiscoveryWaiting = next(waiting) and waiting or nil
    if C_Item.RequestLoadItemDataByID then
        for id in pairs(waiting) do
            if not (previous and previous[id]) then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    if added > 0 then
        if self.RefreshPanel then self:RefreshPanel() end
        if self.RefreshItemBadges then self:RefreshItemBadges() end
    end
    return added
end

-- Coalesce bursts of slot notifications. A timer from a closed bank
-- must never scan the next visit or start any transfers.
local function QueueBankScan(delay)
    if not Trink.bankOpen or Trink.bankScanQueued then return end
    local session = Trink.bankSession
    Trink.bankScanQueued = true
    C_Timer.After(delay or .1, function()
        if not Trink.bankOpen or session ~= Trink.bankSession then return end
        Trink.bankScanQueued = nil
        Trink:DiscoverBankItems()
        if not Trink.bankDiscoveryPending then Trink:StartBankQueue() end
    end)
end

function Trink:MoveRule(from, to, swap)
    if InCombatLockdown() then return false end
    local items = self.db.items
    if type(from) ~= "number" or type(to) ~= "number"
        or from < 1 or from > #items or to < 1 or to > #items
        or from ~= math.floor(from) or to ~= math.floor(to) then return false end
    if from ~= to then
        -- Priority arrows leave intervening Manual and disabled rows in place.
        -- Dragging inserts the row at the exact position the player chose.
        if swap then
            items[from], items[to] = items[to], items[from]
        else
            table.insert(items, to, table.remove(items, from))
        end
        self:BalanceRuleSlots()
        if self.RefreshPanel then self:RefreshPanel() end
        self:Schedule(0)
    end
    return true
end

-- Record only pairs the player actually reversed. A temporary rule can hide
-- one of the two until the player stops moving or clears a target.
function Trink:TrackPriorityChanges(previous)
    local rank, changes = {}, {}
    for index, entry in ipairs(previous) do rank[entry.id] = index end
    local items = self.db.items
    for index, first in ipairs(items) do
        if first.enabled and first.environment ~= "off" and first.slotMode == "auto" and rank[first.id] then
            local waiting = self.priorityChanges and self.priorityChanges[first.id]
            for nextIndex = index + 1, #items do
                local second = items[nextIndex]
                if second.enabled and second.environment ~= "off" and second.slotMode == "auto" and rank[second.id]
                    and (rank[first.id] > rank[second.id] or (waiting and waiting[second.id])) then
                    changes[first.id] = changes[first.id] or {}
                    changes[first.id][second.id] = true
                end
            end
        end
    end
    self.priorityChanges = next(changes) and changes or nil
end

function Trink:SetDefault(slot, id, link, guid)
    if InCombatLockdown() then return false, "Edit defaults outside combat." end
    if self.bankTransfer then return false, "Wait for the current bank transfer." end
    if slot ~= 13 and slot ~= 14 then return false, "Choose trinket slot 1 or 2." end
    if id ~= nil and not self:IsTrinket(id) then return false, "Drop a trinket here." end
    id = id and tonumber(id) or nil
    if id == self.db.defaults[slot] then return true end
    local db, old = self.db, self.db.defaults[slot]
    if id then
        local ok, reason = TrackDrop(db, id, link, guid)
        if not ok then return false, reason end
    end
    local other = slot == 13 and 14 or 13
    local displaced
    if not id then
        -- Explicitly clearing a slot is different from replacing its contents.
        db.defaultRules[old] = nil
        db.ignoredTrinkets = db.ignoredTrinkets or {}
        db.ignoredTrinkets[old] = true
        if db.bindingTrinkets then db.bindingTrinkets[old] = nil end
    elseif db.defaults[other] == id then
        db.defaults[other] = old
    else
        local source
        for index, entry in ipairs(db.items) do
            if entry.id == id then
                source = index
                break
            end
        end
        if source then
            local entry = table.remove(db.items, source)
            db.defaultCooldowns[id] = entry.swapOnCooldown or nil
            entry.swapOnCooldown, entry.recoverOnBankOpen = nil, nil
            db.defaultRules[id] = entry
        end
        if old then
            AppendActive(db, old)
            displaced = old
        end
    end
    db.defaults[slot] = id
    self:BalanceRuleSlots()
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true, nil, displaced
end

function Trink:HoldWaterExit(water)
    if water then
        self.waterHeld = true
        self.waterExitUntil, self.waterExitToken = nil, nil
    elseif self.waterHeld then
        if not self.waterExitUntil then
            self.waterExitUntil = GetTime() + WATER_EXIT_GRACE
            local token = {}
            self.waterExitToken = token
            C_Timer.After(WATER_EXIT_GRACE, function()
                if self.waterExitToken ~= token then return end
                local environment = self:ReadEnvironment()
                if not environment.rawWater then self:Schedule(0) end
            end)
        elseif GetTime() >= self.waterExitUntil then
            self.waterHeld = false
            self.waterExitUntil, self.waterExitToken = nil, nil
        end
    end
    return self.waterHeld == true
end

local function ReadArea(self)
    local zone = GetZoneText() or ""
    local subzone = GetSubZoneText() or ""
    local instance, instanceID, instanceType = "", nil, "none"
    if GetInstanceInfo then
        local name, kind, _, _, _, _, _, id = GetInstanceInfo()
        if kind and kind ~= "none" then instance, instanceID, instanceType = name or "", id, kind end
    end
    local swimming = IsSwimming and IsSwimming("player")
    local submerged = IsSubmerged and IsSubmerged("player")
    local mounted = IsMounted and IsMounted()
    if issecretvalue then
        if issecretvalue(swimming) then swimming = nil end
        if issecretvalue(submerged) then submerged = nil end
        if issecretvalue(mounted) then mounted = nil end
    end
    local environment = self:Environment(zone, subzone, instance, swimming, submerged)
    environment.rawWater = environment.water
    -- Hold equipment rules briefly after leaving water; Luffa's cleanse
    -- metadata still reads the actual swimming state in Cleanse.lua.
    environment.water = self:HoldWaterExit(environment.rawWater)
    environment.mounted = mounted == true
    environment.movement, environment.mountedBlocked = self:ReadMovement(environment.mounted)
    if self.TravelGearChoice then environment.travelGear = self:TravelGearChoice(environment) end
    return environment, zone, subzone, instance, instanceID, instanceType
end

function Trink:ReadEnvironment()
    local environment, zone, subzone, instance, instanceID, instanceType = ReadArea(self)
    environment.zoneName, environment.instanceType = zone, instanceType
    environment.target = self:ReadTarget(environment)
    local area = ZoneKey(zone)
    local dungeon = InstanceKey(instance)
    environment.argentdawn = (instanceType == "none"
        and (area == "western plaguelands" or area == "eastern plaguelands"))
        or (instanceType == "party" and (dungeon == "scholomance" or dungeon == "stratholme"))
    local battlegroundProfile = self:AutoTrinketsEnabled() and instanceType == "pvp"
        and self:HasBattlegroundRule(environment, instance, instanceID)
    local key
    if battlegroundProfile then
        -- Mount, water and subzone changes do not end a manual pause inside
        -- a battleground loadout. Leaving the BG changes this key.
        key = "battleground\031" .. tostring(instanceID or "") .. "\031" .. InstanceKey(instance)
    else
        key = zone .. "\031" .. subzone .. "\031" .. instance .. "\031"
            .. tostring(instanceID or "") .. "\031" .. (environment.water and "water" or "dry")
            .. "\031" .. (environment.mounted and "mounted" or "unmounted")
        if environment.movement then key = key .. "\031movement" end
        if environment.target then key = key .. "\031" .. environment.target end
    end
    return environment, key, zone, subzone, instance, instanceID, instanceType, battlegroundProfile
end

local function MountedRulePaused(entry, environment)
    return environment.mountedBlocked and entry.unequipOnTarget and Trink:IsRidingRule(entry)
end

-- Return the best matching place, whether there are inclusion limits, and
-- whether an exclusion vetoed the entire selection.
local function MatchPlaces(places, environment, instance, instanceID, priority)
    if not places or not places[1] then return priority, false end
    local limited = false
    for _, place in ipairs(places) do
        local candidate = PlacePriority(place, environment, instance, instanceID)
        if place.negative then
            if candidate then return nil, false, true end
        else
            limited = true
            if candidate and (not priority or candidate < priority) then priority = candidate end
        end
    end
    return priority, limited
end

local function MatchingPriority(entry, environment, instance, instanceID)
    if MountedRulePaused(entry, environment) then return nil end
    if entry.mountedOnly and not environment.mounted then return nil end
    if Trink.PLAYER_TARGET_LABELS[entry.environment] then
        -- The class and zone filters belong exclusively to the open-world
        -- branch. A battleground can match without even selecting a target.
        if environment.instanceType == "none" and (environment[entry.environment]
            or (entry.extraClasses and Trink:PlayerClassSelected(entry, environment.target))) then
            local zone, limited, excluded = MatchPlaces(entry.extraPlaces, environment, instance, instanceID)
            if not excluded and (zone or not limited) then
                return Trink:IsSpeciesRule(entry.environment) and SPECIES or CREATURE
            end
        end
        local bg = entry.pvpBattleground
        if not bg then return nil end
        local priority
        if environment.instanceType == "pvp" then
            priority = InstancePriority(bg.instanceName, bg.instanceID, environment.instanceType, instance, instanceID)
        end
        -- Preserve the signed additional locations on a pre-existing BG rule.
        priority = MatchPlaces(bg.extraPlaces, environment, instance, instanceID, priority)
        return priority
    end
    local place, limited, excluded = MatchPlaces(entry.extraPlaces, environment, instance, instanceID)
    if excluded then return nil end
    local matches = environment[entry.environment]
    local required = Trink:RequiresEnvironment(entry)
    if required then
        -- A location restriction cannot substitute for a required condition.
        if not matches then return nil end
        matches = not limited
    elseif entry.environment == "movement" then
        -- The hover preview supplies true. A live plan must match this item,
        -- even when a specific place was added to the rule.
        if matches ~= true and not (matches and matches[entry.id]) then return nil end
        if entry.id == 260308 and environment.travelGear and environment.travelGear.bonus >= 5 then return nil end
        matches = not limited or matches == true
    elseif entry.environment == "cleanse" then
        -- A listed place limits where this rule may run. The debuff check
        -- still applies even for an exact zone or instance match.
        matches = not limited or environment.cleanse == true
    elseif entry.environment == "zone" then
        local wanted = ZoneKey(entry.zoneName)
        matches = environment.instanceType == "none" and wanted ~= ""
            and wanted == ZoneKey(environment.zoneName)
    end
    local priority
    if entry.environment == "instance" then
        priority = InstancePriority(entry.instanceName, entry.instanceID, environment.instanceType, instance, instanceID)
    elseif matches == true then
        if entry.environment == "zone" or entry.environment == "argentdawn" then priority = 2
        elseif entry.environment == "water" or entry.environment == "cleanse" or entry.environment == "movement"
            or entry.environment == "mounted"
            or entry.mountedOnly then priority = 3
        else priority = 4 end
    end
    if entry.environment == "places" and not limited and entry.extraPlaces and entry.extraPlaces[1] then
        priority = 4
    end
    if entry.environment ~= "off" and (entry.environment ~= "mounted" or required)
        and place and (not priority or place < priority) then
        priority = place
    end
    -- Battleground selections keep their map priority. Elsewhere, a
    -- matching enemy takes priority over places.
    if priority and Trink.TARGET_LABELS[entry.environment]
        and not (IsInstancePriority(priority) and environment.instanceType == "pvp") then
        return Trink:IsSpeciesRule(entry.environment) and SPECIES or CREATURE
    end
    return priority
end

function Trink:HasBattlegroundRule(environment, instance, instanceID)
    if environment.instanceType ~= "pvp" then return false end
    for _, entry in ipairs(self.db.items) do
        if entry.enabled and IsInstancePriority(MatchingPriority(entry, environment, instance, instanceID))
            and self:ItemAvailable(entry.id) then return true end
    end
    return false
end

local function HasManualSlot(db)
    return (db.suspend and next(db.suspend)) or (db.onUseSlots and next(db.onUseSlots))
end

-- Protect the on-use item first, then Slot 1. Unreadable effects aren't a tie.
local function PreferToKeep(self, candidate, alternative, inFirstSlot)
    local candidateUse = self:HasUseEffect(candidate)
    if candidateUse == nil then return false end
    local alternativeUse = self:HasUseEffect(alternative)
    if candidateUse == alternativeUse then return inFirstSlot end
    return candidateUse and alternativeUse == false
end

local function PreferSecondSlot(self, first, second)
    local db = self.db
    if not first or HasManualSlot(db) then return false end
    if second and not PreferToKeep(self, first, second, true) then return false end
    -- An outgoing rule may already be returning Slot 1 to a different item.
    local restore = db.defaults[13] or (db.managed[13] and db.baseline[13])
    return not restore or restore == first or not self:ItemAvailable(restore)
end

-- When two Auto rules drop to one, choose which default to restore.
-- Keep worn on-use items in place and let pinned rules return their own slot.
local function SlotAfterOverrides(self, id, first, second)
    local db = self.db
    local default1, default2 = db.defaults[13], db.defaults[14]
    local partner = self.EXCLUSIVE_PARTNER[id]
    if not first or not second or not default1 or not default2 or (first == default1 and second == default2)
        or partner == default1 or partner == default2 or partner == first or partner == second
        or db.managed[13] ~= first or db.managed[14] ~= second or HasManualSlot(db)
        or self.cooldownSwaps or (db.cooldownEffects and next(db.cooldownEffects)) then return end
    if first == id or second == id then
        if first == default1 or second == default2 or self:HasUseEffect(id) ~= false then return end
    end
    for _, entry in ipairs(db.items) do
        if (entry.id == first or entry.id == second) and entry.slotMode ~= "auto" then return end
    end
    -- Equipment changes are confirmed one slot at a time. Once a default
    -- has returned, replace the departing override in the remaining slot.
    if first == default1 then return 14 end
    if second == default2 then return 13 end
    if not InBags(default1) or not InBags(default2) then return end
    if PreferToKeep(self, default1, default2, true) then return 14 end
    if PreferToKeep(self, default2, default1, false) then return 13 end
end

-- A new higher-priority rule can leave just one place for two matching Auto
-- rules. Compare the original pair even after the incoming item has equipped.
local function EquippedItemToKeep(self, incoming, lower, first, second)
    if not first or not second or HasManualSlot(self.db) then return end
    local other
    if first == lower or first == incoming then other = second
    elseif second == lower or second == incoming then other = first end
    if not other or other == incoming or other == lower then return end
    if PreferToKeep(self, other, lower, other == first) then return other end
end

-- Auto must still see the displaced item in its original slot. Otherwise
-- equipping an on-use backup can reverse the next slot decision.
local function OriginalItem(self, slot, environment, instance, instanceID)
    local current = Equipped(slot)
    local swap = self.cooldownSwaps and self.cooldownSwaps[slot]
    if swap and swap.backup == current then
        if swap.default and self.db.defaults[slot] == swap.id and self:ItemAvailable(swap.id) then
            return swap.id
        end
        for _, entry in ipairs(self.db.items) do
            if entry.id == swap.id and entry.enabled and self:ItemAvailable(entry.id)
                and MatchingPriority(entry, environment, instance, instanceID) then return swap.id end
        end
    end
    return current
end

local function PriorityPlan(self, environment, instance, instanceID, exactOnly, allowed, cleanses)
    local plan, selected, selectedIDs, fixedSlots = {}, {}, {}, {}
    local first = OriginalItem(self, 13, environment, instance, instanceID)
    local second = OriginalItem(self, 14, environment, instance, instanceID)
    local firstPriority, tied, keepID

    -- Rank by condition specificity, then by the visible row order. A missing
    -- row or another copy of an already selected item cannot consume a slot.
    local firstPass = environment.instanceType == "pvp" and NAMED_BG or INSTANCE
    if environment.target and not exactOnly then
        firstPass = self:IsSpeciesRule(environment.target) and SPECIES or CREATURE
    end
    for pass = firstPass, exactOnly and INSTANCE or 4 do
        for _, entry in ipairs(self.db.items) do
            local fixed = entry.slotMode ~= "auto"
            local wanted = fixed and entry.slot or nil
            if entry.enabled and (not allowed or allowed(entry)) and not selectedIDs[entry.id]
                and not selectedIDs[self.EXCLUSIVE_PARTNER[entry.id]]
                and (not fixed or not fixedSlots[wanted])
                and MatchingPriority(entry, environment, instance, instanceID) == pass
                and self:ItemAvailable(entry.id)
                and (entry.environment ~= "cleanse" or environment.cleanse == true
                    or self:SelectCleanse(entry.id, cleanses)) then
                -- Look no further than the next eligible row in this same
                -- priority pass. A backup in the bags never gets promoted.
                if keepID then
                    if not fixed and entry.id == keepID then selected[2] = entry end
                    break
                end
                selected[#selected + 1] = entry
                if #selected == 1 then firstPriority = pass else tied = pass == firstPriority end
                selectedIDs[entry.id] = true
                if fixed then fixedSlots[wanted] = true end
                if #selected == 2 then
                    if not tied and not next(fixedSlots) then
                        keepID = EquippedItemToKeep(self, selected[1].id, entry.id, first, second)
                    end
                    if not keepID then break end
                end
            end
        end
        if #selected == 2 then break end
    end

    -- An explicit reorder takes precedence over Auto's usual slot retention
    -- only when row order actually breaks the tie between these two winners.
    if tied and self.priorityChanges and not next(fixedSlots) then
        local a, b = selected[1].id, selected[2].id
        local changes = self.priorityChanges[a]
        if changes and changes[b] and not HasManualSlot(self.db)
            and not (second and self.EXCLUSIVE_PARTNER[a] == second)
            and not (first and self.EXCLUSIVE_PARTNER[b] == first) then
            plan[13], plan[14] = selected[1], selected[2]
            return plan
        end
    end

    if #selected == 1 and selected[1].slotMode == "auto" then
        local slot = SlotAfterOverrides(self, selected[1].id, first, second)
        if slot then
            plan[slot] = selected[1]
            return plan
        end
    end

    -- Pinned rows claim their slots. Auto rows stay in their current slot
    -- whenever that does not displace a pinned row; the remainder use order.
    for _, entry in ipairs(selected) do
        if entry.slotMode ~= "auto" then plan[entry.slot] = entry end
    end
    -- A temporary pick should not push its displaced Auto rule into the other slot.
    if not allowed and self.db.onUseSlots and next(self.db.onUseSlots) then
        local a, b = self:OnUsePick(13), self:OnUsePick(14)
        if a then first = a.previous end
        if b then second = b.previous end
    end
    local remaining = {}
    for _, entry in ipairs(selected) do
        if entry.slotMode == "auto" then
            local partner = self.EXCLUSIVE_PARTNER[entry.id]
            if not plan[13] and (first == entry.id or (partner and first == partner)) then
                plan[13] = entry
            elseif not plan[14] and (second == entry.id or (partner and second == partner)) then
                plan[14] = entry
            else
                remaining[#remaining + 1] = entry
            end
        end
    end
    -- With no other matching rule, choose between the two default slots.
    if #selected == 1 and #remaining == 1 and PreferSecondSlot(self, first, second) then
        plan[14] = remaining[1]
        return plan
    end
    for _, entry in ipairs(remaining) do
        for _, slot in ipairs(SLOTS) do
            if not plan[slot] then
                plan[slot] = entry
                break
            end
        end
    end
    return plan
end

-- Fill only the cooling slot. Never move the other winner, take its pinned
-- backup or let a generic rule into a battleground-specific loadout.
local function CooldownBackup(self, state, plan, slot, original, finish, environment, instance,
    instanceID, exactOnly, allowed, cleanses, isDefault, held, preferred)
    local current = Equipped(slot)
    local other = slot == 13 and 14 or 13
    local otherID = Equipped(other)
    local otherDefault = not plan[other] and (self.db.defaults[other] or self.db.baseline[other])
    -- A default's explicit backup can replace this slot's ordinary winner.
    -- Never borrow the other slot's winner or override a battleground loadout.
    local displaced = isDefault and plan[slot] and plan[slot].id
    if displaced and exactOnly and environment.instanceType == "pvp" then return end
    local function available(id, rule)
        return id and id ~= original and id ~= otherID and id ~= otherDefault
            and (id == displaced or not state.used[id])
            and (self.EXCLUSIVE_PARTNER[id] == displaced or not state.used[self.EXCLUSIVE_PARTNER[id]])
            and (not otherID or self.EXCLUSIVE_PARTNER[id] ~= otherID)
            and (not otherDefault or self.EXCLUSIVE_PARTNER[id] ~= otherDefault)
            and self:ItemAvailable(id)
            and ((current == id and not (rule and rule.swapOnCooldown))
                or self:CanReplaceDuringCooldown(state, original, finish, id, current == id and slot or nil))
    end
    -- A chosen bag trinket is an instruction for this slot, even when it
    -- has no matching rule. Keep exact battleground loadouts exclusive.
    local fallback = self.db.defaults[slot]
    if preferred == "default" then
        if available(fallback) then return fallback end
        return
    end
    if type(preferred) == "number" and self:IsTrinket(preferred) then
        local match
        for _, entry in ipairs(self.db.items) do
            if entry.id == preferred and entry.enabled then match = entry; break end
        end
        local restricted = exactOnly and environment.instanceType == "pvp"
        if (not restricted or (match and (match.slotMode == "auto" or match.slot == slot)
            and IsInstancePriority(MatchingPriority(match, environment, instance, instanceID))))
            and available(preferred, match) then
            return preferred, { id = preferred, environment = "cooldown", slotMode = "fixed", slot = slot,
                swapOnCooldown = match and match.swapOnCooldown }
        end
    end
    if isDefault then return end
    -- A temporary rule in the other slot can free up a passive trinket.
    -- Don't reset a working on-use backup's equip delay to take it. Only
    -- retain an actual Automatic swap, never a stale explicit choice.
    local function keepOnUse()
        return held and not held.default and not exactOnly
            and (not held.rule or held.rule.environment ~= "cooldown")
            and self:HasUseEffect(current)
            and self:CanReplaceDuringCooldown(state, original, finish, current, slot)
    end
    local best, rank
    for _, entry in ipairs(self.db.items) do
        if entry.enabled and (entry.slotMode == "auto" or entry.slot == slot)
            and (not allowed or allowed(entry)) then
            local priority = MatchingPriority(entry, environment, instance, instanceID)
            if priority and (not exactOnly or IsInstancePriority(priority))
                and (not rank or priority < rank or (priority == rank and entry.id == current
                    and best.slotMode == "auto" and keepOnUse()))
                and available(entry.id, entry) and (entry.environment ~= "cleanse"
                    or environment.cleanse == true or self:SelectCleanse(entry.id, cleanses)) then
                best, rank = entry, priority
            end
        end
    end
    -- A baseline is only for leaving a rule. Restoring it here would clear
    -- management of this slot, then cause the cooling item to equip again.
    if best then
        -- A default has no rule of its own. Compare the incoming candidate
        -- with the rule whose cooldown the default is covering.
        if current == fallback and best.slotMode == "auto" and available(fallback) and keepOnUse() then
            local priority = MatchingPriority(plan[slot], environment, instance, instanceID)
            if priority and rank >= priority then return fallback end
        end
        return best.id, best
    end
    if available(fallback) then return fallback end
end

local function NewCooldownState(plan)
    local state = { now = GetTime(), watch = {}, swaps = {}, used = {} }
    for _, winner in pairs(plan) do state.used[winner.id] = true end
    return state
end

-- Automatic placement can redirect a lone Auto rule to a cooling default.
-- Two winners, a specific replacement or a pinned rule already decide placement.
local function PreferCoolingDefault(self, plan, state)
    local db, prefs = self.db, self.db.defaultCooldowns
    if not prefs or not next(prefs) or HasManualSlot(db)
        or (plan[13] and plan[14]) then return end
    local from = plan[13] and 13 or 14
    local incoming = plan[from]
    if not incoming or incoming.slotMode ~= "auto" or Equipped(from) == incoming.id then return end
    local slot = from == 13 and 14 or 13
    local id, current = db.defaults[slot], Equipped(slot)
    if not id or prefs[id] ~= true or not self:HasUseEffect(id) or not self:ItemAvailable(id) then return end
    local held = self.cooldownSwaps and self.cooldownSwaps[slot]
    if held and (not held.default or held.id ~= id or held.backup ~= current) then held = nil end
    if not held and current ~= id then return end
    local other = db.defaults[from]
    if not other or not self:ItemAvailable(other) or self.EXCLUSIVE_PARTNER[incoming.id] == other then
        return
    end
    state = state or NewCooldownState(plan)
    local finish = self:CooldownSwapWindow(state, id, current == id and slot or nil, held)
    -- When both defaults are cooling, keep the usual Auto tie-breaker.
    if finish and prefs[other] and Equipped(from) == other and self:HasUseEffect(other)
        and self:CooldownSwapWindow(state, other, from) then finish = nil end
    local keep = finish and (current == incoming.id
        or self:CanReplaceDuringCooldown(state, id, finish, incoming.id))
    if held and not keep and current == incoming.id and self:CooldownEffectActive(state, current, slot) then
        keep, finish = true, held.finish
    end
    if keep then
        plan[slot], plan[from] = incoming, nil
        state.swaps[slot] = { default = true, id = id, backup = incoming.id, finish = finish }
    elseif held then
        state.swaps[slot] = held
    end
    return state
end

-- A specific item or Let Trink choose always overrides the global preference.
-- The slot default is resolved at the time of the swap, including for Auto.
function Trink:RestoreSlotDefault(entry)
    if not entry or entry.swapOnCooldown then return false end
    if entry.restoreDefault ~= nil then return entry.restoreDefault end
    return self.db.restoreDefaultsAfterUse == true
end

function Trink:PlanRules(environment, instance, instanceID, exactOnly, allowed)
    local cleanses = {}
    local plan = PriorityPlan(self, environment, instance, instanceID, exactOnly, allowed, cleanses)
    local state
    local function rotate(slot, id, isDefault, restoreDefault)
        if (self.db.suspend and self.db.suspend[slot]) or self:OnUsePick(slot) then return end
        state = state or NewCooldownState(plan)
        local current = Equipped(slot)
        local held = self.cooldownSwaps and self.cooldownSwaps[slot]
        if held and (held.id ~= id or held.backup ~= current) then held = nil end
        local finish, waiting = self:CooldownSwapWindow(state, id, current == id and slot or nil, held)
        if waiting and isDefault then
            -- A newly matching rule must wait for the default's effect too.
            plan[slot] = nil
            return
        end
        local backup, rule
        if finish then
            local preferred = restoreDefault and "default"
                or (self.db.cooldownReplacements and self.db.cooldownReplacements[id])
            backup, rule = CooldownBackup(self, state, plan, slot, id, finish, environment,
                instance, instanceID, exactOnly, allowed, cleanses, isDefault, held, preferred)
        end
        if held and backup ~= current and self:CooldownEffectActive(state, current, slot) then
            -- Don't cut short a buff the player just activated on the backup.
            backup, rule, finish = current, held.rule, held.finish
        end
        if backup then
            if isDefault and plan[slot] then state.used[plan[slot].id] = nil end
            plan[slot] = rule
            state.used[backup] = true
            state.swaps[slot] = { default = isDefault, id = id, backup = backup, rule = rule, finish = finish }
            if current == backup and rule and rule.swapOnCooldown then
                self:WatchCooldown(state, backup, slot)
            end
        elseif held then
            -- Retain the slot until a delayed restoration is confirmed.
            state.swaps[slot] = held
        end
    end
    -- A worn default or its active backup gets first choice during cooldown.
    -- A default sitting in bags must not displace an unrelated active rule.
    local db = self.db
    if db.defaultCooldowns and next(db.defaultCooldowns) and db.cooldownReplacements then
        for _, slot in ipairs(SLOTS) do
            local id = db.defaults[slot]
            local held = self.cooldownSwaps and self.cooldownSwaps[slot]
            -- Returning to Automatic must not remove a backup with an active buff.
            local active = held and held.default and held.id == id and held.rule
                and held.rule.environment == "cooldown" and held.backup == Equipped(slot)
            if id and db.defaultCooldowns[id] and (db.cooldownReplacements[id] or active)
                and (not plan[slot] or active or Equipped(slot) == id)
                and self:HasUseEffect(id) and self:ItemAvailable(id) then
                rotate(slot, id, true)
            end
        end
    end
    state = PreferCoolingDefault(self, plan, state) or state
    for _, slot in ipairs(SLOTS) do
        local entry = plan[slot]
        local restore = self:RestoreSlotDefault(entry)
        if entry and entry.environment ~= "cooldown" and (entry.swapOnCooldown or (restore and db.defaults[slot]))
            and self:SupportsCooldownSwap(entry) then
            rotate(slot, entry.id, nil, restore)
        end
    end
    return plan, state
end

function Trink:CurrentRulePlan()
    if not self:AutoTrinketsEnabled() then return {} end
    local environment, _, _, _, instance, instanceID, _, battlegroundProfile = self:ReadEnvironment()
    return self:PlanRules(environment, instance, instanceID, battlegroundProfile)
end

-- Hover only. The menu previews Let Trink choose without a preference.
-- The list can also preview a specific choice. Neither arms cooldown timers.
function Trink:PreviewCooldownChoice(id, entry, preferred)
    if InCombatLockdown() or not self:AutoTrinketsEnabled() then return end
    local env, _, _, _, instance, instanceID, _, exact = self:ReadEnvironment()
    local cleanses = {}
    local plan = PriorityPlan(self, env, instance, instanceID, exact, nil, cleanses)
    local slot
    for _, s in ipairs(SLOTS) do
        if (entry and plan[s] == entry) or (not entry and self.db.defaults[s] == id) then
            slot = s
            break
        end
    end
    if not slot or self:OnUsePick(slot) or (self.db.suspend and self.db.suspend[slot]) then return end
    local state = NewCooldownState(plan)
    local start, finish = self:WatchCooldown(state, id, Equipped(slot) == id and slot or nil)
    -- Before activation the duration is unknown. Show readiness now, not
    -- a prediction of which trinkets will be ready when the effect ends.
    if not finish or finish <= state.now or finish - start <= self.CLEANSE_EQUIP_DELAY then finish = math.huge end
    if not entry then
        local candidate = plan[slot]
        if preferred then
            local backup = CooldownBackup(self, state, plan, slot, id, finish, env, instance,
                instanceID, exact, nil, cleanses, true, nil, preferred)
            if backup then return backup, slot end
        end
        if not candidate then
            local other = plan[27 - slot]
            if other and other.slotMode == "auto" and Equipped(27 - slot) ~= other.id
                and self.EXCLUSIVE_PARTNER[other.id] ~= self.db.defaults[27 - slot]
                and not HasManualSlot(self.db) and self:ItemAvailable(self.db.defaults[27 - slot]) then
                candidate = other
            end
        end
        if candidate and Equipped(27 - slot) ~= candidate.id
            and self:CanReplaceDuringCooldown(state, id, finish, candidate.id,
                Equipped(slot) == candidate.id and slot or nil) then return candidate.id, slot end
        return nil, slot
    end
    local backup = CooldownBackup(self, state, plan, slot, id, finish, env, instance,
        instanceID, exact, nil, cleanses, nil, nil, preferred)
    return backup, slot
end

function Trink:PreviewRulePair(hovered)
    local plan, items = {}, {}
    if not self.db then return plan, items end
    local key = self:RuleGroupKey(hovered)
    if key then
        local environment = { instanceType = "none", zoneName = "", mounted = false }
        local instance, instanceID = "", nil
        environment[hovered.environment] = true
        if self.TARGET_LABELS[hovered.environment] then environment.target = hovered.environment end
        if (hovered.environment == "places" or self:RequiresEnvironment(hovered))
            and hovered.extraPlaces and hovered.extraPlaces[1] then
            local place
            for _, candidate in ipairs(hovered.extraPlaces) do
                if not candidate.negative then place = candidate; break end
            end
            if place then
                if place.category == "zone" then
                    environment.zoneName = place.name
                else
                    instance, instanceID = place.name, place.instanceID
                end
                environment.instanceType = EXTRA_CATEGORIES[place.category]
            end
        end
        if hovered.environment == "instance" then
            instance, instanceID = hovered.instanceName or "", hovered.instanceID
            environment.instanceType = (instance == self.ALL_BATTLEGROUNDS or hovered.instanceCategory == "battleground")
                and "pvp" or "party"
        elseif hovered.environment == "zone" then
            environment.zoneName = hovered.zoneName or ""
        end
        if hovered.environment == "mounted" or hovered.mountedOnly then
            environment.mounted = true
        end
        local function allowed(entry)
            if self:RuleGroupKey(entry) == key then return true end
            -- A generic Mounted rule can accompany a place-specific mounted
            -- row. A generic Mounted hover has no particular place to imply.
            return hovered.mountedOnly and hovered.environment ~= "instance"
                and entry.environment == "mounted"
        end
        plan = self:PlanRules(environment, instance, instanceID,
            hovered.environment == "instance", allowed)
    end
    for _, slot in ipairs(SLOTS) do
        local id = plan[slot] and plan[slot].id
            or (self:ItemAvailable(self.db.defaults[slot]) and self.db.defaults[slot])
            or Equipped(slot)
        local other = slot == 13 and 14 or 13
        if id and plan[other] and plan[other].id == id then id = nil end
        items[slot] = id
    end
    if items[13] and items[13] == items[14] then
        if plan[14] then items[13] = nil
        elseif plan[13] or Equipped(13) == items[13] then items[14] = nil
        else items[13] = nil end
    end
    return plan, items
end

function Trink:RuleGroupPrimary()
    local simulated, primary = {}, {}
    if not self.db then return primary end
    for _, entry in ipairs(self.db.items) do
        local key = self:RuleGroupKey(entry)
        if key and entry.enabled and not simulated[key] then
            simulated[key] = true
            -- Use the same planner as the hover preview. A mounted row can
            -- consume one of the two slots beside a place-specific rule, so
            -- counting each group independently would mislabel its backup.
            local plan = self:PreviewRulePair(entry)
            for _, slot in ipairs(SLOTS) do
                if plan[slot] then primary[plan[slot]] = true end
            end
        end
    end
    return primary
end

function Trink:Choose(slot, environment, instance, instanceID, exactOnly)
    return self:PlanRules(environment, instance, instanceID, exactOnly)[slot]
end

local function SupportedSignature(db)
    if not Trink:AutoTrinketsEnabled(db) then return "" end
    local parts, seen = {}, {}
    local function add(itemID)
        if type(itemID) ~= "number" or seen[itemID] then return end
        seen[itemID] = true
        local metadata = TrinkCleanse and TrinkCleanse.Get and TrinkCleanse.Get(itemID)
        if not metadata then return end
        local effects = {}
        for _, name in ipairs({ "Bleed", "Poison", "Disease", "Curse", "Magic" }) do
            if metadata.cleanse and metadata.cleanse[name] then effects[#effects + 1] = name end
        end
        parts[#parts + 1] = itemID .. ":" .. table.concat(effects, ",")
            .. (metadata.control and ":control" or "")
    end
    for _, entry in ipairs(db.items or {}) do
        if entry.enabled then add(entry.id) end
    end
    for _, slot in ipairs(SLOTS) do add(db.defaults and db.defaults[slot]) end
    table.sort(parts)
    return table.concat(parts, ";")
end

function Trink:Schedule(delay)
    if self:PlayerUnavailable() then return end
    if self.bankDiscoveryPending and not InCombatLockdown() then QueueBankScan() end
    if self.discoveryPending and not InCombatLockdown() then
        self:DiscoverTrinkets()
        if self.RefreshPanel then self:RefreshPanel() end
    end
    if not InCombatLockdown() then
        local signature = SupportedSignature(self.db)
        if signature ~= self.lastSupportedSignature then
            local previous = self.lastSupportedSignature
            self.lastSupportedSignature = signature
            if (signature ~= "" or (previous and previous ~= ""))
                and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink supported items")
            end
        end
    end
    if OnTaxi() then self.lastTaxi = true; return end
    if self.scheduled then return end
    self.scheduled = true
    C_Timer.After(delay or 0.2, function()
        self.scheduled = nil
        self:Evaluate()
    end)
end

function Trink:VerifySwap(equipmentEvent)
    local pending = self.pending
    if not pending then return end
    self.pending = nil
    if pending.move then
        if Equipped(pending.to) == pending.item and not Equipped(pending.from) then
            self.db.baseline[pending.from], self.db.managed[pending.from] = nil, nil
            if pending.rule then
                if not self.db.managed[pending.to] then self.db.baseline[pending.to] = nil end
                self.db.managed[pending.to] = pending.item
                self:QueueSwapReport("equip", pending.to, pending.item)
            elseif pending.item == self.db.defaults[pending.to] then
                self.db.baseline[pending.to], self.db.managed[pending.to] = pending.item, pending.item
                self:QueueSwapReport("restore", pending.to, pending.item)
            end
            if not InCombatLockdown() and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink equipment changed")
            end
            self:Schedule()
        else
            Print("Slot move did not complete; retrying shortly.")
            self.retryAt = GetTime() + 4
            self:Schedule(4)
        end
        return
    end
    if pending.swap then
        if Equipped(13) == pending.items[13] and Equipped(14) == pending.items[14] then
            for _, slot in ipairs(SLOTS) do
                local rule = pending.rules[slot]
                local item = pending.items[slot]
                if rule then
                    if not self.db.managed[slot] then self.db.baseline[slot] = pending.before[slot] end
                    self.db.managed[slot] = item
                    self:QueueSwapReport("equip", slot, item)
                elseif item == self.db.defaults[slot] then
                    self.db.baseline[slot], self.db.managed[slot] = item, item
                    self:QueueSwapReport("restore", slot, item)
                else
                    self.db.baseline[slot], self.db.managed[slot] = nil, nil
                    self:QueueSwapReport("restore", slot, item)
                end
            end
            if not InCombatLockdown() and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink equipment changed")
            end
            self:Schedule()
        else
            Print("Slot swap did not complete; retrying shortly.")
            self.retryAt = GetTime() + 4
            self:Schedule(4)
        end
        return
    end
    if Equipped(pending.slot) == pending.item then
        local timing = self.movementTiming
        if pending.rule == "movement" and timing and timing.id == pending.item then
            timing.confirmed = GetTime()
        end
        if pending.movement and not equipmentEvent and self.RefreshEquippedBar then
            self:RefreshEquippedBar()
        end
        if pending.pick then self:ConfirmOnUse(pending) end
        if pending.rule then
            if not self.db.managed[pending.slot] then self.db.baseline[pending.slot] = pending.base end
            self.db.managed[pending.slot] = pending.item
            self:QueueSwapReport("equip", pending.slot, pending.item)
        else
            local normal = self.db.defaults[pending.slot]
            if not self:AutoTrinketsEnabled() or normal ~= pending.item then normal = nil end
            self.db.baseline[pending.slot] = normal
            self.db.managed[pending.slot] = normal
            self:QueueSwapReport("restore", pending.slot, pending.item)
        end
        if not InCombatLockdown() and BuffRag and BuffRag.db
            and BuffRag.db.enabled ~= false and type(BuffRag.RequestRefresh) == "function"
            and TrinkCleanse and TrinkCleanse.Get
            and (TrinkCleanse.Get(pending.item) or TrinkCleanse.Get(pending.base)) then
            BuffRag:RequestRefresh("Trink supported item equipment")
        end
        -- Recheck the current target after confirmation. It can change again
        -- while a travel trinket is being equipped or restored.
        local state = self.movementState
        if self.lastTarget or self:ReadTarget() or (state and (state.watchMounted or (state.targetBlocked
            and (pending.rule == "movement" or self.MOVEMENT_TRINKETS[pending.base])))) then
            self:Evaluate()
        else
            self:Schedule()
        end
    elseif pending.pick then
        Print("Trinket change unconfirmed. Check the slot before trying again.")
        self:Schedule()
    else
        Print("Swap did not complete; retrying shortly.")
        self.retryAt = GetTime() + 4
        self:Schedule(4)
    end
end

local function ConfirmMovementSwap()
    if Trink.pending and Trink.pending.movement and Trink:PendingSwapComplete() then
        Trink:VerifySwap()
    end
end

local function VerifySwapLater(pending)
    if not pending or Trink.pending ~= pending then return end
    -- The inventory can show the new item before PLAYER_EQUIPMENT_CHANGED.
    -- Check only the requested slot, only until confirmation or timeout.
    if pending.movement then
        local function check()
            if Trink.pending ~= pending then return end
            ConfirmMovementSwap()
            if Trink.pending == pending then C_Timer.After(.1, check) end
        end
        C_Timer.After(.05, check)
    end
    C_Timer.After(.8, function()
        if Trink.pending == pending then Trink:VerifySwap() end
    end)
end

function Trink:TryMoveBetweenSlots(from, to, rule)
    if self.pending or InCombatLockdown() or OnTaxi() or self:PlayerUnavailable() then return false end
    if not PickupInventoryItem then
        if not self.warnedNoSlotMove then
            self.warnedNoSlotMove = true
            Print("This client cannot move an equipped trinket between slots automatically.")
        end
        return false
    end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return false
    end
    local item = Equipped(from)
    if not item or Equipped(to) then return false end
    self.pending = { move = true, from = from, to = to, item = item, rule = rule }
    PickupInventoryItem(from)
    PickupInventoryItem(to)
    if GetCursorInfo and GetCursorInfo() then PickupInventoryItem(from) end
    VerifySwapLater(self.pending)
    return true
end

function Trink:TrySwapSlots(rules, desired)
    if self.pending or InCombatLockdown() or OnTaxi() or self:PlayerUnavailable() then return false end
    if not PickupInventoryItem then
        if not self.warnedNoSlotMove then
            self.warnedNoSlotMove = true
            Print("This client cannot move equipped trinkets between slots automatically.")
        end
        return false
    end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return false
    end
    local before = { [13] = Equipped(13), [14] = Equipped(14) }
    if not before[13] or not before[14] then return false end
    -- One or both desired items must be in the opposite slot. Never replace
    -- an unrelated desired trinket merely because its source is unavailable.
    if not (desired[13] == before[14] or desired[14] == before[13])
        or (desired[13] and desired[13] ~= before[14])
        or (desired[14] and desired[14] ~= before[13]) then
        return false
    end
    self.pending = {
        swap = true,
        items = { [13] = before[14], [14] = before[13] },
        before = before,
        rules = rules,
    }
    PickupInventoryItem(13)
    PickupInventoryItem(14)
    if GetCursorInfo and GetCursorInfo() then PickupInventoryItem(13) end
    if GetCursorInfo and GetCursorInfo() then
        if PutItemInBackpack then PutItemInBackpack() end
        if GetCursorInfo() then Print("A trinket is still on the cursor; put it back before Trink retries.") end
    end
    VerifySwapLater(self.pending)
    return true
end

function Trink:TryEquip(slot, itemID, rule, pick)
    if self.pending or InCombatLockdown() or OnTaxi()
        or self:PlayerUnavailable() then return end
    local available, bag, bagSlot, multiple = InBags(itemID, false, true)
    if not available then return end
    if multiple and not (self.EquipFromBag and C_Container.PickupContainerItem and EquipCursorItem and GetCursorInfo) then return end
    local partner = self.EXCLUSIVE_PARTNER[itemID]
    if partner and Equipped(slot == 13 and 14 or 13) == partner then return end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return
    end
    local pending = { slot = slot, item = itemID, rule = rule, base = Equipped(slot), pick = pick }
    pending.movement = not pick and (rule == "movement" or self.MOVEMENT_TRINKETS[pending.base] ~= nil)
    self.pending = pending
    if rule == "movement" then self:RecordMovementRequest(itemID, slot) end
    -- EquipItemByName can't distinguish a bound copy from a tradeable one.
    if multiple then
        if not self:EquipFromBag(slot, {id = itemID, bag = bag, bagSlot = bagSlot}) then
            self.pending = nil
            return
        end
    else
        C_Item.EquipItemByName(itemID, slot)
    end
    VerifySwapLater(pending)
    return true
end

-- Only a riding rule that would actually win a slot can pause shared gear.
-- Check this during equipment planning, never on the movement ticker.
local function EquipmentRules(self, environment, instance, instanceID, exactOnly, blocked)
    if not self:AutoTrinketsEnabled() then return {} end
    if not environment.mountedBlocked then
        return self:PlanRules(environment, instance, instanceID, exactOnly)
    end
    -- A new target can claim the same slot as the riding trinket. Compare
    -- against the loadout before targeting to decide whether to restore gear.
    local riding = environment
    if environment.target then
        riding = {}
        for key, value in pairs(environment) do
            if key ~= "target" and not self.TARGET_LABELS[key] then riding[key] = value end
        end
    end
    riding.mountedBlocked = false
    local normalBG = riding.instanceType == "pvp" and self:HasBattlegroundRule(riding, instance, instanceID)
    local normal, cooldowns = self:PlanRules(riding, instance, instanceID, normalBG)
    environment.mountedBlocked = true
    local replan, pauseGear = environment.target ~= nil, false
    for _, slot in ipairs(SLOTS) do
        if normal[slot] and MountedRulePaused(normal[slot], environment) then
            replan = true
            if not blocked[slot] then pauseGear = true end
        end
    end
    if not replan then return normal, cooldowns, false end
    local plan, active = self:PlanRules(environment, instance, instanceID, exactOnly)
    return plan, active, pauseGear
end

function Trink:Evaluate()
    if not self.db or self.pending or InCombatLockdown() or self:PlayerUnavailable() then return end
    if self.ridingGearPending then self.recheckAfterGear = true; return end
    local taxi = OnTaxi()
    self.lastTaxi = taxi
    if taxi then return end
    if self.retryAt and GetTime() < self.retryAt then return end
    local environment, key, _, _, instance, instanceID, _, battlegroundProfile = self:ReadEnvironment()
    self.lastWater, self.lastMounted, self.lastTarget = environment.rawWater, environment.mounted, environment.target
    if self.movementState then self.movementState.changed = nil end
    local blocked = {}
    for _, slot in ipairs(SLOTS) do
        local current = Equipped(slot)
        if self.db.suspend[slot] and self.db.suspend[slot] ~= key then self.db.suspend[slot] = nil end
        if self.db.managed[slot] and current ~= self.db.managed[slot] then
            -- A manual change wins until the environment changes.
            self.db.baseline[slot], self.db.managed[slot], self.db.suspend[slot] = nil, nil, key
            Print("Manual change in slot " .. (slot - 12) .. "; paused here until the environment changes.")
        end
        local pick = self:OnUsePick(slot)
        if not pick and self.db.onUseSlots then self.db.onUseSlots[slot] = nil end
        local active = self:UseEffectActive(slot, current, pick)
        blocked[slot] = self.db.suspend[slot] == key or pick ~= nil or active
    end

    local rules, cooldowns, pauseGear = EquipmentRules(self, environment, instance, instanceID, battlegroundProfile, blocked)
    self:SetCooldownWatch(cooldowns)
    if self.priorityChanges and rules[13] and rules[14]
        and rules[13].id == Equipped(13) and rules[14].id == Equipped(14) then
        local changes = self.priorityChanges[rules[13].id]
        if changes then
            changes[rules[14].id] = nil
            if not next(changes) then self.priorityChanges[rules[13].id] = nil end
            if not next(self.priorityChanges) then self.priorityChanges = nil end
        end
    end
    if self.movementState then
        self.movementState.pauseGear = pauseGear
        self.movementState.gearChoice = environment.travelGear
        if self.movementState.targetBlocked and (not environment.mounted or pauseGear or self.movementState.standaloneMounted)
            and not (environment.travelGear and environment.travelGear.slots and environment.travelGear.slots[16])
            and self.RestoreTravelWeapon and self:RestoreTravelWeapon() then return end
    end
    local desired = {}
    local autoTrinkets = self:AutoTrinketsEnabled()
    for _, slot in ipairs(SLOTS) do
        if not blocked[slot] then
            if rules[slot] then
                desired[slot] = rules[slot].id
            elseif self.db.managed[slot] then
                -- A manual one-use pick can borrow a slot whose usual item
                -- differs from its configured default while the tab is off.
                local baseline = self.db.baseline[slot]
                desired[slot] = (not autoTrinkets and baseline) or self.db.defaults[slot] or baseline
            elseif autoTrinkets then
                desired[slot] = self.db.defaults[slot]
            end
            if desired[slot] and not self:ItemAvailable(desired[slot]) then desired[slot] = nil end
        end
    end
    -- A single physical item cannot satisfy both an override and a default.
    if desired[13] and desired[13] == desired[14] then
        if rules[13] or (not rules[14] and Equipped(13) == desired[13]) then
            desired[14] = nil
        else
            desired[13] = nil
        end
    end
    -- Only skip Minor Speed when the Clasp will actually occupy a slot.
    -- Keep custom rules, fixed defaults and manual trinket choices intact.
    if environment.travelGear and environment.travelGear.bonus < 5 then
        for _, slot in ipairs(SLOTS) do
            if (desired[slot] or Equipped(slot)) == 260308 then self.movementState.gearChoice = nil end
        end
    end
    -- Restore the cloak before starting a new trinket swap on shore.
    if not environment.rawWater and self.RestoreTravelCloak and self:RestoreTravelCloak() then
        self.recheckAfterGear = true
        return
    end

    -- Start the relevant equip before restoring the other slot. A pull
    -- can follow the click before the first confirmation arrives.
    local order = SLOTS
    if rules[14] and self.TARGET_LABELS[rules[14].environment]
        and not (rules[13] and self.TARGET_LABELS[rules[13].environment]) then
        order = SECOND_SLOT_FIRST
    end
    for _, slot in ipairs(order) do
        if not blocked[slot] then
            local current = Equipped(slot)
            local item = desired[slot]
            local rule = rules[slot]
            local other = slot == 13 and 14 or 13
            if item == current then
                if not rule and self.db.defaults[slot] and autoTrinkets then
                    self.db.baseline[slot], self.db.managed[slot] = current, current
                elseif not rule and self.db.managed[slot] then
                    self.db.baseline[slot], self.db.managed[slot] = nil, nil
                end
            elseif item and (current or self.db.defaults[slot] or rule) then
                if Equipped(other) == item then
                    -- Free the item from its old slot first when the planned
                    -- replacement is in a bag. Otherwise swap the two slots.
                    if not blocked[other] and desired[other]
                        and desired[other] ~= Equipped(other) and InBags(desired[other]) then
                        self:TryEquip(other, desired[other], rules[other] and rules[other].environment or nil)
                        return
                    end
                    if not blocked[other] and not desired[other] and not current
                        and self:TryMoveBetweenSlots(other, slot, rule) then return end
                    if not blocked[other] and (desired[other] == current or not desired[other])
                        and self:TrySwapSlots(rules, desired) then return end
                elseif self:TryEquip(slot, item, rule and rule.environment or nil) then
                    return -- one equipment change at a time
                end
            end
        end
    end
    if self.EvaluateRidingGear and (self.db.travelMount or self.db.travelRun or self.db.travelSwim
        or (self.movementState and self.movementState.watchMounted)
        or (TrinkDB.ridingGearState and next(TrinkDB.ridingGearState.managed or {}))) then
        self:EvaluateRidingGear(true)
    end
end

local function SlotStatus(slot, default, managed, note)
    local current = Equipped(slot)
    local hidden = issecretvalue and issecretvalue(current)
    if hidden then current = nil end
    local function item(id)
        return ChatItemLink(slot, id, nil, "Unknown trinket") .. " (" .. id .. ")"
    end

    -- Show each item once, even when all three roles refer to the same trinket.
    local text = current and item(current) or (hidden and "restricted" or "empty")
    local labels = {}
    if not default then labels[#labels + 1] = "no default"
    elseif default == current then labels[#labels + 1] = "default" end
    if not managed then labels[#labels + 1] = "unmanaged"
    elseif managed == current then labels[#labels + 1] = "managed" end
    if note then labels[#labels + 1] = note end
    if #labels > 0 then text = text .. " - " .. table.concat(labels, ", ") end
    if default and default ~= current then
        text = text .. (default == managed and ". Default and managed: " or ". Default: ") .. item(default)
    end
    if managed and managed ~= current and managed ~= default then
        text = text .. ". Managed: " .. item(managed)
    end
    return text
end

local function DescribeArea(env, zone, subzone)
    local area = zone ~= "" and zone or "unknown"
    if subzone ~= "" then area = area .. " / " .. subzone end
    local matches = {}
    for _, biome in ipairs(Trink.BIOMES) do
        if env[biome.key] then matches[#matches + 1] = biome.label end
    end
    if env.water then matches[#matches + 1] = "Water" end
    if env.mounted then matches[#matches + 1] = "Mounted" end
    if env.movement or env.travelGear then matches[#matches + 1] = "Movement" end
    return area, #matches > 0 and table.concat(matches, ", ") or "none"
end

function Trink:Where()
    local area, matches = DescribeArea(ReadArea(self))
    Print("Area: " .. area .. ".")
    Print("Matches: " .. matches .. ".")
end

function Trink:Status()
    local env, key, zone, subzone, instance, instanceID = self:ReadEnvironment()
    local kind, related, creatureID, reason = self:TargetInfo()
    if kind then
        local detail = ""
        if related then
            detail = " (" .. self.TARGET_LABELS[related] .. ")"
        elseif kind == "enemyPlayer" then
            detail = " (" .. (reason or "class unavailable") .. ")"
        elseif kind == "humanoid" then
            detail = " (no species match)"
        elseif kind == "demon" then
            detail = " (no Satyr match)"
        end
        local npc = creatureID and (" (NPC " .. creatureID .. ")") or ""
        Print("Target: " .. self.TARGET_LABELS[kind] .. detail .. npc .. ".")
    else
        Print("Target: " .. (reason or "none") .. ".")
    end
    local area, matches = DescribeArea(env, zone, subzone)
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    Print("Area: " .. area .. " (map " .. tostring(mapID or "?") .. ").")
    if instance ~= "" then Print("Instance: " .. instance .. " (" .. tostring(instanceID or "?") .. ").") end
    Print("Matches: " .. matches .. "; auto " .. (self.db.enabled and "on" or "off") .. ".")
    if OnTaxi() then Print("Automatic swaps paused until the flight path ends.") end
    for _, slot in ipairs(SLOTS) do
        local note
        local pick = self:OnUsePick(slot)
        if pick then note = pick.effectExpires and "waiting for effect to end" or "equipped until used"
        elseif self.db.suspend[slot] == key then note = "paused after manual change" end
        Print("Slot " .. (slot - 12) .. ": " ..
            SlotStatus(slot, self.db.defaults[slot], self.db.managed[slot], note) .. ".")
    end
end

-- Pausing from the minimap or slash command is immediate, even if a tab
-- has unsaved edits. Neither tab's own preference changes on pause/resume.
function Trink:SetMasterEnabled(enabled)
    if not self.db or type(TrinkDB) ~= "table" then return end
    self.db.enabled, TrinkDB.enabled = enabled, enabled
    if self:AutoTrinketsEnabled() then
        for slot in pairs(self.db.suspend) do self.db.suspend[slot] = nil end
    end
    self:Schedule(0)
    if self.RefreshPanel then self:RefreshPanel() end
    Print(enabled and "Auto-equip resumed." or "Auto-equip paused.")
end

SLASH_TRINK1 = "/trink"
SlashCmdList.TRINK = function(input)
    if not Trink.db then return end
    local command = string.match(string.lower(input or ""), "^(%S*)")
    if command == "" then
        Trink:TogglePanel()
    elseif command == "where" then
        Trink:Where()
    elseif command == "status" then
        Trink:Status()
    elseif command == "timing" then
        local timing = Trink.movementTiming
        if not timing then
            Print("No Movement swap requested since login or reload.")
            return
        end
        local function elapsed(at)
            return at and string.format("%.2fs", at - timing.start) or "not seen"
        end
        Print(ItemName(timing.id) .. " (Slot " .. (timing.slot - 12) .. ") from movement start: timer "
            .. elapsed(timing.timer) .. ", requested " .. elapsed(timing.requested)
            .. ", confirmed " .. elapsed(timing.confirmed) .. ", icon " .. elapsed(timing.icon) .. ".")
    elseif command == "on" or command == "off" then
        Trink:SetMasterEnabled(command == "on")
    elseif command == "forget" then
        if Trink.pending then
            Print("Wait for the current swap to finish, then use /trink forget.")
        else
            local _, key = Trink:ReadEnvironment()
            for _, slot in ipairs(SLOTS) do
                Trink.db.baseline[slot], Trink.db.managed[slot], Trink.db.suspend[slot] = nil, nil, key
                if Trink.db.onUseSlots then Trink.db.onUseSlots[slot] = nil end
            end
            Print("Left current trinkets in place; auto paused here until the environment changes.")
        end
    else
        Print("Commands: /trink (list), /trink where, /trink status, /trink timing, /trink on, /trink off, /trink forget")
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYERBANKSLOTS_CHANGED"
        or event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" or event == "BANK_TABS_CHANGED"
        or event == "GET_ITEM_INFO_RECEIVED" or event == "PLAYER_ENTERING_WORLD" then
        Trink:InvalidateTravelBank()
    end
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        -- Persist this across logins until the player actually opens Trink.
        if type(TrinkDB) ~= "table" or not next(TrinkDB) then
            TrinkDB = { firstOpenPending = true, restoreDefaultsAfterUse = true }
        end
        if TrinkDB.enabled == nil then TrinkDB.enabled = true end
        if TrinkDB.autoTrinkets == nil then TrinkDB.autoTrinkets = true end
        TrinkDB.travelItems = type(TrinkDB.travelItems) == "table" and TrinkDB.travelItems or {}
        TrinkDB.travelBanked = type(TrinkDB.travelBanked) == "table" and TrinkDB.travelBanked or {}
        for key in pairs(TrinkDB.travelBanked) do
            if not TrinkDB.travelItems[key] or TrinkDB.travelItems[key].ignored then TrinkDB.travelBanked[key] = nil end
        end
        TrinkDB.autoStoreDisabled = nil
        -- The old default was saved even if the player never resized the window.
        -- Clear only that width once, so a later resize back to 820 is respected.
        if not TrinkDB.compactWidthApplied then
            if tonumber(TrinkDB.windowWidth) == 820 then TrinkDB.windowWidth = nil end
            TrinkDB.compactWidthApplied = true
        end
        -- Retire the character-wide delay. Existing rows without their own
        -- setting start at two seconds, even if the old slider saved five.
        TrinkDB.movementDelay = nil
        -- Store display preferences by item so they follow manual and default swaps too.
        if type(TrinkDB.hiddenSpeedItems) ~= "table" then
            local hidden = {}
            if TrinkDB.showSpeedOnBar == false then
                for id in pairs(Trink.RIDING_TRINKETS) do hidden[id] = true end
                for id in pairs(Trink.MOVEMENT_TRINKETS) do hidden[id] = true end
            end
            TrinkDB.hiddenSpeedItems = hidden
        end
        TrinkDB.showSpeedOnBar = nil
        TrinkDB.defaults = type(TrinkDB.defaults) == "table" and TrinkDB.defaults or {}
        TrinkDB.ignoredTrinkets = type(TrinkDB.ignoredTrinkets) == "table" and TrinkDB.ignoredTrinkets or {}
        TrinkDB.bindingTrinkets = type(TrinkDB.bindingTrinkets) == "table" and TrinkDB.bindingTrinkets or {}
        TrinkDB.trinketCopies = type(TrinkDB.trinketCopies) == "table" and TrinkDB.trinketCopies or {}
        Trink.discoveryWaiting, Trink.discoveryPending = nil, nil
        TrinkDB.defaultCooldowns = type(TrinkDB.defaultCooldowns) == "table" and TrinkDB.defaultCooldowns or {}
        TrinkDB.cooldownReplacements = type(TrinkDB.cooldownReplacements) == "table" and TrinkDB.cooldownReplacements or {}
        TrinkDB.items = Trink:NormalizeItems(TrinkDB.items,
            TrinkDB.argentDawnAreasMigrated ~= true)
        TrinkDB.argentDawnAreasMigrated = true
        if TrinkDB.defaults[13] and TrinkDB.defaults[13] == TrinkDB.defaults[14] then
            TrinkDB.defaults[14] = nil
        end
        -- Upgrade the old Luffa suggestion once per character. A later
        -- choice of Water must survive saves, reloads and new sessions.
        local migrateLuffa = TrinkDB.luffaCleanseMigrated ~= true
        local previousRecommendations = tonumber(TrinkDB.recommendationRevision)
            or (TrinkDB.tabletMedallionDefaultsApplied and 1 or 0)
        for _, entry in ipairs(TrinkDB.items) do
            -- Apply only the new recommendations to previously upgraded characters.
            local suggest = (not TrinkDB.targetDefaultsApplied and Trink.TARGET_TRINKETS[entry.id])
                or (previousRecommendations < 1 and (entry.id == 260205 or entry.id == 270275))
                or (previousRecommendations < 2 and entry.id == 269741)
            if suggest and entry.environment == "off" and not entry.customRule and #entry.extraPlaces == 0
                and not entry.zoneName and not entry.instanceName and not entry.instanceID then
                entry.environment = Trink:RecommendedEnvironment(entry.id)
            end
            -- Enable both riding trinkets once, including disabled rules.
            -- Subsequent logins must respect the player's saved opt-outs.
            if not TrinkDB.ridingTargetDefaultsApplied and Trink:IsRidingTrinket(entry.id) then
                entry.unequipOnTarget = true
            end
            if migrateLuffa and entry.id == LUFFA and entry.environment == "water" then
                entry.environment = "cleanse"
            end
            -- Previous positive places expanded the Rose's coverage, and
            -- were dormant on Mounted rows. Never turn those into limits on upgrade.
            if not TrinkDB.ridingPlacesMigrated and Trink:IsRidingRule(entry) and Trink:RequiresEnvironment(entry) then
                for _, place in ipairs(entry.extraPlaces) do
                    if not place.negative then
                        entry.customRule, entry.legacyRidingPlaces = true, true
                        break
                    end
                end
            end
            if TrinkDB.defaults[13] == entry.id then TrinkDB.defaults[13] = nil end
            if TrinkDB.defaults[14] == entry.id then TrinkDB.defaults[14] = nil end
        end
        local defaultRules = {}
        for _, entry in ipairs(Trink:NormalizeItems(TrinkDB.defaultRules)) do
            if entry.id == TrinkDB.defaults[13] or entry.id == TrinkDB.defaults[14] then
                defaultRules[entry.id] = entry
            end
        end
        TrinkDB.defaultRules = defaultRules
        if TrinkDB.travelMount == nil then
            local riding = false
            for _, slot in ipairs(SLOTS) do
                local id = Equipped(slot)
                if Trink:IsRidingTrinket(TrinkDB.defaults[slot])
                    or (not (issecretvalue and issecretvalue(id)) and Trink:IsRidingTrinket(id)) then riding = true end
            end
            for _, entry in ipairs(TrinkDB.items) do
                if entry.enabled and Trink:IsRidingTrinket(entry.id) then riding = true end
            end
            TrinkDB.travelMount = riding
        end
        TrinkDB.luffaCleanseMigrated = true
        TrinkDB.targetDefaultsApplied = true
        TrinkDB.recommendationRevision = math.max(previousRecommendations, 2)
        TrinkDB.ridingTargetDefaultsApplied = true
        TrinkDB.ridingPlacesMigrated = true
        TrinkDB.baseline = type(TrinkDB.baseline) == "table" and TrinkDB.baseline or {}
        TrinkDB.managed = type(TrinkDB.managed) == "table" and TrinkDB.managed or {}
        TrinkDB.suspend = type(TrinkDB.suspend) == "table" and TrinkDB.suspend or {}
        TrinkDB.onUseSlots = type(TrinkDB.onUseSlots) == "table" and TrinkDB.onUseSlots or {}
        TrinkDB.cooldownEffects = type(TrinkDB.cooldownEffects) == "table" and TrinkDB.cooldownEffects or {}
        TrinkDB.favourites = type(TrinkDB.favourites) == "table" and TrinkDB.favourites or {}
        Trink.db = TrinkDB
        Trink.priorityChanges = nil
        Trink.movementState = nil
        Trink:BalanceRuleSlots()
        frame:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE",
            "PLAYER_UNGHOST", "ZONE_CHANGED",
            "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
            "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED",
            "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED",
            "PLAYERBANKSLOTS_CHANGED", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
            "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING", "UNIT_AURA",
            "PLAYER_TARGET_CHANGED", "UNIT_FACTION" }) do
            frame:RegisterEvent(name)
        end
        if frame.RegisterUnitEvent then frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        else frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end
        C_Timer.NewTicker(.25, function()
            if Trink.worldExitAt then return end
            local speed = Trink.movementState and Trink:PollMovement()
            if Trink.UpdateBarSpeed then Trink:UpdateBarSpeed(speed) end
        end)
        C_Timer.NewTicker(1, function()
            if Trink.db and not Trink.worldExitAt and not InCombatLockdown() then
                if Trink.waitingForLootFrame and not (LootFrame and LootFrame:IsShown()) then
                    Trink.waitingForLootFrame = nil
                    Trink:Schedule(0)
                end
                local buffRagState
                if not BuffRag then buffRagState = "missing"
                elseif type(BuffRag.TrinkLuffaSlot) ~= "function" then buffRagState = "incompatible"
                elseif not BuffRag.db or not BuffRag.db.enabled then buffRagState = "disabled"
                else buffRagState = "active" end
                if Trink.lastBuffRagState ~= buffRagState then
                    Trink.lastBuffRagState = buffRagState
                    if Trink.RefreshPanel then Trink:RefreshPanel() end
                end
                local taxi = OnTaxi()
                if Trink.lastTaxi ~= taxi then
                    Trink.lastTaxi = taxi
                    if not taxi then Trink:Schedule(0) end
                end
                if taxi then return end
                local environment = Trink:ReadEnvironment()
                if Trink.lastWater ~= environment.rawWater or Trink.lastMounted ~= environment.mounted
                    or Trink.lastTarget ~= environment.target then
                    Trink.lastWater = environment.rawWater
                    Trink.lastMounted = environment.mounted
                    Trink.lastTarget = environment.target
                    if Trink.RefreshPanel then Trink:RefreshPanel() end
                    Trink:Schedule(0)
                end
            end
        end)
        Trink:Schedule(1)
    elseif event == "PLAYER_LEAVING_WORLD" then
        Trink.worldExitAt = GetTime()
    elseif event == "PLAYER_ENTERING_WORLD" then
        Trink:ResumeMovement(...)
        Trink.looting, Trink.waitingForLootFrame = nil, nil
        Trink:DiscoverTrinkets()
        Trink:Schedule(1)
    elseif event == "PLAYER_STARTED_MOVING" or event == "PLAYER_STOPPED_MOVING" then
        Trink:PollMovement(event == "PLAYER_STOPPED_MOVING", event == "PLAYER_STARTED_MOVING")
    elseif event == "PLAYER_TARGET_CHANGED" or event == "UNIT_FACTION" then
        local unit = ...
        if event == "PLAYER_TARGET_CHANGED" or unit == "target" or unit == "player" then
            if not InCombatLockdown() and Trink.lastTarget ~= Trink:ReadTarget() then
                Trink:Evaluate()
            else
                Trink:PollMovement()
            end
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        -- LOOT_READY covers auto-loot and the interval before the window opens.
        Trink.looting = true
    elseif event == "LOOT_CLOSED" then
        Trink.looting, Trink.waitingForLootFrame = nil, nil
        Trink:Schedule(0)
    elseif event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
        Trink.bankOpen = event == "BANKFRAME_OPENED"
        Trink.bankSession = (Trink.bankSession or 0) + 1
        Trink.bankScanQueued, Trink.bankDiscoveryWaiting, Trink.bankDiscoveryPending = nil, nil, nil
        if event == "BANKFRAME_OPENED" then
            Trink.bankQueueChecked = false
            QueueBankScan(.2)
        else
            Trink.autoBankQueue = nil
            Trink.deferredGearStore = nil
            Trink.bankQueueChecked = false
        end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
    elseif event == "BANK_TABS_CHANGED" then
        QueueBankScan()
        if Trink.RefreshPanel then Trink:RefreshPanel() end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        Trink:Schedule(0)
    elseif event == "PLAYER_REGEN_DISABLED" then
        Trink.movementState = nil
        if Trink.HidePanelForCombat then Trink:HidePanelForCombat() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if Trink.RestorePanelAfterCombat then Trink:RestorePanelAfterCombat() end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule(Trink:IsFeigning() and 0 or nil)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" then Trink:OnUseSucceeded(spellID) end
    elseif event == "UNIT_AURA" then
        if ... == "player" then Trink:Schedule(0) end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        local slot = ...
        local confirmed = false
        if not (issecretvalue and issecretvalue(slot)) and (slot == 13 or slot == 14)
            and Trink:PendingSwapComplete() then
            Trink:VerifySwap(true)
            confirmed = true
        end
        if not confirmed and not Trink.pending and not InCombatLockdown()
            and not (issecretvalue and issecretvalue(slot))
            and (slot == 13 or slot == 14)
            and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
            and type(BuffRag.RequestRefresh) == "function" then
            BuffRag:RequestRefresh("Trink equipment changed")
        end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule()
    else
        if event == "BAG_UPDATE_DELAYED" then ConfirmMovementSwap() end
        if event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED" then
            Trink:CheckBankTransfer()
            QueueBankScan()
        elseif event == "GET_ITEM_INFO_RECEIVED" and Trink.bankDiscoveryWaiting
            and Trink.bankDiscoveryWaiting[Public(...)] then
            QueueBankScan()
        end
        if event == "BAG_UPDATE_DELAYED" or (event == "GET_ITEM_INFO_RECEIVED"
            and Trink.discoveryWaiting and Trink.discoveryWaiting[Public(...)]) then
            Trink:DiscoverTrinkets()
        end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule()
    end
end)
