-- Uses the planner suite's simulated clock and the addon's actual speed ticker.
local CLASP, WATCH, INVERTED = 260308, 2820, 278975
local speed, vehicle, dead, ghost, feign, fighting, casting, cooldown, reads
local target, invertedCooldown
function GetUnitSpeed(unit)
    assert(unit == "player")
    reads = reads + 1
    return speed, 7, 0, 4.72
end
function UnitInVehicle() return vehicle end
function UnitExists(unit)
    assert(unit == "target")
    return target ~= nil
end
function UnitIsFriend(unit, other)
    assert(unit == "player" and other == "target")
    return target == "friendly"
end
function UnitIsDeadOrGhost(unit)
    if unit == "target" then return target == "dead" end
    assert(unit == "player")
    return dead or ghost or feign
end
function UnitIsGhost() return ghost end
function UnitIsFeignDeath() return feign end
function UnitAffectingCombat() return fighting end
function UnitCastingInfo() return casting end
function C_Item.GetItemCooldown(id)
    assert(id == WATCH or id == INVERTED)
    local clock = id == WATCH and cooldown or invertedCooldown
    return clock.start, clock.duration, clock.enabled
end
function GetInventoryItemCooldown(_, slot)
    return C_Item.GetItemCooldown(inventory[slot])
end
local function fire(event, arg)
    frames[1].OnEvent(frames[1], event, arg or (event == "ADDON_LOADED" and "Trink" or "player"))
    advance(0)
