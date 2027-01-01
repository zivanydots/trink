-- Exercise the real event and save paths on an existing character.
local active, disabled, boots, tradeable, duplicate = 6101, 6102, 6103, 6104, 6105
local uncached, pending, inCombat, newLoot = 6106, 6107, 6108, 6109
local hidden, bound, requested = {}, {}, {}
local cached = false
bag = {}
local function loot(id, isBound)
    bag[#bag + 1] = id
    bound[#bag] = isBound
    return #bag
end
function issecretvalue(value) return value == hidden end
function C_Container.GetContainerItemInfo(_, slot) return {isBound = bound[slot]} end
function C_Item.GetItemInfoInstant(id)
    if id == uncached and not cached then return end
    return id, nil, nil, id == boots and "INVTYPE_FEET" or "INVTYPE_TRINKET"
end
function C_Item.GetItemInfo()
    return nil, nil, nil, nil, 1, nil, nil, nil, nil, nil, nil, nil, nil, 2
end
function C_Item.RequestLoadItemDataByID(id) requested[id] = (requested[id] or 0) + 1 end
local function event(name, ...) frame.script(frame, name, ...) end
local function checkOrder(db, ...)
    local ids = {...}
    assert(#db.items == #ids, "unexpected trinket count " .. #db.items)
    for i, id in ipairs(ids) do assert(db.items[i].id == id, "unexpected item at row " .. i) end
end

TrinkDB = {
    defaults = {[13] = inventory[13], [14] = inventory[14]},
    items = {
        {id = active, environment = "zone", zoneName = "Duskwood", slot = 13},
        {id = disabled, enabled = false, autoStoreInBank = false},
    },
}
loot(disabled, true)
loot(boots, true)
loot(inventory[14], true)
loot(tradeable, false)
loot(duplicate, false)
loot(duplicate, true)
loot(active, true)
loot(uncached, true)
loot(uncached, true)
local pendingSlot = loot(pending, hidden)
event("ADDON_LOADED", "Trink")
event("PLAYER_ENTERING_WORLD", true, false)
checkOrder(TrinkDB, active, disabled, duplicate)
assert(TrinkDB.items[1].zoneName == "Duskwood" and TrinkDB.items[1].slot == 13)
assert(not TrinkDB.items[2].enabled and not TrinkDB.items[2].autoStoreInBank)
assert(TrinkDB.defaults[14] == inventory[14] and Trink:DiscoverTrinkets() == 0)
assert(requested[uncached] == 1, "request uncached item info only once across copies and scans")
cached = true
event("GET_ITEM_INFO_RECEIVED", boots, true)
checkOrder(TrinkDB, active, disabled, duplicate)
event("GET_ITEM_INFO_RECEIVED", uncached, true)
checkOrder(TrinkDB, active, disabled, duplicate, uncached)
bound[pendingSlot] = true
event("GET_ITEM_INFO_RECEIVED", pending, true)
checkOrder(TrinkDB, active, disabled, duplicate, uncached, pending)

combat = true
event("PLAYER_REGEN_DISABLED")
loot(inCombat, true)
event("BAG_UPDATE_DELAYED")
checkOrder(TrinkDB, active, disabled, duplicate, uncached, pending)
combat = false
event("PLAYER_REGEN_ENABLED")
checkOrder(TrinkDB, active, disabled, duplicate, uncached, pending, inCombat)

Trink:BeginOptions()
loot(newLoot, true)
event("BAG_UPDATE_DELAYED")
assert(not Trink:OptionsDirty() and TrinkDB.items[7].id == newLoot and Trink.db.items[7].id == newLoot,
    "new drops should appear immediately without prompting to save")
Trink.db.items[7].enabled = false
assert(Trink:OptionsDirty() and TrinkDB.items[7].enabled, "discovered rows must be independent copies")
assert(Trink:RemoveItem(3))
loot(6110, true)
event("BAG_UPDATE_DELAYED")
checkOrder(Trink.db, active, disabled, uncached, pending, inCombat, newLoot, 6110)
checkOrder(TrinkDB, active, disabled, duplicate, uncached, pending, inCombat, newLoot, 6110)
assert(Trink:FinishOptions(false))
assert(TrinkDB.items[7].enabled and not TrinkDB.ignoredTrinkets[duplicate],
    "discarding edits must keep new loot and undo the draft removal")

Trink:BeginOptions()
assert(Trink:RemoveItem(3) and Trink:FinishOptions(true))
event("ADDON_LOADED", "Trink")
event("PLAYER_ENTERING_WORLD", false, true)
event("BAG_UPDATE_DELAYED")
checkOrder(TrinkDB, active, disabled, uncached, pending, inCombat, newLoot, 6110)
assert(TrinkDB.ignoredTrinkets[duplicate], "saving X must prevent rediscovery after reload")
Trink:BeginOptions()
assert(Trink:AddItem(duplicate) and Trink:FinishOptions(true))
assert(not TrinkDB.ignoredTrinkets[duplicate], "a manual drop opts back in")
event("BAG_UPDATE_DELAYED")
checkOrder(TrinkDB, active, disabled, uncached, pending, inCombat, newLoot, 6110, duplicate)

for id = 6201, 6232 do loot(id, true) end
event("BAG_UPDATE_DELAYED")
event("ADDON_LOADED", "Trink")
event("PLAYER_ENTERING_WORLD", false, true)
assert(#TrinkDB.items == 40 and not TrinkDB.items[2].enabled, "large lists must survive reloading")
for i = 1, 32 do assert(TrinkDB.items[8 + i].id == 6200 + i, "append in bag order") end

-- One rule owns one physical copy. Reordering the bags, acquiring a second
-- bound item and visiting the bank must all leave the spare untouched.
local id = 6420
local original, extra, boe = { guid = "chosen" }, { guid = "spare" }, { guid = "boe" }
local slots = { [0] = {boe, original, extra}, [6] = {} }
ItemLocation = { CreateFromBagAndSlot = function(_, b, i) return slots[b][i] end }
function C_Item.GetItemGUID(location) return location.guid end
function C_Item.GetItemCount(_, includeBank) return #slots[0] + (includeBank and #slots[6] or 0) end
function C_Container.GetContainerNumSlots(b) return slots[b] and #slots[b] or 0 end
function C_Container.GetContainerItemID(b, i) return slots[b] and slots[b][i] and id end
function C_Container.GetContainerItemInfo(b, i) return {isBound = slots[b][i] ~= boe, isLocked = false} end
function C_Container.GetContainerItemLink() return "item:" .. id .. ":0" end
function C_Container.GetContainerNumFreeSlots() return 1, 0 end
function C_Container.UseContainerItem(b, i)
    local value = table.remove(slots[b], i)
    assert(value == original, "only bank or retrieve the chosen item")
    table.insert(slots[b == 0 and 6 or 0], value)
end
TrinkDB = {items = {}, defaults = {[13] = inventory[13]}}
event("ADDON_LOADED", "Trink")
event("BAG_UPDATE_DELAYED")
checkOrder(TrinkDB, id)
assert(TrinkDB.trinketCopies[id] == "chosen")
slots[0] = {extra, boe, original}
event("BAG_UPDATE_DELAYED")
assert(not Trink:CanUseBagTrinket(0, 1, id) and not Trink:CanUseBagTrinket(0, 2, id)
    and Trink:CanUseBagTrinket(0, 3, id), "retain the selected copy through a bag sort")
assert(not Trink:SetDefault(13, id, "item:" .. id .. ":0", extra.guid))
assert(TrinkDB.defaults[13] == inventory[13] and #TrinkDB.items == 1, "ignore a dropped duplicate")
TrinkDB.items[1].enabled = false
Trink.bankOpen = true
C_Bank = {FetchPurchasedBankTabIDs = function() return {6} end}
assert(Trink:StoreDisabledItem(1))
event("BAG_UPDATE_DELAYED")
assert(Trink:ItemLocation(id) == "In bank" and not Trink:ItemAvailable(id))
assert(not Trink:StoreDisabledItem(1) and #slots[6] == 1, "never auto-store additional copies")
assert(Trink:RecoverDisabledItem(1))
event("BAG_UPDATE_DELAYED")
assert(#slots[6] == 0 and slots[0][3] == original and Trink:ItemAvailable(id))
local picked
function C_Container.PickupContainerItem(b, i)
    picked = slots[b][i]
    cursorKind, cursorID = "item", id
end
function EquipCursorItem(slot)
    assert(slot == 14 and picked == original, "only the tracked copy may equip")
    cursorKind, cursorID = nil, nil
end
function C_Item.EquipItemByName() error("an item ID is ambiguous here") end
assert(Trink:TryEquip(14, id) and picked == original)
