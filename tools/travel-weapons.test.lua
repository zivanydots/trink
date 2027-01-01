-- Run after the fishing tests against the same loaded addon.
local events
for _, widget in ipairs(widgets) do
    if widget.events and widget.events.PLAYER_LOGOUT and widget.events.PLAYER_EQUIPMENT_CHANGED then
        events = widget
    end
end
local function fire(event, arg) events.script(events, event, arg) end
local main, off, two = 16, 17, "INVTYPE_2HWEAPON"
local hands, bags, cursor, deferred, delay, locked, family
local class, skill, catalog, calls = "WARRIOR", nil, {}, {}
local function weapon(id, equip, guid, subclass)
    local item = { id = id, equip = equip, guid = guid, subclass = subclass or 7,
        link = "|Hitem:" .. id .. ":100:0:0:0:0:0:0:53|h[Weapon]|h", bound = true }
    catalog[id] = item
    return item
end
local first = weapon(5101, "INVTYPE_WEAPON", "first")
local second = weapon(5101, "INVTYPE_WEAPON", "second")
local spare = weapon(5101, "INVTYPE_WEAPON", "spare")
local shield = weapon(5102, "INVTYPE_SHIELD", "shield", 6)
local pole = weapon(5103, two, "pole", 20)
local staff = weapon(2042, two, "westfall", 10)
local blade = weapon(13505, two, "runeblade", 8)
local rider = weapon(284101, "INVTYPE_WEAPONMAINHAND", "rider")
local axe = weapon(251533, two, "axe", 1)
local gnarled = weapon(251534, two, "gnarled", 10)
local state
Trink.Schedule = function() end
Trink.UpdateFishingReminder = function() end
function UnitClass() return class, class end
function IsPlayerSpell(id) return skill == nil or skill == id end
function GetInventoryItemID(_, slot) return hands[slot] and hands[slot].id end
function GetInventoryItemLink(_, slot) return hands[slot] and hands[slot].link end
function GetCursorInfo() if cursor then return "item", cursor.id, cursor.link end end
function ClearCursor() cursor = nil end
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return hands[slot] end,
    CreateFromBagAndSlot = function(_, bag, slot) assert(bag == 0); return bags[slot] end,
}
C_Item.GetItemGUID = function(location) return location.guid end
C_Item.GetItemInfoInstant = function(id)
    local item = catalog[id]
    if item then return id, nil, nil, item.equip, id, item == shield and 4 or 2, item.subclass end
