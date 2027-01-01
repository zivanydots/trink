const fs = require('node:fs');
const path = require('node:path');

global.window = global;
const fengari = require('./fengari-web.cjs');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

const addonArgument = process.argv.find(value => value.startsWith('--addon-dir='));
const addon = addonArgument
  ? path.resolve(addonArgument.slice('--addon-dir='.length))
  : path.resolve(__dirname, '..', 'Trink');
const source = fs.readFileSync(path.join(addon, 'MountedGear.lua'), 'utf8');
const state = lauxlib.luaL_newstate();
lualib.luaL_openlibs(state);

function run(sourceText, label) {
  let result = lauxlib.luaL_loadbuffer(state, to_luastring(sourceText), null, to_luastring(label));
  if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
  result = lua.lua_pcall(state, 0, 0, 0);
  if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
}

function loadModule() {
  const travel = fs.readFileSync(path.join(addon, 'TravelOptions.lua'), 'utf8');
  run(`assert(load(${JSON.stringify(travel)}, '@TravelOptions.lua'))('Trink', Trink)`, 'TravelOptions.lua');
  run(`assert(load(${JSON.stringify(source)}, '@MountedGear.lua'))('Trink', Trink)`, 'MountedGear.lua');
  run('gearFrame.scripts.OnEvent(gearFrame, "ADDON_LOADED", "Trink")', 'addon load');
}

run(`
TrinkDB = {}
  Trink = { db = { enabled = true } }
  deadOrGhost = false
  function Trink:PlayerUnavailable() return deadOrGhost end
  gearReports = {}
  function Trink:QueueSwapReport(action, slot, id, link)
    gearReports[#gearReports + 1] = { action = action, slot = slot, id = id, link = link }
  end
now, timers = 0, {}
mounted, combat, taxi = false, false, false
cursor = nil
swaps = {}
NUM_BAG_SLOTS = 4

local function item(id, enchant, name)
  return { id = id, link = "item:" .. id .. ":" .. enchant, name = name, bound = true }
end
plainCopy = item(5001, 0, "Plain copy of riding boots")
spurredBoots = item(5001, 464, "Spurred boots")
ridingGloves = item(6001, 930, "Riding gloves")
ordinaryBoots = item(5000, 0, "Ordinary boots")
ordinaryGloves = item(6000, 0, "Ordinary gloves")
manualBoots = item(7000, 0, "Manual boots")
carrot = item(11122, 0, "Carrot on a Stick")
otherTrinket = item(100, 0, "Other trinket")
equipment = {
  [8] = ordinaryBoots, [10] = ordinaryGloves,
  [13] = carrot, [14] = otherTrinket,
}
bags = { plainCopy }

function GetTime() return now end
function InCombatLockdown() return combat end
function UnitOnTaxi(unit) assert(unit == "player"); return taxi end
function IsMounted() return mounted end
function GetCursorInfo()
  return cursor and "item" or nil, cursor and cursor.item and cursor.item.id or nil
end
function ClearCursor()
  if cursor and cursor.slot and not bags[cursor.slot] then bags[cursor.slot] = cursor.item end
  cursor = nil
end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function GetInventoryItemID(unit, slot)
  assert(unit == "player")
  return equipment[slot] and equipment[slot].id
end
function GetInventoryItemLink(unit, slot)
  assert(unit == "player")
  return equipment[slot] and equipment[slot].link
end
function EquipCursorItem(slot)
  assert(cursor and cursor.item)
  local previous = equipment[slot]
  equipment[slot] = cursor.item
  cursor.item = previous
  swaps[#swaps + 1] = { slot = slot, id = equipment[slot].id, link = equipment[slot].link,
    source = cursor.slot }
  if not previous then cursor = nil end
end
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end,
  GetContainerItemLink = function(bag, slot)
    return bag == 0 and bags[slot] and bags[slot].link or nil
  end,
  GetContainerItemInfo = function(bag, slot)
    return { isLocked = false, isBound = bags[slot] and bags[slot].bound }
  end,
  PickupContainerItem = function(bag, slot)
    assert(bag == 0)
    if cursor then
      local previous = bags[slot]
      bags[slot] = cursor.item
      cursor.item = previous
      if not previous then cursor = nil end
    else
      assert(bags[slot], "nothing to pick up")
      cursor = { item = bags[slot], slot = slot }
      bags[slot] = nil
    end
  end,
}
C_Item = {
  GetItemInfoInstant = function(id)
    local location = id == 5001 and "INVTYPE_FEET"
      or (id == 6001 or id == 287010) and "INVTYPE_HAND" or nil
    return id, nil, nil, location
  end,
  IsEquippableItem = function() return true end,
  GetItemNameByID = function(id) return "Item " .. id end,
  GetItemIconByID = function(id) return "icon-" .. id end,
}
C_Timer = {
  After = function(delay, callback)
    timers[#timers + 1] = { time = now + delay, callback = callback }
  end,
  NewTicker = function(_, callback) ticker = callback end,
}
function advance(duration)
  local finish = now + duration
  while true do
    local nextIndex, nextTime
    for index, timer in ipairs(timers) do
      if timer.time <= finish and (not nextTime or timer.time < nextTime) then
        nextIndex, nextTime = index, timer.time
      end
    end
    if not nextIndex then break end
    local timer = table.remove(timers, nextIndex)
    now = timer.time
    timer.callback()
  end
  now = finish
end
function CreateFrame()
  local frame = { scripts = {} }
  function frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
  function frame:UnregisterEvent(event) self.events[event] = nil end
  function frame:SetScript(name, callback) self.scripts[name] = callback end
  gearFrame = frame
  return frame
end
`, 'mock WoW equipment');

