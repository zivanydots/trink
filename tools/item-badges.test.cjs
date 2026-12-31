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
function hooksecurefunc(frame, method, callback)
  if type(frame) ~= "table" then return end
  frame.methodHooks = frame.methodHooks or {}
  assert(not frame.methodHooks[method], "duplicate badge hook on " .. method)
  frame.methodHooks[method] = callback
  local original = frame[method]
  frame[method] = function(...)
    original(...)
    callback(...)
  end
end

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
function newBankButton(tab, slot)
  local button = setmetatable({ tab = tab, slot = slot, id = 0 }, Widget)
  function button:GetBankTabID() return self.tab end
  function button:GetContainerSlotID() return self.slot end
  return button
end
function createBank()
  local panel = setmetatable({ active = {}, pagesRead = 0 }, Widget)
  BankFrame = setmetatable({ BankPanel = panel, shown = true }, Widget)
  function panel:IsVisible() return BankFrame:IsShown() and self:IsShown() end
  function panel:GenerateItemSlotsForSelectedTab() end
  function panel:RefreshAllItemsForSelectedTab() end
  function panel:EnumerateValidItems()
    self.pagesRead = self.pagesRead + 1
    return pairs(self.active)
  end
  return panel
end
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

-- Bank slots are pooled frame keys, not array values. The same page can
-- display multiple container IDs with the same slot number.
local panel = createBank()
local disabled, default, active, unrelated, empty =
  newBankButton(6, 1), newBankButton(7, 1), newBankButton(7, 2), newBankButton(7, 3), newBankButton(7, 4)
panel.active = { [disabled] = true, [default] = true, [active] = true, [unrelated] = true, [empty] = true }
bags[6] = { { id = 200 } }
bags[7] = { { id = 100 }, { id = 11122 }, { id = 300 } }
assert(badgeEvents.events.BANKFRAME_OPENED and badgeEvents.events.BANK_TABS_CHANGED
  and badgeEvents.events.PLAYERBANKSLOTS_CHANGED)
badgeEvents.scripts.OnEvent(badgeEvents, "BANKFRAME_OPENED")
flush()
assert(marked(disabled) and marked(default) and marked(active), "configured bank trinkets need badges")
assert(not marked(unrelated) and not marked(empty), "unconfigured and empty bank slots must stay clear")
assert(disabled.trinkItemBadge.texture == ContainerFrame1Item2.trinkItemBadge.texture)
local icon = disabled.trinkItemBadge
disabled.tab, disabled.slot = 7, 3
panel:GenerateItemSlotsForSelectedTab()
flush()
assert(not marked(disabled), "a reused bank button kept its previous badge")
disabled.tab, disabled.slot = 6, 1
panel:GenerateItemSlotsForSelectedTab()
panel:RefreshAllItemsForSelectedTab()
badgeEvents.scripts.OnEvent(badgeEvents, "BANK_TABS_CHANGED")
assert(#timers == 1, "a bank refresh burst must schedule just one update")
flush()
assert(marked(disabled) and icon == disabled.trinkItemBadge, "reuse the existing texture")

bags[7][4], bags[6][1] = bags[6][1], nil
panel:RefreshAllItemsForSelectedTab()
flush()
assert(not marked(disabled) and marked(empty), "badge did not follow a bank move")
bags[0][1], bags[7][4] = bags[7][4], nil
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYERBANKSLOTS_CHANGED")
flush()
assert(marked(ContainerFrame1Item1) and not marked(empty), "badge did not follow a withdrawal")
bags[6][1], bags[0][1] = bags[0][1], nil
TrinkDB.enabled = false
badgeEvents.scripts.OnEvent(badgeEvents, "BAG_UPDATE_DELAYED")
flush()
assert(marked(disabled) and not marked(ContainerFrame1Item1), "badge must survive a deposit with auto-equip off")
TrinkDB.enabled = true
Trink.itemBadgesPreviewEnabled = false
Trink:RefreshItemBadges()
flush()
assert(not marked(disabled) and not marked(default) and not marked(active), "bank ignored badge preview")
Trink.itemBadgesPreviewEnabled = nil
Trink:RefreshItemBadges()
flush()
assert(marked(disabled), "cancelling the preview should restore badges")

local before = panel.pagesRead
BankFrame:SetShown(false)
Trink:RefreshItemBadges()
flush()
assert(panel.pagesRead == before, "a closed bank should not be scanned")
BankFrame:SetShown(true)
combat = true
bags[6][1] = nil
panel.hooks.OnShow(panel)
flush()
assert(panel.pagesRead == before and marked(disabled), "bank refresh should defer during combat")
combat = false
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYER_REGEN_ENABLED")
flush()
assert(not marked(disabled), "deferred refresh must clear the stale badge")
bags[6][1] = { id = 200 }
panel.hooks.OnShow(panel)
flush()
assert(marked(disabled))

TrinkDB.showItemBadges = false
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item2) and not marked(ContainerFrame1Item4)
  and not marked(CharacterFeetSlot) and not marked(CharacterTrinket0Slot)
  and not marked(disabled) and not marked(default) and not marked(active),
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
assert(marked(disabled) and not marked(default) and not marked(active), "bank must reflect the draft list")
Trink.db.items = {}
Trink:RefreshItemBadges()
flush()
assert(not marked(disabled) and not marked(ContainerFrame1Item2), "removed trinket still marked")
Trink.db = TrinkDB
Trink:RefreshItemBadges()
flush()
assert(marked(disabled) and marked(default) and marked(active), "discarded edits left missing badges")

