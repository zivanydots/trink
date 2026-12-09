const fs = require('node:fs');
const path = require('node:path');

global.window = global;
const fengari = require('./fengari-web.cjs');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;
const addonArgument = process.argv.find(value => value.startsWith('--addon-dir='));
const addon = addonArgument
  ? path.resolve(addonArgument.slice('--addon-dir='.length))
  : path.resolve(__dirname, '..', 'Trink');
const source = fs.readFileSync(path.join(addon, 'ItemBadges.lua'), 'utf8');
const state = lauxlib.luaL_newstate();
lualib.luaL_openlibs(state);

function run(sourceText, label) {
  let result = lauxlib.luaL_loadbuffer(state, to_luastring(sourceText), null, to_luastring(label));
  if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
  result = lua.lua_pcall(state, 0, 0, 0);
  if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
}

run(`
NUM_BAG_SLOTS = 4
local Widget = {}
Widget.__index = Widget
function Widget:IsShown() return self.shown ~= false end
function Widget:SetShown(value) self.shown = value end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:SetPoint(...) self.point = { ... } end
function Widget:SetTexture(value) self.texture = value end
function Widget:SetTexCoord(...) self.texCoord = { ... } end
function Widget:CreateTexture()
  return setmetatable({ shown = true }, Widget)
end
function Widget:GetParent() return self.parent end
function Widget:GetID() return self.id end
function Widget:GetBagID() return self.bagID end
function Widget:GetName() return self.name end
function Widget:HookScript(name, callback) self.hooks = self.hooks or {}; self.hooks[name] = callback end
function Widget:RegisterEvent(name) self.events = self.events or {}; self.events[name] = true end
function Widget:SetScript(name, callback) self.scripts = self.scripts or {}; self.scripts[name] = callback end
function CreateFrame()
  local frame = setmetatable({ shown = true }, Widget)
  if not badgeEvents then badgeEvents = frame end
  return frame
end
function hooksecurefunc() end

local function item(id, enchant) return { id = id, enchant = enchant or 0 } end
bags = {
  [0] = {
    [1] = item(100), [2] = item(200), [3] = item(11122),
    [4] = item(5001, 464), [5] = item(5001), [6] = item(6001, 930),
  },
  [1] = { [1] = item(100) },
}
equipment = {
  [8] = item(7001, 464), [10] = item(7002),
  [13] = item(100), [14] = item(300),
}
function GetInventoryItemID(unit, slot)
  assert(unit == "player")
  return equipment[slot] and equipment[slot].id
end
C_Container = {
  GetContainerItemID = function(bag, slot)
    return bags[bag] and bags[bag][slot] and bags[bag][slot].id
  end,
}
TrinkDB = {
  defaults = { [13] = 100 },
  items = { { id = 200, enabled = false }, { id = 11122, enabled = true } },
}
Trink = { db = TrinkDB }
function Trink:RidingGearCandidates(slot)
  local required = slot == 8 and 464 or 930
  local result = {}
  local worn = equipment[slot]
  if worn and worn.enchant == required then
    result[#result + 1] = { id = worn.id, equipped = true }
  end
  for bag = 0, 1 do
    for bagSlot, carried in pairs(bags[bag]) do
      if carried.enchant == required then
        result[#result + 1] = { id = carried.id, bag = bag, bagSlot = bagSlot }
      end
    end
  end
  return result
end

ContainerFrame1 = setmetatable({ name = "ContainerFrame1", id = 0 }, Widget)
for slot = 1, 6 do
  _G["ContainerFrame1Item" .. slot] = setmetatable({ parent = ContainerFrame1, id = slot }, Widget)
end
ContainerFrameCombinedBags = setmetatable({ Items = {} }, Widget)
ContainerFrameCombinedBags.Items[1] = setmetatable({ id = 1, bagID = 1 }, Widget)
function ContainerFrameCombinedBags:EnumerateValidItems()
  local index = 0
  return function()
    index = index + 1
    if self.Items[index] then return index, self.Items[index] end
  end
end
for _, name in ipairs({ "CharacterFeetSlot", "CharacterHandsSlot",
  "CharacterTrinket0Slot", "CharacterTrinket1Slot" }) do
  _G[name] = setmetatable({}, Widget)
end
timers = {}
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
function flush()
  while #timers > 0 do table.remove(timers, 1)() end
end
combat = false
function InCombatLockdown() return combat end
function marked(button)
  return button.trinkItemBadge and button.trinkItemBadge:IsShown() or false
end
`, 'fixture');

run(`assert(load(${JSON.stringify(source)}, '@ItemBadges.lua'))('Trink', Trink)`, 'ItemBadges.lua');
run(`
badgeEvents.scripts.OnEvent(badgeEvents, "ADDON_LOADED", "Trink")
flush()
assert(marked(ContainerFrame1Item1), "configured default in bag lacks badge")
assert(marked(ContainerFrame1Item2), "disabled backup rule lacks badge")
assert(marked(ContainerFrame1Item3), "configured speed trinket lacks badge")
assert(marked(ContainerFrame1Item4), "spurred boots lack badge")
assert(not marked(ContainerFrame1Item5), "plain copy of spurred boots incorrectly badged")
assert(marked(ContainerFrame1Item6), "enchanted gloves lack badge")
assert(marked(ContainerFrameCombinedBags.Items[1]), "combined bag button lacks badge")
assert(marked(CharacterFeetSlot), "equipped spurred boots lack badge")
assert(not marked(CharacterHandsSlot), "plain equipped gloves incorrectly badged")
assert(marked(CharacterTrinket0Slot), "equipped configured trinket lacks badge")
assert(not marked(CharacterTrinket1Slot), "unconfigured equipped trinket incorrectly badged")
assert(ContainerFrame1Item1.trinkItemBadge.width == 22
  and ContainerFrame1Item1.trinkItemBadge.height == 22
  and ContainerFrame1Item1.trinkItemBadge.texture:find("BagBadge.tga", 1, true),
  "bag badge has incorrect size")

bags[0][1] = { id = 300, enchant = 0 }
bags[0][2] = { id = 100, enchant = 0 }
badgeEvents.scripts.OnEvent(badgeEvents, "BAG_UPDATE_DELAYED")
flush()
assert(not marked(ContainerFrame1Item1), "badge remained after bag slot changed")
assert(marked(ContainerFrame1Item2), "moved default trinket lost its badge")

TrinkDB.showItemBadges = false
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item2) and not marked(ContainerFrame1Item4)
  and not marked(CharacterFeetSlot) and not marked(CharacterTrinket0Slot),
  "turning off bag badges did not clear existing markers")

TrinkDB.showItemBadges = true
Trink.db = { defaults = {}, items = { { id = 200, enabled = false } } }
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item2), "draft removed default still badged")
assert(not marked(ContainerFrame1Item4), "riding gear remained badged without a speed trinket")
bags[0][2] = { id = 200, enchant = 0 }
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item2), "disabled draft rule should be protected")
`, 'badge scenarios');

process.stdout.write('Item badges: bag, combined-bag, equipped, exact-enchant, movement and disable checks passed.\n');
