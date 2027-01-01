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
const loadBadges = `assert(load(${JSON.stringify(source)}, '@ItemBadges.lua'))('Trink', Trink)`;

function newFixture() {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  function run(sourceText, label) {
    let result = lauxlib.luaL_loadbuffer(state, to_luastring(sourceText), null, to_luastring(label));
    if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
    result = lua.lua_pcall(state, 0, 0, 0);
    if (result !== lua.LUA_OK) throw new Error(`${label}: ${to_jsstring(lua.lua_tostring(state, -1))}`);
  }
  run(fixture, 'fixture');
  return run;
}

const fixture = `
NUM_BAG_SLOTS = 4
local Widget = {}
Widget.__index = Widget
function Widget:IsShown() return self.shown ~= false end
function Widget:SetShown(value) self.shown = value end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:SetPoint(point, host, relative, x, y)
  self.points = self.points or {}
  self.points[point] = { host = host, relative = relative, x = x, y = y }
end
function Widget:SetTexture(value) self.texture = value end
function Widget:SetTexCoord(...) self.texCoord = { ... } end
function Widget:CreateTexture()
  local icon = setmetatable({ shown = true }, Widget)
  self.textures = self.textures or {}
  table.insert(self.textures, icon)
  return icon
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
  GetContainerNumSlots = function(bag) return bags[bag] and 6 or 0 end,
  GetContainerItemID = function(bag, slot)
    return bags[bag] and bags[bag][slot] and bags[bag][slot].id
  end,
}
C_Bank = { FetchPurchasedBankTabIDs = function()
  if BankFrame and BankFrame:IsShown() then return { 6, 7 } end
  return {}
end }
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
  function BankFrame:GetActiveBankType() return 0 end
  function panel:IsVisible() return BankFrame:IsShown() and self:IsShown() end
  function panel:GenerateItemSlotsForSelectedTab() end
  function panel:RefreshAllItemsForSelectedTab() end
  function panel:EnumerateValidItems()
    self.pagesRead = self.pagesRead + 1
    return pairs(self.active)
  end
  return panel
end
gearLookups, bankLookups = 0, 0
discovered = {
  { gearKey = "spurs", id = 5001, slot = 8, bag = 0, bagSlot = 4 },
  { gearKey = "gloves", id = 6001, slot = 10, bag = 0, bagSlot = 6 },
  { gearKey = "worn", id = 7001, slot = 8, equipped = true },
}
bankGear = {}
function Trink:DiscoverTravelGear()
  gearLookups = gearLookups + 1
  return discovered
end
function Trink:TravelGearRule(item)
  return self.db.travelItems and self.db.travelItems[item.gearKey]
end
function Trink:TravelBankSlots()
  bankLookups = bankLookups + 1
  return bankGear
end

ContainerFrame1 = setmetatable({ name = "ContainerFrame1", id = 0 }, Widget)
for slot = 1, 6 do
  _G["ContainerFrame1Item" .. slot] = setmetatable({ parent = ContainerFrame1, id = slot }, Widget)
end
ContainerFrameCombinedBags = setmetatable({ Items = {} }, Widget)
ContainerFrameCombinedBags.Items[1] = setmetatable({ id = 1, bagID = 1 }, Widget)
ContainerFrameCombinedBags.Items[2] = setmetatable({ id = 1, bagID = 0 }, Widget)
function ContainerFrameCombinedBags:EnumerateValidItems()
  local index = 0
  return function()
    index = index + 1
    if self.Items[index] then return index, self.Items[index] end
  end
end
for _, name in ipairs({ "CharacterFeetSlot", "CharacterHandsSlot", "CharacterWaistSlot", "CharacterBackSlot",
  "CharacterFinger0Slot", "CharacterFinger1Slot", "CharacterHeadSlot", "CharacterNeckSlot", "CharacterChestSlot",
  "CharacterLegsSlot", "CharacterMainHandSlot",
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
`;