loadModule();

run(`
local status, count, total = Trink:RidingGearStatus()
assert(status == "none" and count == 0 and total == 2,
  "plain boots must not count as enchanted gear")
bags = { plainCopy, spurredBoots }
status, count, total = Trink:RidingGearStatus()
assert(status == "some" and count == 1 and total == 2)
bags = { plainCopy, spurredBoots, ridingGloves }
local details
status, count, total, details = Trink:RidingGearStatus()
assert(status == "all" and count == 2 and total == 2
  and details[8].bagSlot == 2 and details[10].bagSlot == 3,
  "both enhanced items must be detected in bags")
local candidates = Trink:RidingGearCandidates(8)
assert(#candidates == 1 and candidates[1].link == spurredBoots.link,
  "unenchanted copy with the same item ID must be ignored")
equipment[8], bags[2] = spurredBoots, ordinaryBoots
status, count, total, details = Trink:RidingGearStatus()
assert(status == "all" and details[8].equipped,
  "already equipped spurred boots must count as loaded")
equipment[8], bags[2] = ordinaryBoots, spurredBoots

mounted = true
Trink.db.enabled = false
Trink:EvaluateRidingGear()
assert(#swaps == 0, "Auto Off must not equip riding gear")
Trink.db.enabled = true
equipment[13] = otherTrinket
Trink:EvaluateRidingGear()
assert(#swaps == 0, "a supported speed trinket must be equipped")
equipment[13] = carrot
taxi = true
Trink:EvaluateRidingGear()
assert(#swaps == 0, "flight paths must pause riding gear")
taxi = false
combat = true
Trink:EvaluateRidingGear()
assert(#swaps == 0, "combat must pause riding gear")
combat = false
cursor = { item = manualBoots }
Trink:EvaluateRidingGear()
assert(#swaps == 0, "a held cursor item must pause riding gear")
cursor = nil
mounted = false
Trink:EvaluateRidingGear()
assert(#swaps == 0, "riding gear must wait until mounted")

mounted = true
deadOrGhost = true
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_DEAD")
Trink:EvaluateRidingGear()
assert(#swaps == 0, "riding gear must not equip while dead")
deadOrGhost = false
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_ALIVE")
assert(#swaps == 1 and swaps[1].slot == 8 and swaps[1].source == 2
  and swaps[1].link == spurredBoots.link and equipment[8] == spurredBoots
  and bags[1] == plainCopy and bags[2] == ordinaryBoots,
  "must equip the exact enchanted boots at bag slot 2, leaving plain copy")
assert(TrinkDB.ridingGearState.pending and not TrinkDB.ridingGearState.managed[8],
  "pending gear swap must be saved until verified")
advance(2)
assert(#swaps == 2 and swaps[2].slot == 10 and swaps[2].source == 3
  and equipment[10] == ridingGloves and bags[3] == ordinaryGloves,
  "riding gloves should equip after the boot swap is verified")
local state = TrinkDB.ridingGearState
assert(state.managed[8].baselineKey == ordinaryBoots.link
  and state.managed[10].baselineKey == ordinaryGloves.link
  and state.pending == nil and cursor == nil,
  "displaced full links must survive in saved variables")
assert(#gearReports == 2 and gearReports[1].action == "equip"
  and gearReports[1].slot == 8 and gearReports[1].link == spurredBoots.link
  and gearReports[2].slot == 10 and gearReports[2].link == ridingGloves.link,
  "both verified riding gear equips must join the swap report")
`, 'gear detection and equip');

