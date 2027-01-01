-- Run against the live Core, Movement and MountedGear handlers loaded by the
-- riding gear suite. Count every trinket request, including transient ones.
local core, equip = gearFrame, C_Item.EquipItemByName
local speed, swimming, casting, trinketSwaps, class
local function item(id, enchant, bound)
    return { id = id, link = "item:" .. id .. ":" .. (enchant or 0), bound = bound ~= false }
end
local fast, minor, spry = item(5001, 8737), item(5001, 911), item(18411)
local belt, cloak, clasp = item(7052), item(273084), item(260308)
local waist, back, second = item(6002), item(6003), item(901)
local leftRing, rightRing = item(6004), item(6005)
local nightskulker, predaceous, seal, clutch, roamer = item(273820), item(287043), item(6321), item(6693), item(285089)
local rings = {}
for _, ring in ipairs({ leftRing, rightRing, nightskulker, predaceous, seal, clutch, roamer }) do
    rings[ring.id] = true
end
ordinaryBoots.bound, ordinaryGloves.bound = true, true
spurredBoots.bound, ridingGloves.bound = true, true

local instant = C_Item.GetItemInfoInstant
function C_Item.GetItemInfoInstant(id)
    local extra = Trink.TRAVEL_ITEMS[id]
    if extra then
        local location = ({ [1] = "HEAD", [2] = "NECK", [5] = "CHEST", [7] = "LEGS", [8] = "FEET",
            [10] = "HAND", [12] = "FINGER", [15] = "CLOAK", [16] = id == 284101 and "WEAPON" or "2HWEAPON" })[extra.slot]
        return id, "Armor", "Cloth", "INVTYPE_" .. location, nil, 4, extra.armor or 1
    end
    if rings[id] then return id, "Armor", "Miscellaneous", "INVTYPE_FINGER", nil, 4, 0 end
    if id == spry.id then return id, "Armor", "Leather", "INVTYPE_FEET", nil, 4, 2 end
    if id == belt.id then return id, "Armor", "Cloth", "INVTYPE_WAIST", nil, 4, 1 end
    if id == cloak.id then return id, "Armor", "Cloth", "INVTYPE_CLOAK", nil, 4, 1 end
    if id == fast.id then return id, "Armor", "Cloth", "INVTYPE_FEET", nil, 4, 1 end
    return instant(id)
end
function C_Item.EquipItemByName(id, slot)
    trinketSwaps = trinketSwaps + 1
    return equip(id, slot)
end
function UnitClass() return class, class end
function UnitLevel() return 60 end
function GetUnitSpeed() return speed, 7, 0, 4.72 end
function IsSwimming() return swimming end
function UnitCastingInfo() return casting end

local function fire(event, ...)
    for _, frame in ipairs({ core, ridingFrame }) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
    advance(0)
end
local function tick(seconds)
    for i = 1, seconds * 4 do
        advance(.25)
        travelTick()
        if i % 4 == 0 then ticker() end
    end
end
local function setup(contents, options, first)
    assert(not Trink.pending and not Trink.ridingGearPending and not cursor, "previous swap unconfirmed")
    timers, swaps, bags, trinketSwaps = {}, {}, contents, 0
    speed, swimming, mounted, target, casting = 0, false, false, nil, nil
    class, zone = "WARLOCK", "Elwynn Forest"
    equipment = { [6] = waist, [8] = ordinaryBoots, [10] = ordinaryGloves,
        [11] = leftRing, [12] = rightRing, [15] = back }
    TrinkDB = options
    if options.items or first then
        equipment[13], equipment[14] = first or otherTrinket, second
        TrinkDB.defaults = { [13] = equipment[13].id, [14] = second.id }
    end
    Trink.scheduled, Trink.waterHeld, Trink.waterExitToken, Trink.swapReport = nil, nil, nil, nil
    core.scripts.OnEvent(core, "ADDON_LOADED", "Trink")
    ridingFrame.scripts.OnEvent(ridingFrame, "ADDON_LOADED", "Trink")
    fire("BAG_UPDATE_DELAYED")
    tick(1)
end
local function move(rate, inWater)
    speed, swimming = rate, inWater or false
    fire(rate == 0 and "PLAYER_STOPPED_MOVING" or "PLAYER_STARTED_MOVING")
end
local function withClasp()
    return { travelRun = true, travelSwim = true, items = {
        { id = clasp.id, enabled = true, environment = "movement", slot = 14, slotMode = "fixed" }
    } }
end

-- Equal IDs with different enchants are distinct candidates. Never bind the
-- tradeable copy, even if its hyperlink is identical to the bound one.
local tradeable = item(5001, 8737, false)
setup({ tradeable, minor, fast, belt, cloak, spurredBoots, ridingGloves }, { travelRun = true })
local status = Trink:TravelGearStatus()
assert(status.run.bonus == 8 and status.run.bagSlot == 3 and status.run.link == fast.link)
assert(status.minor and status.minor.link == minor.link and status.minor.bonus == 4
    and not status.minor.unbound and not status.minor.pending and status.speed.bagSlot == 3,
    "show bound Minor Speed boots even when the faster bound pair wins")
