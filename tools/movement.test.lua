-- Uses the planner suite's simulated clock and the addon's actual speed ticker.
local CLASP, WATCH = 260308, 2820
local speed, vehicle, dead, ghost, feign, fighting, casting, cooldown, reads
local target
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
    assert(id == WATCH)
    return cooldown.start, cooldown.duration, cooldown.enabled
end
function GetInventoryItemCooldown(_, slot)
    assert(inventory[slot] == WATCH)
    return C_Item.GetItemCooldown(WATCH)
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
check(Trink:AddItem(CLASP), true, "add Clasp")
check(Trink:AddItem(WATCH), true, "add Stopwatch")
advance(.25)
local items = Trink:NormalizeItems(Trink.db.items)
check(items[1].environment, "movement", "Clasp suggests Movement")
check(items[2].environment, "movement", "Watch suggests Movement")
check(items[1].movementDelay, 2, "new Clasp starts at two seconds")
check(items[2].movementDelay, 2, "new Watch starts at two seconds")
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
