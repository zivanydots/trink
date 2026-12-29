-- Uses the planner suite's simulated clock and the addon's actual speed ticker.
local CLASP, WATCH = 260308, 2820
local speed, vehicle, dead, ghost, feign, fighting, casting, cooldown, reads
function GetUnitSpeed(unit)
    assert(unit == "player")
    reads = reads + 1
    return speed, 7, 0, 4.72
end
function UnitInVehicle() return vehicle end
function UnitIsDeadOrGhost() return dead or ghost or feign end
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
local function fire(event)
    frames[1].OnEvent(frames[1], event, event == "ADDON_LOADED" and "Trink" or "player")
    advance(0)
end
local function setup(delay)
    reset()
    vehicle, dead, ghost, feign, fighting, casting = false, false, false, false, false, nil
    speed, reads, cooldown = 0, 0, { start = 0, duration = 0, enabled = true }
    bag, tickers = { CLASP, WATCH }, {}
    TrinkDB = { movementDelay = delay, items = { row(CLASP, "movement"), row(WATCH, "movement") } }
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

setup()
Trink.db.items = {}
check(Trink:AddItem(CLASP), true, "add Clasp")
check(Trink:AddItem(WATCH), true, "add Stopwatch")
advance(.25)
local items = Trink:NormalizeItems(Trink.db.items)
check(items[1].environment, "movement", "Clasp suggests Movement")
check(items[2].environment, "movement", "Watch suggests Movement")
local preview = Trink:PreviewRulePair(items[1])
check(preview[13].id, CLASP, "Clasp hover preview")
check(preview[14].id, WATCH, "Watch hover preview")
check(Trink:MovementDelay(nil), 5, "default delay")
check(Trink:MovementDelay(0), 1, "minimum delay")
check(Trink:MovementDelay(31), 30, "maximum delay")
move(7)
tick(4.75)
check(inventory[13], 900, "short run leaves normal gear alone")
move(0)
tick(.25)
move(7)
tick(4.75)
check(inventory[13], 900, "brief stop before activation resets elapsed time")
tick(.25)
check(inventory[13], CLASP, "Clasp starts at five seconds")
tick(2)
check(inventory[14], WATCH, "Watch fills other slot")
move(0)
tick(1.25)
check(inventory[13], CLASP, "hold during brief stop")
move(7)
tick(1)
check(inventory[14], WATCH, "resume during grace without rearming")
move(0)
tick(1.5)
check(inventory[13], 900, "restore after 1.5 seconds at rest")
tick(2)
check(inventory[14], 901, "restore second baseline")

setup(10)
swimming = true
move(4.7)
tick(9.75)
check(inventory[13], 900, "honour longer swimming delay")
tick(2.25)
check(inventory[13], CLASP, "swimming qualifies")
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
setup()
move(7)
tick(7)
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
tick(4)
check(inventory[13], 900, "tram")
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