end
local function setup(delay, watchDelay, legacyDelay)
    reset()
    target = nil
    vehicle, dead, ghost, feign, fighting, casting = false, false, false, false, false, nil
    speed, reads, cooldown = 0, 0, { start = 0, duration = 0, enabled = true }
    invertedCooldown = { start = 0, duration = 0, enabled = true }
    bag, tickers = { CLASP, WATCH }, {}
    TrinkDB = { movementDelay = legacyDelay, items = { row(CLASP, "movement"), row(WATCH, "movement") } }
    TrinkDB.items[1].movementDelay = delay
    TrinkDB.items[2].movementDelay = watchDelay or delay
    fire("ADDON_LOADED")
    check(#tickers, 2, "no additional ticker for movement")
    advance(1)
end
local function tick(seconds)
    for i = 1, seconds * 4 do
        advance(.25)
        tickers[1]()
        advance(0)
    end
end
local function move(rate)
    speed = rate
    fire(rate == 0 and "PLAYER_STOPPED_MOVING" or "PLAYER_STARTED_MOVING")
end
local function selectTarget(value)
    target = value
    frames[1].OnEvent(frames[1], "PLAYER_TARGET_CHANGED")
end

-- The speed sample, repeating ticker and queued bag checks need not line up
-- with the movement event. Measure the equip request, not the chat report.
do
    local function claspOnly()
        setup(2)
        Trink.db.items[2].enabled = false
        Trink:Evaluate()
    end
    claspOnly()
    fire("PLAYER_STARTED_MOVING") -- the first speed read still reports 0
    speed = 7
    tick(1.75)
    Trink:Schedule(1)
    advance(.24)
    check(inventory[13], 900, "no early equip even with an event timestamp")
    advance(.01)
    check(inventory[13], CLASP, "start event to equip takes two seconds despite a queued check")
    fire("PLAYER_EQUIPMENT_CHANGED", 13)
    move(0)
    advance(.99)
    check(inventory[13], CLASP, "honour the full stop grace")
    advance(.01)
    check(inventory[13], 900, "restore at one second without waiting for another tick")

    claspOnly()
    C_Timer.After(2, function() Trink:ReadEnvironment() end)
    move(7)
    advance(2)
    check(inventory[13], CLASP, "a coincident zone or UI sample cannot consume the deadline")

    claspOnly()
    move(7)
    fire("PLAYER_LEAVING_WORLD")
    advance(5)
    check(inventory[13], 900, "no timed equip requests during a loading screen")
    frames[1].OnEvent(frames[1], "PLAYER_ENTERING_WORLD", false, false)
    tick(.25)
    advance(1.74)
    check(inventory[13], 900, "loading time is excluded from the deadline")
    advance(.01)
    check(inventory[13], CLASP, "the new deadline includes only time spent moving")

    claspOnly()
    Trink.movementState = nil -- first movement can precede the initial zone scan
    move(7)
    advance(2)
    check(inventory[13], CLASP, "start promptly even before the initial environment check")
    claspOnly()
    move(7)
    tick(.75)
    speed = 0
    tick(.25)
    speed = 7
    tick(.75)
    check(inventory[13], 900, "one missing speed sample does not shorten the delay")
    tick(.25)
    check(inventory[13], CLASP, "one missing sample without a stop event cannot add an extra second")
    claspOnly()
    move(7)
    tick(.75)
    speed = 0
    tick(.75)
    speed = 7
    tick(1)
    check(inventory[13], 900, "sustained zero speed resets the delay even without a stop event")
    tick(1.25)
    check(inventory[13], CLASP, "qualify after a fresh run")
    claspOnly()
    move(7)
    advance(1.9)
    speed = 0 -- no stop event, timer must validate actual movement
    advance(.2)
    check(inventory[13], 900, "a stale timer cannot equip after stopping")
    move(7)
    advance(1.8)
    selectTarget("hostile")
    advance(.3)
    check(inventory[13], 900, "target cancels a pending activation")
    claspOnly()
    move(7)
    advance(1.5)
    move(0)
    advance(.25)
    move(7)
    advance(1.75)
    check(inventory[13], 900, "an old deadline cannot shorten a restarted run")
    advance(.25)
    check(inventory[13], CLASP, "restarted run uses its own deadline")
end

-- Reordering the Forest pair changes the buttons, not which effect is protected.
do
    local banana, icon = 270226, 270276
    local oldSpell, oldTooltip = C_Item.GetItemSpell, C_TooltipInfo.GetItemByID
    C_Item.GetItemSpell = function(id)
        if id == banana then return "Golden Banana", 8110 end
    end
    C_TooltipInfo.GetItemByID = function(id)
        return { lines = { { leftText = "Item " .. id }, { leftText = "Equip: Passive effect." } } }
    end
    for _, when in ipairs({ "standing", "run before edit", "run before save" }) do
        setup(2)
        bag = { banana, icon, CLASP }
        Trink.db.defaults = { [13] = 276744, [14] = 20534 }
        inventory[13], inventory[14] = 276744, 20534
        Trink.db.items = { row(banana, "forest"), row(icon, "forest"), row(CLASP, "movement") }
        Trink:Evaluate()
        tick(3)
        check(inventory[13], banana, "Banana starts in Slot 1")
        check(inventory[14], icon, "Icon starts in Slot 2")
        if when == "run before edit" then
            move(7)
            tick(4)
            check(inventory[14], CLASP, "Clasp temporarily displaces the passive in Slot 2")
            check(inventory[13], banana, "Banana stays in Slot 1 before reordering")
        end
        Trink:BeginOptions()
        assert(Trink:MoveRule(2, 1))
        if when == "run before save" then move(7) end
        tick(3)
        assert(Trink:SaveOptions())
        tick(3)
        if when ~= "standing" then
            check(inventory[13], banana, "do not touch Banana mid-run when saving")
            check(inventory[14], CLASP, "movement still outranks biome")
            move(0)
            tick(4)
        end
        check(inventory[13], icon, "saved order puts Icon first")
        check(inventory[14], banana, "saved order puts Banana second")
        local equip, changes = C_Item.EquipItemByName, 0
        C_Item.EquipItemByName = function(id, slot)
            check(slot, 13, "never unequip Banana even temporarily")
            changes = changes + 1
            return equip(id, slot)
        end
        move(7)
        tick(4)
        check(inventory[13], CLASP, "Clasp replaces the passive Icon in Slot 1")
        check(inventory[14], banana, "keep Banana in Slot 2 while running")
        fire("BAG_UPDATE_DELAYED")
        fire("UNIT_AURA")
        Trink:Evaluate()
        tick(4)
        check(changes, 1, "rechecking movement does not swap the Icon back in")
        move(0)
        tick(3)
        check(inventory[13], icon, "stopping keeps Icon first")
        check(inventory[14], banana, "Banana stays equipped when stopping")
        check(changes, 2, "only exchange Icon and Clasp once each way")
        C_Item.EquipItemByName = equip
        assert(Trink:FinishOptions(false))
        tick(1)
    end
    C_Item.GetItemSpell, C_TooltipInfo.GetItemByID = oldSpell, oldTooltip
end

for _, legacy in ipairs({ 5, 10 }) do
    setup(nil, nil, legacy)
    check(TrinkDB.movementDelay, nil, "retire the old global delay")
    check(TrinkDB.items[1].movementDelay, 2, "existing Clasp gets the new default")
    check(TrinkDB.items[2].movementDelay, 2, "existing Watch gets the new default")
    move(7)
    tick(1.75)
    check(inventory[13], 900, "wait for the new default")
    tick(.25)
    check(inventory[13], CLASP, "upgraded Clasp starts after two seconds")
    check(Trink.movementState.active[WATCH], true, "upgraded Watch qualifies after two seconds")
end

setup(2, 5)
move(7)
tick(4.75)
check(inventory[13], CLASP, "Clasp uses its shorter delay")
check(inventory[14], 901, "Watch still waiting for its own delay")
tick(.25)
check(inventory[14], WATCH, "Watch activates at its own threshold")

setup(5, 2)
move(7)
tick(3.5)
check(inventory[13], WATCH, "Watch can activate first")
check(inventory[14], 901, "Clasp still waiting")
move(0)
tick(.5)
move(7)
tick(4.75)
check(inventory[13], WATCH, "short stop keeps the active trinket")
check(inventory[14], 901, "short stop resets the other trinket's incomplete timer")
tick(.25)
check(inventory[14], CLASP, "Clasp qualifies after a fresh five seconds")

setup()
Trink.db.items = {}
bag[3] = INVERTED
check(Trink:AddItem(CLASP), true, "add Clasp")
check(Trink:AddItem(WATCH), true, "add Stopwatch")
check(Trink:AddItem(INVERTED), true, "add Inverted Stopwatch")
advance(.25)
local items = Trink:NormalizeItems(Trink.db.items)
check(items[1].environment, "movement", "Clasp suggests Movement")
check(items[2].environment, "off", "Stopwatch starts in Manual")
check(items[3].environment, "off", "Inverted Stopwatch starts in Manual")
check(items[1].movementDelay, 2, "new Clasp starts at two seconds")
check(items[2].movementDelay, 2, "Stopwatch keeps the two-second delay available for opt-in")
check(items[3].movementDelay, 2, "Inverted Stopwatch supports a per-item delay")
move(7)
tick(35)
check(Trink.movementState.watchDelay, nil, "Manual Stopwatch has no running timer")
check(inventory[13] == CLASP or inventory[14] == CLASP, true, "Clasp still equips by default")
check(inventory[13] == WATCH or inventory[14] == WATCH, false, "running never equips a Manual Stopwatch")
check(inventory[13] == INVERTED or inventory[14] == INVERTED, false, "Inverted Stopwatch also waits for opt-in")
move(0)
tick(3)
check(inventory[13], 900, "stopping restores the original first slot")
check(inventory[14], 901, "stopping restores the original second slot")

-- Choosing While running still allows the two trinkets to work together.
Trink.db.items[2].environment = "movement"
Trink:Evaluate()
local preview = Trink:PreviewRulePair(items[1])
check(preview[13].id, CLASP, "Clasp hover preview")
check(preview[14].id, WATCH, "Watch hover preview")
check(Trink:MovementDelay(nil), 2, "default delay")
check(Trink:MovementDelay(0), 1, "minimum delay")
check(Trink:MovementDelay(10), 10, "ten seconds remains selectable")
check(Trink:MovementDelay(11), 10, "maximum delay")
move(7)
tick(1.75)
check(inventory[13], 900, "short run leaves normal gear alone")
move(0)
tick(.25)
move(7)
tick(1.75)
check(inventory[13], 900, "brief stop before activation resets elapsed time")
tick(.25)
check(inventory[13], CLASP, "Clasp starts at two seconds")
check(Trink.movementState.active[WATCH], true, "Watch qualifies at two seconds")
tick(2)
check(inventory[14], WATCH, "Watch fills other slot")
move(0)
tick(.75)
check(inventory[13], CLASP, "hold during brief stop")
move(7)
tick(1)
check(inventory[14], WATCH, "resume during grace without rearming")
move(0)
tick(.75)
check(inventory[13], CLASP, "hold until a full second at rest")
tick(.25)
check(inventory[13], 900, "restore after one second at rest")
tick(2)
check(inventory[14], 901, "restore second baseline")

setup()
swimming = true
move(4.7)
tick(1.75)
check(inventory[13], 900, "default swim delay has not elapsed")
tick(.25)
check(inventory[13], CLASP, "Clasp starts at two seconds of swimming")
check(Trink.movementState.active[WATCH], false, "swimming still excludes the Watch")

-- No timer tick between choosing a live enemy and the first equip request.
setup(1)
Trink.db.defaults = { [13] = 900, [14] = 901 }
move(7)
tick(4)
selectTarget("friendly")
selectTarget("dead")
check(inventory[13], CLASP, "friendly and dead targets leave running gear alone")
check(inventory[14], WATCH, "dead target does not interrupt Stopwatch")
Trink:Schedule(1)
selectTarget("hostile")
check(inventory[13], 900, "start restoring immediately even with a pending timer")
check(inventory[14], WATCH, "second slot waits for confirmation")
fire("PLAYER_EQUIPMENT_CHANGED", 13)
check(inventory[14], 901, "second slot follows confirmation without an extra timer")
fire("PLAYER_EQUIPMENT_CHANGED", 14)
tick(3)
check(inventory[13], 900, "continued running cannot re-equip while targeting a living enemy")
check(inventory[14], 901, "Watch stays out while targeting an enemy")
target = "dead" -- same target, no target-change event
tick(1)
check(inventory[13], 900, "rearm delay starts when the selected target dies")
tick(.25)
check(inventory[13], CLASP, "running with a corpse selected qualifies")
tick(2)
check(inventory[14], WATCH, "Watch also returns with a corpse selected")
move(0)
tick(.25)
selectTarget("neutral")
check(inventory[13], 900, "living neutral target skips the stop grace")
tick(2)
move(7)
tick(2)
check(inventory[13], 900, "neutral target blocks Movement before a run starts")
selectTarget("friendly")
tick(.75)
check(inventory[13], 900, "new friendly target restarts the full delay")
tick(.25)
check(inventory[13], CLASP, "friendly target permits running")
tick(2)
target = "hostile"
fire("UNIT_FACTION", "target")
check(inventory[13], 900, "target turning hostile restores immediately")
tick(2)
selectTarget(nil)
tick(1)
check(inventory[13], CLASP, "clearing the target restarts Movement")

setup(1)
swimming = true
selectTarget("dead")
move(4.7)
tick(3)
check(inventory[13], CLASP, "swimming with a dead target")
move(0)
tick(.75)
check(inventory[13], CLASP, "brief swim stop")
tick(.25)
check(inventory[13], 900, "swim ends after one second at rest")
tick(1)
move(4.7)
tick(2)
selectTarget("hostile")
check(inventory[13], 900, "live target also interrupts a swim")

setup(1)
move(7)
tick(1)
local pending = Trink.pending
selectTarget("hostile")
check(Trink.pending, pending, "do not overlap a pending Movement equip")
fire("PLAYER_EQUIPMENT_CHANGED", 13)
check(inventory[13], 900, "restore as soon as the pending equip is confirmed")
tick(2)
check(inventory[14], 901, "cancel the second Movement equip")

setup(1)
move(7)
tick(4)
combat = true
fire("PLAYER_REGEN_DISABLED")
selectTarget("hostile")
tick(1)
check(inventory[13], CLASP, "combat lockdown prevents target-based swaps")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(3)
check(inventory[13], 900, "restore after combat with a living target")
check(inventory[14], 901, "no re-equip after combat with the target still selected")

setup(1)
move(7)
tick(4)
fire("LOOT_READY")
selectTarget("hostile")
tick(1)
check(inventory[13], CLASP, "targeting must not interrupt looting")
fire("LOOT_CLOSED")
check(inventory[13], 900, "restore when looting ends")
combat = true
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_EQUIPMENT_CHANGED", 13)
check(inventory[14], WATCH, "combat between slot confirmations blocks the second swap")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(2)
check(inventory[14], 901, "finish the interrupted restore after combat")

setup(30, 11)
check(TrinkDB.items[1].movementDelay, 10, "cap the former maximum on load")
check(TrinkDB.items[2].movementDelay, 10, "cap saved Watch delays above ten seconds")
swimming = true
move(4.7)
tick(9.75)
check(inventory[13], 900, "honour longer swimming delay")
tick(.25)
check(inventory[13], CLASP, "swimming qualifies at ten seconds")
tick(2)
check(inventory[14], 901, "swimming never selects Watch")
swimming, speed = false, 7
tick(10)
check(inventory[13], CLASP, "continuous transition to land keeps Clasp")
check(inventory[14], 901, "Watch needs a full run on land")
tick(2)
check(inventory[14], WATCH, "long enough on land")
submerged, speed = true, 4
tick(2)
check(inventory[14], 901, "submerging drops Watch immediately")
check(inventory[13], CLASP, "Clasp remains underwater")

setup(1)
cooldown = { start = now, duration = 8, enabled = true }
move(7)
tick(4)
check(inventory[13], CLASP, "Watch cooldown does not suppress Clasp")
check(inventory[14], 901, "Watch in bag on cooldown")
tick(4)
check(inventory[14], WATCH, "equip when ready without another event")
cooldown = { start = now, duration = 30, enabled = 1 }
tick(3)
check(inventory[14], WATCH, "initial equip lock does not bounce Watch")
cooldown = { start = now, duration = 360, enabled = true }
tick(9.75)
check(inventory[14], WATCH, "hold through boost")
tick(2.25)
check(inventory[14], 901, "restore slot for remaining cooldown")
check(inventory[13], CLASP, "Clasp stays equipped while running")

-- Each optional stopwatch rule has its own threshold, cooldown and boost.
do
    setup()
    bag = { WATCH, INVERTED }
    local nifty = row(WATCH, "movement", "fixed", 13)
    local inverted = row(INVERTED, "movement", "fixed", 14)
    nifty.movementDelay, inverted.movementDelay = 5, 2
    Trink.db.items = { nifty, inverted }
    Trink:Evaluate()
    move(7)
    tick(1.75)
    check(inventory[14], 901, "Inverted Stopwatch waits for its own threshold")
    tick(.25)
    check(inventory[14], INVERTED, "Inverted Stopwatch qualifies at two seconds")
    tick(2.75)
    check(inventory[13], 900, "Nifty Stopwatch still waits for five seconds")
    tick(.25)
    check(inventory[13], WATCH, "Nifty Stopwatch qualifies separately")
    tick(2)
    cooldown = { start = now, duration = 360, enabled = true }
    invertedCooldown = { start = now, duration = 360, enabled = true }
    tick(9.75)
    check(inventory[13], WATCH, "Nifty Stopwatch remains during its ten-second boost")
    tick(.25)
    check(inventory[13], 900, "Nifty Stopwatch leaves at ten seconds")
    tick(1.75)
    check(inventory[14], INVERTED, "Inverted Stopwatch keeps its full twelve-second boost")
    tick(.25)
    check(inventory[14], 901, "Inverted Stopwatch leaves at twelve seconds")
    invertedCooldown.duration = 0
    tick(3)
    check(inventory[14], INVERTED, "Inverted Stopwatch can return while Nifty is cooling down")
    check(inventory[13], 900, "Nifty Stopwatch stays in the bag on cooldown")
    swimming, speed = true, 4.72
    tick(3)
    check(inventory[14], 901, "Inverted Stopwatch only applies on land")
end

-- Backpedalling with Inverted Stopwatch can exceed the usual speed filter.
do
    setup()
    local previous, aura = C_UnitAuras.GetPlayerAuraBySpellID, { spellId = 1309283 }
    C_UnitAuras.GetPlayerAuraBySpellID = function(id)
        if id == 1309283 then return aura end
    end
    speed = 13.5
    check(Trink:TravelSpeed(), nil, "an aura alone cannot bypass the transport filter")
    inventory[13] = INVERTED
    local current, run = Trink:TravelSpeed()
    check(current, 193, "show actual boosted backpedal speed")
    check(run, 100, "normal forward speed stays at 100 percent")
    inventory[13], inventory[14] = 900, INVERTED
    check(Trink:TravelSpeed(), 193, "the boost also works from slot 2")
    taxi = true
    check(Trink:TravelSpeed(), nil, "hide flight path speed even with the boost")
    taxi, vehicle = false, true
    check(Trink:TravelSpeed(), nil, "hide vehicle speed even with the boost")
    vehicle, aura = false, "secret"
    check(Trink:TravelSpeed(), nil, "a hidden aura cannot authorise abnormal speed")
    aura = nil
    check(Trink:TravelSpeed(), nil, "an equipped Inverted Stopwatch alone does not bypass the filter")
    C_UnitAuras.GetPlayerAuraBySpellID = previous
end

-- A hunter can use the watch in combat, then Feign Death to drop combat.
setup(5)
move(7)
tick(4.75)
check(inventory[13], 900, "honour an explicit five-second rule delay")
tick(.25)
check(inventory[13], CLASP, "saved five-second delay activates at five seconds")
tick(2)
combat, fighting = true, true
fire("PLAYER_REGEN_DISABLED")
cooldown = { start = now, duration = 360, enabled = true }
feign = true
move(0)
tick(.25)
check(inventory[14], WATCH, "no swap while combat is locked")
combat = false
fire("PLAYER_REGEN_ENABLED")
check(inventory[13], CLASP, "failed or resisted Feign Death cannot bypass combat")
fighting = false
fire("UNIT_AURA")
check(inventory[13], 900, "confirmed Feign Death skips stop grace")
tick(2)
check(inventory[14], 901, "Feign Death restores both slots even with dead flag")
feign = false
move(7)
tick(4.75)
check(inventory[13], 900, "restart timer after combat")
tick(2)
check(inventory[13], CLASP, "resume movement after combat")
check(inventory[14], 901, "used watch stays out during cooldown")
ghost, feign = true, true
check(Trink:PlayerUnavailable(), true, "ghost remains protected")
ghost, feign, dead = false, false, true
check(Trink:PlayerUnavailable(), true, "actual death stays protected")

setup(1)
move(7)
tick(4)
combat = true
fire("PLAYER_REGEN_DISABLED")
feign, combat = true, false
fire("PLAYER_REGEN_ENABLED")
check(inventory[13], 900, "instant restore on successful Feign Death, even with stale speed")
tick(3)
check(inventory[14], 901, "no further movement swaps while feigning")

setup(1)
move(2.5)
tick(4)
check(inventory[13], 900, "walking")
mounted = true
move(7)
tick(4)
check(inventory[13], 900, "mount")
mounted, taxi = false, true
tick(4)
check(inventory[13], 900, "taxi")
taxi, vehicle = false, true
tick(4)
check(inventory[13], 900, "vehicle")
vehicle, zone = false, "Deeprun Tram"
speed = 0
tick(4)
check(inventory[13], 900, "stationary passenger in Deeprun Tram")
local oldMoving = IsPlayerMoving
IsPlayerMoving = function() return false end
move(7)
tick(3)
check(inventory[13], 900, "transport motion without player movement must not start the timer")
IsPlayerMoving = function() return true end
move(7)
tick(.75)
check(inventory[13], 900, "passenger time does not count toward the configured delay")
tick(.25)
check(inventory[13], CLASP, "running along the Deeprun Tram platform activates the Clasp")
tick(2)
check(inventory[14], WATCH, "running in the tram area activates the Stopwatch")
IsPlayerMoving = function() return false end
fire("PLAYER_STOPPED_MOVING")
tick(1)
check(inventory[13], 900, "standing on a moving tram restores after normal stop grace")
tick(2)
check(inventory[14], 901, "standing on a moving tram restores the second slot")
IsPlayerMoving = oldMoving
zone, subzone, instanceName = "Stormwind City", "Deeprun Tram", "Deeprun Tram"
move(7)
tick(3)
check(inventory[13], CLASP, "tram subzone or instance name alone must not block a run")
speed = 25
tick(3)
check(inventory[13], 900, "abnormal tram speed is not a run")
check(inventory[14], 901, "transport speed removes the Watch")
subzone, instanceName = "", ""
zone, speed = "Elwynn Forest", 25
tick(4)
check(inventory[13], 900, "transport above normal speed")
speed = 7
fire("LOOT_READY")
tick(4)
check(inventory[13], 900, "loot remains open")
casting = "Gathering"
fire("LOOT_CLOSED")
tick(2)
check(inventory[13], 900, "casting")
casting = nil
tick(4)
check(inventory[13], CLASP, "resume when safe")

-- A held run across the tram portal need not fire PLAYER_STARTED_MOVING again.
-- Count requests as well as checking the final item to catch a restore/re-equip.
do
    local city, tram, normal = "Stormwind City", "Deeprun Tram", 20534
    local originalMoving, originalEquip = IsPlayerMoving, C_Item.EquipItemByName
    local moving, requests
    IsPlayerMoving = function() return moving end
    C_Item.EquipItemByName = function(id, slot)
        requests = requests + 1
        return originalEquip(id, slot)
    end
    local function startRun(from)
        moving, requests = false, 0
        setup(2)
        zone, inventory[14], bag = from, normal, { CLASP }
        Trink.db.items = { row(CLASP, "movement", "fixed", 14) }
        Trink.db.defaults[14] = normal
        Trink:Evaluate()
        moving = true
        move(7)
    end
    local function cross(to, reportedMoving, firstSpeed)
        fire("PLAYER_LEAVING_WORLD")
        moving, speed = false, 0
        fire("PLAYER_STOPPED_MOVING")
        tick(5)
        Trink:Evaluate()
        zone, moving, speed = to, reportedMoving, firstSpeed
        frames[1].OnEvent(frames[1], "PLAYER_ENTERING_WORLD", false, false)
        fire("ZONE_CHANGED_NEW_AREA")
        tick(.25)
        speed = 7
    end

    for _, route in ipairs({ { city, tram }, { tram, city } }) do
        startRun(route[1])
        tick(4)
        check(inventory[14], CLASP, "Clasp equipped before leaving " .. route[1])
        cross(route[2], true, 7)
        tick(4)
        check(requests, 1, "no unnecessary swaps on arrival in " .. route[2])

        startRun(route[1])
        tick(4)
        cross(route[2], false, 7)
        tick(4)
        check(requests, 1, "stale flag alone must not interrupt a run into " .. route[2])

        startRun(route[1])
        tick(4)
        cross(route[2], false, 0) -- first sample is zero, then only speed recovers
        tick(5)
        check(inventory[14], CLASP, "continued running with a stale flag in " .. route[2])
        check(requests, 1, "brief loading interruption must not swap out the Clasp")
        if route[2] == tram then
            fire("PLAYER_STOPPED_MOVING") -- tram can still report positive speed
            tick(.75)
            check(inventory[14], CLASP, "real stop still gets the usual grace")
            tick(.25)
            check(inventory[14], normal, "a stop ends continuous running after a crossing")
            tick(4)
            check(requests, 2, "passenger motion cannot restart the Clasp")
        else
            selectTarget("hostile")
            check(inventory[14], normal, "enemy immediately ends a run after leaving the tram")
            tick(2)
            selectTarget(nil)
            tick(1.75)
            check(inventory[14], normal, "clear target starts a fresh delay")
            tick(2)
            check(inventory[14], CLASP, "still running after clearing a target with a stale flag")
        end
    end

    startRun(city)
    tick(.75)
    cross(tram, true, 7)
    tick(.5)
    check(requests, 0, "loading time must not finish an incomplete Movement delay")
    tick(4)
    check(inventory[14], CLASP, "an incomplete run can qualify without a new start event")
    startRun(city)
    tick(.75)
    cross(tram, false, 0)
    tick(4)
    check(inventory[14], CLASP, "a brief zero before the delay expires must not stall the run")

    startRun(city)
    tick(4)
    cross(tram, false, "secret")
    tick(3)
    check(requests, 1, "a single unavailable speed sample is not a stop")
    speed = 0
    tick(2)
    speed = 7
    tick(4)
    check(inventory[14], normal, "a prolonged stop clears the run even without a stop event")

    startRun(city)
    tick(4)
    cross(tram, false, 7)
    vehicle = true
    tick(2)
    vehicle = false
    tick(3)
    check(inventory[14], normal, "boarding a vehicle clears the run")
    for _, login in ipairs({ true, false }) do
        startRun(city)
        tick(4)
        moving = false
        frames[1].OnEvent(frames[1], "PLAYER_ENTERING_WORLD", login, not login)
        tick(4)
        check(inventory[14], normal, "login and reload cannot inherit a stale run")
    end
    IsPlayerMoving, C_Item.EquipItemByName = originalMoving, originalEquip
end

setup(1)
Trink.db.items[2].enabled = false
Trink.db.items[1].extraPlaces = { { category = "zone", name = "Tanaris" } }
move(7)
tick(3)
check(inventory[13], 900, "location limit applies while running")
zone = "Tanaris"
Trink:Evaluate()
tick(2)
check(inventory[13], CLASP, "movement within matching location")
move(0)
tick(4)
check(inventory[13], 900, "a place alone cannot activate Movement")
Trink.db.items[1].enabled = false
Trink:Evaluate()
reads = 0
move(7)
tick(5)
check(reads, 0, "no movement scans for disabled rules")

setup(1)
bag[3] = 300
instanceType, instanceName = "pvp", "Warsong Gulch"
local bg = row(300, "instance")
bg.instanceName = instanceName
Trink.db.items[3] = bg
Trink:Evaluate()
move(7)
tick(4)
check(inventory[13], 300, "exact battleground loadout still wins")
check(inventory[14], 901, "no Movement trinket in remaining BG slot")
selectTarget("hostile")
check(inventory[13], 300, "target changes respect the battleground loadout")

setup(1)
bag[3] = 270226
Trink.db.items[3] = row(270226, "forest", "fixed", 13)
Trink:Evaluate()
tick(2)
move(7)
tick(4)
check(inventory[13], CLASP, "Movement wins over biome")
move(0)
tick(4)
check(inventory[13], 270226, "resume biome when stopped")
check(inventory[14], 901, "restore other slot after running")
move(7)
tick(4)
selectTarget("hostile")
check(inventory[13], 270226, "targeting restores the applicable Forest rule")
tick(2)
check(inventory[14], 901, "targeting restores the other baseline alongside a biome")

-- Mounted is configurable per row. Movement rules can coexist without activating
-- on the mount, and targeting must not change the physical mounted state.
setup()
mounted = true
bag = { 11122, 274648, 270226, CLASP, WATCH }
local carrot = row(11122, "mounted", "fixed", 13)
carrot.unequipOnTarget = true
local rose = row(274648, "mounted", "fixed", 14)
rose.unequipOnTarget = false
Trink.db.items = { carrot, rose, row(270226, "forest"), row(CLASP, "movement"), row(WATCH, "movement") }
Trink:Evaluate()
tick(3)
check(inventory[13], 11122, "Carrot active with no target")
check(inventory[14], 274648, "second Mounted rule active")
fire("LOOT_READY")
selectTarget("hostile")
tick(1)
check(inventory[13], 11122, "target change waits for loot to close")
fire("LOOT_CLOSED")
tick(2)
check(inventory[13], 270226, "restore the applicable biome while still mounted")
check(inventory[14], 274648, "unchecked Mounted rule stays active")
check(Trink:ReadEnvironment().mounted, true, "targeting must not simulate a dismount")
check(Trink:ReadEnvironment().movement, nil, "targeting cannot activate foot travel")
selectTarget(nil)
tick(2)
check(inventory[13], 11122, "clearing a target re-equips Carrot without dismounting")
selectTarget("neutral")
tick(2)
mounted = false
selectTarget(nil)
tick(3)
check(inventory[13], 270226, "clearing a target after dismount keeps normal rules")
check(inventory[14], 901, "dismount restores the other baseline")

-- The Rose must respond independently of Carrot. Being configured is not
-- enough to pause riding gear when the Rose is missing, blocked or a backup.
setup()
mounted, zone = true, "Tanaris"
bag = { 274648, 11122, 321 }
rose = row(274648, "desert", "fixed", 14)
rose.mountedOnly, rose.unequipOnTarget = true, true
Trink.db.items = { rose }
Trink:Evaluate()
tick(2)
check(inventory[14], 274648, "Rose works without a literal Mounted rule")
selectTarget("hostile")
check(inventory[14], 901, "Rose restores its previous slot immediately")
tick(2)
check(Trink.movementState.pauseGear, true, "winning Rose pauses shared gear")
local originalItemID = C_Container.GetContainerItemID
C_Container.GetContainerItemID = function() error("unexpected bag scan on travel ticker") end
for i = 1, 8 do tickers[1]() end
C_Container.GetContainerItemID = originalItemID
local primary = row(321, "zone", "fixed", 14)
primary.zoneName = zone
Trink.db.items[2] = primary
Trink:Evaluate()
tick(2)
check(inventory[14], 321, "exact zone beats mounted Rose")
check(Trink.movementState.pauseGear, false, "a backup cannot pause shared gear")
Trink.db.items[2] = nil
rose.extraPlaces = { { category = "zone", name = zone, negative = true } }
Trink:Evaluate()
tick(2)
check(Trink.movementState.pauseGear, false, "excluded Rose cannot pause shared gear")
rose.extraPlaces = nil
local _, key = Trink:ReadEnvironment()
Trink.db.suspend[14] = key
Trink:Evaluate()
check(Trink.movementState.pauseGear, false, "manual slot override prevents a gear pause")
Trink.db.suspend[14] = nil
bag = { 11122 }
Trink:Evaluate()
check(Trink.movementState.pauseGear, false, "missing Rose cannot pause shared gear")
rose.enabled = false
Trink:Evaluate()
check(Trink.movementState, nil, "disabled Rose alone needs no travel polling")

-- A desert instance is covered without adding it. A place limit still
-- requires the biome and mounting, even when it would win exact priority.
setup()
mounted, zone, instanceType, instanceName = true, "", "party", "Zul'Farrak"
bag = { 274648, 11122 }
rose = row(274648, "desert", "fixed", 14)
rose.mountedOnly = true
carrot = row(11122, "mounted", "fixed", 13)
Trink.db.items = { rose, carrot }
check(Trink:CurrentRulePlan()[14], rose, "desert dungeon qualifies automatically")
instanceType, instanceName = "raid", "Ruins of Ahn'Qiraj"
check(Trink:CurrentRulePlan()[14], rose, "desert raid qualifies automatically")
rose.extraPlaces = { { category = "dungeon", name = "Zul'Farrak" } }
check(Trink:CurrentRulePlan()[14], nil, "location limit narrows the desert rule")
instanceType, instanceName = "party", "Zul'Farrak"
check(Trink:CurrentRulePlan()[14], rose, "mounted in the limited dungeon")
check(Trink:PreviewRulePair(rose)[14].id, rose.id, "limited Rose keeps its hover preview")
mounted = false
check(Trink:CurrentRulePlan()[14], nil, "exact dungeon cannot bypass the mount requirement")
mounted, instanceName = true, "Stratholme"
rose.extraPlaces[1].name = instanceName
check(Trink:CurrentRulePlan()[14], nil, "an exact non-desert dungeon cannot bypass the biome")
instanceType, instanceName = "pvp", "Warsong Gulch"
carrot.extraPlaces = { { category = "battleground", name = instanceName } }
check(Trink:CurrentRulePlan()[13], carrot, "Carrot can be limited to one battleground")
mounted = false
check(Trink:CurrentRulePlan()[13], nil, "battleground cannot bypass the mount requirement")
mounted, instanceType, instanceName, zone = true, "none", "", "Tanaris"
check(Trink:CurrentRulePlan()[13], nil, "a limited Carrot stays out elsewhere")