assert(status.swim.id == belt.id and status.swim.bonus == 15 and status.cloak.id == cloak.id)
assert(status.boots.link == spurredBoots.link and status.gloves.link == ridingGloves.link)
assert(status.belt.id == belt.id and status.ridingSkill.link == ridingGloves.link and not status.showLeather)
move(7)
tick(1.75)
assert(#swaps == 0, "wait for the default two-second travel delay")
tick(.25)
assert(equipment[8] == fast and bags[1] == tradeable and trinketSwaps == 0,
    "speed boots work on a character with empty trinket slots and no rules")
tick(1)
move(0)
tick(.75)
assert(equipment[8] == fast, "allow a brief pause")
tick(1.25)
assert(equipment[8] == ordinaryBoots and #swaps == 2, "restore the original pair one second after stopping")

-- Both never-binding boots and a tradeable BoE can report isBound = false.
-- GetItemInfo supplies bindType at position 14 once the item data is ready.
do
    local getInfo, bindType = C_Item.GetItemInfo, nil
    local boots = item(5001, 911, false)
    boots.link = "|cffffffff|Hitem:5001:911:::::::60:::::::::|h[Soft Boots]|h|r"
    function C_Item.GetItemInfo(value)
        if value ~= boots.id and value ~= boots.link then return end
        if bindType == nil then return end
        return "Soft Boots", boots.link, 1, 12, 7, "Armor", "Cloth", 1,
            "INVTYPE_FEET", 132539, 10, 4, 1, bindType
    end
    setup({ boots }, { travelRun = true })
    status = Trink:TravelGearStatus()
    assert(status.minor and status.minor.pending and not status.run,
        "show Minor Speed as pending until WoW supplies the binding type")
    move(7)
    tick(3)
    assert(#swaps == 0, "unknown binding data must never trigger a gear swap")
    bindType = 0
    fire("GET_ITEM_INFO_RECEIVED", boots.id, true)
    status = Trink:TravelGearStatus()
    assert(status.run and status.run.link == boots.link and status.minor.bonus == 4
        and not status.minor.unbound and not status.minor.pending,
        "an item-data event must discover never-binding Minor Speed boots without a bag change")
    tick(2)
    assert(equipment[8] == boots and bags[1] == ordinaryBoots and #swaps == 1,
        "equip safe never-binding boots during an active run")
    move(0)
    tick(2)
    assert(equipment[8] == ordinaryBoots and bags[1] == boots and #swaps == 2,
        "restore the original pair after using never-binding Minor Speed boots")

    -- A never-binding original must also be restorable without an item GUID.
    setup({ spry }, { travelRun = true })
    class, equipment[8] = "ROGUE", boots
    fire("PLAYER_EQUIPMENT_CHANGED", 8)
    move(7)
    tick(3)
    assert(equipment[8] == spry and bags[1] == boots)
    move(0)
    tick(2)
    assert(equipment[8] == boots and bags[1] == spry and #swaps == 2,
        "restore never-binding originals by hyperlink when no GUID is available")

    bindType = 2
    setup({ boots }, { travelRun = true })
    status = Trink:TravelGearStatus()
    assert(status.minor and status.minor.unbound and not status.minor.pending and not status.run,
        "show tradeable BoE boots as unbound without selecting them for use")
    move(7)
    tick(4)
    assert(#swaps == 0 and bags[1] == boots, "never bind tradeable Minor Speed boots automatically")
    C_Item.GetItemInfo = getInfo
end

do
    local instantInfo, loadInfo = C_Item.GetItemInfoInstant, C_Item.RequestLoadItemDataByID
    local requested
    function C_Item.GetItemInfoInstant(id)
        if id ~= minor.id then return instantInfo(id) end
    end
    function C_Item.RequestLoadItemDataByID(id) requested = id end
    setup({ minor }, { travelRun = true })
    status = Trink:TravelGearStatus()
    assert(requested == minor.id and status.waiting[minor.id] and not status.run,
        "request missing boot slot information before using an enchanted item")
    C_Item.GetItemInfoInstant, C_Item.RequestLoadItemDataByID = instantInfo, loadInfo
    fire("GET_ITEM_INFO_RECEIVED", minor.id, true)
    assert(Trink:FootGearStatus().run.link == minor.link, "retry once the boot slot is known")
end

setup({ spry, tradeable, item(7052, 0, false), item(273084, 0, false) }, { travelRun = true })
status = Trink:TravelGearStatus()
assert(not status.run and not status.swim and not status.spry
    and (status.cloak.unbound or status.cloak.pending), "skip unbound gear and leather on cloth wearers")
class = "ROGUE"
fire("BAG_UPDATE_DELAYED")
status = Trink:TravelGearStatus()
assert(status.showLeather and status.spry.id == spry.id
    and status.run.id == spry.id and status.swim.id == spry.id and status.swim.bonus == 8,
    "Spry Boots can cover land and water on a leather wearer")
do
    local settings = { travelRun = true, travelSwim = true, travelMount = true }
    local preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.run == "spry" and preview.swim == "spry" and preview.mounted.total == 0
        and not preview.desert, "exclude pending and unbound gear from available bonuses")
    local rose = item(274648)
    setup({ clasp, rose, minor, spurredBoots, ridingGloves }, {}, carrot)
    local count = C_Item.GetItemCount
    function C_Item.GetItemCount(id, includeBank)
        assert(not includeBank, "only compare trinkets the player carries")
        for _, entry in ipairs(bags) do if entry.id == id then return 1 end end
        return 0
    end
    status = Trink:TravelGearStatus()
    C_Item.GetItemCount = count
    assert(status.carrot.equipped and not status.rose.equipped and not status.clasp.equipped)
    preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.run == "minor" and not preview.swim and preview.inactive.clasp == "unconfigured"
        and preview.desert.total == 9, "inactive trinkets should not displace the selected gear")
    Trink.db.items = { { id = clasp.id, enabled = true, environment = "off" },
        { id = rose.id, enabled = false, environment = "desert" } }
    preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.inactive.clasp == "manual" and preview.inactive.rose == "disabled")
    Trink.db.items[1].environment, Trink.db.items[2].enabled = "movement", true
    preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.run == "clasp" and preview.swim == "clasp"
        and preview.mounted.total == 9 and preview.desert.total == 16)
    assert(#swaps == 0 and trinketSwaps == 0, "the preview never initiates swaps")

    local gloves = item(287010)
    setup({ spurredBoots, rose, gloves }, {})
    class = "ROGUE"
    Trink.db.defaults[13] = rose.id
    status = Trink:TravelGearStatus()
    preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.mounted.total == 5 and preview.mounted.outrider == 5 and not preview.mounted.boots
        and preview.desert.total == 11 and preview.desert.boots == 4 and not preview.desert.outrider,
        "recalculate the desert combination instead of adding Rose to Outrider's Gloves")
    settings.travelMount = false
    preview = Trink:TravelBonusPreview(status, settings)
    assert(preview.mounted.total == 0 and preview.desert.total == 7,
        "gear switches do not change the trinket bonuses")
    settings.travelMount = true
    setup({ spurredBoots, item(287010, 930), rose }, {})
    class = "ROGUE"
    Trink.db.defaults[13] = rose.id
    preview = Trink:TravelBonusPreview(Trink:TravelGearStatus(), settings)
    assert(preview.mounted.total == 6 and preview.desert.total == 13 and preview.mounted.ridingSkill == 2,
        "enchanted Outrider's Gloves never count the built-in bonus twice")
    setup({ fast, ridingGloves, carrot }, {})
    class, equipment[8], equipment[10] = "ROGUE", spry, item(287010, 930)
    fire("PLAYER_EQUIPMENT_CHANGED", 8)
    status = Trink:TravelGearStatus()
    assert(status.ridingSkill.equipped and Trink:TravelBonusPreview(status, settings).run == "spry",
        "prefer equally fast items already equipped")
    preview = Trink:TravelBonusPreview(status, {})
    assert(preview.run == "spry" and preview.swim == "spry" and preview.mounted.total == 5,
        "worn gear contributes even with gear swaps off")
