// Focused integration checks for Trink's Auto-slot rule planner. Run with Node.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
global.window = global;
const fengari = require('./fengari-web.cjs');

const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;
const addonArgument = process.argv.find(value => value.startsWith('--addon-dir='));
const root = addonArgument
  ? path.resolve(addonArgument.slice('--addon-dir='.length))
  : path.join(__dirname, '..', 'Trink');
const state = lauxlib.luaL_newstate();
lualib.luaL_openlibs(state);

function run(source, name) {
  let status = lauxlib.luaL_loadbuffer(state, to_luastring(source), null, to_luastring(name));
  if (status !== lua.LUA_OK) throw new Error(`${name}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
  status = lua.lua_pcall(state, 0, 0, 0);
  if (status !== lua.LUA_OK) throw new Error(`${name}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
}

run(String.raw`
Trink = {}
NUM_BAG_SLOTS = 4
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}
frames, timers, tickers, now = {}, {}, {}, 0
inventory, bag = { [13] = 900, [14] = 901 }, {}
zone, subzone, instanceName, instanceType, instanceID = 'Elwynn Forest', '', '', 'none', nil
mounted, swimming, submerged, combat, taxi = false, false, false, false, false
cursorKind, cursorID = nil, nil

function CreateFrame()
  local frame = {
    RegisterEvent = function() end,
    UnregisterEvent = function() end,
    SetScript = function(self, event, callback) self[event] = callback end,
  }
  frames[#frames + 1] = frame
  return frame
end
function GetTime() return now end
function GetInventoryItemID(_, slot) return inventory[slot] end
function GetZoneText() return zone end
function GetSubZoneText() return subzone end
function GetInstanceInfo() return instanceName, instanceType, 0, '', 5, 0, false, instanceID end
function IsMounted() return mounted end
function IsSwimming() return swimming end
function IsSubmerged() return submerged end
function InCombatLockdown() return combat end
function UnitOnTaxi() return taxi end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function GetCursorInfo() return cursorKind, cursorID end

C_Container = {
  GetContainerNumSlots = function(index) return index == 0 and #bag or 0 end,
  GetContainerItemID = function(index, slot) return index == 0 and bag[slot] or nil end,
}
C_Item = {
  GetItemInfoInstant = function() return nil, nil, nil, 'INVTYPE_TRINKET' end,
  GetItemNameByID = function(id) return 'Item ' .. id end,
  EquipItemByName = function(id, slot)
    for index, held in ipairs(bag) do
      if held == id then
        table.remove(bag, index)
        if inventory[slot] then bag[#bag + 1] = inventory[slot] end
        inventory[slot] = id
        return
      end
    end
  end,
}
C_Timer = {
  After = function(delay, callback)
    timers[#timers + 1] = { at = now + delay, callback = callback }
  end,
  NewTicker = function(_, callback) tickers[#tickers + 1] = callback end,
}
function advance(seconds)
  local finish = now + seconds
  for iteration = 1, 100 do
    local nextIndex, nextTime
    for index, timer in ipairs(timers) do
      if timer.at <= finish and (not nextTime or timer.at < nextTime) then
        nextIndex, nextTime = index, timer.at
      end
    end
    if not nextIndex then now = finish; return end
    local timer = table.remove(timers, nextIndex)
    now = timer.at
    timer.callback()
  end
  error('timer loop did not settle')
end
function PickupInventoryItem(slot)
  if cursorKind == 'item' then
    local previous = inventory[slot]
    inventory[slot] = cursorID
    cursorID = previous
    cursorKind = previous and 'item' or nil
  else
    cursorID = inventory[slot]
    inventory[slot] = nil
    cursorKind = cursorID and 'item' or nil
  end
end
function reset()
  inventory, bag = { [13] = 900, [14] = 901 }, {}
  zone, subzone, instanceName, instanceType, instanceID = 'Elwynn Forest', '', '', 'none', nil
  mounted, swimming, submerged, combat, taxi = false, false, false, false, false
  cursorKind, cursorID, timers = nil, nil, {}
  Trink.db = { enabled = true, items = {}, defaults = {}, baseline = {}, managed = {}, suspend = {} }
  Trink.pending, Trink.scheduled, Trink.retryAt = nil, nil, nil
  Trink.waterHeld, Trink.waterExitUntil, Trink.waterExitToken = nil, nil, nil
end
function row(id, environment, slotMode, slot)
  return { id = id, environment = environment, slotMode = slotMode or 'auto',
    slot = slot or 14, enabled = true }
end
function check(actual, expected, message)
  if actual ~= expected then
    error(message .. ': expected ' .. tostring(expected) .. ', got ' .. tostring(actual))
  end
end
`, 'WoW mocks');

for (const file of ['Environment.lua', 'Cleanse.lua', 'Movement.lua', 'Target.lua', 'Core.lua', 'OnUse.lua']) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  run(`assert(load(${JSON.stringify(source)}, ${JSON.stringify('@' + file)}))('Trink', Trink)`, file);
}