end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 5 or 0 end,
    GetContainerNumFreeSlots = function(bag)
        local count = 0
        for i = 1, C_Container.GetContainerNumSlots(bag) do
            if not bags[i] then count = count + 1 end
        end
        return count, family or 0
    end,
    GetContainerItemID = function(_, slot) return bags[slot] and bags[slot].id end,
    GetContainerItemLink = function(_, slot) return bags[slot] and bags[slot].link end,
    GetContainerItemInfo = function(_, slot) return { isLocked = locked == slot, isBound = bags[slot].bound } end,
    PickupContainerItem = function(bag, slot)
        assert(bag == 0 and locked ~= slot)
        cursor, bags[slot] = bags[slot], cursor
    end,
}
function EquipCursorItem(slot)
    assert(cursor and not combat and not taxi and not deadOrGhost and not Trink.looting and not deferred)
    local item = cursor
    cursor = hands[slot]
    calls[#calls + 1] = item
    local function complete()
        deferred = nil
        if slot == main and item.equip == two and hands[off] then
            -- Do not count the main-hand swap's bag slot as free.
            for i = 5, 1, -1 do
                if not bags[i] then bags[i], hands[off] = hands[off], nil; break end
            end
            assert(not hands[off])
        end
        hands[slot] = item
        fire("PLAYER_EQUIPMENT_CHANGED", slot)
    end
    if delay then deferred = complete else complete() end
end
local function reset(a, b, carried)
    state = { managed = {}, suspended = {} }
    TrinkDB = { ridingGearState = state, showSwapReports = false, fishingEnabled = false }
    Trink.db = TrinkDB
    hands, bags, calls = { [main] = a, [off] = b }, carried, {}
    combat, taxi, deadOrGhost = false, false, false
    class, skill, locked, delay, family = "WARRIOR", nil, nil, nil, nil
    Trink.weaponPending, Trink.ridingGearRetryAt = nil, nil
    assert(not cursor and not deferred)
end
local function choice(item)
    local candidate = { id = item.id, link = item.link, slot = main, requireBound = true }
    if hands[main] == item then candidate.equipped = true; return candidate end
    for slot, value in pairs(bags) do
        if value == item then candidate.bag, candidate.bagSlot = 0, slot; return candidate end
    end
    error(item.guid .. " missing from mock inventory")
end
local function update(item)
    return Trink:UpdateTravelWeapon(item and choice(item), item and "run", state)
end
local function finish()
    for i = 1, 3 do if not update() then break end end
    assert(not state.managed[main] and not Trink.weaponPending and not cursor)
end

-- Only trained weapons, only bound gear, and only with enough general bag space.
reset(first, second, { spare, staff, rider, axe, blade })
assert(not Trink:CanUseTravelWeapon(choice(staff)))
assert(Trink:CanUseTravelWeapon(choice(rider)))
assert(not update(blade) and #calls == 0)
bags[5] = nil
family = 8
assert(not Trink:CanUseTravelWeapon(choice(staff)))
family = nil
skill = 227
assert(Trink:CanUseTravelWeapon(choice(staff)) and not Trink:CanUseTravelWeapon(choice(axe)))
class = "PRIEST"
assert(Trink:CanWearTravelWeapon(gnarled.id) and not Trink:CanWearTravelWeapon(blade.id))
class, skill = "ROGUE", nil
assert(not Trink:CanUseTravelWeapon(choice(staff)) and Trink:CanUseTravelWeapon(choice(rider)))
class, locked = "WARRIOR", 2
assert(not update(staff))
locked, staff.bound = nil, false
assert(not update(staff))
staff.bound = true
taxi = true
update(staff)
taxi, combat = false, true
update(staff)
combat, Trink.looting = false, true
update(staff)
Trink.looting, Trink.ridingGearPending = nil, {}
update(staff)
Trink.ridingGearPending = nil
assert(#calls == 0 and not state.managed[main])

-- Restore exact GUIDs even with three identical weapons and a reload during the swap.
delay = true
local requested = choice(staff)
assert(update(staff) and Trink.weaponPending)
assert(Trink:UpdateTravelWeapon(requested, "run", state) and #calls == 1, "equipment changes must be serialized")
Trink.weaponPending = nil
deferred()
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_LOGOUT")
delay = false
assert(Trink:CanUseTravelWeapon(choice(staff)))
assert(not update(staff))
assert(TrinkDB.fishingWeapons[main].guid == first.guid and TrinkDB.fishingWeapons[off].guid == second.guid)
bags[5], bags[3] = bags[3], bags[5]
locked = 3
assert(update() and hands[main] == staff, "preflight both originals")
assert(not Trink:RestoreTravelWeapon(), "a missing or locked original must not delay trinkets")
locked = nil
assert(Trink:RestoreTravelWeapon() and hands[main] == first and not hands[off])
fire("PLAYER_ENTERING_WORLD")
assert(Trink:RestoreTravelWeapon() and hands[off] == second)
finish()
assert(hands[main] == first and hands[off] == second and bags[1] == spare)

-- Link-only fallback may only stow distinguishable items.
reset(first, second, { blade })
local guid = C_Item.GetItemGUID
C_Item.GetItemGUID = nil
assert(not update(blade) and #calls == 0)
hands[off] = shield
bags[2] = spare
assert(not update(blade) and #calls == 0)
bags[2] = nil
assert(update(blade))
finish()
assert(hands[main] == first and hands[off] == shield)
C_Item.GetItemGUID = guid

-- Moving directly between travel weapons must not change the baseline.
reset(first, shield, { blade, rider, axe, gnarled })
assert(update(blade) and hands[main] == blade and not hands[off])
assert(update(axe) and hands[main] == axe)
assert(update(rider) and update(rider) and hands[main] == rider and hands[off] == shield)
assert(not update(rider))
assert(update(gnarled) and hands[main] == gnarled and not hands[off])
finish()
assert(hands[main] == first and hands[off] == shield)

-- Do not remove a fishing pole, fill an empty main hand or undo a player's manual change.
reset(pole, nil, { blade })
assert(not update(blade) and #calls == 0)
hands[main] = nil
assert(not update(blade) and #calls == 0)
hands[main] = first
assert(update(blade))
hands[main], bags[2] = pole, blade
assert(not update(blade) and not state.managed[main] and #calls == 1)
assert(TrinkDB.fishingWeapons[main].guid == first.guid)
hands[main] = second
assert(not update(blade) and #calls == 1)
reset(first, shield, { rider })
assert(update(rider) and hands[off] == shield)
hands[off] = second
finish()
assert(hands[main] == first and hands[off] == second)

-- Confirm a delayed change in combat but wait to restore until safe.
reset(first, shield, { blade })
delay = true
assert(update(blade))
combat = true
fire("PLAYER_REGEN_DISABLED")
deferred()
assert(not Trink.weaponPending and hands[main] == blade)
assert(update() and #calls == 1)
combat, delay = false, false
fire("PLAYER_REGEN_ENABLED")
finish()
assert(hands[main] == first and hands[off] == shield)

-- Exercise real discovery, training, zone, planner and swap integration.
reset(first, shield, { staff })
TrinkDB.enabled, TrinkDB.travelRun = true, true
Trink.movementState = { gearActivity = "run" }
mounted, zone, instanceName = false, "Westfall", ""
function UnitLevel() return 60 end
C_Item.GetItemInfo = nil
skill = 201
Trink:TravelGearStatus()
Trink:EvaluateRidingGear(true)
assert(hands[main] == first and hands[off] == shield, "ignore untrained skills")
skill = 227
Trink:TravelGearStatus()
Trink:EvaluateRidingGear(true)
assert(hands[main] == staff and not hands[off] and #calls == 1, "use the zone staff")
Trink:TravelGearStatus()
Trink:EvaluateRidingGear(true)
assert(#calls == 1, "keep the staff while it is useful")
zone = "Duskwood"
for i = 1, 3 do
    Trink:TravelGearStatus()
    Trink:EvaluateRidingGear(true)
end
assert(hands[main] == first and hands[off] == shield and not state.managed[main], "restore when leaving Westfall")