// Reload only the addon module. TrinkDB, equipment, bags, and time remain as-is.
run('Trink = { db = { enabled = true }, QueueSwapReport = Trink.QueueSwapReport, PlayerUnavailable = Trink.PlayerUnavailable }', 'simulated reload');
loadModule();

run(`
assert(TrinkDB.ridingGearState.managed[8]
  and TrinkDB.ridingGearState.managed[10],
  "managed gear state must persist across reload")
mounted = false
deadOrGhost = true
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_DEAD")
advance(2)
assert(equipment[8] == spurredBoots and equipment[10] == ridingGloves,
  "riding gear must not restore while dead")
deadOrGhost = false
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_UNGHOST")
advance(2)
assert(equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves
  and bags[2] == spurredBoots and bags[3] == ridingGloves,
  "dismount must restore exact displaced gear after reload")
assert(not TrinkDB.ridingGearState.managed[8]
  and not TrinkDB.ridingGearState.managed[10],
  "restored gear must no longer be managed")
assert(#gearReports == 4 and gearReports[3].action == "restore"
  and gearReports[3].slot == 8 and gearReports[3].link == ordinaryBoots.link
  and gearReports[4].slot == 10 and gearReports[4].link == ordinaryGloves.link,
  "verified gear restores must join the swap report")

mounted = true
Trink:EvaluateRidingGear()
assert(Trink.ridingGearPending and Trink.ridingGearPending.slot == 8)
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_EQUIPMENT_CHANGED", 8)
assert(Trink.ridingGearPending and Trink.ridingGearPending.slot == 10
  and #gearReports == 5,
  "the boot equipment event should confirm and start gloves immediately")
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_EQUIPMENT_CHANGED", 10)
assert(not Trink.ridingGearPending and #gearReports == 6,
  "the glove equipment event should confirm without waiting for the fallback timer")
advance(2)
assert(equipment[8] == spurredBoots and equipment[10] == ridingGloves)
equipment[8] = manualBoots
bags[4] = spurredBoots
local swapCount = #swaps
Trink:EvaluateRidingGear()
assert(not TrinkDB.ridingGearState.managed[8]
  and TrinkDB.ridingGearState.suspended[8]
  and equipment[8] == manualBoots,
  "manual gear replacement must suspend the addon on that slot")
Trink:EvaluateRidingGear()
assert(#swaps == swapCount and equipment[8] == manualBoots,
  "manual replacement must not be re-equipped during same mount state")
mounted = false
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[8] == manualBoots and equipment[10] == ordinaryGloves,
  "dismount must retain manually chosen boots and restore managed gloves")
`, 'restore and manual override');