const run = newFixture();
run(loadBadges, 'ItemBadges.lua');
run(`
badgeEvents.scripts.OnEvent(badgeEvents, "ADDON_LOADED", "Trink")
flush()
local combined = ContainerFrameCombinedBags.Items
assert(not marked(ContainerFrame1Item1) and not marked(combined[1]) and not marked(combined[2]),
  "equipping the default should leave its spare copies unmarked")
assert(marked(ContainerFrame1Item2), "disabled backup rule lacks badge")
assert(marked(ContainerFrame1Item3), "configured speed trinket lacks badge")
assert(marked(ContainerFrame1Item4), "spurred boots lack badge")
assert(not marked(ContainerFrame1Item5), "plain copy of spurred boots incorrectly badged")
assert(marked(ContainerFrame1Item6), "enchanted gloves lack badge")
assert(marked(CharacterFeetSlot), "equipped spurred boots lack badge")
assert(not marked(CharacterHandsSlot), "plain equipped gloves incorrectly badged")
assert(marked(CharacterTrinket0Slot), "equipped configured trinket lacks badge")
assert(not marked(CharacterTrinket1Slot), "unconfigured equipped trinket incorrectly badged")
equipment[14] = { id = 100 }
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYER_EQUIPMENT_CHANGED")
flush()
assert(marked(CharacterTrinket0Slot) and not marked(CharacterTrinket1Slot),
  "if both trinket slots hold a copy, only the first should carry a badge")
equipment[14] = { id = 300 }
equipment[13] = nil
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYER_EQUIPMENT_CHANGED")
flush()
assert(marked(ContainerFrame1Item1) and marked(combined[2]) and not marked(combined[1])
  and not marked(CharacterTrinket0Slot), "show the first bag copy in both bag layouts and skip the spare")
assert(ContainerFrame1Item1.trinkItemBadge.texture:find("BagBadge.tga", 1, true))

bags[0][1] = { id = 300, enchant = 0 }
bags[0][2] = { id = 100, enchant = 0 }
badgeEvents.scripts.OnEvent(badgeEvents, "BAG_UPDATE_DELAYED")
flush()
assert(not marked(ContainerFrame1Item1) and not marked(combined[2]) and not marked(combined[1]),
  "badge remained on a changed slot or a spare")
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
assert(marked(disabled) and not marked(default) and not marked(active)
  and marked(ContainerFrame1Item2) and marked(ContainerFrame1Item3), "a carried copy takes priority over bank copies")
bags[0][2], bags[0][3] = nil, nil
badgeEvents.scripts.OnEvent(badgeEvents, "BAG_UPDATE_DELAYED")
flush()
assert(marked(combined[1]) and not marked(default) and marked(active),
  "the remaining copy in another bag should take priority over the bank")
bags[1][1] = nil
local bankSpare = newBankButton(7, 5)
bags[7][5], panel.active[bankSpare] = { id = 200 }, true
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYERBANKSLOTS_CHANGED")
flush()
assert(not marked(bankSpare) and not marked(combined[1]), "only the first bank copy should be badged")
bags[7][5], panel.active[bankSpare] = nil, nil
assert(marked(disabled) and marked(default) and marked(active), "configured bank trinkets need badges")
assert(not marked(unrelated) and not marked(empty), "unconfigured and empty bank slots must stay clear")
assert(disabled.trinkItemBadge.texture == ContainerFrame1Item2.trinkItemBadge.texture)
for _, button in ipairs({ ContainerFrame1Item2, disabled, CharacterTrinket0Slot }) do
  local badge = button.trinkItemBadge
  local anchor = badge.points.TOPLEFT
  assert(badge.width == 22 and badge.height == 22 and anchor and anchor.host == button
    and anchor.relative == "TOPLEFT", "Blizzard badges should stay 22x22 at the top left")
end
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
panel.hooks.OnShow(panel)
flush()
assert(marked(disabled), "reopening a bank should restore its selected copy")
before = panel.pagesRead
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
assert(not marked(default) and not marked(active), "draft removed default or active rule still badged")
assert(marked(ContainerFrame1Item4), "discovered gear is independent of speed trinkets")
bags[0][2] = { id = 200, enchant = 0 }
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item2), "disabled draft rule should be protected")
assert(not marked(disabled), "bringing another disabled copy into bags should clear its bank badge")
Trink.db.items = {}
Trink:RefreshItemBadges()
flush()
assert(not marked(disabled) and not marked(ContainerFrame1Item2), "removed trinket still marked")
Trink.db = TrinkDB
Trink:RefreshItemBadges()
flush()
assert(not marked(disabled) and marked(ContainerFrame1Item2) and marked(default) and marked(active),
  "discarded edits must restore one badge per configured item")

-- Neither a closed bag nor a released bank button is visited by the normal repaint.
assert(marked(ContainerFrame1Item2) and marked(active), "expected a bag and a bank rule to start marked")
ContainerFrame1:SetShown(false)
panel.active[active] = nil
Trink.db = { defaults = TrinkDB.defaults, items = {} }
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item2), "a hidden bag kept the removed rule's badge")
assert(not marked(active), "a pooled bank button kept the removed rule's badge")
assert(marked(default), "removing rules cleared an unrelated default")
Trink.db = TrinkDB
ContainerFrame1:SetShown(true)
panel.active[active] = true
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item2) and not marked(disabled) and marked(active),
  "discard must restore the two rules without marking the spare")

-- A configured ID can stay active while its preferred copy changes.
ContainerFrame1:SetShown(false)
panel.active[active] = nil
equipment[13], bags[1][1] = { id = 200 }, { id = 11122 }
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYER_EQUIPMENT_CHANGED")
flush()
assert(marked(CharacterTrinket0Slot) and marked(combined[1]), "newly preferred copies lack badges")
assert(not marked(ContainerFrame1Item2) and not marked(active),
  "closed bag and released bank buttons kept marks after another copy became preferred")
equipment[13], bags[1][1] = nil, nil
ContainerFrame1:SetShown(true)
panel.active[active] = true
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item2) and marked(active) and not marked(disabled),
  "return badges to the remaining preferred copies")

-- Favourites save immediately even with an older options draft open.
local talisman = { id = 1490, enchant = 0 }
bags[0][1], bags[7][3], equipment[14] = talisman, talisman, talisman
Trink.db = { defaults = TrinkDB.defaults, items = TrinkDB.items, enabled = false }
TrinkDB.favourites = { [1490] = true, [100] = true, [200] = true, [11122] = true }
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and marked(CharacterTrinket1Slot),
  "only the equipped copy of a standalone favourite should be marked")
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
assert(marked(CharacterTrinket1Slot) and not marked(unrelated) and marked(default)
  and marked(ContainerFrame1Item2) and not marked(disabled) and marked(active))
equipment[14] = nil
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item1) and not marked(unrelated) and not marked(CharacterTrinket1Slot),
  "a standalone favourite should move to a bag copy before a bank copy")
bags[0][1] = nil
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and marked(unrelated), "a favourite can mark the last bank copy")
TrinkDB.favourites = {}
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and not marked(CharacterTrinket1Slot),
  "removing a standalone favourite should clear all its badges")
assert(marked(default) and marked(ContainerFrame1Item2) and not marked(disabled) and marked(active),
  "removing favourites must keep badges from defaults and enabled or disabled rules")

-- A Manual row protects an item independently of its star and auto-equip.
local manual = { id = 1490, environment = "off", enabled = true }
equipment[14], bags[0][1] = talisman, talisman
local function checkManual(expected, message)
  Trink:RefreshItemBadges()
  flush()
  assert(not marked(ContainerFrame1Item1) and not marked(unrelated)
    and marked(CharacterTrinket1Slot) == expected, message)
end
table.insert(TrinkDB.items, manual)
checkManual(true, "an unstarred Manual row should mark the equipped copy")
manual.enabled, TrinkDB.enabled = false, false
checkManual(true, "disabling a Manual row and auto-equip must retain the badge")
TrinkDB.favourites[1490] = true
table.remove(TrinkDB.items)
checkManual(true, "removing a Manual row must retain the favourite's badges")
TrinkDB.favourites[1490], TrinkDB.enabled = nil, true
checkManual(false, "removing the last reference must clear the badges")

TrinkDB.cooldownReplacements = { [100] = 1490 }
TrinkDB.defaultCooldowns = { [100] = true }
Trink:RefreshItemBadges()
flush()
assert(not marked(ContainerFrame1Item1) and not marked(unrelated) and marked(CharacterTrinket1Slot),
  "a default's chosen backup should mark just the equipped copy")
TrinkDB.defaultCooldowns[100] = nil
Trink:RefreshItemBadges()
flush()
assert(not marked(CharacterTrinket1Slot) and not marked(ContainerFrame1Item1) and not marked(unrelated),
  "a dormant choice alone is not a configured item")
equipment[14] = nil
TrinkDB.items[2].swapOnCooldown = true
TrinkDB.cooldownReplacements[11122] = 1490
Trink:RefreshItemBadges()
flush()
assert(marked(ContainerFrame1Item1) and not marked(unrelated), "a rule's chosen backup marks one bag copy")
`, 'badge scenarios');