end

setup({ fast, belt, cloak, spurredBoots, ridingGloves }, {
    travelRun = true, travelSwim = true, travelMount = true, travelDelay = 3,
})
move(7)
tick(2.75)
assert(#swaps == 0, "honour custom gear delay")
tick(1.25)
assert(equipment[8] == fast)
mounted = true
fire("UNIT_AURA", "player")
tick(3)
assert(equipment[8] == spurredBoots and equipment[10] == ridingGloves and #swaps == 3,
    "switch directly from speed boots to spurs without a riding trinket")
target = "neutral"
fire("PLAYER_TARGET_CHANGED")
tick(3)
assert(equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves,
    "restore the pre-run pair when preparing to fight on a mount")
target = nil
fire("PLAYER_TARGET_CHANGED")
tick(3)
assert(equipment[8] == spurredBoots and equipment[10] == ridingGloves)
mounted, speed = false, 0
fire("UNIT_AURA", "player")
tick(3)
assert(equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves)

local outriders = item(287010)
setup({ spurredBoots, outriders }, { travelMount = true })
class, mounted = "ROGUE", true
fire("UNIT_AURA", "player")
tick(3)
assert(equipment[10] == outriders and equipment[8] == ordinaryBoots and #swaps == 1,
    "without a riding trinket, plain Outrider's Gloves beat Spurs alone")

setup({ fast, belt, cloak, clasp }, withClasp())
move(7)
tick(4)
assert(equipment[8] == fast and equipment[14] == second and trinketSwaps == 0,
    "8% boots beat the Clasp without even briefly triggering an equip cooldown")
local bagSlots = C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function() error("unexpected bag scan during stable travel") end
for i = 1, 8 do advance(.25); travelTick() end
C_Container.GetContainerNumSlots = bagSlots
swimming, speed = true, 4.72
tick(4)
assert(equipment[8] == ordinaryBoots and equipment[6] == waist and equipment[15] == cloak
    and trinketSwaps == 0, "Swimming automatically picks the faster cloak over the belt and Clasp")
swimming, speed = false, 7
tick(.5)
assert(equipment[15] == back and equipment[8] == ordinaryBoots,
    "restore the original cloak first when running ashore")
tick(3.5)
assert(equipment[8] == fast and equipment[6] == waist and equipment[15] == back and trinketSwaps == 0,
    "continuous movement across the shoreline must reselect the correct gear")
target = "hostile"
fire("PLAYER_TARGET_CHANGED")
tick(2)
assert(equipment[8] == ordinaryBoots and trinketSwaps == 0, "hostile targets cancel travel gear immediately")

for _, enabled in ipairs({ true, false }) do
    local settings = withClasp()
    settings.travelRun = enabled
    setup({ clasp }, settings)
    equipment[8] = fast
    fire("PLAYER_EQUIPMENT_CHANGED", 8)
    move(7)
    tick(4)
    move(0)
    tick(2)
    assert(equipment[8] == fast and #swaps == 0 and trinketSwaps == 0,
        "boots worn before running already beat the Clasp, even with travel swaps off")
end

local options = withClasp()
options.travelCloak = false -- Legacy local builds saved an independent cloak switch.
setup({ cloak, clasp, belt }, options)
move(4.72, true)
tick(4)
assert(equipment[15] == cloak and equipment[6] == waist and #swaps == 1 and trinketSwaps == 0,
    "the old cloak switch cannot override Swimming")
swimming, speed = false, 7
tick(.5)
assert(equipment[15] == back, "remove the cloak on land without waiting for water rule grace")
tick(3)
assert(equipment[14] == clasp, "fall back to the Clasp on land when speed boots are absent")

setup({ item(cloak.id, 0, false), belt, clasp }, withClasp())
move(4.72, true)
tick(4)
assert(equipment[6] == belt and equipment[15] == back and trinketSwaps == 0,
    "an unbound swim cloak must leave the belt available without a trinket swap")

setup({ minor, clasp }, withClasp())
move(7)
tick(4)
assert(equipment[14] == clasp and #swaps == 0, "5% Clasp wins over 4% boots")
options = withClasp()
options.items[1].extraPlaces = { { category = "zone", name = "Tanaris" } }
setup({ minor, clasp }, options)
move(7)
tick(4)
assert(equipment[8] == minor and trinketSwaps == 0, "an out-of-zone Clasp must not block a useful 4% upgrade")
SlashCmdList.TRINK("off")
tick(2)
assert(equipment[8] == ordinaryBoots and #swaps == 2, "Auto Off restores travel gear while still running")

setup({ spurredBoots, fast, belt, ridingGloves, cloak }, { travelMount = false, travelCloak = true }, carrot)
mounted = true
fire("UNIT_AURA", "player")
tick(3)
assert(#swaps == 0, "turn off mounted gear independently of Carrot")
mounted = false
move(7)
tick(3)
move(4.72, true)
tick(3)
assert(#swaps == 0, "existing characters must opt into running and swimming gear")

setup({ fast }, { travelRun = true })
casting = "Gathering"
move(7)
tick(4)
casting = nil
fire("LOOT_OPENED")
tick(2)
assert(#swaps == 0, "travel gear waits through casting and looting")
fire("LOOT_CLOSED")
tick(2)
assert(equipment[8] == fast)
equipment[8], bags[2] = manualBoots, fast
fire("PLAYER_EQUIPMENT_CHANGED", 8)
tick(3)
move(0)
tick(2)
assert(equipment[8] == manualBoots and #swaps == 1, "respect a manual change during and after the run")

setup({ belt }, { travelSwim = true })
move(4.72, true)
tick(4)
assert(equipment[6] == belt)
combat = true
fire("PLAYER_REGEN_DISABLED")
move(0)
tick(2)
assert(equipment[6] == belt, "combat defers gear restoration")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(3)
assert(equipment[6] == waist and #swaps == 2, "restore after combat without requiring a new movement event")

-- The player can set a different delay for travel gear and for the Clasp.
-- Don't put the usual trinket on cooldown for the time between thresholds.
options = withClasp()
options.travelDelay = 4
setup({ fast, clasp }, options)
move(7)
tick(3)
assert(trinketSwaps == 0 and #swaps == 0, "wait for the better boots instead of cycling the Clasp")
tick(2)
assert(equipment[8] == fast and trinketSwaps == 0)
target = "friendly"
fire("PLAYER_TARGET_CHANGED")
target = "dead"
fire("PLAYER_TARGET_CHANGED")
tick(1)
assert(#swaps == 1, "friendly and dead targets leave the gear alone")
target = "neutral"
fire("PLAYER_TARGET_CHANGED")
assert(equipment[8] == ordinaryBoots, "a live neutral target ends the run immediately")
tick(1)
target = nil
fire("PLAYER_TARGET_CHANGED")
tick(5)
assert(equipment[8] == fast and trinketSwaps == 0, "clearing the target restarts the gear timer")

setup({ cloak }, { travelSwim = true })
move(4.72, true)
tick(3)
target = "hostile"
fire("PLAYER_TARGET_CHANGED")
assert(equipment[15] == back, "restore the normal cloak before combat even while still swimming")
tick(1)
target = "dead"
fire("PLAYER_TARGET_CHANGED")
tick(3)
assert(equipment[15] == cloak)
move(0, false)
assert(equipment[15] == back, "stopping on shore must bypass stop grace for the cloak")
tick(2)

setup({ cloak, fast }, { travelRun = true, travelSwim = true })
move(4.72, true)
tick(3)
assert(equipment[15] == cloak)
combat = true
fire("PLAYER_REGEN_DISABLED")
swimming, speed = false, 7
tick(3)
assert(equipment[15] == cloak and #swaps == 1, "combat blocks cloak restoration on shore")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(4)
assert(equipment[15] == back and equipment[8] == fast and swaps[2].slot == 15 and swaps[3].slot == 8,
    "restore the original cloak after combat before switching to running boots")

-- A switch through two different pairs must remember the exact pre-run boots.
local duplicate = item(ordinaryBoots.id)
local previousLocation, previousGUID = ItemLocation, C_Item.GetItemGUID
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return equipment[slot] end,
    CreateFromBagAndSlot = function(_, bag, slot) assert(bag == 0); return bags[slot] end,
}
function C_Item.GetItemGUID(location)
    if location == ordinaryBoots then return "original" end
    if location == duplicate then return "duplicate" end
end
setup({ duplicate, fast, spurredBoots }, { travelRun = true, travelMount = true })
move(7)
tick(3)
mounted = true
fire("UNIT_AURA", "player")
tick(3)
assert(equipment[8] == spurredBoots)
local bagLink = C_Container.GetContainerItemLink
C_Container.GetContainerItemLink = function() error("stable mounted gear must not rescan bags") end
tick(2)
C_Container.GetContainerItemLink = bagLink
target = "hostile"
fire("PLAYER_TARGET_CHANGED")
tick(2)
assert(equipment[8] == ordinaryBoots and bags[1] == duplicate, "restore the exact boots by GUID")
ItemLocation, C_Item.GetItemGUID = previousLocation, previousGUID

-- Run continuously across zone and biome boundaries. Both original rings
-- must survive changing from one travel pair directly to another.
local function enter(name)
    zone = name
    fire("ZONE_CHANGED_NEW_AREA")
    tick(3)
end
local function checkRings(first, second, message)
    assert(equipment[11] == first and equipment[12] == second, message .. " in " .. zone)
end
setup({ nightskulker, predaceous, seal, clutch, roamer }, { travelRun = true, travelDelay = 3 })
move(7)
tick(2.75)
assert(#swaps == 0, "rings use the configured travel gear delay")
tick(1.25)
checkRings(leftRing, predaceous, "use slot 12 for the forest ring")
enter("Duskwood")
checkRings(nightskulker, predaceous, "keep the matching forest ring and add the local ring")
assert(#swaps == 2 and trinketSwaps == 0, "rings work independently of boots and trinkets")
local slots = C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function() error("stable running rings must not rescan bags") end
tick(2)
C_Container.GetContainerNumSlots = slots
for _, name in ipairs({ "Tirisfal Glades", "Silverpine Forest", "Shadowfang Keep" }) do
    enter(name)
    checkRings(seal, predaceous, "select Silverlaine's Family Seal in its areas")
end
for _, name in ipairs({ "Dustwallow Marsh", "Swamp of Sorrows" }) do
    enter(name)
    checkRings(roamer, predaceous, "select Swamp Roamer's Band in its areas")
end
for _, name in ipairs({ "The Barrens", "Thousand Needles", "Razorfen Kraul", "Razorfen Downs" }) do
    enter(name)
    checkRings(leftRing, clutch, "restore the spare slot and use Agamaggan's Clutch")
end
enter("Tanaris")
checkRings(leftRing, rightRing, "restore both originals where no ring works")

-- A ring supplements either winner of the boots-versus-Clasp comparison.
for _, boots in ipairs({ minor, fast }) do
    setup({ nightskulker, predaceous, clasp, boots }, withClasp())
    enter("Duskwood")
    move(7)
    tick(6)
    assert(equipment[8] == (boots == fast and fast or ordinaryBoots)
        and equipment[14] == (boots == fast and second or clasp), "rings must not change the faster option")
    assert((equipment[11] == predaceous and equipment[12] == nightskulker)
        or (equipment[12] == predaceous and equipment[11] == nightskulker), "both matching rings should equip")
    if boots == fast then
        target = "hostile"
        fire("PLAYER_TARGET_CHANGED")
    else
        move(0)
    end
    tick(5)
    checkRings(leftRing, rightRing, "restore both rings when targeting an enemy or stopping")
end

setup({ nightskulker, predaceous }, { travelRun = true, travelSwim = true })
enter("Duskwood")
move(7)
tick(4)
assert(#swaps == 2, "both Duskwood rings are active before swimming")
combat = true
fire("PLAYER_REGEN_DISABLED")
move(4.72, true)
tick(3)
assert(#swaps == 2, "combat defers both ring restorations")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(3)
checkRings(leftRing, rightRing, "running rings come off in water")
move(7)
tick(4)
assert(#swaps == 6, "return to running gear on shore")
SlashCmdList.TRINK("off")
tick(3)
checkRings(leftRing, rightRing, "disabling automatic swaps restores both rings")

setup({ nightskulker, item(predaceous.id, 0, false) }, { travelRun = true })
move(7)
tick(4)
assert(#swaps == 0, "skip an out-of-zone ring and an unbound forest ring")
setup({ predaceous }, { travelRun = false, travelSwim = true })
move(7)
tick(4)
assert(#swaps == 0, "Swimming alone does not enable running rings")
setup({ predaceous }, { travelRun = true })
equipment[12] = nil
fire("PLAYER_EQUIPMENT_CHANGED", 12)
move(7)
tick(4)
checkRings(predaceous, nil, "use slot 11 if slot 12 has no original")
move(0)
tick(3)
checkRings(leftRing, nil, "restore slot 11 without filling the empty slot")

setup({ nightskulker }, { travelRun = true })
equipment[11] = predaceous
fire("PLAYER_EQUIPMENT_CHANGED", 11)
enter("Duskwood")
move(7)
tick(4)
checkRings(predaceous, nightskulker, "preserve a matching ring already worn")
move(0)
tick(3)
checkRings(predaceous, rightRing, "only restore the finger Trink changed")
assert(#swaps == 2, "never move a player's matching ring between slots")

setup({ nightskulker, predaceous }, { travelRun = true })
enter("Duskwood")
move(7)
tick(4)
local manualRing = item(6006)
equipment[11], bags[3] = manualRing, equipment[11]
fire("PLAYER_EQUIPMENT_CHANGED", 11)
tick(3)
assert(equipment[11] == manualRing and #swaps == 2, "respect a manual ring swap during a run")
move(0)
tick(3)
checkRings(manualRing, rightRing, "restore just the remaining managed ring")

setup({ predaceous }, { travelRun = true })
move(7)
tick(4)
assert(bags[1] == rightRing)
bags[1] = nil
fire("BAG_UPDATE_DELAYED")
move(0)
tick(3)
checkRings(leftRing, predaceous, "wait for a missing original without guessing")
bags[1] = rightRing
fire("BAG_UPDATE_DELAYED")
tick(2)
checkRings(leftRing, rightRing, "retry restoration when the original returns")

setup({ clutch, seal }, { travelRun = true })
equipment[12], equipment[11] = predaceous, nightskulker
fire("PLAYER_EQUIPMENT_CHANGED", 12)
fire("PLAYER_EQUIPMENT_CHANGED", 11)
enter("The Barrens")
move(7)
tick(6)
enter("Tirisfal Glades")
checkRings(seal, predaceous, "return the biome bonus to its own finger")
enter("Duskwood")
move(0)
tick(8)
checkRings(nightskulker, predaceous, "restore both originals even when both are travel rings")

-- Identical links can represent two separate, stackable rings. The swamp
-- also counts as forest, so both faster copies should replace the forest pair.
local forestCopy, swampCopy = item(predaceous.id), item(roamer.id)
local function checkPair(ring, copy, message)
    assert((equipment[11] == ring and equipment[12] == copy)
        or (equipment[11] == copy and equipment[12] == ring), message)
end
setup({ predaceous, forestCopy, roamer, swampCopy }, { travelRun = true })
move(7)
tick(5)
checkPair(predaceous, forestCopy, "equip both Predaceous Bands in Elwynn Forest")
local forestBonus = Trink:TravelBonusPreview(Trink:TravelGearStatus(), Trink.db).rings
assert(forestBonus.predaceous == 4 and not forestBonus.roamer, "preview two matching +2% bands")
enter("Swamp of Sorrows")
checkPair(roamer, swampCopy, "prefer two Swamp Roamer's Bands over both eligible forest rings")
local swampBonus = Trink:TravelBonusPreview(Trink:TravelGearStatus(), Trink.db).rings
assert(swampBonus.roamer == 6 and not swampBonus.predaceous, "preview the fastest two rings only")
move(0)
tick(4)
checkRings(leftRing, rightRing, "restore each original after switching between identical pairs")

local uniqueCopy = item(nightskulker.id)
setup({ nightskulker, uniqueCopy }, { travelRun = true })
enter("Duskwood")
move(7)
tick(5)
assert(equipment[11] == leftRing and equipment[12].id == nightskulker.id and #swaps == 1
    and (bags[1] == nightskulker or bags[2] == uniqueCopy), "leave a second unique-equipped Nightskulker Ring in bags")
move(0)
tick(3)
checkRings(leftRing, rightRing, "restore the original after using one Nightskulker Ring")

-- Guide projections and tab totals must agree on exactly which bonuses count.
do
    local function check(preview, mode, total, parts)
        assert(Trink:TravelBonusTotal(preview, mode) == total, "wrong guide total for " .. mode)
        for key in pairs(Trink.TRAVEL_BONUSES) do
            assert(Trink:TravelBonusPart(preview, mode, key) == (parts[key] or 0), "unexpected " .. mode .. " bonus for " .. key)
        end
    end

    setup({ minor, clasp }, withClasp())
    local snapshot, draft = Trink:TravelGearStatus(), { travelRun = true, travelSwim = false }
    local before, after, details = Trink:TravelGuidePreview("arathi", "run", snapshot, draft)
    check(before, "run", 5, { clasp = 5 })
    check(after, "run", 8, { arathi = 8 })
    assert(details.hint:find("Minor Speed", 1, true) and details.hint:find("Item 5001", 1, true)
        and not details.reapplied, "Minor Speed stays on its original pair and cannot improve the Arathi bonus")
    before, after, details = Trink:TravelGuidePreview("nightskulker", "run", snapshot, draft)
    check(before, "run", 5, { clasp = 5 })
    check(after, "run", 7, { clasp = 5, nightskulker = 2 })
    assert(details.zone == "Duskwood" and zone == "Elwynn Forest" and not snapshot.previewZone,
        "previewing Duskwood must leave the active area intact")
    before, after = Trink:TravelGuidePreview("belt", "swim", snapshot, draft)
    check(before, "swim", 5, { clasp = 5 })
    check(after, "swim", 15, { belt = 15 })
    assert(not snapshot.arathi and not snapshot.belt and #snapshot.runBoots == 1
        and snapshot.runBoots[1] == snapshot.minor and snapshot.minor.enchant == 911
        and draft.travelSwim == false and #swaps == 0 and trinketSwaps == 0, "guide must leave real gear and settings alone")

    setup({ item(278211), predaceous, forestCopy }, { travelRun = true })
    class = "WARRIOR"
    before, after = Trink:TravelGuidePreview("arathi", "run", Trink:TravelGearStatus(), draft)
    check(before, "run", 9, { grovewalker = 5, predaceous = 4 })
    check(after, "run", 12, { arathi = 8, predaceous = 4 })

    setup({ fast }, { travelRun = true })
    class = "WARRIOR"
    snapshot = Trink:TravelGearStatus()
    before, after, details = Trink:TravelGuidePreview("grovewalker", "run", snapshot, draft)
    check(before, "run", 8, { speed = 8 })
    check(after, "run", 8, { speed = 8 })
    check(details.reapplied, "run", 13, { speed = 8, grovewalker = 5 })
    assert(not snapshot.grovewalker and #snapshot.runBoots == 1 and snapshot.speed.enchant == 8737,
        "only re-enchanting Grovewalker Treads combines both bonuses")

    setup({ item(278211) }, { travelRun = true })
    class = "WARRIOR"
    snapshot = Trink:TravelGearStatus()
    before, after, details = Trink:TravelGuidePreview("speed", "run", snapshot, draft)
    check(before, "run", 5, { grovewalker = 5 })
    check(after, "run", 13, { grovewalker = 5, speed = 8 })
    assert(details.hint:find("Item 278211", 1, true) and snapshot.grovewalker.enchant == 0 and not snapshot.speed)
    setup({ item(20159, 911) }, { travelRun = true })
    snapshot = Trink:TravelGearStatus()
    check(Trink:TravelBonusPreview(snapshot, draft), "run", 8, { arathi = 8 })
    before, after, details = Trink:TravelGuidePreview("speed", "run", snapshot, draft)
    check(after, "run", 8, { arathi = 8 })
    assert(not details.reapplied and snapshot.arathi.enchant == 911)

    setup({ item(284266) }, { travelMount = true }, carrot)
    enter("Winterspring")
    snapshot = Trink:TravelGearStatus()
    before, after = Trink:TravelGuidePreview("ridingSkill", "mounted", snapshot, Trink.db)
    check(before, "mounted", 9, { carrot = 3, wintersaber = 6 })
    check(after, "mounted", 11, { carrot = 3, wintersaber = 6, ridingSkill = 2 })
    assert(snapshot.wintersaber.enchant == 0)

    setup({ spurredBoots, ridingGloves }, { travelMount = true }, carrot)
    before, after = Trink:TravelGuidePreview("rose", "mounted", Trink:TravelGearStatus(), Trink.db)
    check(before, "mounted", 9, { carrot = 3, boots = 4, ridingSkill = 2 })
    check(after, "mounted", 9, { carrot = 3, boots = 4, ridingSkill = 2 })
    check(after, "desert", 16, { carrot = 3, rose = 7, boots = 4, ridingSkill = 2 })
end

-- The less common options share normal activity triggers and restoration.
do
    local head, neck, chest, legs = item(6007), item(6008), item(6009), item(6010)
    local function armour()
        equipment[1], equipment[2], equipment[5], equipment[7] = head, neck, chest, legs
        fire("BAG_UPDATE_DELAYED")
    end
    local ursoc, collar, grove, frost = item(279891), item(281598), item(278211, 8737), item(278316)
    local arathi = item(20159)
    setup({ ursoc, collar, arathi, clasp }, withClasp())
    armour()
    move(7)
    tick(6)
    assert(equipment[8] == arathi and equipment[15] == ursoc and equipment[2] == neck and trinketSwaps == 0,
        "Arathi boots beat the Clasp and Guidance of Ursoc works in the forest")
    enter("Mount Hyjal")
    assert(equipment[2] == collar and equipment[15] == ursoc, "wear the collar and cloak only where they work")
    local count = #swaps
    local links = C_Container.GetContainerItemLink
    C_Container.GetContainerItemLink = function() error("do not rescan bags for a stable running plan") end
    tick(4)
    C_Container.GetContainerItemLink = links
    assert(#swaps == count, "keep a stable forest cloak on land")
    enter("Tanaris")
    assert(equipment[2] == neck and equipment[15] == back and equipment[8] == arathi)
    target = "hostile"
    fire("PLAYER_TARGET_CHANGED")
    tick(4)
    assert(equipment[8] == ordinaryBoots, "restore all new gear when targeting an enemy")

    setup({ grove, frost, clasp }, withClasp())
    class = "WARRIOR"
    armour()
    local snapshot = Trink:TravelGearStatus()
    local preview = Trink:TravelBonusPreview(snapshot, Trink.db)
    assert(preview.runTotal == 13 and preview.run == "speed" and preview.extra.grovewalker == 5,
        "choose a single physical boot with a forest bonus and a compatible enchant")
    local _, projected = Trink:TravelGuidePreview("ursoc", "run", snapshot, Trink.db)
    assert(Trink:TravelBonusTotal(projected, "run") == 15 and Trink:TravelBonusPart(projected, "run", "ursoc") == 2
        and not snapshot.ursoc and #swaps == 0, "project a missing item without changing inventory")
    move(7)
    tick(5)
    assert(equipment[8] == grove and trinketSwaps == 0)
    enter("Winterspring")
    assert(equipment[8] == grove, "the enchanted pair still wins where both biomes match")
    move(0)
    tick(3)
    setup({ frost, clasp }, withClasp())
    class = "WARRIOR"
    armour()
    enter("Winterspring")
    move(7)
    tick(5)
    assert(equipment[8] == frost and equipment[14] == clasp, "use additive snowy boots alongside the Clasp")
    enter("Tanaris")
    assert(equipment[8] == ordinaryBoots and equipment[14] == clasp, "return boots without removing the Clasp")

    local tunic, trousers, seal = item(13388), item(13389), item(13392)
    local raptor, signet, mark = item(285329), item(285330), item(285331)
    setup({ tunic, clasp }, withClasp())
    armour()
    move(7)
    tick(5)
    assert(equipment[5] == chest and equipment[14] == clasp, "no partial set swaps")
    setup({ seal, tunic, trousers, raptor, signet, mark, clutch, clasp }, withClasp())
    armour()
    enter("The Barrens")
    move(7)
    tick(9)
    preview = Trink:TravelBonusPreview(Trink:TravelGearStatus(), Trink.db)
    assert(preview.runTotal == 16 and preview.run == "postmaster"
        and preview.extra.kalimdor == 5 and preview.rings.clutch == 3 and trinketSwaps == 0,
        "combine Postmaster, Blessing of Kalimdor and the best local ring")
    assert(equipment[5] == tunic and equipment[7] == trousers and equipment[15] == raptor and equipment[2] == mark)
    enter("Tanaris")
    tick(3)
    assert(equipment[15] == back and equipment[2] == neck and equipment[5] == tunic and equipment[7] == trousers)
    checkRings(leftRing, rightRing, "restore the original rings after leaving the Barrens")
    move(0)
    tick(4)
    assert(equipment[5] == chest and equipment[7] == legs and not next(TrinkDB.ridingGearState.managed))

    local wrap, winter = item(282631), item(284266, 930)
    local shroud, rider = item(284100), item(284102)
    setup({ wrap, winter, shroud, rider, spurredBoots }, { travelMount = true })
    mounted = true
    fire("UNIT_AURA", "player")
    tick(4)
    assert(equipment[8] == spurredBoots and equipment[10] == winter,
        "Spurs plus Riding Skill win outside Winterspring")
    enter("Winterspring")
    preview = Trink:TravelBonusPreview(Trink:TravelGearStatus(), Trink.db)
    assert(preview.mounted.wintersaber == 6 and preview.mounted.total == 12)
    enter("Western Plaguelands")
    assert(equipment[15] == shroud and equipment[12] == rider, "use the two-piece riding set in the Plaguelands")
    enter("Stormwind City")
    assert(equipment[15] == back and equipment[12] == rightRing, "restore the cloak and ring when leaving")
    mounted = false
    fire("UNIT_AURA", "player")
    tick(4)
    assert(equipment[10] == ordinaryGloves and equipment[8] == ordinaryBoots)
    setup({ wrap, spurredBoots }, { travelMount = true })
    mounted = true
    fire("UNIT_AURA", "player")
    tick(4)
    assert(equipment[8] == wrap, "use Xorothian Footwraps over Spurs alone")
    local byID = 0
    for _, value in pairs(Trink.TRAVEL_ITEMS) do if value.key == "arathi" then byID = byID + 1 end end
    assert(byID == 56, "all 56 Arathi Basin variants use the same bonus")
end
