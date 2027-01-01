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
  Trink.db = { enabled = true, items = {}, defaults = {}, baseline = {}, managed = {}, suspend = {}, onUseSlots = {} }
  Trink.pending, Trink.scheduled, Trink.retryAt = nil, nil, nil
  Trink.priorityChanges = nil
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

for (const file of ['Environment.lua', 'Cleanse.lua', 'Movement.lua', 'Target.lua', 'Core.lua', 'OnUse.lua', 'UI.lua']) {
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
check(Trink.db.items[1].environment, 'off', 'unrecognised trinkets start in Manual')

-- A Manual row may retain a previous fixed slot and places. Neither is active.
do
  local manual = row(103, 'off', 'fixed', 13)
  manual.extraPlaces = {
    { category = 'zone', name = 'Elwynn Forest' },
    { category = 'battleground', name = 'All battlegrounds' },
  }
  bag = { 103, 111, 112, 113 }
  Trink.db.items = { manual, row(111, 'forest'), row(112, 'forest'), row(113, 'forest') }
  check(Trink:RuleGroupKey(manual), nil, 'Manual has no automatic rule group')
  local chosen = Trink:CurrentRulePlan()
  check(chosen[13].id, 111, 'Manual leaves slot 1 for the first matching rule')
  check(chosen[14].id, 112, 'Manual leaves slot 2 for the second matching rule')
  manual.slotMode = 'auto'
  Trink:TrackPriorityChanges({ { id = 111 }, { id = 103 }, { id = 112 }, { id = 113 } })
  check(Trink.priorityChanges, nil, 'moving Manual above an auto rule cannot queue a priority swap')
  Trink.db.items = { manual }
  zone, instanceName, instanceType, instanceID = 'Warsong Gulch', 'Warsong Gulch', 'pvp', 489
  check(select(8, Trink:ReadEnvironment()), false, 'Manual cannot activate a battleground profile')
  check(next(Trink:CurrentRulePlan()), nil, 'Manual never equips by location')
end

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

-- A single choice covers unlisted maps too. Map-specific picks override it
-- one slot at a time, regardless of the order of the general pair.
do
  reset()
  local all = 'All battlegrounds'
  local general = row(131, 'instance', 'fixed', 13)
  general.instanceName = all
  local extra = row(132, 'places', 'fixed', 14)
  extra.extraPlaces = { { category = 'battleground', name = all } }
  local map = row(133, 'instance', 'fixed', 13)
  map.instanceName, map.instanceID = 'Warsong Gulch', 489
  local normal = row(134, 'mounted', 'fixed', 14)
  Trink.db.items = { normal, general, extra, map }
  bag = { 131, 132, 133, 134 }
  mounted = true
  check(Trink:PreviewRulePair(general)[13], general, 'all BG primary has a preview')
  check(Trink:PreviewRulePair(extra)[14], extra, 'all BG place has a preview')
  for _, kind in ipairs({ 'none', 'party', 'raid', 'arena' }) do
    instanceType = kind
    local outside = Trink:CurrentRulePlan()
    check(outside[13], nil, 'all BG does not equip in ' .. kind)
    check(outside[14], normal, 'regular rules still apply in ' .. kind)
  end
  instanceType, instanceName, instanceID = 'pvp', 'Unlisted map', 99999
  local _, generalKey, _, _, _, _, _, profile = Trink:ReadEnvironment()
  check(profile, true, 'unlisted battleground activates the BG loadout')
  local pair = Trink:CurrentRulePlan()
  check(pair[13], general, 'primary all BG pick')
  check(pair[14], extra, 'all BG place wins over mounted')
  instanceName, instanceID = 'Warsong Gulch', 489
  local _, namedKey = Trink:ReadEnvironment()
  assert(namedKey ~= generalKey, 'changing maps ends a manual pause')
  pair = Trink:CurrentRulePlan()
  check(pair[13], map, 'named BG wins over all BG')
  check(pair[14], extra, 'general BG rule fills remaining slot')
  map.enabled = false
  check(Trink:CurrentRulePlan()[13], general, 'disabled map falls back to general')
  general.extraPlaces = { { category = 'battleground', name = 'Warsong Gulch', negative = true } }
  check(Trink:CurrentRulePlan()[13], nil, 'map exception blocks a primary all BG choice')
  extra.extraPlaces[2] = { category = 'battleground', name = 'Warsong Gulch', negative = true }
  check(Trink:CurrentRulePlan()[14], normal, 'excluding all BG picks restores ordinary rules')
  normal.extraPlaces = { { category = 'battleground', name = all, negative = true } }
  check(next(Trink:CurrentRulePlan()), nil, 'exclude all BG blocks an otherwise matching rule')
  instanceName, instanceID = 'Darkspear Islands', 99998
  bag = { 134 }
  check(select(8, Trink:ReadEnvironment()), false, 'unavailable all BG items cannot lock the profile')
  instanceType, instanceName, instanceID = 'none', '', nil
  check(Trink:CurrentRulePlan()[14], normal, 'all BG exclusion ends on exit')
end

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

-- Use the real options draft, save and swap verification, including the case
-- where the live draft has finished evaluating before the player clicks Save.
local function startOptions()
  reset()
  bag = { 111, 112, 113 }
  Trink.db.items = { row(111, 'forest'), row(112, 'forest'), row(113, 'forest') }
  TrinkDB = Trink.db
  Trink:Evaluate()
  advance(3)
  Trink:BeginOptions()
end
local function expectPair(first, second, message)
  check(inventory[13], first, message .. ' slot 1')
  check(inventory[14], second, message .. ' slot 2')
  check(cursorKind, nil, message .. ' clear cursor')
  check(Trink.pending, nil, message .. ' swap confirmed')
end

-- Previewing an Argent Dawn rule outside the dungeon and actually entering
-- Stratholme should break a tie between two on-use defaults the same way.
do
  local pouch, shard, commission = 276744, 20534, 12846
  local banana, icon = 270226, 270276
  local previousSpell = C_Item.GetItemSpell
  C_Item.GetItemSpell = function(id)
    if id == pouch then return 'Summon whelp', 314 end
    if id == shard then return 'Summon Voidwalker', 315 end
    if id == banana then return 'Increase attributes', 310 end
  end
  local function defaults(...)
    reset()
    Trink.db.defaults = { [13] = pouch, [14] = shard }
    inventory, bag = { [13] = pouch, [14] = shard }, { ... }
    for _, id in ipairs(bag) do assert(Trink:AddItem(id)) end
  end
  local function enterStratholme()
    zone, instanceName, instanceType, instanceID = 'Stratholme', 'Stratholme', 'party', 329
    Trink:Evaluate()
    advance(2)
  end
  defaults(commission)
  local rule = Trink.db.items[1]
  check(rule.slotMode, 'auto', 'Commission starts on Auto')
  check(rule.environment, 'argentdawn', 'Commission starts with its recommended rule')
  local _, pair = Trink:PreviewRulePair(rule)
  check(pair[13], pouch, 'Commission preview keeps the Pouch in Slot 1')
  check(pair[14], commission, 'Commission preview replaces the Shard in Slot 2')
  expectPair(pouch, shard, 'preview leaves both defaults equipped')

  enterStratholme()
  expectPair(pouch, commission, 'one Auto rule in Stratholme with two on-use defaults')
  check(Trink.db.managed[14], commission, 'Commission is managed in Slot 2')
  zone, instanceName, instanceType, instanceID = 'Stormwind City', '', 'none', nil
  Trink:Evaluate()
  advance(2)
  expectPair(pouch, shard, 'leaving all Argent Dawn areas restores the Shard')

  -- Eastern Plaguelands is forest, Stratholme isn't. Keep an on-use
  -- survivor in its slot, but a passive survivor can move without a cooldown.
  defaults(banana, icon)
  Trink.db.items[1].extraPlaces = { { category = 'dungeon', name = 'Stratholme' } }
  zone = 'Eastern Plaguelands'
  advance(2)
  expectPair(banana, icon, 'both forest rules match in Eastern Plaguelands')
  enterStratholme()
  expectPair(banana, shard, 'keep the on-use Banana in Slot 1 to avoid a fresh cooldown')

  defaults(icon, commission)
  Trink.db.items[2].slot = 13 -- Auto with a previously saved Slot 1
  Trink.db.defaultCooldowns = { [pouch] = true, [shard] = true }
  Trink.db.cooldownReplacements = { [pouch] = 7734 }
  zone = 'Eastern Plaguelands'
  advance(2)
  expectPair(commission, icon, 'Commission and Icon both match in Eastern Plaguelands')
  local _, nextPair = Trink:PreviewRulePair(Trink.db.items[2])
  check(nextPair[13], pouch, 'preview the returning default')
  check(nextPair[14], commission, 'preview the remaining Auto rule')
  enterStratholme()
  expectPair(pouch, commission, 'lone passive Commission returns to Slot 2 in Stratholme')
  Trink:Evaluate()
  check(Trink.pending, nil, 'the new pair stays put')

  -- Repeat the transition with different defaults and an outgoing on-use
  -- item. Slot selection must stay stable between the two confirmations.
  local function transition(first, second, firstRule, secondRule)
    defaults(firstRule, secondRule)
    Trink.db.defaults = { [13] = first, [14] = second }
    inventory = { [13] = first, [14] = second }
    zone = 'Eastern Plaguelands'
    advance(2)
    expectPair(firstRule, secondRule, 'two matching Auto overrides')
    enterStratholme()
  end
  transition(7121, 7122, commission, banana)
  expectPair(7121, commission, 'passive defaults tie in favour of Slot 2')
  transition(7121, shard, commission, icon)
  expectPair(commission, shard, 'protect the only on-use default in Slot 2')
  transition(pouch, shard, banana, icon)
  expectPair(pouch, shard, 'restore both defaults when no rules remain')

  defaults(banana, icon, commission)
  advance(2)
  expectPair(banana, icon, 'two forest rules outside the Plaguelands')
  enterStratholme()
  expectPair(pouch, commission, 'a new lone rule goes straight to the correct slot')

  defaults(commission, icon)
  Trink.db.items[1].slotMode, Trink.db.items[1].slot = 'fixed', 13
  zone = 'Eastern Plaguelands'
  advance(2)
  enterStratholme()
  expectPair(commission, shard, 'a pinned Commission stays in Slot 1')
  C_Item.GetItemSpell = previousSpell
end

startOptions()
Trink:MoveRule(2, 1)
advance(3)
expectPair(111, 112, 'avoid a physical slot swap while dragging')
assert(Trink:SaveOptions())
advance(2)
expectPair(112, 111, 'save reversed Auto pair with panel open')
check(Trink.priorityChanges, nil, 'a confirmed reversal is applied only once')
check(Trink.db.managed[13], 112, 'new slot 1 managed')
check(Trink.db.managed[14], 111, 'new slot 2 managed')
Trink:MoveRule(2, 1)
assert(Trink:FinishOptions(false))
advance(3)
expectPair(112, 111, 'discarding an edit leaves last saved order intact')
zone = 'Tanaris'
Trink:Evaluate()
advance(3)
expectPair(900, 901, 'correct original slots after the reordered rules stop matching')

startOptions()
Trink:MoveRule(3, 1)
advance(3)
assert(Trink:FinishOptions(true))
advance(3)
expectPair(113, 111, 'promoting a backup to first priority and saving on close')

startOptions()
Trink:MoveRule(2, 1)
local casting = UnitCastingInfo
UnitCastingInfo = function() return 'Gathering' end
assert(Trink:SaveOptions())
advance(2)
expectPair(111, 112, 'hold order change while casting')
UnitCastingInfo = casting
advance(3)
expectPair(112, 111, 'honour saved order when casting ends')
Trink:FinishOptions(false)
advance(1)

startOptions()
Trink:MoveRule(2, 1)
Trink.db.items[1].slotMode, Trink.db.items[1].slot = 'fixed', 14
assert(Trink:FinishOptions(true))
advance(3)
expectPair(111, 112, 'a fixed slot takes priority over order')

startOptions()
Trink:MoveRule(2, 1)
local _, pausedKey = Trink:ReadEnvironment()
Trink.db.suspend[13] = pausedKey
assert(Trink:FinishOptions(true))
advance(3)
expectPair(111, 112, 'a saved order cannot override a manual pause')

startOptions()
Trink:MoveRule(2, 1)
inventory[13] = 114
bag[#bag + 1] = 111
Trink.db.managed[13] = 114
Trink.db.onUseSlots[13] = { id = 114, previous = 111 }
assert(Trink:FinishOptions(true))
advance(3)
expectPair(114, 112, 'do not displace an equip-until-used pick')
Trink.db.onUseSlots[13] = nil
Trink:Schedule(0)
advance(4)
expectPair(112, 111, 'restore in saved order after a temporary pick')

startOptions()
Trink:MoveRule(2, 1)
Trink.db.items[1].environment = 'zone'
Trink.db.items[1].zoneName = 'Elwynn Forest'
assert(Trink:FinishOptions(true))
advance(3)
expectPair(111, 112, 'no forced exchange across different rule priorities')

-- Turning off automatic trinkets leaves manual picks available, including
-- returning to the item the player actually had equipped before the pick.
reset()
Trink.db.autoTrinkets = false
Trink.db.travelRun = true
Trink.db.defaults = { [13] = 111, [14] = 112 }
Trink.db.items = { row(113, 'forest'), row(114, 'undead') }
bag = { 111, 112, 113, 114 }
Trink:Evaluate()
advance(2)
expectPair(900, 901, 'gear-only mode leaves both manually equipped trinkets alone')
check(next(Trink:CurrentRulePlan()), nil, 'no active rules while trinket automation is off')
assert(Trink:TryEquip(13, 114, 'onUse', { id = 114 }))
advance(2)
expectPair(114, 901, 'one-use selection works with the trinket tab off')
assert(Trink:OnUsePick(13) and Trink.db.baseline[13] == 900)
Trink.db.onUseSlots[13] = nil
Trink:Evaluate()
advance(2)
expectPair(900, 901, 'restore the previous manual trinket, even with a different default')
assert(not next(Trink.db.managed) and not next(Trink.db.suspend))
Trink.db.autoTrinkets = true
Trink:Evaluate()
advance(4)
assert(inventory[13] == 113 or inventory[14] == 113, 'resume matching rules on the trinket tab')
`, 'Auto slot planner checks');

run(fs.readFileSync(path.join(__dirname, 'cooldown.test.lua'), 'utf8'), '@cooldown.test.lua');
run(fs.readFileSync(path.join(__dirname, 'cleanse.test.lua'), 'utf8'), '@cleanse.test.lua');
run(fs.readFileSync(path.join(__dirname, 'movement.test.lua'), 'utf8'), '@movement.test.lua');
run(fs.readFileSync(path.join(__dirname, 'target.test.lua'), 'utf8'), '@target.test.lua');
assert.ok(true);
process.stdout.write('Auto slots, cooldown backups, Cleanse, Movement, Feign Death and Target checks passed.\n');