run(String.raw`
-- Saved rows without slotMode keep their chosen fixed slot. Newly dropped rows use Auto.
local migrated = Trink:NormalizeItems({
  { id = 101, slot = 13, environment = 'forest' },
  { id = 102, slot = 14, slotMode = 'auto', environment = 'forest' },
})
check(migrated[1].slotMode, 'fixed', 'legacy slot mode')
check(migrated[1].slot, 13, 'legacy slot value')
check(migrated[2].slotMode, 'auto', 'saved auto slot mode')
reset()
check(Trink:AddItem(103), true, 'AddItem succeeds')
check(Trink.db.items[1].slotMode, 'auto', 'new rule defaults to Auto')

-- The first available pair fills slots in visible order and keeps a matching
-- trinket in its already equipped slot when possible.
reset()
bag = { 111, 112 }
Trink.db.items = { row(111, 'forest'), row(112, 'forest') }
local env = Trink:ReadEnvironment()
local plan = Trink:PlanRules(env, '', nil, false)
check(plan[13].id, 111, 'Auto first row slot 1')
check(plan[14].id, 112, 'Auto second row slot 2')
inventory[14] = 111
inventory[13] = 900
plan = Trink:PlanRules(env, '', nil, false)
check(plan[14].id, 111, 'Auto retains equipped slot')
check(plan[13].id, 112, 'remaining Auto uses open slot')

-- A missing row and a second row for the same physical item do not consume
-- the two available places. A pinned row claims its slot first.
reset()
bag = { 122, 123 }
Trink.db.items = {
  row(121, 'forest'), row(122, 'forest'), row(122, 'forest'), row(123, 'forest'),
}
env = Trink:ReadEnvironment()
plan = Trink:PlanRules(env, '', nil, false)
check(plan[13].id, 122, 'missing rule is skipped')
check(plan[14].id, 123, 'duplicate rule is skipped')
Trink.db.items = { row(122, 'forest'), row(123, 'forest', 'fixed', 13) }
plan = Trink:PlanRules(env, '', nil, false)
check(plan[13].id, 123, 'fixed rule claims slot 1')
check(plan[14].id, 122, 'Auto uses slot left by fixed rule')
Trink.db.items = { row(122, 'forest', 'fixed', 13), row(123, 'forest', 'fixed', 13) }
plan = Trink:PlanRules(env, '', nil, false)
check(plan[13].id, 122, 'first conflicting fixed rule wins')
check(plan[14], nil, 'conflicting fixed rule is a backup')

-- An available exact BG row locks the profile to exact rules even while
-- mounted; the BG key also remains constant across mount changes.
reset()
bag = { 131, 132, 133 }
zone, instanceName, instanceType, instanceID = 'Warsong Gulch', 'Warsong Gulch', 'pvp', 489
mounted = true
local bg = row(131, 'instance', 'auto')
bg.instanceName = 'Warsong Gulch'
Trink.db.items = { row(132, 'mounted'), row(133, 'forest'), bg }
local bgEnv, bgKey, _, _, bgName, bgID, _, locked = Trink:ReadEnvironment()
check(locked, true, 'BG exact profile active')
plan = Trink:PlanRules(bgEnv, bgName, bgID, locked)
check(plan[13].id, 131, 'exact BG rule beats mounted rule')
check(plan[14], nil, 'non BG rules excluded from exact BG profile')
mounted = false
local _, unmountedBGKey = Trink:ReadEnvironment()
check(unmountedBGKey, bgKey, 'BG manual pause key ignores mount')
bag = { 132, 133 }
local _, _, _, _, _, _, _, unavailableBG = Trink:ReadEnvironment()
check(unavailableBG, false, 'missing BG row does not lock profile')

-- Manual changes pause the affected slot until the environment changes.
reset()
bag = { 141 }
Trink.db.items = { row(141, 'forest') }
local _, key = Trink:ReadEnvironment()
Trink.db.suspend[13] = key
Trink:Evaluate()
check(inventory[13], 900, 'manual pause retains slot 1')
check(inventory[14], 901, 'manual pause does not spill rule into slot 2')
check(Trink.pending, nil, 'manual pause does not start equipment change')

-- A mounted Desert Rose hover previews the Rose and the generic mounted
-- Carrot, while a third matching item remains an ordered backup.
reset()
bag = { 151, 152, 153, 154 }
local rose = row(151, 'desert')
rose.mountedOnly = true
local carrot = row(152, 'mounted')
local backup = row(153, 'desert')
backup.mountedOnly = true
local laterBackup = row(154, 'desert')
laterBackup.mountedOnly = true
Trink.db.items = { rose, carrot, backup, laterBackup }
local preview, items = Trink:PreviewRulePair(rose)
check(preview[13].id, 151, 'Rose preview first')
check(preview[14].id, 152, 'generic mount rule pairs with Rose')
check(items[13], 151, 'Rose preview item 1')
check(items[14], 152, 'Carrot preview item 2')
check(preview[13].id == 153 or preview[14].id == 153, false, 'third eligible row is preview backup')
local primary = Trink:RuleGroupPrimary()
check(primary[rose], true, 'Rose stays active in mounted desert group')
check(primary[carrot], true, 'generic mount partner stays active')
check(primary[backup], nil, 'cross-group second desert row is backup')
check(primary[laterBackup], nil, 'third same-group row is backup')

-- Two equipped trinkets can exchange physical slots to satisfy pinned rules,
-- then exchange back when the override ends and defaults resume.
reset()
inventory = { [13] = 161, [14] = 162 }
Trink.db.defaults = { [13] = 161, [14] = 162 }
Trink.db.items = { row(161, 'forest', 'fixed', 14), row(162, 'forest', 'fixed', 13) }
Trink:Evaluate()
check(inventory[13], 162, 'cross-slot swap slot 1')
check(inventory[14], 161, 'cross-slot swap slot 2')
check(cursorKind, nil, 'cross-slot swap clears cursor')
advance(1)
check(Trink.pending, nil, 'cross-slot swap verifies')
zone = 'Tanaris'
Trink:Evaluate()
check(inventory[13], 161, 'default slot 1 restored')
check(inventory[14], 162, 'default slot 2 restored')
advance(1)
check(Trink.pending, nil, 'default restoration verifies')
`, 'Auto slot planner checks');

run(fs.readFileSync(path.join(__dirname, 'cleanse.test.lua'), 'utf8'), '@cleanse.test.lua');
run(fs.readFileSync(path.join(__dirname, 'movement.test.lua'), 'utf8'), '@movement.test.lua');
run(fs.readFileSync(path.join(__dirname, 'target.test.lua'), 'utf8'), '@target.test.lua');
assert.ok(true);
process.stdout.write('Auto slot planner, Cleanse, Movement, Feign Death and Target checks passed.\n');