-- Neither a closed bag nor a released bank button is visited by the normal repaint.
assert(marked(ContainerFrame1Item2) and marked(disabled), "expected both copies to start marked")
ContainerFrame1:SetShown(false)
panel.active[disabled] = nil
Trink.db = { defaults = TrinkDB.defaults, items = { TrinkDB.items[1], TrinkDB.items[2] } }
table.remove(Trink.db.items, 1)
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item2), "a hidden bag kept the removed rule's badge")
assert(not marked(disabled), "a pooled bank button kept the removed rule's badge")
assert(marked(default) and marked(active), "removing one rule cleared unrelated badges")
Trink.db = TrinkDB
ContainerFrame1:SetShown(true)
panel.active[disabled] = true
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item2) and marked(disabled), "discard must restore both copies' badges")

-- Favourites save immediately even with an older options draft open.
local talisman = { id = 1490, enchant = 0 }
bags[0][1], bags[7][3], equipment[14] = talisman, talisman, talisman
Trink.db = { defaults = TrinkDB.defaults, items = TrinkDB.items, enabled = false }
TrinkDB.favourites = { [1490] = true, [100] = true, [200] = true, [11122] = true }
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item1) and marked(unrelated) and marked(CharacterTrinket1Slot),
  "a favourite without a rule should be marked in bags, bank and equipment")
Trink.itemBadgesPreviewEnabled = false
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and not marked(CharacterTrinket1Slot),
  "a favourite must respect the badge preview")
Trink.itemBadgesPreviewEnabled = nil
Trink.db = TrinkDB
TrinkDB.showItemBadges = false
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and not marked(CharacterTrinket1Slot),
  "a favourite must respect disabled badges")
TrinkDB.showItemBadges = true
Trink:RefreshItemBadges()
flush()
assert(marked(unrelated) and marked(default) and marked(disabled) and marked(active))
TrinkDB.favourites = {}
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and not marked(CharacterTrinket1Slot),
  "removing a standalone favourite should clear all its badges")
assert(marked(default) and marked(disabled) and marked(active),
  "removing favourites must keep badges from defaults and enabled or disabled rules")

-- A Manual row protects an item independently of its star and auto-equip.
local manual = { id = 1490, environment = "off", enabled = true }
local function checkManual(expected, message)
  Trink:RefreshItemBadges()
  flush()
  assert(marked(ContainerFrame1Item1) == expected and marked(unrelated) == expected
    and marked(CharacterTrinket1Slot) == expected, message)
end
table.insert(TrinkDB.items, manual)
checkManual(true, "an unstarred Manual row needs badges in bags, bank and equipment")
manual.enabled, TrinkDB.enabled = false, false
checkManual(true, "disabling a Manual row and auto-equip must retain all its badges")
TrinkDB.favourites[1490] = true
table.remove(TrinkDB.items)
checkManual(true, "removing a Manual row must retain the favourite's badges")
TrinkDB.favourites[1490], TrinkDB.enabled = nil, true
checkManual(false, "removing the last reference must clear the badges")

TrinkDB.cooldownReplacements = { [100] = 1490 }
TrinkDB.defaultCooldowns = { [100] = true }
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item1) and marked(unrelated) and marked(CharacterTrinket1Slot),
  "a default's chosen backup is configured even without a rule")
TrinkDB.defaultCooldowns[100] = nil
Trink:RefreshItemBadges()
flush()
assert(not marked(unrelated), "a dormant choice alone is not a configured item")
TrinkDB.items[2].swapOnCooldown = true
TrinkDB.cooldownReplacements[11122] = 1490
Trink:RefreshItemBadges()
flush()
assert(marked(unrelated), "a rule's chosen backup is also marked")
`, 'badge scenarios');

process.stdout.write('Item badges: Manual rows, favourites, bags, equipment, bank pages, transfers, deferred updates and settings passed.\n');
