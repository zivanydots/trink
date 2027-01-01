-- Run against the same planner and bank queue as the regular travel tests.
local bank, bankType, bagCapacity, bankCapacity, moves, scans, blocked
local function item(id, enchant, guid)
    return {id = id, link = "item:" .. id .. ":" .. enchant, guid = guid}
end
local boots, twin = item(5001, 911, "boots"), item(5001, 911, "twin")
local spurs, trinket = item(5001, 464, "spurs"), item(1234, 0, "trinket")
local function newEntry(gear)
    local entry = {id = gear.id, key = gear.link, gearKey = gear.guid or gear.link,
        guid = gear.guid, enabled = false}
    Trink.db.travelItems[entry.gearKey] = entry
    Trink:InvalidateTravelBank()
    return entry
end
local function reset()
    bagCapacity, bankCapacity, bankType, moves, scans = 10, 10, 0, 0, 0
    bags, bank, equipment, timers = {}, {}, {}, {}
    combat, taxi, cursor, blocked = false, false, nil, false
    TrinkDB = {items = {}, defaults = {}, travelItems = {}, ridingGearState = {managed = {}}}
    Trink.db, Trink.bankOpen, Trink.bankQueueChecked = TrinkDB, true, false
    Trink.deferredGearStore = nil
    Trink.pending, Trink.ridingGearPending, Trink.weaponPending, Trink.bankTransfer = nil, nil, nil, nil
    Trink.Schedule = function() end
    Trink:InvalidateTravelBank()
end
local function contents(bag)
    return bag == nil and equipment or bag == 0 and bags or bag == 6 and bank or {}
end
BankFrame = { GetActiveBankType = function() return bankType end }
C_Bank = { FetchPurchasedBankTabIDs = function(kind) assert(kind == 0); return {6} end }
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return equipment[slot] end,
    CreateFromBagAndSlot = function(_, bag, slot) return contents(bag)[slot] end,
}
function C_Item.GetItemGUID(location) return location.guid end
function C_Container.GetContainerNumSlots(bag) return #contents(bag) end
function C_Container.GetContainerItemID(bag, slot)
    if bag == 6 then scans = scans + 1 end
    local value = contents(bag)[slot]
    return value and value.id
end
function C_Container.GetContainerItemLink(bag, slot)
    local value = contents(bag)[slot]
    return value and value.link
end
function C_Container.GetContainerItemInfo(bag, slot) return contents(bag)[slot] end
function C_Container.GetContainerNumFreeSlots(bag)
    local size = bag == 0 and bagCapacity or bag == 6 and bankCapacity or 0
    return size - #contents(bag), 0