run(`
local function refresh()
  Trink:RefreshItemBadges()
  flush()
end
gearLookups, bankLookups = 0, 0
TrinkDB.travelMount, TrinkDB.travelRun, TrinkDB.travelSwim = false, false, false
TrinkDB.items, TrinkDB.defaults, TrinkDB.travelItems = {}, {}, {}
local rules = TrinkDB.travelItems
refresh()
assert(marked(CharacterFeetSlot) and marked(ContainerFrame1Item6) and marked(ContainerFrame1Item4),
  "activity switches and trinket rules should not affect travel badges")
assert(gearLookups == 1 and bankLookups == 1, "one cached gear and bank lookup per refresh")

bags[0][1], bags[0][2], bags[0][5] = { id = 7052 }, { id = 273084 }, { id = 5001, enchant = 8737 }
local belt = { gearKey = "belt", slot = 6, bag = 0, bagSlot = 1, id = 7052 }
local cloak = { gearKey = "cloak", slot = 15, bag = 0, bagSlot = 2, id = 273084 }
local boots = { gearKey = "speed", slot = 8, bag = 0, bagSlot = 5, id = 5001 }
discovered = { belt, cloak, boots, discovered[1], discovered[2], discovered[3] }
rules.spurs, rules.speed = { ignored = true }, { enabled = false }
refresh()
assert(marked(ContainerFrame1Item5) and not marked(ContainerFrame1Item4),
  "disabled speed boots must stay marked without marking the ignored copy")
assert(marked(ContainerFrame1Item1) and marked(ContainerFrame1Item2), "swimming gear should be marked when off")

belt.unbound, cloak.pending, boots.unusable = true, true, "Needs training"
refresh()
assert(not marked(ContainerFrame1Item1) and not marked(ContainerFrame1Item2) and marked(ContainerFrame1Item5),
  "only explicitly configured gear keeps a badge while unbound, pending or unusable")
rules.speed, rules.belt = nil, { enabled = true }
refresh()
assert(not marked(ContainerFrame1Item5) and marked(ContainerFrame1Item1),
  "unusable gear needs a rule and explicitly added unbound gear should stay marked")
belt.unbound, cloak.pending, boots.unusable = nil, nil, nil
discovered[6] = nil
for _, gear in ipairs({ belt, cloak, boots }) do
  equipment[gear.slot], bags[gear.bag][gear.bagSlot] = bags[gear.bag][gear.bagSlot], nil
  gear.bag, gear.bagSlot, gear.equipped = nil, nil, true
end
badgeEvents.scripts.OnEvent(badgeEvents, "PLAYER_EQUIPMENT_CHANGED")
flush()
assert(marked(CharacterFeetSlot) and marked(CharacterWaistSlot) and marked(CharacterBackSlot),
  "travel badges should follow equipment to the character sheet")
assert(not marked(ContainerFrame1Item1) and not marked(ContainerFrame1Item2) and not marked(ContainerFrame1Item5))

local bank, copy = newBankButton(7, 5), newBankButton(6, 5)
BankFrame.BankPanel.active = { [bank] = true, [copy] = true }
bags[7][5], equipment[6], bags[6][5] = equipment[6], nil, { id = 7052 }
rules.belt.enabled = false
table.remove(discovered, 1)
bankGear = { { gearKey = "belt", bag = 7, bagSlot = 5, id = 7052 } }
refresh()
assert(marked(bank) and not marked(copy) and not marked(CharacterWaistSlot),
  "a disabled item's badge must follow the exact copy into the bank")
rules.belt.ignored = true
refresh()
assert(not marked(bank), "removing gear clears even a cached bank slot's badge")
rules.belt.ignored = nil
bankGear[1].bag = 6
refresh()
assert(not marked(bank) and marked(copy), "banked gear must follow a bank tab change")
TrinkDB.showItemBadges = false
gearLookups, bankLookups = 0, 0
refresh()
assert(not marked(copy) and not marked(CharacterFeetSlot) and gearLookups == 0 and bankLookups == 0,
  "hidden badges must not look up travel gear")
TrinkDB.showItemBadges = true
bags[0][1], equipment[11], equipment[12] = { id = 6321 }, { id = 273820 }, { id = 287043 }
equipment[5], equipment[16], bags[0][3] = { id = 13388 }, { id = 284101 }, { id = 281598 }
discovered = {
  { gearKey = "ring", bag = 0, bagSlot = 1, id = 6321 },
  { gearKey = "left", slot = 11, id = 273820 }, { gearKey = "right", slot = 12, id = 287043 },
  { gearKey = "chest", slot = 5, id = 13388 }, { gearKey = "weapon", slot = 16, id = 284101 },
  { gearKey = "neck", bag = 0, bagSlot = 3, id = 281598 },
}
refresh()
assert(marked(ContainerFrame1Item1) and marked(CharacterFinger0Slot) and marked(CharacterFinger1Slot),
  "mark eligible rings in bags and on both fingers")
assert(marked(CharacterChestSlot) and marked(ContainerFrame1Item3) and marked(CharacterMainHandSlot))
rules.left, rules.weapon = { ignored = true }, { ignored = true }
refresh()
assert(not marked(CharacterFinger0Slot) and not marked(CharacterMainHandSlot) and marked(CharacterFinger1Slot),
  "ignoring one worn ring should clear only its own badge")
`, 'travel gear badges');