run(`
local plain = { id = 287010, link = "item:287010:0", bound = true }
local enchanted = { id = 287010, link = "item:287010:930", bound = true }
local saleable = { id = 287010, link = enchanted.link, bound = false }
local unknown = { id = 287010, link = plain.link, bound = "secret" }
local oldSecret = issecretvalue
issecretvalue = function(value) return value == "secret" end
equipment = { [8] = ordinaryBoots, [10] = ordinaryGloves, [13] = carrot }
bags, swaps, mounted = { saleable, unknown }, {}, true
Trink:EvaluateRidingGear()
assert(#swaps == 0 and #Trink:RidingGearCandidates(10) == 0,
  "never bind Outrider's Gloves automatically, even with a riding enchant")
bags[3] = plain
local oldClass, oldLevel = UnitClass, UnitLevel
for _, class in ipairs({ "WARLOCK", "PRIEST", "MAGE" }) do
  UnitClass = function() return class, class end
  local _, _, _, cloth = Trink:RidingGearStatus()
  assert(#Trink:RidingGearCandidates(10) == 0 and not cloth.showOutrider,
    "cloth-only classes should not see a missing leather option")
end
UnitClass = function() return "Rogue", "ROGUE" end
UnitLevel = function() return 38 end
assert(#Trink:RidingGearCandidates(10) == 0, "Outrider's Gloves require level 39")
UnitLevel = function() return 39 end
local status, count, total, details = Trink:RidingGearStatus()
assert(status == "some" and count == 1 and total == 2 and details[10].bagSlot == 3
  and details.showOutrider and details.outrider == details[10] and not details.ridingSkill,
  "bound Outrider's Gloves work without an enchant")
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and bags[3] == ordinaryGloves and #swaps == 1)
bags[4] = ridingGloves
assert(Trink:RidingGearCandidates(10)[1].equipped, "keep an already worn riding pair")
mounted = false
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ordinaryGloves and bags[3] == plain and #swaps == 2,
  "restore ordinary gloves after riding with Outrider's Gloves")
assert(Trink:RidingGearCandidates(10)[1].link == plain.link,
  "two bagged pairs tie with Carrot alone, so keep the first")
equipment[10], bags[4] = ridingGloves, ordinaryGloves
status, count, total, details = Trink:RidingGearStatus()
assert(details.ridingSkill.equipped and details.outrider.bagSlot == 3 and count == 1,
  "report both glove options in a single slot")
local beforeTie = #swaps
mounted = true
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and bags[3] == plain and #swaps == beforeTie,
  "Carrot + Riding Skill ties the built-in 5%, so keep the worn enchant")
mounted = false
Trink:EvaluateRidingGear()
advance(2)
assert(#swaps == beforeTie and not TrinkDB.ridingGearState.managed[10])
equipment[10] = ordinaryGloves
bags[4], bags[5] = enchanted, spurredBoots
status, count, total, details = Trink:RidingGearStatus()
assert(status == "all" and count == 2 and total == 2 and details[10].bagSlot == 4
  and details.outrider == details[10] and not details.ridingSkill,
  "enchanted Outriders are one pair, with the better of +5 or the conventional stack")
mounted = true
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == enchanted and equipment[8] == spurredBoots and bags[1] == saleable,
  "equip the exact bound copy even when an unbound copy has the same link")
mounted = false
Trink:EvaluateRidingGear()
advance(2)

-- Start with the original pair in the hand slot. Only the bound copy may
-- be restored, even if a tradeable copy has an identical link.
local tradeable = { id = 287010, link = plain.link, bound = false }
equipment = { [8] = spurredBoots, [10] = plain, [14] = carrot }
bags, mounted, swaps = { tradeable, ridingGloves }, true, {}
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and bags[2] == plain and #swaps == 1,
  "Carrot + Spurs + Riding Skill gives 9 rather than 7 with plain Outriders")
mounted = false
plain.bound = nil
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and #swaps == 1 and TrinkDB.ridingGearState.managed[10],
  "defer restoration if the original binding is unknown")
plain.bound = true
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and bags[1] == tradeable and #swaps == 2,
  "restore the bound original and leave the tradeable copy untouched")

equipment = { [8] = spurredBoots, [10] = ordinaryGloves, [13] = carrot }
bags, mounted, swaps = { plain }, true, {}
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ordinaryGloves and #swaps == 0,
  "avoid swapping ordinary gloves for a 5% bonus when Carrot and Spurs already give 7%")
mounted = false
Trink:EvaluateRidingGear()

-- Re-evaluate already managed gloves after a boot upgrade during the ride.
equipment = { [8] = ordinaryBoots, [10] = ordinaryGloves, [13] = carrot }
bags, mounted, swaps = { plain }, true, {}
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain)
bags[2], bags[3] = ridingGloves, spurredBoots
gearFrame.scripts.OnEvent(gearFrame, "BAG_UPDATE_DELAYED")
advance(2)
assert(equipment[10] == ridingGloves and equipment[8] == spurredBoots and #swaps == 3
  and TrinkDB.ridingGearState.managed[10].baselineKey == ordinaryGloves.link,
  "choose the faster enchant after equipping Spurs without losing the original gloves")
mounted = false
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ordinaryGloves and equipment[8] == ordinaryBoots and #swaps == 5)

local area = "Elwynn Forest"
GetZoneText = function() return area end
Trink.Environment = function(_, zone) return { desert = zone == "Tanaris" } end
local rose = { id = 274648, link = "item:274648:0" }
equipment = { [8] = ordinaryBoots, [10] = plain, [14] = rose }
bags, mounted, swaps = { ridingGloves }, true, {}
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and #swaps == 0, "outside a desert, 5 beats 2")
area = "Tanaris"
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and #swaps == 1, "Rose and Riding Skill give 9 in a desert")
area = "Elwynn Forest"
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and #swaps == 2 and not TrinkDB.ridingGearState.managed[10],
  "choosing the original pair mid-ride clears management")
equipment[10], bags[1] = ridingGloves, plain
gearFrame.scripts.OnEvent(gearFrame, "PLAYER_EQUIPMENT_CHANGED", 10)
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and #swaps == 2, "respect manual glove swaps")
equipment[13], equipment[14] = rose, otherTrinket
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and #swaps == 3, "a trinket change re-enables automatic choice")
equipment[14] = carrot
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == plain and #swaps == 3, "keep the worn pair on a new tie")
area = "Tanaris"
assert(Trink:RidingBonuses(rose.id, carrot.id, true, area) == 14)
Trink:EvaluateRidingGear()
advance(2)
assert(equipment[10] == ridingGloves and #swaps == 4,
  "the active Rose in the other slot breaks the tie")
mounted = false
Trink:EvaluateRidingGear()
Trink.Environment, GetZoneText = nil, nil
UnitClass, UnitLevel = oldClass, oldLevel
issecretvalue = oldSecret
`, "Outrider's Gloves selection and restoration");

