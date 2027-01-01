-- A fresh character visits the bank before opening /trink for the first time.
local clasp, carrot, spurs, worn = 260308, 11122, 5001, 5002
local function item(id, guid, enchant, unbound)
    return {id = id, guid = guid, link = "item:" .. id .. ":" .. (enchant or 0), isBound = not unbound}
end
local equipped = item(worn, "worn", 911)
inventory[8], inventoryLinks[8], speedCurrent = worn, equipped.link, 0
local slots = {
    [0] = {item(carrot, "carried")},
    [6] = {
        item(clasp, "clasp"), item(spurs, "spurs", 464),
        item(carrot, "spare"), item(inventory[13], "extra default"), item(worn, "extra boots", 911),
        item(6103, "unbound trinket", 0, true), item(5003, "unbound boots", 464, true),
        item(5004, "plain boots"),
    },
    [7] = {item(clasp, "extra clasp"), item(spurs, "extra spurs", 464)},
}
local bankType, transfers, uncached, requests = 0, {}, 6123, 0
BankFrame = {GetActiveBankType = function() return bankType end, IsShown = function() return Trink.bankOpen end}
C_Bank = {FetchPurchasedBankTabIDs = function() return {6, 7} end}
ItemLocation = {
    CreateFromBagAndSlot = function(_, b, s) return slots[b][s] end,
    CreateFromEquipmentSlot = function(_, s) if s == 8 then return equipped end end,
}
function UnitLevel() return 60 end
function C_Item.GetItemGUID(location) return location.guid end
function C_Item.GetItemInfoInstant(id)
    if id == uncached then return end
    return id, nil, nil, id >= 5001 and id <= 5004 and "INVTYPE_FEET" or "INVTYPE_TRINKET"
end
function C_Item.RequestLoadItemDataByID(id)
    if id == uncached then requests = requests + 1 end
end
function C_Item.GetItemInfo()
    return nil, nil, nil, nil, 1, nil, nil, nil, nil, nil, nil, nil, nil, 2
end
function C_Container.GetContainerNumSlots(b) return slots[b] and #slots[b] or 0 end
function C_Container.GetContainerNumFreeSlots(b) return slots[b] and 24 - #slots[b] or 0, 0 end
function C_Container.GetContainerItemInfo(b, s) return slots[b] and slots[b][s] end
function C_Container.GetContainerItemID(b, s)
    local entry = C_Container.GetContainerItemInfo(b, s)
    return entry and entry.id
end
function C_Container.GetContainerItemLink(b, s)
    local entry = C_Container.GetContainerItemInfo(b, s)
    return entry and entry.link