for (const order of ['before Trink', 'after Trink', 'without overlay API']) {
  const runEUI = newFixture();
  const label = `EllesmereUI ${order}`;
  const register = `
EUI_Bags = {}
function EUI_Bags.RegisterItemOverlayIcon(name, callback)
  assert(type(name) == "string" and type(callback) == "function", "bad overlay registration")
  assert(not paintOverlay, "registered the overlay twice")
  paintOverlay = callback
end`;
  if (order !== 'after Trink') runEUI(order === 'before Trink' ? register : 'EUI_Bags = {}', label);
  runEUI(loadBadges, 'ItemBadges.lua');
  runEUI(`
local function send(event, addon)
  badgeEvents.scripts.OnEvent(badgeEvents, event, addon)
  flush()
end
table.insert(TrinkDB.items, { id = 400, environment = "off", enabled = true })
TrinkDB.favourites = { [500] = true }
TrinkDB.defaultCooldowns, TrinkDB.cooldownReplacements = { [100] = true }, { [100] = 600 }
createBank()
equipment[13], equipment[14], bags[0][2] = nil, nil, nil
bags[1][2], bags[1][3], bags[1][4] = { id = 400 }, { id = 500 }, { id = 300 }
bags[6], bags[7] = { { id = 200 } }, { { id = 100 }, { id = 600 }, { id = 900 } }
send("ADDON_LOADED", "Trink")
${order === 'after Trink' ? register + '\nsend("ADDON_LOADED", "EllesmereUIBags")' : ''}
send("ADDON_LOADED", "Blizzard_BankUI")
send("PLAYER_ENTERING_WORLD")
assert(marked(ContainerFrame1Item1), "EllesmereUI broke Blizzard badges")
if not EUI_Bags.RegisterItemOverlayIcon then return end
assert(paintOverlay, "missing EllesmereUI overlay")

local function newButton()
  local secure = CreateFrame()
  secure._textOverlay = CreateFrame()
  return setmetatable({}, { __index = secure,
    __newindex = function() error("wrote to a secure item button") end })
end
local function hasBadge(button)
  local textures = button._textOverlay.textures or {}
  assert(#textures <= 1, "allocated another texture on a pooled slot")
  return textures[1] and textures[1]:IsShown()
    and textures[1].texture == ContainerFrame1Item1.trinkItemBadge.texture or false
end

-- The bank reuses its data table. The grid and list also recycle buttons.
local data = {}
gearLookups, bankLookups = 0, 0
local function paint(button, bag, slot, id, link)
  data.bag, data.slot, data.itemLink = bag, slot, link
  data.info = id and { itemID = id } or nil
  paintOverlay(button, data)
end
local grid, list, bank = newButton(), newButton(), newButton()
paint(grid, 0, 1, 100)
paint(list, 1, 1, 100)
paint(bank, 7, 1, 100)
assert(hasBadge(grid) and marked(ContainerFrame1Item1) and not hasBadge(list) and not hasBadge(bank),
  "Blizzard and EllesmereUI must agree on the same physical copy")
paint(list, 0, 1, 100)
assert(hasBadge(grid) and hasBadge(list), "both views can show the same physical bag slot")
paint(list, 1, 2, 400)
paint(bank, 6, 1, 200)
assert(hasBadge(grid) and hasBadge(list) and hasBadge(bank), "default, Manual or disabled badge missing")
for _, button in ipairs({ grid, list, bank }) do
  local host = button._textOverlay
  local points = host.textures[1].points
  local corner, inner = points.BOTTOMRIGHT, points.TOPLEFT
  assert(corner and corner.host == host and corner.relative == "BOTTOMRIGHT"
    and inner and inner.host == host and inner.relative == "CENTER",
    "EllesmereUI badges should scale from the bottom right, clear of the item level")
end
paint(grid, 0, 5, 5001)
paint(list, 1, 3, 500)
paint(bank, 7, 2, 600)
assert(not hasBadge(grid) and hasBadge(list) and hasBadge(bank), "plain copy, favourite or backup mismatch")
paint(grid, 0, 4, 5001)
paint(list, 0, 0)
paint(bank, 6, 1, nil, "|cffffffff|Hitem:200:0|h[Disabled]|h|r")
assert(hasBadge(grid) and not hasBadge(list) and hasBadge(bank), "riding gear, placeholder or item link mismatch")
bags[0][4] = { id = 900 }
paint(grid, 0, 4, 900)
assert(not hasBadge(grid), "replacement item inherited the previous occupant's riding badge")
bags[0][4] = { id = 5001, enchant = 464 }
paint(list, 1, 4, 300)
paint(grid, 0, 1, 100)
assert(gearLookups == 0 and bankLookups == 0, "painting slots must reuse the existing gear scan")

-- Settings and draft changes must update existing icons without another paint.
local function refresh()
  Trink:RefreshItemBadges()
  flush()
end
equipment[13] = { id = 100 }
refresh()
assert(not hasBadge(grid) and marked(CharacterTrinket0Slot),
  "equipping another copy must clear stale EllesmereUI marks without waiting for a new paint")
equipment[13] = nil
refresh()
assert(hasBadge(grid) and not marked(CharacterTrinket0Slot), "refresh must reselect the original bag slot")
Trink.itemBadgesPreviewEnabled = false
refresh()
assert(not hasBadge(grid) and not hasBadge(bank), "badge preview left EllesmereUI icons visible")
Trink.itemBadgesPreviewEnabled = nil
refresh()
assert(hasBadge(grid) and hasBadge(bank) and not hasBadge(list), "preview lost per-slot data")
TrinkDB.showItemBadges = false
refresh()
assert(not hasBadge(grid) and not hasBadge(bank), "disabled badges still visible")
TrinkDB.showItemBadges, TrinkDB.favourites[300] = true, true
refresh()
assert(hasBadge(grid) and hasBadge(bank) and hasBadge(list), "enabling badges or starring a visible item failed")

local fresh = newButton()
combat = true
paint(fresh, 0, 3, 11122)
paint(bank, 7, 3, 900)
flush()
assert(not fresh._textOverlay.textures, "created a badge during combat")
combat = false
send("PLAYER_REGEN_ENABLED")
assert(hasBadge(fresh) and not hasBadge(bank), "combat recovery lost the latest pooled item")
TrinkDB.travelRun, TrinkDB.travelSwim, TrinkDB.travelMount = true, true, false
TrinkDB.travelItems = { spurs = { ignored = true }, bankBelt = { enabled = false } }
bags[0][2], bags[6][2], bags[7][2] = { id = 7052 }, { id = 7052 }, { id = 7052 }
table.insert(discovered, { gearKey = "boots", id = 5001, bag = 0, bagSlot = 5, slot = 8 })
table.insert(discovered, { gearKey = "belt", id = 7052, bag = 0, bagSlot = 2, slot = 6 })
bankGear = { { gearKey = "bankBelt", id = 7052, bag = 7, bagSlot = 2 } }
gearLookups, bankLookups = 0, 0
refresh()
paint(grid, 0, 5, 5001)
paint(list, 0, 2, 7052)
paint(bank, 6, 2, 7052)
assert(hasBadge(grid) and hasBadge(list) and not hasBadge(bank), "travel badges must match the detected item location")
paint(grid, 0, 4, 5001)
paint(bank, 7, 2, 7052)
assert(not hasBadge(grid) and hasBadge(bank) and gearLookups == 1 and bankLookups == 1,
  "pooled slots should reuse travel lookups and mark the disabled bank copy")
TrinkDB.travelSwim = false
refresh()
assert(hasBadge(list) and hasBadge(bank), "activity switches should not clear configured gear")
TrinkDB.travelItems.belt = { ignored = true }
bankGear = {}
refresh()
assert(not hasBadge(list) and not hasBadge(bank), "EllesmereUI retained removed travel gear")
`, label);
}

process.stdout.write('Item badges: Blizzard and EllesmereUI bags and bank, duplicates, equipment, transfers, deferred updates and settings passed.\n');