// Exercise target changes through the live planner and gear event handlers.
run(`
ridingFrame = gearFrame
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text)
  assert(not text:find("retrying") and not text:find("Manual change"), text)
end }
TrinkDB = { ridingTargetDefaultsApplied = true, defaults = { [13] = otherTrinket.id }, items = {
  { id = carrot.id, environment = "mounted", slot = 13, slotMode = "fixed", unequipOnTarget = false },
} }
timers, swaps = {}, {}
mounted, target = true, "hostile"
equipment = { [8] = ordinaryBoots, [10] = ordinaryGloves, [13] = otherTrinket }
bags = { carrot, spurredBoots, ridingGloves }
zone = "Elwynn Forest"
function GetZoneText() return zone end
function GetSubZoneText() return "" end
function UnitExists(unit) return unit == "target" and target ~= nil end
function UnitIsFriend(_, unit) return unit == "target" and target == "friendly" end
function UnitIsDeadOrGhost(unit) return unit == "target" and target == "dead" end
function C_Container.GetContainerItemID(bag, slot)
  return bag == 0 and bags[slot] and bags[slot].id or nil
end
function C_Item.EquipItemByName(id, slot)
  assert(not Trink.ridingGearPending and not combat and not cursor)
  for index, item in ipairs(bags) do
    if item.id == id then
      equipment[slot], bags[index] = item, equipment[slot]
      return
    end
  end
  error("missing trinket")
end
function C_Timer.NewTicker(interval, callback)
  if interval == .25 then travelTick = callback end
end
`, 'mounted target mocks');
for (const file of ['Environment.lua', 'Movement.lua', 'Target.lua', 'Core.lua', 'OnUse.lua']) {
  const code = fs.readFileSync(path.join(addon, file), 'utf8');
  run(`assert(load(${JSON.stringify(code)}, '@${file}'))('Trink', Trink)`, file);
}
run(`
local core = gearFrame
local function fire(event, arg) core.scripts.OnEvent(core, event, arg) end
local function confirm(slot)
  fire("PLAYER_EQUIPMENT_CHANGED", slot)
  ridingFrame.scripts.OnEvent(ridingFrame, "PLAYER_EQUIPMENT_CHANGED", slot)
end
local function selectTarget(value)
  target = value
  fire("PLAYER_TARGET_CHANGED")
end
local function checkLoadout(riding)
  assert(equipment[13] == (riding and carrot or otherTrinket))
  assert(equipment[8] == (riding and spurredBoots or ordinaryBoots))
  assert(equipment[10] == (riding and ridingGloves or ordinaryGloves))
  assert(not Trink.pending and not Trink.ridingGearPending and not cursor and mounted)
end
fire("ADDON_LOADED", "Trink")
advance(2.5)
Trink:EvaluateRidingGear()
advance(2)
checkLoadout(true)
assert(not Trink.movementState, "an explicit opt-out must not activate target polling")
selectTarget(nil)
Trink.db.items[1].unequipOnTarget = true
Trink:Evaluate()
selectTarget("friendly")
selectTarget("dead")
checkLoadout(true)
selectTarget("hostile")
assert(equipment[13] == otherTrinket and Trink.pending, "restore before the next timer tick")
confirm(13)
assert(equipment[8] == ordinaryBoots and equipment[10] == ridingGloves)
confirm(8)
confirm(10)
checkLoadout(false)
advance(2)
checkLoadout(false)
selectTarget(nil)
assert(equipment[13] == carrot and Trink.pending, "clearing the target must immediately rearm Mounted")
confirm(13)
confirm(8)
confirm(10)
checkLoadout(true)

-- A second speed item must not put riding gear back while the target is live.
local rose = { id = 274648, link = "item:274648:0" }
equipment[14] = rose
selectTarget("neutral")
advance(3)
checkLoadout(false)
Trink:EvaluateRidingGear()
checkLoadout(false)
assert(equipment[14] == rose, "leave other trinkets alone")
target = "dead"
travelTick()
advance(3)
checkLoadout(true)

-- Reverse direction during each type of pending equipment change.
selectTarget("hostile")
selectTarget(nil)
assert(Trink.pending and equipment[13] == otherTrinket)
confirm(13)
assert(equipment[13] == carrot and Trink.pending)
confirm(13)
checkLoadout(true)
selectTarget("hostile")
confirm(13)
selectTarget(nil)
assert(Trink.ridingGearPending and not Trink.pending and equipment[13] == otherTrinket)
confirm(8)
confirm(13)
confirm(8)
checkLoadout(true)

selectTarget("hostile")
combat = true
fire("PLAYER_REGEN_DISABLED")
confirm(13)
advance(1)
assert(equipment[8] == spurredBoots and equipment[10] == ridingGloves, "combat pauses further swaps")
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(3)
checkLoadout(false)
selectTarget("friendly")
advance(3)
checkLoadout(true)

-- Only the Rose opts in. The unchecked Carrot and its gear stay active in
-- forests, even while targeting an enemy. The Rose requires a desert.
local normal = { id = 901, link = "item:901:0" }
equipment[14], bags[#bags + 1] = normal, rose
Trink.db.defaults[14] = normal.id
Trink.db.items[1].unequipOnTarget = false
Trink.db.items[2] = { id = rose.id, environment = "desert", slot = 14 }
Trink.db.items = Trink:NormalizeItems(Trink.db.items)
assert(Trink.db.items[2].mountedOnly and Trink.db.items[2].unequipOnTarget)
Trink:Evaluate()
selectTarget("hostile")
advance(3)
checkLoadout(true)
assert(equipment[14] == normal)

-- Moving into a desert while an enemy is selected should keep the Rose
-- out and put ordinary gear back, despite the Carrot still being worn.
zone = "Tanaris"
fire("ZONE_CHANGED_NEW_AREA")
advance(3)
assert(equipment[13] == carrot and equipment[14] == normal
  and equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves)
selectTarget(nil)
assert(equipment[14] == rose and Trink.pending)
confirm(14)
confirm(8)
confirm(10)
checkLoadout(true)
selectTarget("dead")
assert(equipment[14] == rose)
selectTarget("neutral")
assert(equipment[14] == normal and Trink.pending)
confirm(14)
confirm(8)
confirm(10)
assert(equipment[13] == carrot and equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves)
zone = "Elwynn Forest"
fire("ZONE_CHANGED_NEW_AREA")
advance(3)
checkLoadout(true)
selectTarget(nil)
advance(3)
assert(equipment[14] == normal, "clearing the target outside a desert must not restore the Rose")
checkLoadout(true)

-- An explicit positive location is a limit, even in another desert.
Trink.db.items[2].extraPlaces = { { category = "zone", name = "Tanaris" } }
zone = "Durotar"
fire("ZONE_CHANGED_NEW_AREA")
advance(3)
assert(equipment[14] == normal, "the Tanaris-only Rose should stay in the bags in Durotar")
selectTarget("hostile")
advance(3)
checkLoadout(true)
assert(equipment[14] == normal, "an out-of-area Rose must not interrupt Carrot or its gear")
selectTarget(nil)
advance(3)
checkLoadout(true)

-- Both checked rows can restore and re-equip, one confirmed change at a time.
Trink.db.items[1].unequipOnTarget = true
zone = "Tanaris"
fire("ZONE_CHANGED_NEW_AREA")
advance(3)
assert(equipment[14] == rose)
selectTarget("hostile")
confirm(13)
confirm(14)
confirm(8)
confirm(10)
checkLoadout(false)
assert(equipment[14] == normal)
selectTarget(nil)
confirm(13)
confirm(14)
confirm(8)
confirm(10)
checkLoadout(true)
assert(equipment[14] == rose)

-- A pinned target item displaces the Rose. Its riding gear must still
-- come off, even though the Carrot is set to stay equipped.
function UnitCanAttack() return target == "hostile" end
function UnitIsPlayer(unit) return unit == "player" end
function UnitCreatureType() return "Undead", 6 end
local lichbane = { id = 275347, link = "item:275347:0" }
bags[#bags + 1] = lichbane
Trink.db.items[1].unequipOnTarget = false
Trink.db.items[3] = { id = lichbane.id, environment = "undead", slot = 14, enabled = true }
selectTarget("hostile")
assert(equipment[14] == lichbane and Trink.pending)
confirm(14)
confirm(8)
confirm(10)
assert(equipment[13] == carrot and equipment[8] == ordinaryBoots and equipment[10] == ordinaryGloves)
selectTarget(nil)
confirm(14)
confirm(8)
confirm(10)
assert(equipment[14] == rose)
checkLoadout(true)
`, 'Mounted rule target and riding gear transitions');

run(fs.readFileSync(path.join(__dirname, 'travel-gear.test.lua'), 'utf8'), 'travel-gear.test.lua');
run(fs.readFileSync(path.join(__dirname, 'gear-bank.test.lua'), 'utf8'), 'gear-bank.test.lua');
const binding = fs.readFileSync(path.join(addon, 'Binding.lua'), 'utf8');
run(`assert(load(${JSON.stringify(binding)}, '@Binding.lua'))('Trink', Trink)`, 'Binding.lua');
run(fs.readFileSync(path.join(__dirname, 'binding.test.lua'), 'utf8'), '@binding.test.lua');
lua.lua_close(state);
console.log("Travel gear: running, swimming, riding, speed priority, restoration, safe swaps, bank transfers, reload and manual override passed.");
