-- The native equip request waits on the player. Only answer() simulates the
-- decision. Equipment and bag access otherwise use the live gear test harness.
local requests, capacity, popup, casting, dead, bindType, prompt
local bindFrame = gearFrame
local function item(id, guid, unbound)
    return { id = id, link = "item:" .. id .. ":0", guid = guid, isBound = not unbound, isLocked = false }
end
function C_Container.GetContainerNumSlots(bag) return bag == 0 and capacity or 0 end
function C_Container.GetContainerNumFreeSlots(bag)
    local count = 0
    if bag == 0 then for i = 1, capacity do if not bags[i] then count = count + 1 end end end
    return count, 0
end
function UnitCastingInfo() return casting end
function UnitIsDeadOrGhost() return dead end
function C_Item.GetItemInfo(link)
    return "Item", link, 2, 5, 1, "Armor", "Cloth", 1, "INVTYPE_FEET", 0, 0, 4, 1, bindType
end
function C_Item.GetItemInfoInstant(id)
    return id, nil, nil, id == 5001 and "INVTYPE_FEET" or id == 13505 and "INVTYPE_2HWEAPON" or "INVTYPE_TRINKET"
end
function C_Item.GetItemSpell(id) if id == 1001 then return "Use", 1001 end end
function Trink:TravelWeaponTrained(id) return id == 13505 end
function StaticPopup_Visible(name) return name == (prompt or "EQUIP_BIND") and popup ~= nil end
C_Cursor = {GetCursorItem = function() return cursor and cursor.item end}
function PickupInventoryItem(slot)
    assert(not cursor and equipment[slot])
    cursor = {item = equipment[slot]}
    equipment[slot] = nil
end
local equip = EquipCursorItem
function EquipCursorItem(slot)
    local current = cursor.item
    if not current.isBound then
        assert(not popup)
        requests = requests + 1
        popup = {slot = slot, bagSlot = cursor.slot, item = current}
        if not prompt then ClearCursor() end
    else
        equip(slot)
    end
end
local function answer(yes)
    local choice = assert(popup)
    popup = nil
    if not yes then return end
    local slot = choice.slot
    assert(bags[choice.bagSlot] == choice.item or (cursor and cursor.item == choice.item))
    choice.item.isBound = true
    if cursor then
        equip(slot)
    else
        bags[choice.bagSlot], equipment[slot] = equipment[slot], choice.item
    end
    if slot == 16 and equipment[17] then
        assert(not bags[2])
        bags[2], equipment[17] = equipment[17], nil
    end
end
local function reset(id, slot)
    assert(not Trink.bindingSwap and not cursor and not popup)
    timers, swaps = {}, {}
    capacity, requests, bindType, prompt = 1, 0, 2, nil
    combat, casting, taxi, dead = false, nil, false, false
    Trink.bankOpen, Trink.looting, Trink.cooldownSwaps = false, nil, nil
    TrinkDB = { defaults = {}, items = {}, onUseSlots = {}, cooldownEffects = {}, managed = {} }
    Trink.db = TrinkDB
    local candidate = item(id, "candidate", true)
    local original = item(1001, "original")
    bags, equipment = {candidate}, {[slot] = original}
    return {id = id, guid = candidate.guid, link = candidate.link, bag = 0, bagSlot = 1, slot = slot}, original, candidate
end