end
function C_Container.UseContainerItem(b, s)
    local dest = slots[b == 0 and 6 or 0]
    transfers[#transfers + 1] = slots[b][s].guid
    dest[#dest + 1] = table.remove(slots[b], s)
end
local function event(name, ...) frame.script(frame, name, ...) end
local function click(button)
    assert(button:IsShown() and button:IsEnabled())
    button:SetChecked(true)
    button.scripts.OnClick(button)
end
local function find(db, id)
    for i, entry in ipairs(db.items) do if entry.id == id then return entry, i end end
end

event("ADDON_LOADED", "Trink")
event("PLAYER_ENTERING_WORLD", true, false)
event("BANKFRAME_OPENED")
advance(.15)
event("BANKFRAME_CLOSED")
event("BANKFRAME_OPENED")
advance(.1)
assert(not find(TrinkDB, clasp) and not next(TrinkDB.travelItems) and #transfers == 0,
    "a stale scan from the closed bank must not run during a new visit")
advance(.5)
SlashCmdList.TRINK("")
advance(.5)
local panel = TrinkOptions
assert(TrinkDB.defaults[13] == inventory[13] and TrinkDB.defaults[14] == inventory[14],
    "visiting the bank first must preserve first-open defaults")
assert(#TrinkDB.items == 2 and find(TrinkDB, carrot).enabled and not find(TrinkDB, clasp).enabled
    and find(TrinkDB, clasp).environment == "movement", "only new bound bank trinkets start disabled")
local active, disabled = Trink:TravelRows()
assert(#active == 1 and active[1].item.id == worn and #disabled == 1 and disabled[1].item.id == spurs
    and disabled[1].item.mounted == 4, "skip duplicates, worn gear, unbound items and plain boots")
assert(not Trink:OptionsDirty() and panel.overrideTabs.disabled.text == "Disabled (2)")
click(panel.overrideTabs.disabled)
assert(panel.rows[1].bankLocation.text == "In bank" and panel.gearRows[1].location.text == "In bank")

-- Switching banks and late tab data must work even after the first queue has run.
event("BANKFRAME_CLOSED")
bankType = 1
slots[7][3] = item(19141, "luffa")
slots[7][4] = item(5004, "running", 8737)
event("BANKFRAME_OPENED")
advance(.5)
assert(not find(Trink.db, 19141) and not Trink.db.travelItems.running, "never import from another bank type")
bankType = 0
event("BANK_TABS_CHANGED")
advance(.5)
assert(find(TrinkDB, 19141).environment == "cleanse" and not find(Trink.db, 19141).enabled
    and not Trink:OptionsDirty(), "switching to character bank discovers new items in both copies")
local _, index = find(Trink.db, 19141)
assert(Trink:RemoveItem(index))
for _, row in ipairs(panel.gearRows) do
    if row:IsShown() and row.gear.guid == "running" then
        click(row.remove)
        click(Trink.removePrompt.remove)
        break
    end
end
slots[7][5] = item(6123, "late")
event("PLAYERBANKSLOTS_CHANGED")
advance(.5)
assert(requests == 1 and not find(Trink.db, 6123), "request missing item data and wait for it")
uncached = nil
event("GET_ITEM_INFO_RECEIVED", 6123, true)
advance(.5)
assert(not find(Trink.db, 19141) and find(TrinkDB, 19141) and find(TrinkDB, 6123)
    and not find(Trink.db, 6123).enabled, "late bank updates preserve independent draft edits")
assert(Trink.db.travelItems.running.ignored and not TrinkDB.travelItems.running.ignored)
assert(Trink:SaveOptions())
event("BANKFRAME_CLOSED")
event("BANKFRAME_OPENED")
advance(.5)
assert(not find(Trink.db, 19141) and not find(TrinkDB, 19141) and TrinkDB.travelItems.running.ignored
    and panel.overrideTabs.disabled.text == "Disabled (3)", "respect saved removals on later visits")
assert(#transfers == 0 and #slots[0] == 1, "discovery must not transfer anything")

-- Enabling a disabled row should retrieve its selected physical copy.
local claspEntry, claspIndex = find(Trink.db, clasp)
local boots = panel.gearRows[1]
local gear = Trink:TravelGearRule(boots.gear)
for _, row in ipairs(panel.rows) do
    if row:IsShown() and row.index == claspIndex then click(row.enabled); break end
end
event("BAG_UPDATE_DELAYED")
assert(claspEntry.enabled and transfers[1] == Trink.db.trinketCopies[clasp])
click(boots.enabled)
event("BAG_UPDATE_DELAYED")
assert(gear.enabled and transfers[2] == gear.guid and #transfers == 2 and #slots[0] == 3,
    "retrieve exactly one copy of each item when the user enables it")
local spare, ambiguous = 7015, 7016
slots[0][4], slots[0][5] = item(spare, "tradeable", 0, true), item(ambiguous, nil, 0, true)
slots[6][#slots[6]+1] = item(spare, "bound")
slots[6][#slots[6]+1] = item(ambiguous)
event("BAG_UPDATE_DELAYED")
advance(.5)
assert(find(Trink.db, spare) and not find(Trink.db, spare).enabled
    and Trink:ItemLocation(spare) == "In bank" and Trink.db.trinketCopies[spare] == "bound",
    "a tradeable spare must not mask a uniquely identifiable banked trinket")
assert(not find(Trink.db, ambiguous) and #transfers == 2, "skip copies we cannot distinguish")
print("Bank discovery: first visit, disabled rows, delayed item data, saved removals and retrieval passed.")
