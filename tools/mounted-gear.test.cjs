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
  return { id = id, link = "item:" .. id .. ":" .. enchant, name = name }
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
  GetContainerItemInfo = function() return { isLocked = false } end,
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
      or id == 6001 and "INVTYPE_HAND" or nil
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

lua.lua_close(state);
console.log('Mounted gear: enchanted-link detection, safe swaps, reload restoration and manual override passed.');