end
function C_Container.UseContainerItem(bag, slot, _, kind)
    assert(Trink:CharacterBankOpen() and kind == 0 and not combat and not cursor)
    if blocked then return end
    local target = bag == 0 and bank or bags
    assert(#target < (target == bank and bankCapacity or bagCapacity), "attempted transfer into full destination")
    target[#target + 1] = table.remove(contents(bag), slot)
    moves = moves + 1
end

reset()
bags = {spurs, twin, boots}
local entry = newEntry(boots)
Trink:StartBankQueue()
assert(Trink.bankTransfer and moves == 1 and bank[1] == boots and bags[2] == twin,
    "store only the specific disabled pair, even beside identical boots")
Trink:CheckBankTransfer()
local slots = Trink:TravelBankSlots()
local seen = scans
assert(#slots == 1 and slots[1].bag == 6 and slots[1].bagSlot == 1 and slots[1].gearKey == entry.gearKey
    and Trink:TravelItemLocation(entry) == "In bank" and scans == seen, "share a bank snapshot with badges")
Trink.bankOpen = false
assert(Trink:TravelItemLocation(entry) == "In bank" and #Trink:TravelBankSlots() == 0 and scans == seen,
    "remember the banked copy without scanning a closed bank")
entry.enabled, entry.recoverOnBankOpen, Trink.bankOpen = true, true, true
bagCapacity = #bags
Trink:StartBankQueue(true)
assert(not Trink.bankTransfer and moves == 1 and entry.recoverOnBankOpen, "leave a full-bags pickup queued")
bagCapacity = bagCapacity + 1
Trink:StartBankQueue(true)
assert(Trink.bankTransfer and bags[3] == boots and entry.recoverOnBankOpen)
Trink:CheckBankTransfer()
assert(not entry.recoverOnBankOpen and not Trink.bankTransfer and Trink:TravelItemLocation(entry) == "In bags")

reset()
bags = {boots}
entry = newEntry(boots)
entry.autoStoreInBank = false
Trink:StartBankQueue()
assert(moves == 0)
bankCapacity = 0
assert(not Trink:StoreDisabledGear(entry) and moves == 0)
bankCapacity = 1
assert(Trink:StoreDisabledGear(entry), "manual store works with auto-bank off")
Trink:CheckBankTransfer()
bankType = 2
assert(not Trink:RecoverDisabledGear(entry), "do not use an account-bank tab")
bankType, blocked = 0, true
assert(Trink:RecoverDisabledGear(entry))
bags[#bags + 1] = twin
Trink:CheckBankTransfer()
assert(Trink.bankTransfer and not entry.enabled, "another copy entering bags cannot confirm a pickup")
advance(3.1)
assert(not Trink.bankTransfer and not entry.enabled)
blocked = false
assert(Trink:RecoverDisabledGear(entry) and not entry.enabled)
Trink:CheckBankTransfer()
assert(entry.enabled and bags[2] == boots, "only a confirmed manual pickup enables the item")

reset()
equipment[8], bags[1] = boots, twin
entry = newEntry(boots)
assert(Trink:TravelItemLocation(entry) == "Equipped" and not Trink:StoreDisabledGear(entry))
equipment[8], bags[1] = twin, boots
local managed = TrinkDB.ridingGearState.managed
managed[8] = {baselineGUID = boots.guid, baselineKey = boots.link}
Trink:StartBankQueue()
assert(not Trink.bankTransfer and moves == 0, "an everyday pair temporarily displaced by travel gear must stay in bags")
managed[8] = nil
for _, field in ipairs({"weaponPending", "ridingGearPending", "pending", "looting"}) do
    Trink[field] = {}
    assert(not Trink:StoreDisabledGear(entry) and moves == 0, field)
    Trink[field] = nil
end
boots.isLocked = true
assert(not Trink:StoreDisabledGear(entry))
boots.isLocked = nil
entry.ignored = true
Trink:StartBankQueue(true)
assert(moves == 0, "removed items are never deposited")
entry.ignored, entry.enabled = nil, true
Trink.db.travelRun = false
Trink:StartBankQueue(true)
assert(moves == 0, "disabling an activity does not opt gear into storage")

-- Disabling a temporary pair while at the bank should let Trink restore
-- the usual boots first. A manual swap should not cause a deposit.
reset()
entry = newEntry(boots)
equipment[8] = boots
Trink.db.showSwapReports = false
Trink:StartBankQueue()
equipment[8], bags[1] = spurs, boots
Trink:QueueSwapReport("restore", 8, spurs.id, spurs.link)
advance(.5)
assert(moves == 0, "ordinary boots get no deferred storage")
equipment[8], bags[1] = boots, spurs
TrinkDB.ridingGearState.managed[8] = {targetKey = boots.link, baselineKey = spurs.link, baselineLink = spurs.link}
Trink:StartBankQueue(true)
assert(moves == 0 and Trink.deferredGearStore[8])
equipment[8], bags[1] = spurs, boots
TrinkDB.ridingGearState.managed[8] = nil
Trink:QueueSwapReport("restore", 8, spurs.id, spurs.link)
advance(.5)
assert(moves == 1 and bank[1] == boots and equipment[8] == spurs,
    "only a confirmed automatic restoration releases the disabled pair for deposit")
Trink:CheckBankTransfer()

reset()
entry = newEntry(boots)
equipment[8], bags[1] = spurs, boots
TrinkDB.ridingGearState.managed[8] = {targetKey = boots.link, baselineKey = spurs.link, baselineLink = spurs.link}
Trink.ridingGearPending = {action = "restore", slot = 8, targetKey = spurs.link}
Trink:StartBankQueue()
assert(moves == 0 and Trink.deferredGearStore[8], "saving during a restoration waits for confirmation")
Trink.ridingGearPending, TrinkDB.ridingGearState.managed[8] = nil, nil
Trink:QueueSwapReport("restore", 8, spurs.id, spurs.link)
advance(.5)
assert(moves == 1 and bank[1] == boots and equipment[8] == spurs)
Trink:CheckBankTransfer()

reset()
local sword = item(13505, 0, "sword")
bags[1] = sword
entry = newEntry(sword)
TrinkDB.ridingGearState.managed[16] = {main = sword}
assert(not Trink:StoreDisabledGear(entry))
TrinkDB.ridingGearState.managed[16] = nil
TrinkDB.fishingWeapons = {[16] = sword}
assert(not Trink:StoreDisabledGear(entry), "preserve the remembered fishing loadout")

reset()
boots.guid, twin.guid, spurs.guid = nil, nil, nil
entry = newEntry(boots)
bags = {twin, boots, spurs}
assert(not Trink:StoreDisabledGear(entry) and moves == 0, "identical links without GUIDs are ambiguous")
bags = {spurs, boots}
assert(Trink:StoreDisabledGear(entry) and bank[1] == boots, "link fallback distinguishes enchants")
Trink:CheckBankTransfer()

reset()
bags, bank, bagCapacity = {boots}, {trinket}, 1
entry = newEntry(boots)
Trink.db.items[1] = { id = trinket.id, enabled = true, recoverOnBankOpen = true }
Trink:StartBankQueue()
assert(Trink.bankTransfer and moves == 1 and bank[2] == boots and #bags == 0)
Trink:CheckBankTransfer()
assert(Trink.bankTransfer and moves == 2 and bags[1] == trinket and bank[1] == boots)
Trink:CheckBankTransfer()
assert(not Trink.bankTransfer and not Trink.autoBankQueue and not Trink.db.items[1].recoverOnBankOpen,
    "gear and trinkets share the same serialized transfer queue")