local request, original, candidate = reset(5001, 8)
assert(Trink:BindOnce(request, 8))
advance(10)
assert(requests == 1 and Trink.bindingSwap and not candidate.isBound and equipment[8] == original)
assert(not Trink:BindOnce(request, 8))
answer(false)
advance(4)
assert(not Trink.bindingSwap and bags[1] == candidate and equipment[8] == original and #swaps == 0)
assert(Trink:BindOnce(request, 8))
answer(true)
combat = true
advance(5)
combat, Trink.looting = false, true
advance(5)
assert(Trink.bindingSwap and equipment[8] == candidate and #swaps == 0)
Trink.looting = false
advance(1)
assert(not Trink.bindingSwap and equipment[8] == original and bags[1] == candidate and candidate.isBound,
    "a full bag still permits a one-for-one swap and exact restoration")
assert(not Trink:BindOnce(request, 8), "do not repeat a bind")

for _, name in ipairs({"EQUIP_BIND", "AUTOEQUIP_BIND", "EQUIP_BIND_TRADEABLE"}) do
    request, original, candidate = reset(5001, 8)
    prompt = name
    assert(Trink:BindOnce(request, 8))
    advance(8)
    assert(cursor and cursor.item == candidate and popup and Trink.bindingSwap,
        "leave the cursor item in place while the native dialog is visible")
    answer(false)
    advance(4)
    assert(not cursor and bags[1] == candidate and not candidate.isBound and equipment[8] == original)
    assert(Trink:BindOnce(request, 8))
    advance(1)
    answer(true)
    assert(cursor and cursor.item == original)
    advance(1)
    assert(not cursor and equipment[8] == original and bags[1] == candidate and candidate.isBound)
end

request, original, candidate = reset(5001, 8)
assert(Trink:BindOnce(request, 8))
answer(true)
local twin = item(original.id, "different-item")
cursor = {item = twin}
advance(2)
assert(cursor and cursor.item == twin and Trink.bindingSwap, "never touch an unrelated cursor item")
cursor = nil
advance(2)
assert(equipment[8] == original and not Trink.bindingSwap)

local function reload()
    Trink.bindingSwap, timers = nil, {}
    bindFrame.scripts.OnEvent(bindFrame, "ADDON_LOADED", "Trink")
    bindFrame.scripts.OnEvent(bindFrame, "PLAYER_ENTERING_WORLD")
    advance(8)
end
request, original, candidate = reset(5001, 8)
assert(Trink:BindOnce(request, 8))
answer(false)
reload()
assert(not Trink.bindingSwap and not TrinkDB.bindingRestore and requests == 1 and equipment[8] == original,
    "reload after cancellation never repeats the binding request")
assert(Trink:BindOnce(request, 8))
answer(true)
reload()
assert(not Trink.bindingSwap and not TrinkDB.bindingRestore and requests == 2 and equipment[8] == original,
    "reload after acceptance restores only the original")

request, original, candidate = reset(1234, 14)
equipment[13] = item(1002, "passive")
local passive = equipment[13]
assert(Trink:BindOnce(request) and popup.slot == 13, "prefer a passive trinket")
answer(true)
bags[1], bags[2], capacity = item(passive.id, "twin"), passive, 2
advance(1)
assert(equipment[13] == passive and equipment[14] == original and bags[2] == candidate,
    "recover the exact original by GUID across a bag sort")
request, original, candidate = reset(1234, 14)
TrinkDB.onUseSlots[14] = {id = original.id}
assert(not Trink:BindOnce(request, 14))
assert(Trink:BindOnce(request) and popup.slot == 13, "prefer the empty slot")
answer(true)
advance(1)
assert(not equipment[13] and bags[1] == candidate and equipment[14] == original, "restore an empty slot")
request, original, candidate = reset(5001, 8)
assert(Trink:BindOnce(request, 8))
answer(true)
local manual = item(5003, "manual")
equipment[8] = manual
advance(5)
assert(equipment[8] == manual and not Trink.bindingSwap and #swaps == 0, "respect a manual change")

request, original, candidate = reset(13505, 16)
equipment[17] = item(5555, "shield")
local off = equipment[17]
assert(not Trink:BindOnce(request, 16) and requests == 0, "an extra displaced off-hand requires bag space")
capacity = 2
assert(Trink:BindOnce(request, 16))
answer(true)
advance(2)
assert(equipment[16] == original and equipment[17] == off and bags[1] == candidate and not Trink.bindingSwap,
    "restore the original main hand and shield after binding a two-hander")

request, original, candidate = reset(5001, 8)
for _, flag in ipairs({"pending", "ridingGearPending", "weaponPending", "bankTransfer", "looting"}) do
    Trink[flag] = {}
    assert(not Trink:BindOnce(request, 8))
    Trink[flag] = nil
end
taxi = true
assert(not Trink:BindOnce(request, 8))
taxi, combat = false, true
assert(not Trink:BindOnce(request, 8))
combat, casting = false, "Casting"
assert(not Trink:BindOnce(request, 8))
casting, dead = nil, true
assert(not Trink:BindOnce(request, 8))
dead, candidate.isLocked = false, true
assert(not Trink:BindOnce(request, 8))
candidate.isLocked, candidate.guid = false, "different"
assert(not Trink:BindOnce(request, 8))
candidate.guid, bindType = request.guid, 0
assert(not Trink:BindOnce(request, 8))
bindType = nil
assert(not Trink:BindOnce(request, 8) and requests == 0, "never bind an unknown, locked or replaced copy")
