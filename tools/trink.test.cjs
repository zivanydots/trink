const fs = require('node:fs');
const path = require('node:path');
global.window = global;
const fengari = require('./fengari-web.cjs');
const parse = require('./luaparse.cjs');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

const addonArgument = process.argv.find(arg => arg.startsWith('--addon-dir='));
const root = addonArgument ? path.resolve(addonArgument.slice('--addon-dir='.length))
  : path.resolve(__dirname, '../Trink');
const toc = fs.readFileSync(path.join(root, 'Trink.toc'), 'utf8');
if (!/^## Version: 0\.2\.63\s*$/m.test(toc)) throw new Error('Trink version must be 0.2.63');
if (/^Bindings\.xml\s*$/m.test(toc)) throw new Error('Forever loads root Bindings.xml automatically; do not list it in Trink.toc');
const bindings = fs.readFileSync(path.join(root, 'Bindings.xml'), 'utf8');
for (const slot of [1, 2]) {
  if (!bindings.includes(`CLICK TrinkSlot${slot}Button:LeftButton`)) {
    throw new Error(`Missing keybinding for TrinkSlot${slot}Button`);
  }
}
const files = toc
  .split(/\r?\n/).filter(name => name.endsWith('.lua'));

// WoW rejects functions with more than 60 upvalues at load time. Luaparse
// checks syntax only. Fengari's compiled prototypes include nested closures
// and the locals they capture through parents, plus Lua 5.3's extra _ENV.
function checkUpvalues(file, proto) {
  const count = proto.upvalues.filter(u => to_jsstring(u.name.getstr()) !== '_ENV').length;
  if (count > 60) {
    throw new Error(`${file}:${proto.linedefined} captures ${count} upvalues (WoW Lua 5.1 limit: 60)`);
  }
  for (const child of proto.p) checkUpvalues(file, child);
}

const compiler = lauxlib.luaL_newstate();
for (const file of files) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  parse.parse(source, { luaVersion: '5.1' });
  const result = lauxlib.luaL_loadbuffer(compiler, to_luastring(source), null, to_luastring('@' + file));
  if (result !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(compiler, -1)));
  checkUpvalues(file, lua.lua_topointer(compiler, -1).p);
  lua.lua_pop(compiler, 1);
}
lua.lua_close(compiler);
for (const file of ['Libs/LibStub.lua', 'Libs/CallbackHandler-1.0.lua',
  'Libs/LibDataBroker-1.1.lua', 'Libs/LibDBIcon-1.0.lua']) {
  if (!files.includes(file)) throw new Error(`Missing vendored minimap library: ${file}`);
}
const iconPath = path.join(root, 'Media/Icon.tga');
if (!fs.existsSync(iconPath) || fs.statSync(iconPath).size < 128) {
  throw new Error('Missing Trink minimap icon');
}

function run(state, source, name) {
  let result = lauxlib.luaL_loadbuffer(state, to_luastring(source), null, to_luastring(name));
  if (result !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(state, -1)));
  result = lua.lua_pcall(state, 0, 0, 0);
  if (result !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(state, -1)));
}

const wowMocks = `
Trink = {}
local now, timers, tickers = 0, {}, {}
tickerIntervals = {}
zone, subzone, instanceName, instanceType, instanceID = "Elwynn Forest", "", "", "none", nil
water, submerged, mounted, combat, taxi, deadOrGhost = false, false, false, false, false, false
ctrlHeld, shiftHeld, altHeld = false, false, false
inventory = { [13] = 200, [14] = 100 }
inventoryLinks = {}
speedCurrent, speedMaximum = 7, 7
cooldowns = { [13] = { 0, 0, 1 }, [14] = { 0, 0, 1 } }
bag = { 270226, 274648, 19141, 300 }
messages = {}
bindings = {}
savedBindingSet = nil
function GetBindingKey(action)
  local keys = {}
  for key, value in pairs(bindings) do if value == action then keys[#keys + 1] = key end end
  table.sort(keys)
  return keys[1], keys[2]
end
function GetBindingAction(key) return bindings[key] or "" end
function GetBindingName(action) return action end
function GetBindingText(key) return key end
function SetBindingClick(key, button, mouse)
  bindings[key] = "CLICK " .. button .. ":" .. mouse
  return true
end
function SetBinding(key, action) bindings[key] = action; return true end
function SaveBindings(set) savedBindingSet = set; return true end
function GetCurrentBindingSet() return 1 end
function IsKeyPressIgnoredForBinding(key) return key == "ESCAPE" end
function CreateKeyChordStringUsingMetaKeyState(key) return key end
function HideUIPanel(widget) widget:Hide() end
function CreateColor(...) return { ... } end
NUM_BAG_SLOTS = 4
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) messages[#messages + 1] = message end }
SlashCmdList = {}
GameTooltip = {
  SetOwner = function(self, owner, anchor, x, y)
    self.owner, self.anchor, self.offsetX, self.offsetY = owner, anchor, x, y
  end,
  GetOwner = function(self) return self.owner end,
  IsShown = function(self) return self.shown == true end,
  ClearLines = function(self) self.lines, self.doubleLines = "", {} end,
  SetText = function(self, value, r, g, b, alpha, wrap)
    assert(alpha == nil or type(alpha) == "number", "GameTooltip:SetText expected numeric alpha for " .. tostring(value))
    assert(wrap == nil or type(wrap) == "boolean", "GameTooltip:SetText expected boolean wrap")
    self.text, self.lines, self.doubleLines, self.link = value, "", {}, nil
    self.allLinesWhite = true
  end,
  SetHyperlink = function(self, link) self.link, self.lines = link, "" end,
  AddLine = function(self, line, r, g, b)
    self.lines = (self.lines or "") .. " | " .. line
    if r ~= 1 or g ~= 1 or b ~= 1 then self.allLinesWhite = false end
  end,
  AddDoubleLine = function(self, left, right)
    self.doubleLines[#self.doubleLines + 1] = { left, right }
  end,
  Show = function(self) self.shown = true end,
  Hide = function(self) self.shown = false end,
}
C_TooltipInfo = { GetItemByID = function(id)
  if id == 505 then
    local lines = {}
    for index = 1, 8 do lines[index] = { leftText = "Trinket detail " .. index } end
    -- Some tooltip providers append invisible rows. They must not force a
    -- scrollbar when all visible item details fit inside the default panel.
    for index = 9, 14 do lines[index] = { leftText = "", rightText = "" } end
    return { lines = lines }
  end
  if id == 503 or id == 504 then
    local lines = {}
    for index = 1, id == 503 and 8 or 14 do lines[index] = { leftText = "Trinket detail " .. index } end
    return { lines = lines }
  end
  return { lines = { { leftText = "item " .. id }, { leftText = "Item Level 47" },
    { leftText = "Binds when picked up" }, { leftText = "Trinket" },
    { leftText = "Use: Test effect " .. id } } }
end }
function GetTime() return now end
function GetZoneText() return zone end
function GetSubZoneText() return subzone end
function GetInstanceInfo() return instanceName, instanceType, 0, "", 5, 0, false, instanceID end
function GetInventoryItemID(_, slot) return inventory[slot] end
function GetInventoryItemLink(_, slot) return inventoryLinks[slot] end
function GetInventoryItemTexture(_, slot) return inventory[slot] and "icon-" .. inventory[slot] end
function GetUnitSpeed() return speedCurrent, speedMaximum end
function GetInventoryItemCooldown(_, slot)
  local value = cooldowns[slot] or { 0, 0, 0 }
  return value[1], value[2], value[3]
end
function CooldownFrame_Set(widget, start, duration, enabled)
  widget.cooldown = { start, duration, enabled }
  widget.cooldownUpdates = (rawget(widget, "cooldownUpdates") or 0) + 1
end
function InCombatLockdown() return combat end
function IsControlKeyDown() return ctrlHeld end
function IsShiftKeyDown() return shiftHeld end
function IsAltKeyDown() return altHeld end
function RegisterStateDriver(widget, state, rule)
  widget.stateDriver = { state = state, rule = rule }
end
function IsMounted() return mounted end
function UnitOnTaxi() return taxi end
function UnitIsDeadOrGhost(unit) assert(unit == "player"); return deadOrGhost end
function GetCursorInfo() return cursorKind, cursorID end
function GetCursorPosition() return cursorX or 900, cursorY or 600 end
function IsMouseButtonDown() return true end
function ToggleCharacter()
  characterOpens = (characterOpens or 0) + 1
  if CharacterFrame:IsShown() then CharacterFrame:Hide() else CharacterFrame:Show() end
end
function OpenAllBags() bagOpens = (bagOpens or 0) + 1 end
function CloseAllBags() bagCloses = (bagCloses or 0) + 1 end
function ClearCursor() cursorKind, cursorID = nil, nil end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
C_Unit = nil
function IsSwimming(unit) assert(unit == "player"); return water end
function IsSubmerged(unit) assert(unit == "player"); return submerged end
C_Map = { GetBestMapForUnit = function() return 42 end }
C_Container = {
  GetContainerNumSlots = function(bagID) return bagID == 0 and #bag or 0 end,
  GetContainerItemID = function(bagID, slot) return bagID == 0 and bag[slot] or nil end,
}
C_Item = {
  GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_TRINKET" end,
  GetItemNameByID = function(id) return "item " .. id end,
  GetItemIconByID = function(id) return "item-icon-" .. id end,
  EquipItemByName = function(id, slot)
    for index, value in ipairs(bag) do
      if value == id then
        table.remove(bag, index)
        if inventory[slot] then bag[#bag + 1] = inventory[slot] end
        inventory[slot] = id
        return
      end
    end
  end,
}
C_Timer = {
  After = function(delay, callback) timers[#timers + 1] = { time = now + delay, callback = callback } end,
  NewTicker = function(interval, callback)
    tickers[#tickers + 1] = callback
    tickerIntervals[#tickerIntervals + 1] = interval
    tick = function() for _, ticker in ipairs(tickers) do ticker() end end
  end,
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
function setTestTime(value) now = value end
widgets = {}
local Widget = {}
setmetatable(Widget, { __index = function(_, key)
  if type(key) == "string" and key:match("^[A-Z]") then return function() end end
end })
function Widget:RegisterEvent(event)
  self.events = rawget(self, "events") or {}
  self.events[event] = true
end
function Widget:RegisterUnitEvent(event, unit)
  assert(unit == "player")
  self:RegisterEvent(event)
end
function Widget:UnregisterEvent(event)
  if rawget(self, "events") then self.events[event] = nil end
end
function Widget:SetScript(name, callback)
  self.scripts[name] = callback
  if name == "OnEvent" then self.script = callback end
end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:HookScript(name, callback)
  local previous = self.scripts[name]
  self.scripts[name] = function(...)
    if previous then previous(...) end
    callback(...)
  end
end
function Widget:Show()
  if self.shown then return end
  self.shown = true
  if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide()
  if not self.shown then return end
  self.shown = false
  if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:IsShown() return self.shown end
function Widget:IsMouseOver() return self.mouseOver ~= false end
function Widget:SetShown(value) if value then self:Show() else self:Hide() end end
function Widget:SetFontString(label) self.fontString = label end
function Widget:GetFontString() return self.fontString or self end
function Widget:GetUnboundedStringWidth()
  local text, icons = (self.text or ""):gsub("|T.-|t", "")
  return #text * 6 + icons * 16
end
function Widget:SetText(value)
  self.text = value
  if self.fontString then self.fontString:SetText(value) end
end
function Widget:GetText() return self.text or "" end
function Widget:SetTextColor(...) self.textColor = { ... } end
function Widget:GetStringWidth() return #(self.text or "") * 6 end
function Widget:SetJustifyH(value) self.justifyH = value end
function Widget:SetChecked(value) self.checked = value end
function Widget:GetChecked() return self.checked end
function Widget:SetEnabled(value) self.enabled = value end
function Widget:IsEnabled() return self.enabled ~= false end
function Widget:EnableMouse(value) self.mouseEnabled = value end
function Widget:EnableMouseWheel(value) self.mouseWheelEnabled = value end
function Widget:SetAlpha(value) self.alpha = value end
function Widget:SetDesaturated(value) self.desaturated = value end
function Widget:CreateAnimationGroup()
  local group = { animations = {}, parent = self }
  function group:CreateAnimation(kind)
    local animation = { kind = kind }
    function animation:SetFromAlpha(value) self.fromAlpha = value end
    function animation:SetToAlpha(value) self.toAlpha = value end
    function animation:SetDuration(value) self.duration = value end
    function animation:SetSmoothing(value) self.smoothing = value end
    self.animations[#self.animations + 1] = animation
    return animation
  end
  function group:SetLooping(value) self.looping = value end
  function group:Play() self.playing = true end
  function group:Stop() self.playing = false end
  return group
end
function Widget:SetDefaultText(value) self.defaultText = value end
function Widget:SetupMenu(callback) self.menuSetup = callback end
function Widget:GenerateMenu()
  if not self.menuSetup then return end
  local root = { radios = {} }
  function root:CreateRadio(label, selected, select)
    self.radios[#self.radios + 1] = { label = label, selected = selected, select = select }
  end
  self.menuSetup(self, root)
  self.radios = root.radios
end
function Widget:SetAttribute(key, value)
  self.attributes = rawget(self, "attributes") or {}
  self.attributes[key] = value
end
function Widget:GetAttribute(key) return rawget(self, "attributes") and self.attributes[key] end
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:RegisterForDrag(...) self.dragButtons = { ... } end
function Widget:SetMovable(value) self.movable = value end
function Widget:EnableKeyboard(value) self.keyboardEnabled = value end
function Widget:SetPropagateKeyboardInput(value) self.propagateKeyboardInput = value end
function Widget:GetName() return self.name end
function Widget:GetParent() return self.parent end
function Widget:GetScale() return self.scale or 1 end
function Widget:StartMoving() self.movingStarts = (rawget(self, "movingStarts") or 0) + 1 end
function Widget:StopMovingOrSizing() self.movingStops = (rawget(self, "movingStops") or 0) + 1 end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:SetWidth(width) self.width = width end
function Widget:SetHitRectInsets(...) self.hitInsets = { ... } end
function Widget:SetHeight(height) self.height = height end
function Widget:GetWidth() return rawget(self, "width") or 280 end
function Widget:GetHeight() return rawget(self, "height") or 280 end
function Widget:GetStringHeight() return 14 end
function Widget:SetVerticalScroll(value) self.verticalScroll = value end
function Widget:GetVerticalScroll() return self.verticalScroll or 0 end
function Widget:GetEffectiveScale() return .9 end
function Widget:SetFrameLevel(value) self.frameLevel = value end
function Widget:SetFrameStrata(value) self.frameStrata = value end
function Widget:GetFrameStrata() return self.frameStrata end
function Widget:Raise() self.raiseCount = (self.raiseCount or 0) + 1 end
function Widget:IsMouseOver() return self.mouseOver == true end
function Widget:GetLeft() return 100 end
function Widget:GetTop() return 900 end
function Widget:SetPoint(point, relative, relativePoint, x, y)
  self.point, self.relative, self.relativePoint, self.anchorX, self.anchorY = point, relative, relativePoint, x, y
  self.points = rawget(self, "points") or {}
  self.points[#self.points + 1] = { point, relative, relativePoint, x, y }
end
function Widget:ClearAllPoints()
  self.point, self.relative, self.relativePoint, self.allPoints, self.points = nil, nil, nil, nil, nil
end
function Widget:SetAllPoints(target) self.allPoints = target end
function Widget:SetClampedToScreen(value) self.clampedToScreen = value end
function Widget:SetBackdrop(value) self.backdrop = value end
function Widget:SetBackdropColor(...) self.backdropColor = { ... } end
function Widget:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
function Widget:GetPoint() return self.point or "CENTER", nil, self.relativePoint or "CENTER", self.anchorX or 0, self.anchorY or 0 end
function Widget:SetTexture(value) self.texture = value end
function Widget:SetAtlas(value) self.atlas = value end
function Widget:GetTexture() return rawget(self, "texture") end
function Widget:SetColorTexture(...) self.color = { ... } end
function Widget:SetTexCoord(...) self.texCoord = { ... } end
function Widget:AddMaskTexture(value) self.mask = value end
function Widget:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
function Widget:GetValue() return self.value end
function Widget:SetMinMaxValues(low, high) self.minValue, self.maxValue = low, high end
function Widget:SetValueStep(step) self.valueStep = step end
function Widget:SetObeyStepOnDrag(value) self.obeyStepOnDrag = value end
function Widget:HasFocus() return false end
function Widget:GetFrameLevel() return rawget(self, "frameLevel") or 1 end
local function makeWidget()
  local widget = setmetatable({ scripts = {}, shown = true }, { __index = Widget })
  widgets[#widgets + 1] = widget
  return widget
end
function Widget:CreateTexture() local value = makeWidget(); value.parent = self; return value end
function Widget:CreateMaskTexture() local value = makeWidget(); value.parent = self; return value end
function Widget:CreateFontString() local value = makeWidget(); value.parent = self; return value end
frame = makeWidget()
UIParent = makeWidget()
UIParent:SetSize(1920, 1080)
CharacterFrame = makeWidget()
CharacterFrame:Hide()
settingsCategories = {}
Settings = {
  RegisterCanvasLayoutCategory = function(page, name)
    local category = { page = page, name = name, subcategories = {} }
    settingsCategories[#settingsCategories + 1] = category
    return category
  end,
  RegisterCanvasLayoutSubcategory = function(category, page, name)
    local subcategory = { parent = category, page = page, name = name }
    category.subcategories[#category.subcategories + 1] = subcategory
    return subcategory
  end,
  RegisterAddOnCategory = function(category) category.registered = true end,
}
local coreCreated = false
function CreateFrame(_, name, parent, template)
  if not parent and not coreCreated then coreCreated = true; return frame end
  local widget = makeWidget()
  if name then _G[name] = widget end
  widget.name = name
  widget.parent = parent
  widget.template = template
  if template == "BasicFrameTemplateWithInset" then
    widget.TitleText = makeWidget()
    widget.CloseButton = makeWidget()
    widget.CloseButton.parent = widget
  end
  if template == "UIPanelScrollFrameTemplate" then widget.ScrollBar = makeWidget() end
  if template == "OptionsSliderTemplate" and name then
    _G[name .. "Low"] = makeWidget()
    _G[name .. "High"] = makeWidget()
    _G[name .. "Text"] = makeWidget()
  end
  return widget
end
local brokers = {}
local minimapIcons = {}
local dataBroker = {
  NewDataObject = function(_, name, data)
    brokers[name] = data
    return data
  end,
}
local dbIcon = {
  Register = function(_, name, broker, database)
    local button = makeWidget()
    button:Hide()
    minimapIcons[name] = { broker = broker, database = database, button = button }
  end,
  GetMinimapButton = function(_, name)
    return minimapIcons[name] and minimapIcons[name].button
  end,
  Show = function(_, name)
    local record = minimapIcons[name]
    if record then record.button:Show() end
  end,
  Hide = function(_, name)
    local record = minimapIcons[name]
    if record then record.button:Hide() end
  end,
}
function LibStub(name)
  if name == "LibDataBroker-1.1" then return dataBroker end
  if name == "LibDBIcon-1.0" then return dbIcon end
end
local function menuItems()
  local menu = { order = {}, titles = {}, titleAt = {}, tooltips = {} }
  local function description(label, option)
    function option:SetTooltip(callback) menu.tooltips[label] = callback end
    return option
  end
  function menu:CreateTitle(name)
    self.title = self.title or name
    self.titles[#self.titles+1] = name
    self.titleAt[#self.order+1] = name
  end
  function menu:SetScrollMode(height) self.scrollHeight = height end
  function menu:CreateCheckbox(label, selected, toggle)
    self.order[#self.order+1] = label
    self[label] = { selected = selected, toggle = toggle }
    return self[label]
  end
  function menu:CreateRadio(label, selected, choose)
    self.order[#self.order+1] = label
    self[label] = { selected = selected, choose = choose }
    return description(label, self[label])
  end
  function menu:CreateDivider() self.order[#self.order+1] = "-" end
  function menu:CreateButton(label, choose)
    self.order[#self.order+1] = label
    local child = menuItems()
    self[label] = choose or child
    return description(label, child)
  end
  return menu
end
function contextMenu(widget, trigger, mouse)
  local saved, menu = MenuUtil
  MenuUtil = { CreateContextMenu = function(owner, build)
    assert(owner == widget)
    menu = menuItems()
    build(owner, menu)
  end }
  widget.scripts[trigger](widget, mouse)
  MenuUtil = saved
  return menu
end
function defaultMenu(preview)
  local id = Trink.db.defaults[preview.slot]
  local menu = contextMenu(preview, "OnMouseUp", "RightButton")
  assert(Trink.db.defaults[preview.slot] == id, "right-click should not clear a default")
  return menu
end
function menuItemLabel(id)
  return "|T" .. C_Item.GetItemIconByID(id) .. ":16:16|t  " .. C_Item.GetItemNameByID(id)
end
function checkCooldownHover(widget, sentence)
  widget.scripts.OnEnter(widget)
  assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == widget)
  assert(#GameTooltip.doubleLines == 0, "use a sentence instead of cooldown fields")
  local _, count = GameTooltip.lines:gsub("cooldown", "")
  assert(count == (sentence and 1 or 0) and (not sentence or GameTooltip.lines:find(" | " .. sentence, 1, true))
    and not GameTooltip.lines:find(" After use,", 1, true), GameTooltip.lines)
  if GameTooltip.lines:find("Left-click to toggle", 1, true) then
    local intro = sentence and " | " .. sentence .. " |   | " or " | "
    assert(GameTooltip.lines:find(intro .. "Left-click to toggle", 1, true) == 1, GameTooltip.lines)
  elseif GameTooltip.lines:find("Click to edit this rule.", 1, true) then
    assert(GameTooltip.lines:find(" |   | Click to edit this rule.", 1, true), GameTooltip.lines)
  end
  assert(not GameTooltip.lines:find("instead of", 1, true), GameTooltip.lines)
  widget.scripts.OnLeave(widget)
end
function checkChoiceTooltip(menu, expected)
  local label = "Let Trink choose"
  GameTooltip:SetText(label)
  menu.tooltips[label](GameTooltip)
  local prefix = " | Trink checks matching rules first, then your slot's default."
    .. " | Swaps wait for combat and the active effect to end. | Currently eligible | "
  assert(GameTooltip.text == label and GameTooltip.lines:sub(1, #prefix) == prefix
    and not GameTooltip.allLinesWhite, GameTooltip.lines)
  local result = GameTooltip.lines:sub(#prefix + 1)
  assert(result ~= "" and (not expected or result == expected), GameTooltip.lines)
  return result
end
function checkItemHover(menu, label, id, detail)
  if menu["Let Trink choose"] then assert(menu.tooltips["Let Trink choose"], "the bar also explains Let Trink choose") end
  GameTooltip:SetText("previous item")
  menu.tooltips[label](GameTooltip)
  assert(GameTooltip.text == C_Item.GetItemNameByID(id) and not GameTooltip.link
    and GameTooltip.lines:find(detail, 1, true), "hover shows details for just this trinket")
end
function clearDefault(preview)
  defaultMenu(preview)["Clear slot"]()
end
`;

function mockWorld() {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  run(state, wowMocks, 'mock WoW API');
  for (const file of files) {
    if (/^Libs\//i.test(file)) continue; // vendor code is syntax-checked; integration uses the mocks above
    const source = fs.readFileSync(path.join(root, file), 'utf8');
    run(state, `assert(load(${JSON.stringify(source)}, ${JSON.stringify('@' + file)}))('Trink', Trink)`, file);
  }
  return state;
}

for (const testFile of ['travel-loadout.test.lua', 'gear-trinket-badge.test.lua', 'mouse-wheel.test.lua', 'discovery.test.lua', 'bank-discovery.test.lua']) {
  const world = mockWorld();
  try {
    run(world, fs.readFileSync(path.join(__dirname, testFile), 'utf8'), '@' + testFile);
  } finally {
    lua.lua_close(world);
  }
}

// Isolate delayed inventory updates, pending timers and failed requests from the UI scenarios.
for (const scenario of ['event', 'bag', 'late', 'early', 'silent', 'unconfirmed']) {
  const movement = mockWorld();
  try {
    run(movement, `
local scenario = "${scenario}"
local clasp, pouch, shard = 260308, 276744, 20534
inventory[13], inventory[14] = pouch, shard
bag, speedCurrent = { clasp }, 0
TrinkDB = { defaults = { [13] = pouch, [14] = shard },
  items = { { id = clasp, environment = "movement", slotMode = "auto",
    enabled = true, movementDelay = 2 } } }
frame.script(frame, "ADDON_LOADED", "Trink")
local barEvents
for _, widget in ipairs(widgets) do
  if widget ~= frame and rawget(widget, "events") and widget.events.ADDON_LOADED then
    widget.scripts.OnEvent(widget, "ADDON_LOADED", "Trink")
    if widget.events.PLAYER_EQUIPMENT_CHANGED then barEvents = widget end
  end
end
advance(1.25)
local plan, preview = Trink:PreviewRulePair(Trink.db.items[1])
assert(not plan[13] and plan[14] == Trink.db.items[1] and preview[13] == pouch and preview[14] == clasp,
  "Clasp preview keeps Zarla's Snack Pouch and replaces Abyss Shard when both defaults have Use")
SlashCmdList.TRINK("timing")
assert(#messages == 1 and messages[1]:find("No Movement swap requested"))
messages = {}
local slot1, slot2 = Trink.barButtons[13], Trink.barButtons[14]
local equip, requests = C_Item.EquipItemByName, 0
local function equipmentEvent()
  frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", 14)
  barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 14)
end
local function unchanged()
  assert(slot2.itemID == shard and slot2.icon.texture == "icon-20534" and Trink.db.managed[14] == shard,
    "never show or record a requested Clasp until inventory confirms it")
  assert(#messages == 0, "never announce an unconfirmed swap")
end
local function confirmed()
  assert(inventory[13] == pouch and slot1.itemID == pouch and slot1.icon.texture == "icon-276744")
  assert(slot2.itemID == clasp and slot2.icon.texture == "icon-260308"
    and not Trink.pending and Trink.db.managed[14] == clasp,
    scenario .. ": confirmed Clasp should already be visible on the bar")
end
local start = GetTime()
C_Item.EquipItemByName = function(id, slot)
  requests = requests + 1
  assert(id == clasp and slot == 14 and GetTime() - start == 2, "Clasp request at the configured delay")
end
speedCurrent = 7
frame.script(frame, "PLAYER_STARTED_MOVING")
advance(2)
assert(requests == 1 and Trink.pending)
if scenario == "early" then equipmentEvent() end
unchanged()
advance(.08)
if scenario ~= "unconfirmed" then equip(clasp, 14) end
local delayed = scenario == "silent" or scenario == "early"
if scenario == "event" then equipmentEvent()
elseif not delayed then frame.script(frame, "BAG_UPDATE_DELAYED") end
if scenario == "unconfirmed" then
  advance(.25)
  tick()
  unchanged()
  SlashCmdList.TRINK("timing")
  assert(messages[1]:find("confirmed not seen, icon not seen", 1, true))
else
  if delayed then advance(.1) end
  confirmed()
  if scenario == "late" then
    advance(.92)
    equipmentEvent()
  end
  advance(1.5)
  confirmed()
  assert(requests == 1 and #messages == 1 and messages[1]:find("|Hitem:260308|h", 1, true),
    scenario .. ": late events and fallback timers cannot repeat the swap or its report")
  SlashCmdList.TRINK("timing")
  local time = delayed and "2.15s" or "2.08s"
  assert(messages[2]:find("timer 0.00s, requested 2.00s, confirmed " .. time .. ", icon " .. time, 1, true),
    "timing should retain the earliest real confirmation and icon update: " .. messages[2])
  C_Item.EquipItemByName, speedCurrent = equip, 0
  frame.script(frame, "PLAYER_STOPPED_MOVING")
  advance(1.1)
  assert(slot1.itemID == pouch and slot2.itemID == shard and slot2.icon.texture == "icon-20534" and not Trink.pending,
    scenario .. ": restore the original artwork without depending on another equipment event")
  SlashCmdList.TRINK("timing")
  assert(messages[#messages] == messages[2], "timing remains available after stopping")
end
`, 'Clasp confirmation: ' + scenario);
  } finally {
    lua.lua_close(movement);
  }
}

// Start with a recommended creature rule and edit it through the same menus as the player.
const targetEditorUI = mockWorld();
try {
  run(targetEditorUI, `
local lichbane, pouch = 275347, 276744
local itemName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function(id)
  return id == lichbane and "Lichbane" or id == pouch and "Zarla's Snack Pouch" or itemName(id)
end
bag = { lichbane, pouch }
TrinkDB = { items = { { id = lichbane, environment = "undead", slotMode = "auto" } } }
local function click(widget) widget.scripts.OnClick(widget) end
local function menu(widget) return contextMenu(widget, "OnClick", "LeftButton") end
local function open()
  frame.script(frame, "ADDON_LOADED", "Trink")
  Trink:TogglePanel()
  click(TrinkOptions.rows[1].rule)
  assert(not Trink:OptionsDirty())
  return TrinkOptions.ruleEditor
end
local editor = open()
local function addDungeon(name)
  click(editor.tabs.dungeon)
  editor.extraPlace:SetText(name)
  click(editor.add)
end
local function summary(text) assert(editor.summary.text == text, editor.summary.text) end
local anywhere = "Equip Lichbane when targeting Undead anywhere."
local include = "Only in selected locations"
local exclude = "Except in selected locations"
local mixed = "Include and exclude locations"
assert(editor.kind.text == "Targeting a creature" and editor.biome:IsShown() and editor.biome.text == "Undead")
assert(editor.locationMode.text == "No extra locations" and not editor.extraPlace:IsShown()
  and not editor.tableBacking:IsShown() and #editor.configured == 0)
summary(anywhere)
local choices = menu(editor.locationMode)
assert(#choices.order == 3 and choices["No extra locations"] and choices[include] and choices[exclude])
choices[include]()
assert(editor.extraPlace:IsShown() and not editor.extraNegative:IsShown() and not Trink:OptionsDirty(),
  "opening the optional picker does not edit the rule")
choices[exclude]()
assert(editor.locationMode.text == include, "ignore a stale mode selection")
addDungeon("Scholomance")
summary("Equip Lichbane when targeting Undead in Scholomance.")
addDungeon("Stratholme")
local pair = "Equip Lichbane when targeting Undead in Scholomance or Stratholme."
summary(pair)
do
  local rule = TrinkOptions.rows[1].rule
  rule.scripts.OnEnter(rule)
  assert(GameTooltip.lines == " | " .. pair .. " |   | Click to edit this rule.",
    "the list tooltip uses the editor sentence without repeating the target or locations")
  rule.scripts.OnLeave(rule)
end
assert(#editor.configured == 2 and #TrinkDB.items[1].extraPlaces == 0)
menu(editor.cooldownReplacement)[menuItemLabel(pouch)].choose()
assert(editor.summary.text:find("Zarla's Snack Pouch", 1, true))
menu(editor.cooldownReplacement)["Let Trink choose"].choose()
assert(editor.summary.text:find("let Trink choose", 1, true))
menu(editor.cooldownReplacement)["Keep equipped"].choose()
summary(pair)
menu(editor.locationMode)[exclude]()
assert(not editor.extraNegative:IsShown() and Trink.db.items[1].extraPlaces[1].negative
  and Trink.db.items[1].extraPlaces[2].negative and editor.summary.text:find("except in Scholomance", 1, true))
menu(editor.locationMode)[include]()
summary(pair)
menu(editor.locationMode)[mixed]()
editor.extraNegative:SetChecked(true)
addDungeon("Dire Maul")
assert(editor.summary.text:find("except in Dire Maul", 1, true))
click(editor.done)
assert(#TrinkDB.items[1].extraPlaces == 0, "Done only edits the draft")
assert(Trink:FinishOptions(true))
editor = open()
assert(editor.locationMode.text == mixed and editor.extraNegative:IsShown() and #editor.configured == 3)
assert(not Trink.db.items[1].extraPlaces[1].negative and Trink.db.items[1].extraPlaces[3].negative)
menu(editor.locationMode)["No extra locations"]()
summary(anywhere)
assert(#Trink.db.items[1].extraPlaces == 0 and not editor.tableBacking:IsShown() and not editor.extraPlace:IsShown())
menu(editor.locationMode)[mixed]()
assert(not Trink:OptionsDirty() and #editor.configured == 3 and editor.configured[3].negative,
  "restore mixed choices directly after collapsing the location list")
menu(editor.locationMode)["No extra locations"]()
assert(Trink:FinishOptions(false))
assert(#TrinkDB.items[1].extraPlaces == 3 and TrinkDB.items[1].extraPlaces[3].negative,
  "discarding a change to No extra locations keeps saved mixed locations intact")
`, 'Live target rule summary, location modes and cooldown choices');
} finally {
  lua.lua_close(targetEditorUI);
}

// Start with an empty item cache so a passive or uncached item cannot inherit
// the previously edited trinket's cooldown picker in the shared rule editor.
const cooldownUI = mockWorld();
try {
  run(cooldownUI, `
local banana, icon, watch, luffa, delayed, pouch = 270226, 270276, 2820, 19141, 600, 276744
local tooltip, loaded = C_TooltipInfo.GetItemByID, false
C_TooltipInfo.GetItemByID = function(id)
  if id == icon then return { lines = { { leftText = "Icon" }, { leftText = "Equip: Passive" } } } end
  if id == delayed and not loaded then return { lines = { { leftText = "Loading" } } } end
  return tooltip(id)
end
bag = { banana, icon, watch, luffa, delayed, pouch }
TrinkDB = { items = {
  { id = banana, environment = "forest", slotMode = "auto" },
  { id = icon, environment = "forest", slotMode = "auto" },
  { id = watch, environment = "movement", slotMode = "auto" },
  { id = luffa, environment = "cleanse", slotMode = "auto" },
  { id = delayed, environment = "water", slotMode = "auto" },
} }
local function click(button) button.scripts.OnClick(button) end
local function open()
  frame.script(frame, "ADDON_LOADED", "Trink")
  Trink:TogglePanel()
  click(TrinkOptions.rows[1].rule)
  assert(not Trink:OptionsDirty())
end
open()
local editor, save = TrinkOptions.ruleEditor, TrinkOptions.saveButton
local picker, label, pouchName = editor.cooldownReplacement, editor.replacementLabel, menuItemLabel(pouch)
local function choices(expected)
  local menu = contextMenu(picker, "OnClick", "LeftButton")
  assert(menu.title == "When on cooldown" and #menu.titles == 2 and menu.titleAt[3] == "Swap to..."
    and menu.order[1] == "Keep equipped" and menu.order[2] == "Let Trink choose" and not menu[menu.title],
    "the rule picker opens directly onto the cooldown choices")
  if expected then
    assert(menu[expected] and menu[expected].selected(), "expected the selected rule option " .. expected)
    for _, item in ipairs(menu.order) do
      assert(menu[item].choose and (not not menu[item].selected()) == (item == expected), "exactly one rule option must be selected")
    end
  end
  return menu
end
local function checkPickerPlacement()
  assert(label:IsShown() and label:GetText() == "When on cooldown" and picker:IsShown()
    and label.anchorX == 12 and picker.anchorX == 149 and picker.anchorX > label.anchorX + label:GetStringWidth()
    and math.abs(label.anchorY - picker.anchorY) <= 8
    and picker.anchorX + picker.width <= editor.width - 12 and picker.width <= 320
    and picker.anchorY < editor.topDivider.anchorY and picker.anchorY - picker.height > -editor.height,
    "the cooldown control stays on one row below the equip condition and location section")
  assert(picker.label and picker.label:GetText() == picker:GetText()
    and picker.width == math.min(320, math.ceil(picker.label:GetUnboundedStringWidth()) + 20)
    and picker.label.width == picker.width - 20,
    "the clickable value fits its text and reserves room for the dropdown arrow")
  local speed = editor.showMovementSpeed
  if speed:IsShown() then
    assert(speed.anchorX == 12 and speed.anchorY < editor.topDivider.anchorY
      and (speed.anchorY - speed.height >= picker.anchorY or picker.anchorY - picker.height >= speed.anchorY),
      "a custom Stopwatch keeps its speed checkbox separate from the cooldown picker")
  end
end
assert(not editor.swapOnCooldown and picker:GetText() == "Keep equipped",
  "a single compact picker replaces the checkbox and starts Keep equipped")
checkPickerPlacement()
local offWidth = picker.width
local function checkPickerColour(green, blue)
  local color = picker.label.textColor
  assert(color and color[1] == 1 and color[2] == green and color[3] == blue,
    "the cooldown value is white at rest and gold while hovered")
end
checkPickerColour(1, 1)
picker.scripts.OnEnter(picker)
checkPickerColour(.82, 0)
assert(GameTooltip:GetOwner() == picker and GameTooltip.text == label:GetText()
  and GameTooltip.lines ~= "" and GameTooltip.allLinesWhite)
picker.scripts.OnLeave(picker)
checkPickerColour(1, 1)
assert(not GameTooltip:IsShown())
picker.scripts.OnEnter(picker)
picker:Hide()
checkPickerColour(1, 1)
assert(not GameTooltip:IsShown(), "hiding a hovered picker dismisses its help")
picker:Show()
do
  local original = bag
  bag = { banana }
  local empty = contextMenu(picker, "OnClick", "LeftButton")
  assert(#empty.titles == 1 and empty.title == "When on cooldown" and #empty.order == 2,
    "omit the Swap to heading when there are no replacements")
  bag = original
end
local menu = choices("Keep equipped")
assert(menu[pouchName] and not menu[menuItemLabel(banana)] and not menu[C_Item.GetItemNameByID(banana)],
  "a rule can pick a bag trinket without a rule, but never itself")
assert(#menu.order == 7)
for index, id in ipairs({ luffa, icon, pouch, watch, delayed }) do
  assert(menu.order[index + 2] == menuItemLabel(id), "the rule picker lists trinkets alphabetically with icons")
end
checkItemHover(menu, menuItemLabel(icon), icon, "Equip: Passive")
checkItemHover(menu, pouchName, pouch, "Use: Test effect " .. pouch)
checkChoiceTooltip(menu)
combat = true
menu["Let Trink choose"].choose()
menu[pouchName].choose()
combat = false
assert(not Trink.db.items[1].swapOnCooldown and not Trink.db.cooldownReplacements[banana]
  and not Trink:OptionsDirty() and picker:GetText() == "Keep equipped", "combat locks an open rule picker")
choices("Keep equipped")["Let Trink choose"].choose()
assert(Trink.db.items[1].swapOnCooldown and not TrinkDB.items[1].swapOnCooldown and save.enabled
  and picker:GetText() == "Let Trink choose" and not Trink.db.cooldownReplacements[banana])
local automaticWidth = picker.width
assert(automaticWidth > offWidth, "the picker widens from Keep equipped to Let Trink choose")
checkPickerPlacement()
choices("Let Trink choose")["Keep equipped"].choose()
assert(Trink:OptionsDirty() and save.enabled and Trink.db.items[1].restoreDefault == false,
  "explicit Keep equipped overrides future global changes")
choices("Keep equipped")[pouchName].choose()
assert(picker:GetText() == pouchName and Trink.db.items[1].swapOnCooldown and not TrinkDB.items[1].swapOnCooldown
  and Trink.db.cooldownReplacements[banana] == pouch and not TrinkDB.cooldownReplacements[banana],
  "choosing the Pouch directly from Keep equipped enables the editable Banana rule")
checkPickerPlacement()
assert(picker.width > offWidth and picker.width < automaticWidth,
  "size the picker to the short item name and icon even when Let Trink choose is longer")
local previousName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function(id)
  if id == pouch then return string.rep("Long item name ", 5) end
  return previousName(id)
end
editor:Refresh()
checkPickerPlacement()
assert(picker.width == 320, "long names use the available width without displacing the arrow")
C_Item.GetItemNameByID = previousName
editor:Refresh()
local getIcon, secret = C_Item.GetItemIconByID, {}
function issecretvalue(value) return value == secret end
C_Item.GetItemIconByID = function(id)
  if id == pouch then return secret end
  if id ~= icon then return getIcon(id) end
end
local fallback = choices()
assert(fallback[C_Item.GetItemNameByID(icon)] and fallback[C_Item.GetItemNameByID(pouch)],
  "when an icon is missing or private the item name remains selectable")
editor:Refresh()
assert(picker:GetText() == C_Item.GetItemNameByID(pouch), "the selected option also tolerates private icons")
C_Item.GetItemIconByID, issecretvalue = getIcon, nil
editor:Refresh()
local ruleTypes = contextMenu(editor.kind, "OnClick", "LeftButton")
assert(ruleTypes.title == "Location" and editor.biome:IsShown() and not editor.resetRule:IsShown()
  and picker:GetText() == pouchName, "opening the recommended rule menu leaves the cooldown choice in place")
ruleTypes["In a specific biome"]()
assert(editor.biome:IsShown() and editor.biome:GetText() == "Forest & Grassland"
  and editor.biome.label.width + 20 == editor.biome.width and picker:GetText() == pouchName
  and not editor.resetRule:IsShown(), "choosing the current rule type leaves its recommendation intact")
contextMenu(editor.biome, "OnClick", "LeftButton")["Marsh & Swamp"]()
assert(editor.resetRule:IsShown() and picker:GetText() == pouchName,
  "changing the biome directly preserves the chosen trinket and enables reset")
checkPickerPlacement()
click(editor.resetRule)
assert(editor.biome:GetText() == "Forest & Grassland" and picker:GetText() == pouchName)
checkPickerPlacement()
click(editor.done)
assert(not TrinkDB.items[1].swapOnCooldown and not TrinkDB.cooldownReplacements[banana], "Done alone must not commit a rule")
click(save)
assert(TrinkDB.items[1].swapOnCooldown and TrinkDB.cooldownReplacements[banana] == pouch and not Trink:OptionsDirty())
Trink:FinishOptions(false)
open()
assert(Trink.db.items[1].swapOnCooldown and picker:IsShown() and picker:GetText() == pouchName,
  "the per-item settings survive saving and reloading")
choices(pouchName)["Let Trink choose"].choose()
assert(Trink.db.items[1].swapOnCooldown and not Trink.db.cooldownReplacements[banana]
  and picker:GetText() == "Let Trink choose" and save.enabled,
  "Let Trink choose restores the old replacement behaviour without disabling cooldown swapping")
choices("Let Trink choose")[pouchName].choose()
assert(not Trink:OptionsDirty())
local stale = choices(pouchName)
click(editor.done)
stale["Keep equipped"].choose()
assert(not Trink:OptionsDirty(), "closing the rule editor invalidates its open picker")
for i = 2, 5 do
  click(TrinkOptions.rows[i].rule)
  assert(not label:IsShown() and not picker:IsShown(), "hide cooldown swapping for passive, self-managed and unknown effects")
  stale["Let Trink choose"].choose()
  assert(not contextMenu(picker, "OnClick", "LeftButton"), "an unsupported item cannot open a stale picker")
  assert(not Trink:OptionsDirty(), "a stale click cannot edit an unsupported rule")
  if i == 5 then
    assert(editor.events.GET_ITEM_INFO_RECEIVED)
    loaded = true
    editor.scripts.OnEvent(editor, "GET_ITEM_INFO_RECEIVED", banana, true)
    assert(not picker:IsShown(), "ignore unrelated item data")
    editor.scripts.OnEvent(editor, "GET_ITEM_INFO_RECEIVED", delayed, true)
    assert(picker:IsShown() and label:IsShown() and picker:GetText() == "Keep equipped" and not editor.events.GET_ITEM_INFO_RECEIVED,
      "show the independent option when item data arrives and stop watching the event")
  end
  click(editor.done)
end
click(TrinkOptions.rows[1].rule)
choices(pouchName)["Keep equipped"].choose()
assert(picker:GetText() == "Keep equipped" and picker.width == offWidth and not Trink.db.items[1].swapOnCooldown
  and not Trink.db.cooldownReplacements[banana] and TrinkDB.items[1].swapOnCooldown
  and TrinkDB.cooldownReplacements[banana] == pouch and save.enabled, "Keep equipped clears the draft choice and opt-in")
click(editor.done)
click(TrinkOptions.rows[3].rule)
contextMenu(editor.kind, "OnClick", "LeftButton")["In a specific biome"]()
assert(editor.biome:IsShown() and editor.showMovementSpeed:IsShown() and picker:GetText() == "Keep equipped")
checkPickerPlacement()
choices("Keep equipped")["Let Trink choose"].choose()
assert(Trink.db.items[3].swapOnCooldown and not Trink.db.items[1].swapOnCooldown)
checkPickerPlacement()
stale[pouchName].choose()
assert(not Trink.db.cooldownReplacements[watch] and picker:GetText() == "Let Trink choose",
  "a menu opened for the Banana cannot set a different rule's replacement")
choices("Let Trink choose")[pouchName].choose()
assert(Trink.db.cooldownReplacements[watch] == pouch)
checkPickerPlacement()
Trink:FinishOptions(false)
assert(TrinkDB.items[1].swapOnCooldown and not TrinkDB.items[3].swapOnCooldown,
  "discarding the opt-out restores the saved setting on that trinket alone")
assert(TrinkDB.cooldownReplacements[banana] == pouch and not TrinkDB.cooldownReplacements[watch],
  "discarding restores saved replacement choices")
do
  local shard = 20534
  inventory = { [13] = banana, [14] = shard }
  bag = { icon, pouch }
  C_Item.GetItemCooldown = function() return 0, 0, 1 end
  TrinkDB = { defaults = { [13] = pouch, [14] = shard }, restoreDefaultsAfterUse = true,
    items = { { id = banana, environment = "zone", zoneName = "Elwynn Forest", slotMode = "fixed", slot = 13 },
              { id = icon, environment = "forest", slotMode = "fixed", slot = 13 } } }
  open()
  local first = Trink.db.items[1]
  local function pick() return contextMenu(picker, "OnClick", "LeftButton") end
  local label = "Re-equip " .. pouchName
  local auto = "Let Trink choose"
  local rule = TrinkOptions.rows[1].rule
  local swap = "When on cooldown, Trink will swap to "
  assert(pick()[label].selected() and picker:GetText() == label and first.restoreDefault == nil,
    "the inherited setting shows the fixed slot's icon and default")
  checkCooldownHover(rule, swap .. pouchName .. ".")
  checkCooldownHover(TrinkOptions.rows[2].rule, nil)
  bag = { icon }
  checkCooldownHover(rule, nil)
  bag = { icon, pouch }
  checkChoiceTooltip(pick(), menuItemLabel(icon))
  assert(not Trink:OptionsDirty() and not Trink.cooldownSwaps and inventory[13] == banana)
  pick()[auto].choose()
  checkCooldownHover(rule, swap .. menuItemLabel(icon) .. ".")
  checkCooldownHover(TrinkOptions.rows[1].iconHit, swap .. menuItemLabel(icon) .. ".")
  Trink.db.items[2].enabled = false
  checkChoiceTooltip(pick(), pouchName)
  checkCooldownHover(rule, swap .. pouchName .. ".")
  bag = { icon }
  checkChoiceTooltip(pick(), "None.")
  checkCooldownHover(rule, nil)
  bag = { icon, pouch }
  Trink.db.items[2].enabled = true
  pick()["Keep equipped"].choose()
  assert(first.restoreDefault == false and pick()["Keep equipped"].selected())
  checkCooldownHover(rule, nil)
  pick()[label].choose()
  assert(first.restoreDefault and not first.swapOnCooldown and not Trink.db.cooldownReplacements[banana])
  first.slotMode = "auto"
  editor:Refresh()
  local both = pick()["Re-equip " .. pouchName .. " or " .. menuItemLabel(shard)]
  assert(both and both.selected(), "Auto shows the names and icons of both defaults")
  Trink.db.items[2].enabled = false
  checkCooldownHover(rule, swap .. pouchName .. ".")
  Trink.db.items[2].enabled = true
  pick()[auto].choose()
  assert(pick()[auto].selected() and not Trink:RestoreSlotDefault(first))
  first.slotMode = "fixed"
  editor:Refresh()
  pick()[pouchName].choose()
  checkCooldownHover(rule, swap .. pouchName .. ".")
  first.enabled = false
  checkCooldownHover(rule, swap .. pouchName .. " if available.")
  first.enabled = true
  bag = { icon }
  checkCooldownHover(rule, swap .. menuItemLabel(icon) .. ".")
  bag = { icon, pouch }
  checkChoiceTooltip(pick(), menuItemLabel(icon))
  assert(Trink.db.cooldownReplacements[banana] == pouch,
    "hover previews automatic selection without applying the explicit choice or changing it")
  Trink:FinishOptions(false)
end
`, 'Cooldown swap rule editor');
} finally {
  lua.lua_close(cooldownUI);
}

const defaultCooldownUI = mockWorld();
try {
  run(defaultCooldownUI, `
local pouch, shard, passive, banana, boots = 276744, 20534, 503, 270226, 601
local name = menuItemLabel
local getIcon = C_Item.GetItemIconByID
C_Item.GetItemIconByID = function(id)
  if id == banana then return "z-last-texture" end
  return getIcon(id)
end
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
  if id == boots then return id, nil, nil, "INVTYPE_FEET" end
  return instant(id)
end
inventory[13], inventory[14], bag = pouch, shard, { passive, banana, boots, banana, pouch, shard }
TrinkDB = { defaults = { [13] = pouch, [14] = shard } }
local function open()
  frame.script(frame, "ADDON_LOADED", "Trink")
  Trink:TogglePanel()
  assert(not Trink:OptionsDirty())
end
open()
local previews, save = {}, TrinkOptions.saveButton
assert(not TrinkOptions.defaultCooldownChecks, "keep checkbox controls off the main window")
for _, widget in ipairs(widgets) do
  if rawget(widget, "emptyButton") then previews[widget.slot] = widget end
end
local first, second = previews[13], previews[14]
local cooldown = "When on cooldown"
local function choices(preview)
  local root = defaultMenu(preview)
  assert(#root.titles == 1 and root.title == C_Item.GetItemNameByID(preview.itemID))
  assert(table.concat(root.order, "|") == cooldown .. "|-|Clear slot" and not root.scrollHeight,
    "keep the item name and a single cooldown submenu above Clear slot")
  local child = root[cooldown]
  assert(#child.titles == 1 and child.titleAt[3] == "Swap to..." and child["Keep equipped"] and child["Let Trink choose"],
    "the default slot pop-out separates the two behaviours from the trinkets")
  return child
end
local function selected(preview, expected)
  local menu = choices(preview)
  assert(menu[expected] and menu[expected].selected(), "expected the selected default option " .. expected)
  for _, label in ipairs(menu.order) do
    local option = menu[label]
    if type(option) == "table" and option.choose and label ~= expected then
      assert(not option.selected(), "only one cooldown choice may be selected")
    end
  end
  return menu
end
for _, preview in pairs(previews) do
  preview.scripts.OnEnter(preview)
  assert(GameTooltip:GetOwner() == preview and GameTooltip.lines:find("Right-click for trinket options.", 1, true))
  local menu = selected(preview, "Keep equipped")
  assert(not GameTooltip:IsShown())
  assert(table.concat(menu.order, "|") == table.concat({"Keep equipped", "Let Trink choose", name(banana), name(passive)}, "|"),
    "show each bag trinket once in plain-name order, skipping the source, other default and non-trinkets")
  checkChoiceTooltip(menu, "None.")
  checkItemHover(menu, name(passive), passive, "Trinket detail 2")
  checkItemHover(menu, name(banana), banana, "Use: Test effect " .. banana)
end
do
  local clock = C_Item.GetItemCooldown
  C_Item.GetItemCooldown = function() return 0, 0, 1 end
  Trink.db.items[1] = { id = banana, enabled = true, environment = "forest", slotMode = "fixed", slot = 14 }
  checkChoiceTooltip(choices(second), name(banana))
  checkChoiceTooltip(choices(first), "None.")
  choices(second)["Let Trink choose"].choose()
  checkCooldownHover(second, "When on cooldown, Trink will swap to " .. name(banana) .. ".")
  choices(second)[name(passive)].choose()
  checkCooldownHover(second, "When on cooldown, Trink will swap to " .. name(passive) .. ".")
  checkChoiceTooltip(choices(second), name(banana))
  assert(Trink.db.cooldownReplacements[shard] == passive and inventory[14] == shard)
  choices(second)["Keep equipped"].choose()
  Trink.db.items[1], C_Item.GetItemCooldown = nil, clock
end
local originalBag = bag
bag = {}
for i = 1, 10 do bag[i] = 6000 + i end
local short = choices(first)
assert(#short.order == 12 and not short.scrollHeight, "twelve child options fit without scrolling")
bag[11] = banana
local clock = C_Item.GetItemCooldown
C_Item.GetItemCooldown = function(id)
  if id == banana then return GetTime(), 125, 1 end
  return 0, 0, 1
end
local long, timed = choices(first), name(banana) .. "  |cffffcc662:05|r"
assert(#long.order == 13 and long.scrollHeight == 12 * 22 and long[timed],
  "scroll the child alone past twelve options, counting Keep equipped and Let Trink choose and retaining cooldowns")
checkItemHover(long, timed, banana, "Use: Test effect " .. banana)
bag, C_Item.GetItemCooldown = originalBag, clock
local stale = defaultMenu(first)
combat = true
stale[cooldown]["Let Trink choose"].choose()
stale[cooldown][name(banana)].choose()
stale["Clear slot"]()
combat = false
selected(first, "Keep equipped")
assert(not Trink:OptionsDirty(), "combat blocks menu edits")
choices(first)[name(banana)].choose()
selected(first, name(banana))
selected(second, "Keep equipped")
C_Item.GetItemCooldown = function() return 0, 0, 1 end
checkCooldownHover(first, "When on cooldown, Trink will swap to " .. name(banana) .. ".")
C_Item.GetItemCooldown = clock
checkCooldownHover(second, nil)
assert(Trink.db.defaultCooldowns[pouch] and Trink.db.cooldownReplacements[pouch] == banana
  and not TrinkDB.defaultCooldowns[pouch] and not TrinkDB.cooldownReplacements[pouch] and save.enabled,
  "choosing a bag trinket enables swapping in one step, on this default only")
local active = choices(first)
combat = true
active["Keep equipped"].choose()
active["Let Trink choose"].choose()
active[name(passive)].choose()
combat = false
selected(first, name(banana))
choices(first)["Keep equipped"].choose()
selected(first, "Keep equipped")
assert(not Trink.db.defaultCooldowns[pouch] and not Trink.db.cooldownReplacements[pouch]
  and not save.enabled and not Trink:OptionsDirty(), "Keep equipped clears both settings and undoing the opt-in leaves the draft clean")
choices(first)["Let Trink choose"].choose()
selected(first, "Let Trink choose")
checkCooldownHover(first, nil)
assert(Trink.db.defaultCooldowns[pouch] and not Trink.db.cooldownReplacements[pouch] and save.enabled,
  "Let Trink choose alone enables normal cooldown swaps")
save.scripts.OnClick(save)
assert(TrinkDB.defaultCooldowns[pouch] and not TrinkDB.defaultCooldowns[shard] and not Trink:OptionsDirty())
choices(first)[name(banana)].choose()
assert(Trink.db.cooldownReplacements[pouch] == banana and not TrinkDB.cooldownReplacements[pouch]
  and save.enabled, "a default replacement by itself enables Save and remains staged")
choices(first)["Let Trink choose"].choose()
selected(first, "Let Trink choose")
assert(not Trink:OptionsDirty() and not save.enabled and not Trink.db.cooldownReplacements[pouch])
choices(first)[name(banana)].choose()
save.scripts.OnClick(save)
assert(TrinkDB.cooldownReplacements[pouch] == banana and not Trink:OptionsDirty())
stale = defaultMenu(first)
Trink:FinishOptions(false)
stale[cooldown]["Keep equipped"].choose()
stale["Clear slot"]()
stale[cooldown]["Let Trink choose"].choose()
assert(TrinkDB.defaultCooldowns[pouch] and TrinkDB.defaults[13] == pouch
  and TrinkDB.cooldownReplacements[pouch] == banana, "closed menu cannot edit saved defaults")
open()
selected(first, name(banana))
selected(second, "Keep equipped")
stale[cooldown][name(passive)].choose()
assert(not Trink:OptionsDirty(), "reopening settings does not reactivate a previous draft's choices")
local savedBag = bag
bag = { passive }
inventory[13] = banana
selected(first, name(banana) .. " (equipped)")
inventory[13] = pouch
local missing = selected(first, name(banana) .. " (not carried)")
checkCooldownHover(first, nil)
missing["Let Trink choose"].choose()
assert(not selected(first, "Let Trink choose")[name(banana)], "a missing saved choice remains clearable")
bag = savedBag
choices(first)[name(banana)].choose()
assert(not Trink:OptionsDirty(), "reopening the picker detects the returned bag item")
stale = defaultMenu(first)
assert(Trink:SetDefault(14, pouch))
stale[cooldown]["Keep equipped"].choose()
stale["Clear slot"]()
stale[cooldown]["Let Trink choose"].choose()
stale[cooldown][name(passive)].choose()
selected(second, name(banana))
selected(first, "Keep equipped")
assert(not Trink.db.cooldownReplacements[shard] and not Trink.db.defaultCooldowns[shard],
  "a default's replacement follows the trinket and stale menu actions are ignored")
choices(second)[name(passive)].choose()
assert(Trink.db.cooldownReplacements[pouch] == passive and not Trink.db.cooldownReplacements[shard])
assert(Trink.db.defaults[13] == shard and Trink.db.defaults[14] == pouch)
second.scripts.OnMouseUp(second, "LeftButton")
assert(CharacterFrame:IsShown() and bagOpens == 1)
second.scripts.OnMouseUp(second, "LeftButton")
assert(not CharacterFrame:IsShown() and bagCloses == 1)
selected(second, name(passive))
clearDefault(second)
assert(not Trink.db.defaults[14] and not defaultMenu(second), "empty defaults have no context menu")
cursorKind, cursorID = "item", passive
second.scripts.OnReceiveDrag(second)
local passiveMenu = defaultMenu(second)
assert(not cursorKind and Trink.db.defaults[14] == passive and #passiveMenu.titles == 1
  and table.concat(passiveMenu.order, "|") == "Clear slot", "passive defaults only offer Clear slot")
passiveMenu["Clear slot"]()
assert(not Trink.db.defaults[14] and Trink.db.defaults[13] == shard)
choices(first)["Let Trink choose"].choose()
Trink:FinishOptions(false)
assert(TrinkDB.defaults[13] == pouch and TrinkDB.defaults[14] == shard
  and TrinkDB.defaultCooldowns[pouch] and not TrinkDB.defaultCooldowns[shard]
  and TrinkDB.cooldownReplacements[pouch] == banana, "discard restores slots and preferences")
open()
assert(Trink:AddItem(pouch))
TrinkOptions.rows[1].rule.scripts.OnClick(TrinkOptions.rows[1].rule)
local picker = TrinkOptions.ruleEditor.cooldownReplacement
assert(picker:IsShown() and picker:GetText() == name(banana) and Trink.db.cooldownReplacements[pouch] == banana,
  "a moved default keeps its cooldown replacement enabled in the list")
local targets = contextMenu(picker, "OnClick", "LeftButton")
assert(not targets["Keep equipped"].selected() and targets[name(banana)].selected())
targets["Let Trink choose"].choose()
assert(Trink.db.items[1].swapOnCooldown and Trink:SetDefault(13, pouch))
selected(first, "Let Trink choose")
Trink:FinishOptions(false)
`, 'Default cooldown controls');
} finally {
  lua.lua_close(defaultCooldownUI);
}

const barCooldownUI = mockWorld();
try {
  run(barCooldownUI, `
local pouch, shard, banana, passive = 276744, 20534, 270226, 503
local name, submenu = menuItemLabel, "When on cooldown"
inventory[13], inventory[14], bag = pouch, shard, { banana, passive }
TrinkDB = { defaults = { [13] = pouch, [14] = shard }, defaultCooldowns = { [pouch] = true },
  items = { { id = banana, environment = "forest", slotMode = "auto", enabled = true, swapOnCooldown = true } } }
frame.script(frame, "ADDON_LOADED", "Trink")
for _, widget in ipairs(widgets) do
  if widget ~= frame and rawget(widget, "events") and widget.events.ADDON_LOADED then
    widget.scripts.OnEvent(widget, "ADDON_LOADED", "Trink")
  end
end
local function barMenu(slot) return contextMenu(Trink.barButtons[slot], "PostClick", "RightButton") end
local menu = barMenu(13)
assert(#menu[submenu].titles == 1 and menu[submenu].titleAt[2] == "Swap to...",
  "the bar shortcut groups replacement trinkets below Let Trink choose")
assert(menu[submenu]["Let Trink choose"].selected() and menu[submenu][name(passive)] and menu[submenu][name(banana)])
local bananaLabel = "|Titem-icon-270226:16:16|t  item 270226"
assert(menu[bananaLabel] and menu[submenu][bananaLabel] and menu[submenu][name(passive)],
  "the bar's equip-until-used action and cooldown replacement use identical 16px icon labels")
local clock = C_Item.GetItemCooldown
C_Item.GetItemCooldown = function(id)
  if id == banana then return GetTime(), 125, 1 end
  return 0, 0, 1
end
local timed, label = barMenu(13), bananaLabel .. "  |cffffcc662:05|r"
assert(timed[label] and timed[submenu][label] and timed[submenu][name(passive)] and timed[submenu]["Let Trink choose"],
  "both menus show the same remaining time, leaving passive trinkets and Let Trink choose unchanged")
checkItemHover(timed, label, banana, "Use: Test effect " .. banana)
checkItemHover(timed[submenu], label, banana, "Use: Test effect " .. banana)
checkItemHover(timed[submenu], name(passive), passive, "Trinket detail 2")
C_Item.GetItemCooldown = clock
assert(not barMenu(14)[submenu] and table.concat(menu.order, "|"):find(name(banana), 1, true),
  "only opted-in items get the extra submenu and the original equip-until-used menu remains")
menu[submenu][name(passive)].choose()
assert(TrinkDB.cooldownReplacements[pouch] == passive and inventory[13] == pouch and not Trink:OnUsePick(13),
  "a bar preference saves immediately without an equip-until-used pick")
local stale = barMenu(13)[submenu]
Trink:TogglePanel()
stale["Let Trink choose"].choose()
assert(TrinkDB.cooldownReplacements[pouch] == passive, "an old bar action cannot bypass an open draft")
barMenu(13)[submenu][name(banana)].choose()
assert(Trink.db.cooldownReplacements[pouch] == banana and TrinkDB.cooldownReplacements[pouch] == passive
  and TrinkOptions.saveButton.enabled, "changes made while editing belong to the draft")
Trink:FinishOptions(false)
assert(barMenu(13)[submenu][name(passive)].selected())
inventory[13], bag = passive, { pouch, banana }
Trink.cooldownSwaps = { [13] = { id = pouch, backup = passive, default = true } }
local held = barMenu(13)[submenu]
assert(held[name(passive) .. " (equipped)"].selected() and not held[name(pouch)],
  "a temporary replacement still edits the original's preference")
held[name(banana)].choose()
assert(TrinkDB.cooldownReplacements[pouch] == banana and not TrinkDB.cooldownReplacements[passive])
Trink.cooldownSwaps = nil
inventory[13], bag = banana, { pouch, passive }
held["Let Trink choose"].choose()
assert(TrinkDB.cooldownReplacements[pouch] == banana, "stale action after the slot changed")
local rule = barMenu(13)[submenu]
assert(rule["Let Trink choose"].selected() and rule[name(passive)])
rule[name(passive)].choose()
assert(TrinkDB.cooldownReplacements[banana] == passive, "bar shortcut supports a configured rule as well")
Trink.db.onUseSlots[13] = { id = banana, previous = pouch }
rule["Let Trink choose"].choose()
assert(not barMenu(13)[submenu] and TrinkDB.cooldownReplacements[banana] == passive,
  "a manual pick suppresses the shortcut and invalidates pending changes")
`, 'Cooldown replacement bar shortcut');
} finally {
  lua.lua_close(barCooldownUI);
}

// A speed default can be passive (Clasp, Carrot, Rose) or on-use (Stopwatch).
// Test the actual bar while editing so changes must take effect before Save.
const defaultSpeedUI = mockWorld();
try {
  run(defaultSpeedUI, `
local clasp, watch, carrot, rose = 260308, 2820, 11122, 274648
local speed, cooldown = "Show movement speed", "When on cooldown"
local tooltip = C_TooltipInfo.GetItemByID
C_TooltipInfo.GetItemByID = function(id)
  if id == clasp or id == carrot or id == rose then
    return { lines = { { leftText = "item " .. id }, { leftText = "Equip: Speed bonus" } } }
  end
  return tooltip(id)
end
inventory[13], inventory[14], bag = clasp, watch, { carrot, rose }
TrinkDB = { defaults = { [13] = clasp, [14] = watch } }
frame.script(frame, "ADDON_LOADED", "Trink")
for _, widget in ipairs(widgets) do
  if widget ~= frame and rawget(widget, "events") and widget.events.ADDON_LOADED then
    widget.scripts.OnEvent(widget, "ADDON_LOADED", "Trink")
  end
end
advance(1.25)
Trink:TogglePanel()
local previews, save = {}, TrinkOptions.saveButton
for _, widget in ipairs(widgets) do
  if rawget(widget, "emptyButton") then previews[widget.slot] = widget end
end
local first, second = previews[13], previews[14]
local function speedOnly(preview)
  local menu = defaultMenu(preview)
  assert(#menu.titles == 1 and table.concat(menu.order, "|") == speed .. "|-|Clear slot",
    "passive speed trinkets have a speed toggle and one divider")
  return menu[speed]
end
local claspCheck, watchMenu = speedOnly(first), defaultMenu(second)
assert(#watchMenu.titles == 1 and watchMenu[cooldown].titleAt[3] == "Swap to...")
assert(table.concat(watchMenu.order, "|") == table.concat({speed, cooldown, "-", "Clear slot"}, "|")
  and table.concat(watchMenu[cooldown].order, "|") ==
  table.concat({"Keep equipped", "Let Trink choose", menuItemLabel(carrot), menuItemLabel(rose)}, "|"),
  "the independent speed checkbox precedes the cooldown pop-out")
assert(claspCheck.selected() and watchMenu[speed].selected() and watchMenu[cooldown]["Keep equipped"].selected())
local a, b = Trink.barButtons[13].speedFrame, Trink.barButtons[14].speedFrame
assert(a.shown and b.shown and not save.enabled)
combat = true
claspCheck.toggle()
combat = false
assert(a.shown and not Trink:OptionsDirty(), "ignore stale menu edits during combat")
claspCheck.toggle()
assert(not a.shown and b.shown and save.enabled and Trink.db.hiddenSpeedItems[clasp]
  and not TrinkDB.hiddenSpeedItems[clasp], "right-click toggles just the equipped Clasp's badge immediately")
claspCheck.toggle()
assert(a.shown and b.shown and not save.enabled and not Trink:OptionsDirty())
watchMenu[cooldown]["Let Trink choose"].choose()
assert(defaultMenu(second)[speed].selected() and defaultMenu(second)[cooldown]["Let Trink choose"].selected())
watchMenu[speed].toggle()
assert(a.shown and not b.shown and defaultMenu(second)[cooldown]["Let Trink choose"].selected(),
  "Stopwatch speed and cooldown options are independent")
defaultMenu(second)[cooldown][menuItemLabel(carrot)].choose()
assert(not defaultMenu(second)[speed].selected() and Trink.db.cooldownReplacements[watch] == carrot)
Trink:FinishOptions(false)
assert(a.shown and b.shown and not TrinkDB.hiddenSpeedItems[watch] and not TrinkDB.defaultCooldowns[watch]
  and not TrinkDB.cooldownReplacements[watch],
  "discard resets both preferences and the live bar")
Trink:TogglePanel()
claspCheck.toggle()
assert(not Trink:OptionsDirty(), "a menu from a previous draft cannot affect the new one")
speedOnly(first).toggle()
assert(Trink:FinishOptions(true))
assert(TrinkDB.hiddenSpeedItems[clasp] and not a.shown and b.shown)
frame.script(frame, "ADDON_LOADED", "Trink")
Trink:TogglePanel()
local stale = speedOnly(first)
assert(not stale.selected() and not Trink:OptionsDirty(), "the Clasp preference survives reload")
assert(Trink:SetDefault(14, clasp))
stale.toggle()
assert(not speedOnly(second).selected() and defaultMenu(first)[speed].selected(),
  "the preference follows the item and stale actions cannot edit a new slot occupant")
assert(Trink:AddItem(clasp))
TrinkOptions.rows[1].rule.scripts.OnClick(TrinkOptions.rows[1].rule)
local editor = TrinkOptions.ruleEditor
assert(editor.showMovementSpeed:IsShown() and not editor.showMovementSpeed:GetChecked(),
  "the rule editor sees the same preference after moving a default to the list")
editor.showMovementSpeed:SetChecked(true)
editor.showMovementSpeed.scripts.OnClick(editor.showMovementSpeed)
editor.done.scripts.OnClick(editor.done)
assert(Trink:SetDefault(14, clasp) and speedOnly(second).selected(),
  "rule editor changes follow the Clasp back to a default")
assert(Trink:SetDefault(13, carrot) and Trink:SetDefault(14, rose))
speedOnly(first).toggle()
assert(not speedOnly(first).selected() and speedOnly(second).selected()
  and Trink.db.hiddenSpeedItems[carrot] and not Trink.db.hiddenSpeedItems[rose],
  "Carrot and Desert Rose settings are independent")
`, 'Default speed controls');
} finally {
  lua.lua_close(defaultSpeedUI);
}

const state = mockWorld();
run(state, `
assert(TrinkCleanse and type(TrinkCleanse.Get) == "function")
assert(C_Unit == nil, "water tests must use the global WoW APIs")
local dryLuffa = TrinkCleanse.Get(19141)
assert(dryLuffa and dryLuffa.cleanse.Bleed and not dryLuffa.cleanse.Poison
  and not dryLuffa.cleanse.Disease and not dryLuffa.control
  and type(dryLuffa.label) == "string" and dryLuffa.label ~= "")
water = true
assert(IsSwimming("player") and Trink:ReadEnvironment().water,
  "the global swimming API must match Trink's Water condition")
local wetLuffa = TrinkCleanse.Get(19141)
assert(wetLuffa.cleanse.Bleed and wetLuffa.cleanse.Poison and wetLuffa.cleanse.Disease
  and type(wetLuffa.label) == "string" and wetLuffa.label ~= "",
  "swimming Luffa must advertise its wet cleanse without C_Unit")
water = false
submerged = true
assert(IsSubmerged("player") and Trink:ReadEnvironment().water,
  "the global submerged API must match Trink's Water condition")
local submergedLuffa = TrinkCleanse.Get(19141)
assert(submergedLuffa.cleanse.Poison and submergedLuffa.cleanse.Disease,
  "submerged Luffa must advertise its wet cleanse without C_Unit")
submerged = false
local heart = TrinkCleanse.Get(17744)
assert(heart and heart.cleanse.Poison and not heart.cleanse.Bleed
  and not heart.cleanse.Disease and not heart.control
  and type(heart.label) == "string" and heart.label ~= "")
for _, id in ipairs({ 274444, 274445 }) do
  local insignia = TrinkCleanse.Get(id)
  assert(insignia and insignia.control and type(insignia.label) == "string"
    and insignia.label ~= "")
end
local originalTooltipInfo = C_TooltipInfo.GetItemByID
C_TooltipInfo.GetItemByID = function(id)
  if id == 765432 then
    return { lines = { { leftText = "Mystery Trinket" },
      { leftText = "Trinket" }, { leftText = "Use: Removes 1 Poison effect." } } }
  elseif id == 765433 then
    return { lines = { { leftText = "Self-Cleansing Trinket" },
      { leftText = "Trinket" }, { leftText = "Use: Removes 1 Curse effect from yourself." } } }
  elseif id == 765434 then
    return { lines = { { leftText = "Escape Trinket" }, { leftText = "Trinket" },
      { leftText = "Use: Removes all movement impairing effects from yourself." } } }
  elseif id == 765435 then
    return { lines = { { leftText = "Passive Trinket" }, { leftText = "Trinket" },
      { leftText = "Equip: Removes 1 Poison effect from yourself when struck." } } }
  elseif id == 765436 then
    return { lines = { { leftText = "Friendly Trinket" }, { leftText = "Trinket" },
      { leftText = "Use: Removes 1 Curse effect from a friendly target." } } }
  elseif id == 765437 then
    return { lines = { { leftText = "Typed Trinket" }, { leftText = "Trinket" },
      { type = 44, leftText = "Removes 1 Disease effect from yourself." } } }
  end
  return originalTooltipInfo(id)
end
assert(TrinkCleanse.Get(765432) == nil,
  "ambiguous on-use trinket was classified as self-only")
local inferredSelfCleanse = TrinkCleanse.Get(765433)
assert(inferredSelfCleanse and inferredSelfCleanse.cleanse.Curse
  and not inferredSelfCleanse.cleanse.Poison and not inferredSelfCleanse.control,
  "explicit self-only on-use trinket was not classified")
local inferredControl = TrinkCleanse.Get(765434)
assert(Trink:CleanseTypes(765433).Curse and not Trink:CleanseTypes(765434)
  and not Trink:CleanseTypes(274444), "Cleanse requires a typed dispel")
assert(inferredControl and inferredControl.control and not next(inferredControl.cleanse),
  "explicit self-only control breaker was not classified")
assert(TrinkCleanse.Get(765435) == nil,
  "passive equip proc was classified as an on-use cleanse")
assert(TrinkCleanse.Get(765436) == nil,
  "friendly-target item was classified as a self-only cleanse")
local inferredTyped = TrinkCleanse.Get(765437)
assert(inferredTyped and inferredTyped.cleanse.Disease and not inferredTyped.control,
  "typed on-use self cleanse was not classified")
C_TooltipInfo.GetItemByID = originalTooltipInfo

frame.script(frame, "ADDON_LOADED", "Trink")
assert(#Trink.db.items == 0)
assert(frame.events.PLAYER_TARGET_CHANGED and frame.events.UNIT_FACTION,
  "Movement must react to target changes and faction changes")
assert(tickerIntervals[1] == .25 and tickerIntervals[2] == 1,
  "speed display must sample four times per second without changing rule checks")
local barEvents
for _, widget in ipairs(widgets) do
  if widget ~= frame and rawget(widget, "events") and widget.events.ADDON_LOADED then
    widget.scripts.OnEvent(widget, "ADDON_LOADED", "Trink")
    if widget.events.PLAYER_EQUIPMENT_CHANGED then barEvents = widget end
  end
end
assert(barEvents)
assert(Trink.minimapButton and Trink.minimapButton:IsShown()
  and Trink.launcherBroker and Trink.launcherBroker.type == "launcher"
  and Trink.launcherBroker.icon:find("Media", 1, true)
  and Trink.launcherBroker.icon:find("Icon.tga", 1, true))
assert(type(TrinkMinimapDB) == "table" and TrinkMinimapDB.hide == false)
assert(Trink.addonOptionsPage and Trink.addonOptionsPage.name == "Trink")
assert(Trink.addonKeybindingsPage and Trink.addonKeybindingsPage.name == "Keybindings"
  and Trink.addonKeybindingsPage.parent == "Trink")
assert(Trink.addonOptionsCategory and Trink.addonOptionsCategory.registered
  and #Trink.addonOptionsCategory.subcategories == 1)
-- The independent bar uses fixed equipment slots so keybindings never change with a rule.
assert(Trink.bar == TrinkButtonBar and Trink.bar.parent == UIParent)
local slot1, slot2 = Trink.barButtons[13], Trink.barButtons[14]
assert(slot1 == TrinkSlot1Button and slot2 == TrinkSlot2Button)
assert(slot1.parent == Trink.barHolders[13] and slot2.parent == Trink.barHolders[14]
  and Trink.barHolders[13].parent == UIParent and Trink.barHolders[14].parent == UIParent)
assert(Trink.bar.clampedToScreen and Trink.barHolders[13].clampedToScreen == false
  and Trink.barHolders[14].clampedToScreen == false,
  "a grouped bar must clamp as one unit, not clamp its icons separately")
assert(slot1.template:find("SecureActionButtonTemplate", 1, true)
  and slot2.template:find("SecureActionButtonTemplate", 1, true))
assert(slot1:GetAttribute("*type1") == "macro" and slot1:GetAttribute("*macrotext1") == "/use 13")
assert(slot2:GetAttribute("*type1") == "macro" and slot2:GetAttribute("*macrotext1") == "/use 14")
assert(slot1.clicks[1] == "AnyDown" and slot2.clicks[1] == "AnyDown")
assert(barEvents.events.PLAYER_EQUIPMENT_CHANGED and barEvents.events.BAG_UPDATE_COOLDOWN)
assert(barEvents.events.MODIFIER_STATE_CHANGED and barEvents.events.PLAYER_REGEN_DISABLED)
assert(slot1.dragCover and slot2.dragCover
  and slot1.dragCover.parent == Trink.barHolders[13]
  and slot2.dragCover.parent == Trink.barHolders[14]
  and slot1.dragCover.dragButtons[1] == "LeftButton")
assert(slot1.dragCover.stateDriver.state == "visibility"
  and slot1.dragCover.stateDriver.rule == "[combat] hide; show"
  and slot2.dragCover.stateDriver.rule == "[combat] hide; show")
assert(slot1.dragCover.mouseEnabled == false and slot2.dragCover.mouseEnabled == false)
assert(_G["BINDING_NAME_CLICK TrinkSlot1Button:LeftButton"] == "Use Trink slot 1"
  and _G["BINDING_NAME_CLICK TrinkSlot2Button:LeftButton"] == "Use Trink slot 2")
bindings["CTRL-1"] = "CLICK TrinkSlot1Button:LeftButton"
bindings["CTRL-2"] = "CLICK TrinkSlot2Button:LeftButton"
barEvents.scripts.OnEvent(barEvents, "UPDATE_BINDINGS")
assert(slot1.hotkey.text == "CTRL-1" and slot2.hotkey.text == "CTRL-2")
assert(slot1.hotkey.point == "TOPRIGHT" and slot1.hotkey.relative == slot1
  and slot2.hotkey.point == "TOPRIGHT" and slot2.hotkey.relative == slot2)
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(slot1.icon.texture == "icon-200" and slot2.icon.texture == "icon-100")
inventory[13] = 201
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(slot1.icon.texture == "icon-201")
combat = true
inventory[13] = 202
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(slot1.icon.texture == "icon-201", "bar icon changed during combat")
cooldowns[13] = { 20, 30, 1 }
barEvents.scripts.OnEvent(barEvents, "BAG_UPDATE_COOLDOWN")
assert(slot1.cooldown.cooldown[1] == 20 and slot1.cooldown.cooldown[2] == 30
  and slot1.cooldown.cooldown[3] == 1, "combat cooldown did not refresh")
local starts = rawget(Trink.bar, "movingStarts") or 0
assert(Trink.bar.movable and Trink.bar.scripts.OnDragStart and Trink.bar.scripts.OnDragStop)
Trink.bar.scripts.OnDragStart(Trink.bar)
assert((rawget(Trink.bar, "movingStarts") or 0) == starts, "bar moved in combat")
combat = false
barEvents.scripts.OnEvent(barEvents, "PLAYER_REGEN_ENABLED")
assert(slot1.icon.texture == "icon-202", "bar icon did not refresh after combat")
Trink.bar.scripts.OnDragStart(Trink.bar)
assert(Trink.bar.movingStarts == starts + 1)
Trink.bar.scripts.OnDragStop(Trink.bar)
assert((rawget(Trink.bar, "movingStops") or 0) >= 1)
assert(Trink.db.barPosition.point == "BOTTOM" and Trink.db.barPosition.y == 180)
-- The two speed trinkets share the measured speed; the tooltip only shows
-- the equipped item's useful details and currently contributing gear.
local originalAfter = C_Timer.After
local badgeTimers = {}
C_Timer.After = function(delay, callback)
  badgeTimers[#badgeTimers + 1] = { delay = delay, callback = callback }
end
local function takeBadgeTimer(delay)
  for index, timer in ipairs(badgeTimers) do
    if timer.delay == delay then
      table.remove(badgeTimers, index)
      return timer.callback
    end
  end
  error("Missing speed timer: " .. delay)
end
local function finishSpeedCount()
  local count = 0
  while true do
    local index
    for i, timer in ipairs(badgeTimers) do
    if timer.delay == .05 then index = i; break end
    end
    if not index then break end
    local callback = table.remove(badgeTimers, index).callback
    callback()
    count = count + 1
    assert(count <= 30, "speed count scheduled too many updates")
  end
  return count
end
inventory[13], inventory[14] = 274648, 11122
inventoryLinks[8], inventoryLinks[10] = "item:501:464:0", "item:502:930:0"
zone, subzone, mounted = "Tanaris", "Gadgetzan", true
speedCurrent, speedMaximum = 12.32, 12.32
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(slot1.speedBadge.text == "0%" and slot2.speedBadge.text == "0%")
local firstCount = finishSpeedCount()
assert(firstCount == 8, "large speed change should count over 0.4 seconds: " .. firstCount)
assert(slot1.speedBadge.text == "176%" and slot2.speedBadge.text == "176%"
  and slot1.speedFrame.shown and slot2.speedFrame.shown)
slot1.scripts.OnEnter(slot1)
assert(GameTooltip.link == nil and GameTooltip.text == "item 274648"
  and GameTooltip.lines:find("Use: Test effect 274648", 1, true)
  and not GameTooltip.lines:find("Item Level", 1, true))
local function speedLine(label)
  for _, line in ipairs(GameTooltip.doubleLines) do
    if line[1] == label then return line[2] end
  end
end
assert(speedLine("Base movement speed") == "100%" and speedLine("Mount") == "60%"
  and speedLine("Desert Rose") == "7%" and speedLine("Carrot on a Stick") == "3%"
  and speedLine("Mithril Spurs") == "4%" and speedLine("Riding gloves") == "2%"
  and speedLine("Total") == "176%")
do
  local previous, oldSecret, oldHover = C_UnitAuras, issecretvalue, slot1.mouseOver
  slot1.mouseOver = true
  local hidden, aura = {}, { spellId = 1289654 }
  C_UnitAuras = { GetPlayerAuraBySpellID = function(id) assert(id == 1289654); return aura end }
  issecretvalue = function(value) return value == hidden end
  for _, tier in ipairs({ 60, 100 }) do
    local total = 100 + tier + 16 + 10
    speedCurrent, speedMaximum = total * .07, total * .07
    Trink:UpdateBarSpeed()
    finishSpeedCount()
    assert(speedLine("Gift of Galloping") == "10%" and not speedLine("Other effects")
      and speedLine("Mount") == tier .. "%" and speedLine("Total") == total .. "%"
      and slot1.speedBadge.text == total .. "%" and slot2.speedBadge.text == total .. "%",
      "WoW includes Gift in measured movement speed. Count it once on both mount tiers")
  end
  aura = hidden
  Trink:UpdateBarSpeed()
  assert(not speedLine("Gift of Galloping") and speedLine("Other effects") == "+10%"
    and speedLine("Total") == "226%", "never guess a hidden buff from the total")
  C_UnitAuras.GetPlayerAuraBySpellID = function() error("restricted aura query") end
  assert(not Trink:HasGalloping())
  C_UnitAuras = { GetUnitAuraBySpellID = function(unit, id)
    assert(unit == "player" and id == 1289654); return { spellId = id }
  end }
  mounted, speedCurrent, speedMaximum = false, 7, 7
  Trink:UpdateBarSpeed()
  assert(not speedLine("Gift of Galloping") and speedLine("Total") == "100%")
  mounted, speedCurrent, speedMaximum = true, 12.32, 12.32
  C_UnitAuras, issecretvalue = previous, oldSecret
  Trink:UpdateBarSpeed()
  finishSpeedCount()
  assert(not speedLine("Gift of Galloping") and speedLine("Total") == "176%")
  slot1.mouseOver = oldHover
end
slot1.scripts.OnLeave(slot1)
Trink.db.hiddenSpeedItems[11122] = true
Trink:UpdateBarSpeed()
assert(slot1.speedFrame.shown and not slot2.speedFrame.shown, "hide only Carrot's percentage")
slot2.scripts.OnEnter(slot2)
assert(GameTooltip.text == "item 11122" and speedLine("Total") == "176%"
  and speedLine("Desert Rose") == "7%" and speedLine("Carrot on a Stick") == "3%",
  "hiding a badge must not remove the tooltip or change the speed breakdown")
slot2.scripts.OnLeave(slot2)
Trink.db.hiddenSpeedItems[11122] = nil
Trink:UpdateBarSpeed()
assert(slot2.speedFrame.shown and slot2.speedBadge.text == "176%")
speedCurrent = 2.5
tick()
assert(finishSpeedCount() == 8)
assert(slot1.speedBadge.text == "36%" and slot2.speedBadge.text == "36%")
slot1.scripts.OnEnter(slot1)
assert(speedLine("Total") == "176%" and speedLine("Current speed") == nil)
slot1.scripts.OnLeave(slot1)
speedCurrent = 0
Trink:UpdateBarSpeed()
assert(finishSpeedCount() == 8)
assert(slot1.speedBadge.text == "0%" and slot2.speedBadge.text == "0%"
  and slot1.speedFrame.shown and slot2.speedFrame.shown)
slot1.scripts.OnEnter(slot1)
assert(speedLine("Current speed") == nil and speedLine("Total") == "176%",
  "a stopped player should see only the icon's live speed")
slot1.scripts.OnLeave(slot1)
takeBadgeTimer(5)(); takeBadgeTimer(5)()
assert(slot1.speedFade.playing and slot2.speedFade.playing)
takeBadgeTimer(1)(); takeBadgeTimer(1)()
assert(not slot1.speedFrame.shown and not slot2.speedFrame.shown)
speedCurrent = 12.32
Trink:UpdateBarSpeed()
assert(finishSpeedCount() == 8)
assert(slot1.speedFrame.shown and slot2.speedFrame.shown
  and slot1.speedBadge.text == "176%" and slot2.speedBadge.text == "176%")
speedCurrent = 0
Trink:UpdateBarSpeed()
finishSpeedCount()
local staleFade = takeBadgeTimer(5)
speedCurrent = 12.32
Trink:UpdateBarSpeed()
finishSpeedCount()
staleFade()
assert(slot1.speedFrame.shown and slot1.speedBadge.text == "176%"
  and not slot1.speedFade.playing, "movement must cancel the pending zero fade")
inventoryLinks[8] = nil
speedCurrent, speedMaximum = 12.04, 12.04
Trink:UpdateBarSpeed()
slot1.scripts.OnEnter(slot1)
assert(speedLine("Mithril Spurs") == nil and speedLine("Total") == "172%"
  and speedLine("Riding gloves") == "2%")
slot1.scripts.OnLeave(slot1)
zone, subzone = "Elwynn Forest", ""
speedCurrent, speedMaximum = 11.55, 11.55
Trink:UpdateBarSpeed()
slot1.scripts.OnEnter(slot1)
assert(speedLine("Desert Rose") == nil and speedLine("Carrot on a Stick") == "3%"
  and speedLine("Total") == "165%")
slot1.scripts.OnLeave(slot1)
do
  local hands = inventory[10]
  inventory[10] = 287010
  for _, link in ipairs({ "item:287010:0", "item:287010:930" }) do
    inventoryLinks[10] = link
    slot1.scripts.OnEnter(slot1)
    assert(speedLine("Outrider's Gloves") == "5%" and speedLine("Total") == "165%"
      and not speedLine("Carrot on a Stick") and not speedLine("Riding Skill")
      and not speedLine("Other effects"), "the built-in 5% does not stack")
    local old = C_UnitAuras
    C_UnitAuras = { GetPlayerAuraBySpellID = function() return { spellId = 1289654 } end }
    speedCurrent, speedMaximum = 12.25, 12.25
    slot1.scripts.OnEnter(slot1)
    assert(speedLine("Outrider's Gloves") == "5%" and speedLine("Gift of Galloping") == "10%"
      and speedLine("Total") == "175%" and not speedLine("Other effects"))
    C_UnitAuras = old
    speedCurrent, speedMaximum = 11.55, 11.55
    slot1.scripts.OnLeave(slot1)
  end
  inventoryLinks[8] = "item:501:464:0"
  for _, total in ipairs({ 167, 169 }) do
    speedCurrent, speedMaximum = total * .07, total * .07
    slot1.scripts.OnEnter(slot1)
    assert(speedLine("Total") == total .. "%" and speedLine("Carrot on a Stick") == "3%"
      and speedLine("Mithril Spurs") == "4%" and not speedLine("Outrider's Gloves")
      and speedLine("Riding Skill") == (total == 169 and "2%" or nil)
      and not speedLine("Other effects"), "don't add Outrider's 5% to a stronger combination")
    slot1.scripts.OnLeave(slot1)
  end
  inventory[10], inventoryLinks[8], inventoryLinks[10] = hands, nil, "item:502:930:0"
end
do
  local gloves, boots, ring, back = inventory[10], inventory[8], inventory[12], inventory[15]
  zone, inventory[10] = "Winterspring", 284266
  speedCurrent, speedMaximum = 171 * .07, 171 * .07
  slot1.scripts.OnEnter(slot1)
  assert(speedLine("Wintersaber gloves") == "6%" and not speedLine("Other effects"))
  zone, inventory[15], inventory[12] = "Western Plaguelands", 284100, 284102
  speedCurrent, speedMaximum = 170 * .07, 170 * .07
  slot1.scripts.OnEnter(slot1)
  assert(speedLine("Rider of the Plaguelands") == "5%" and not speedLine("Other effects"))
  zone, inventory[8], inventoryLinks[10] = "Elwynn Forest", 282631, nil
  speedCurrent, speedMaximum = 165 * .07, 165 * .07
  slot1.scripts.OnEnter(slot1)
  assert(speedLine("Xorothian Footwraps") == "5%" and not speedLine("Carrot on a Stick") and not speedLine("Other effects"))
  slot1.scripts.OnLeave(slot1)
  inventory[10], inventory[8], inventory[12], inventory[15] = gloves, boots, ring, back
  inventoryLinks[10] = "item:502:930:0"
end
inventory[14] = 100
zone, subzone = "Tanaris", "Gadgetzan"
speedCurrent, speedMaximum = 11.83, 11.83
Trink:UpdateBarSpeed()
assert(slot1.speedBadge.text == "169%" and slot1.speedFrame.shown
  and not slot2.speedFrame.shown)
slot1.scripts.OnEnter(slot1)
assert(speedLine("Carrot on a Stick") == nil and speedLine("Desert Rose") == "7%"
  and speedLine("Total") == "169%")
slot1.scripts.OnLeave(slot1)
Trink.db.hiddenSpeedItems[274648] = true
Trink:ApplyBarSettings({ barFrameVisible = false })
assert(not slot1.speedFrame.shown and not slot2.speedFrame.shown)
Trink.db.hiddenSpeedItems[274648] = nil
Trink:ApplyBarSettings(TrinkDB)
assert(finishSpeedCount() == 8)
assert(slot1.speedFrame.shown and slot1.speedBadge.text == "169%")
-- Taxi and transport movement must not be presented as mount-item speed.
taxi = true
speedCurrent, speedMaximum = 30.17, 7
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown)
slot1.scripts.OnEnter(slot1)
assert(speedLine("Total") == nil and speedLine("Other effects") == nil)
slot1.scripts.OnLeave(slot1)
taxi = false
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown, "transport speed above ground maximum must be ignored")
zone = "Deeprun Tram"
speedCurrent, speedMaximum = 11.83, 11.83
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown, "the tram must suppress mounted speed")
zone = "Tanaris"
Trink:UpdateBarSpeed()
assert(finishSpeedCount() == 8)
slot1.scripts.OnEnter(slot1)
slot1.mouseOver = false
Trink:UpdateBarSpeed()
assert(not GameTooltip.shown, "a bar tooltip must close when its owner loses the pointer")
slot1.mouseOver = true
slot1.scripts.OnEnter(slot1)
slot2.scripts.OnLeave(slot2)
assert(GameTooltip.shown, "leaving a different button must not hide this tooltip")
slot1.scripts.OnLeave(slot1)
mounted = false
speedCurrent, speedMaximum = 7, 7
Trink:UpdateBarSpeed()
slot1.scripts.OnEnter(slot1)
assert(speedLine("Mount") == nil and speedLine("Desert Rose") == nil
  and speedLine("Carrot on a Stick") == nil and speedLine("Total") == "100%")
slot1.scripts.OnLeave(slot1)
speedCurrent = 2.8
Trink:UpdateBarSpeed()
finishSpeedCount()
assert(slot1.speedBadge.text == "40%", "walking speed should still be measured")
slot1.scripts.OnEnter(slot1)
assert(speedLine("Current speed") == nil and speedLine("Total") == "100%")
slot1.scripts.OnLeave(slot1)
inventory[13], inventory[14] = 260308, 2820
speedCurrent, speedMaximum = 7.35, 7.35
Trink:UpdateBarSpeed()
finishSpeedCount()
assert(slot1.speedBadge.text == "105%" and slot2.speedBadge.text == "105%"
  and slot1.speedFrame.shown and slot2.speedFrame.shown, "movement badges use actual speed")
Trink.db.hiddenSpeedItems[260308] = true
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown and slot2.speedFrame.shown)
inventory[13], inventory[14] = 2820, 260308
Trink:UpdateBarSpeed()
assert(slot1.speedFrame.shown and not slot2.speedFrame.shown, "the badge preference follows the trinket")
inventory[13], inventory[14] = 260308, 2820
Trink.db.hiddenSpeedItems[260308] = nil
Trink:UpdateBarSpeed()
slot2.scripts.OnEnter(slot2)
assert(speedLine("Mount") == nil and speedLine("Total") == nil,
  "the Stopwatch must not display a mount breakdown")
slot2.scripts.OnLeave(slot2)
inventory[13] = nil
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown and slot2.speedFrame.shown, "empty slot got a movement badge")
Trink.db.hiddenSpeedItems[2820] = true
Trink:UpdateBarSpeed()
assert(not slot2.speedFrame.shown)
Trink.db.hiddenSpeedItems[2820] = nil
Trink:ApplyBarSettings(TrinkDB)
finishSpeedCount()
inventory[13], inventory[14] = 274648, 100
zone = "Deeprun Tram"
Trink:UpdateBarSpeed()
assert(not slot1.speedFrame.shown, "manual speed trinkets must stay quiet on the tram")
do
  local oldMoving = IsPlayerMoving
  IsPlayerMoving = function() return true end
  inventory[14] = 260308
  Trink:UpdateBarSpeed(105)
  finishSpeedCount()
  assert(not slot1.speedFrame.shown and slot2.speedFrame.shown and slot2.speedBadge.text == "105%",
    "only Movement trinkets show on-foot speed in the tram area, including ticker samples")
  slot1.scripts.OnEnter(slot1)
  assert(speedLine("Total") == nil, "a manually equipped Rose must not show mount stats in the tram")
  slot1.scripts.OnLeave(slot1)
  IsPlayerMoving = function() return false end
  Trink:UpdateBarSpeed(105)
  assert(not slot1.speedFrame.shown and not slot2.speedFrame.shown, "no badges while riding as a passenger")
  local prior = Trink.movementState
  Trink.movementState = { resumeRunAt = GetTime(), running = true }
  Trink:UpdateBarSpeed(105)
  finishSpeedCount()
  assert(slot2.speedFrame.shown and not slot1.speedFrame.shown, "continued run shows only the Clasp speed")
  Trink.movementState.running = false
  Trink:UpdateBarSpeed(105)
  assert(not slot2.speedFrame.shown, "clear the tram badge when the run stops")
  Trink.movementState = prior
  IsPlayerMoving = oldMoving
end
inventory[13], inventory[14] = 202, 100
inventoryLinks[8], inventoryLinks[10] = nil, nil
zone, subzone = "Elwynn Forest", ""
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(not slot1.speedFrame.shown and not slot2.speedFrame.shown)
C_Timer.After = originalAfter
-- Layout previews preserve secure slot actions and do not silently save settings.
assert(Trink:ApplyBarSettings({ barSize = 52, barLayout = "vertical", barFrameVisible = false }))
assert(slot1.width == 52 and slot2.width == 52 and Trink.bar.height > Trink.bar.width)
assert(Trink.barHolders[13].relative == Trink.bar and Trink.barHolders[14].relative == Trink.bar
  and Trink.barHolders[14].anchorY < Trink.barHolders[13].anchorY
  and not Trink.barHolders[13].clampedToScreen and not Trink.barHolders[14].clampedToScreen)
assert(slot1.border.shown and slot2.border.shown
  and slot1.icon.allPoints == nil and slot2.icon.allPoints == nil
  and slot1.icon.point == "BOTTOMRIGHT" and slot2.icon.point == "BOTTOMRIGHT"
  and slot1.icon.anchorX == -2 and slot2.icon.anchorX == -2)
assert(Trink.bar.backdropColor[4] == 0 and Trink.bar.backdropBorderColor[4] == 0)
assert(TrinkDB.barSize == nil and TrinkDB.barLayout == nil)
-- Holding Ctrl intercepts a physical click on either bare icon for dragging;
-- the secure slot actions remain available to normal clicks and keybindings.
local groupCover = slot1.dragCover
local groupMoves = rawget(Trink.bar, "movingStarts") or 0
ctrlHeld = true
barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
assert(groupCover.mouseEnabled and slot2.dragCover.mouseEnabled)
groupCover.scripts.OnDragStart(groupCover)
assert(Trink.bar.movingStarts == groupMoves + 1)
ctrlHeld = false
barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LCTRL", 0)
assert(groupCover.mouseEnabled and groupCover.dragging)
groupCover.scripts.OnDragStop(groupCover)
assert(TrinkDB.barPosition)
assert(slot1:GetAttribute("*type1") == "macro" and slot1:GetAttribute("*macrotext1") == "/use 13")
assert(groupCover.mouseEnabled == false and slot2.dragCover.mouseEnabled == false)
assert(Trink:ApplyBarSettings({ barSize = 36, barLayout = "separate", barFrameVisible = false }))
assert(not Trink.bar.shown and slot1.width == 36 and slot2.width == 36
  and Trink.barHolders[13].relative == UIParent and Trink.barHolders[14].relative == UIParent
  and slot1.border.shown and slot2.border.shown
  and Trink.barHolders[13].clampedToScreen and Trink.barHolders[14].clampedToScreen)
local holder = Trink.barHolders[13]
local holderMoves = rawget(holder, "movingStarts") or 0
combat = true
holder.scripts.OnDragStart(holder)
assert((rawget(holder, "movingStarts") or 0) == holderMoves)
combat = false
holder.scripts.OnDragStart(holder)
assert(holder.movingStarts == holderMoves + 1)
holder.scripts.OnDragStop(holder)
assert(TrinkDB.barButtonPositions and TrinkDB.barButtonPositions[13]
  and TrinkDB.barButtonPositions[13].point == holder.point)
local separateMoves = rawget(holder, "movingStarts") or 0
ctrlHeld = true
barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
slot1.dragCover.scripts.OnDragStart(slot1.dragCover)
assert(holder.movingStarts == separateMoves + 1)
slot1.dragCover.scripts.OnDragStop(slot1.dragCover)
assert(TrinkDB.barButtonPositions[13].point == holder.point)
local stopsBeforeCombat = holder.movingStops
slot1.dragCover.scripts.OnDragStart(slot1.dragCover)
assert(slot1.dragCover.dragging)
combat = true
barEvents.scripts.OnEvent(barEvents, "PLAYER_REGEN_DISABLED")
assert(slot1.dragCover.dragging == nil and holder.movingStops == stopsBeforeCombat + 1)
slot1.dragCover.scripts.OnDragStop(slot1.dragCover)
assert(holder.movingStops == stopsBeforeCombat + 1)
separateMoves = holder.movingStarts
slot1.dragCover.scripts.OnDragStart(slot1.dragCover)
assert(holder.movingStarts == separateMoves)
combat = false
ctrlHeld = false
barEvents.scripts.OnEvent(barEvents, "PLAYER_REGEN_ENABLED")
assert(Trink:ApplyBarSettings({ barSize = 40, barLayout = "horizontal", barFrameVisible = true }))
assert(Trink.bar.shown and slot1.border.shown and slot2.border.shown
  and Trink.barHolders[14].anchorX > Trink.barHolders[13].anchorX
  and not Trink.barHolders[13].clampedToScreen and not Trink.barHolders[14].clampedToScreen)
assert(barEvents.events.DISPLAY_SIZE_CHANGED and barEvents.events.UI_SCALE_CHANGED)
-- A temporary smaller display can move WoW's clamped frames. Restore the
-- saved bar anchor and both icon anchors when the original size returns.
Trink.bar:SetPoint("CENTER", UIParent, "CENTER", -300, -200)
Trink.barHolders[14]:SetPoint("CENTER", UIParent, "CENTER", 100, 100)
barEvents.scripts.OnEvent(barEvents, "DISPLAY_SIZE_CHANGED")
assert(Trink.bar.point == TrinkDB.barPosition.point
  and Trink.bar.anchorX == TrinkDB.barPosition.x
  and Trink.bar.anchorY == TrinkDB.barPosition.y
  and Trink.barHolders[13].relative == Trink.bar
  and Trink.barHolders[14].relative == Trink.bar
  and Trink.barHolders[14].anchorX > Trink.barHolders[13].anchorX,
  "display resize must rejoin grouped trinket icons at the saved bar position")
Trink.bar:SetPoint("CENTER", UIParent, "CENTER", -200, -100)
barEvents.scripts.OnEvent(barEvents, "UI_SCALE_CHANGED")
assert(Trink.bar.point == TrinkDB.barPosition.point,
  "UI scale changes must restore the saved bar anchor")
combat = true
Trink.bar:SetPoint("CENTER", UIParent, "CENTER", -100, -100)
barEvents.scripts.OnEvent(barEvents, "DISPLAY_SIZE_CHANGED")
assert(Trink.bar.point == "CENTER", "combat must defer bar reanchoring")
combat = false
barEvents.scripts.OnEvent(barEvents, "PLAYER_REGEN_ENABLED")
assert(Trink.bar.point == TrinkDB.barPosition.point
  and Trink.barHolders[13].relative == Trink.bar
  and Trink.barHolders[14].relative == Trink.bar,
  "bar reanchoring must resume after combat")
local groupedHolder = Trink.barHolders[13]
local groupedMoves = Trink.bar.movingStarts
combat = true
groupedHolder.scripts.OnDragStart(groupedHolder)
assert(Trink.bar.movingStarts == groupedMoves)
combat = false
groupedHolder.scripts.OnDragStart(groupedHolder)
assert(Trink.bar.movingStarts == groupedMoves + 1)
groupedHolder.scripts.OnDragStop(groupedHolder)
assert(TrinkDB.barPosition and TrinkDB.barPosition.point == "BOTTOM")
-- The floating settings window previews appearance, then commits it and WoW bindings on Save.
assert(Trink.addonOptionsOpenButton and Trink.addonOptionsOpenButton.text == "Open Options")
assert(Trink.addonKeybindingsOpenButton and Trink.addonKeybindingsOpenButton.text == "Open Trink settings")
Trink:OpenBarSettings()
local settings = Trink.barSettingsWindow
assert(settings and settings:IsShown() and settings.width == 492 and settings.height < 480
  and settings.point == "TOP" and settings.template == "BackdropTemplate")
assert(settings.backdrop and settings.backdropColor[1] == .07
  and settings.backdropBorderColor[1] == .44)
assert(settings.heading and settings.heading.text == "Trink Settings"
  and settings.heading.anchorX == 12 and settings.heading.anchorY == -11
  and not rawget(settings, "TitleText"))
assert(settings.tabs and #settings.tabs == 3 and settings.pages and #settings.pages == 3)
assert(settings.pages[1].shown and not settings.pages[2].shown and not settings.pages[3].shown
  and not settings.events.BAG_UPDATE_DELAYED and settings.draft.travelDelay == nil)
assert(settings.tabs[1].text == "Button Bar" and settings.tabs[2].text == "Keybindings"
  and settings.tabs[3].text == "Fishing" and not settings.controls.travel
  and settings.tabs[3].anchorX + settings.tabs[3].width == settings.width - 12)
local controls = settings.controls
assert(controls and controls.layout and controls.layout.template == "WowStyle1DropdownTemplate"
    and controls.frame and controls.size and controls.dragModifier
    and not controls.speed and settings.draft.showSpeedOnBar == nil and controls.reports
  and controls.keybinds[13] and controls.keybinds[14]
  and controls.save and controls.cancel)
assert(controls.frame.label.text == "Bar frame")
assert(controls.cancel.point == "BOTTOMLEFT" and controls.save.point == "BOTTOMRIGHT"
  and controls.cancel.anchorY == controls.save.anchorY, "the footer follows the active page height")
assert(not controls.movementDelay and settings.draft.movementDelay == nil
  and controls.layoutHint.relative == controls.dragModifier, "Movement delay belongs in the rule editor")
assert(controls.size.slider and controls.size.slider.template == "OptionsSliderTemplate"
  and controls.size.slider.minValue == 24 and controls.size.slider.maxValue == 64
  and controls.size.slider.valueStep == 1
  and controls.size.slider.anchorX == 260 and controls.size.slider.anchorY == -25
  and controls.layout.anchorX == 4 and controls.layout.anchorY == -19)
do
  local frame = controls.frame
  local on, off = frame.on, frame.off
  assert(on.caption.text == "On" and off.caption.text == "Off" and on.anchorX < off.anchorX
    and on.anchorY == off.anchorY and on.check.shown and not off.check.shown)
  assert(on.sample.title.text == "Trink" and on.sample.backdropBorderColor[4] == 1
    and not off.sample.title and not off.sample.backdrop, "only On gets the shared Trink frame")
  for _, option in ipairs({on, off}) do
    assert(not option.sample.mouseEnabled and option.sample.width > option.sample.height
      and option.borders[13].anchorX < option.borders[14].anchorX
      and option.borders[13].anchorY == option.borders[14].anchorY)
    assert(option.icons[13].texture == "icon-202" and option.icons[14].texture == "icon-100")
    for _, slot in ipairs({13,14}) do
      assert(option.icons[slot].relative == option.borders[slot] and option.borders[slot].color[4] == 1,
        "each sample retains both individual slot borders")
    end
  end
  assert(settings.events.PLAYER_EQUIPMENT_CHANGED and not settings.events.GET_ITEM_INFO_RECEIVED)
  local oldTexture, oldIcon = GetInventoryItemTexture, C_Item.GetItemIconByID
  GetInventoryItemTexture = function() return nil end
  settings.scripts.OnEvent(settings, "PLAYER_EQUIPMENT_CHANGED", 13)
  assert(on.icons[13].texture == "item-icon-202" and off.icons[13].texture == "item-icon-202")
  C_Item.GetItemIconByID = function() return nil end
  settings.scripts.OnEvent(settings, "PLAYER_EQUIPMENT_CHANGED", 13)
  assert(on.icons[13].texture:find("Slot-Trinket", 1, true) and settings.events.GET_ITEM_INFO_RECEIVED)
  GetInventoryItemTexture, C_Item.GetItemIconByID = oldTexture, oldIcon
  settings.scripts.OnEvent(settings, "GET_ITEM_INFO_RECEIVED", 202, true)
  assert(on.icons[13].texture == "icon-202" and off.icons[13].texture == "icon-202"
    and not settings.events.GET_ITEM_INFO_RECEIVED, "both samples refresh with the equipped artwork")
  assert(controls.dragModifier.parent.relative == frame and controls.dragModifier.parent.relativePoint == "BOTTOMLEFT")
  assert(not controls.save.enabled and not frame.note.shown)
end
do
  local general
  for _, widget in ipairs(widgets) do
    if widget.parent == controls.minimap.parent and widget.text == "General" then general = widget end
    assert(widget.parent ~= settings.pages[1] or widget.text ~= "Button layout",
      "do not repeat the tab title above the layout controls")
  end
  assert(general and general.anchorY < controls.dragModifier.anchorY
    and general.anchorY > controls.minimap.anchorY and controls.minimap.anchorX == 0
    and controls.badges.anchorX == 238 and controls.badges.anchorY == controls.minimap.anchorY
    and controls.reports.anchorX == 0 and controls.reports.anchorY < controls.badges.anchorY,
    "General groups minimap, badges and chat below the bar controls")
  local function checkHint(check, label, detail)
    check.scripts.OnEnter(check)
    assert(check.caption.text == label and GameTooltip:GetOwner() == check
      and GameTooltip.allLinesWhite and GameTooltip.lines:find(detail, 1, true))
    check.scripts.OnLeave(check)
    assert(not GameTooltip:IsShown())
  end
  checkHint(controls.badges, "Show TR item badges", "bank")
  checkHint(controls.reports, "Report swaps in chat", "travel gear")
end
function chooseLayout(label)
  controls.layout:GenerateMenu()
  for _, radio in ipairs(controls.layout.radios) do
    if radio.label == label then radio.select(); return end
  end
  error("Missing layout option: " .. label)
end
  assert(controls.dragModifier.template == "WowStyle1DropdownTemplate"
    and controls.dragModifier.defaultText == "Ctrl"
    and settings.draft.barDragModifier == "ctrl" and TrinkDB.barDragModifier == nil)
  local function chooseDragModifier(label)
    controls.dragModifier:GenerateMenu()
    for _, radio in ipairs(controls.dragModifier.radios) do
      if radio.label == label then
        radio.select()
        return
      end
    end
    error("Missing drag modifier option: " .. label)
  end
assert(controls.minimap and controls.minimap.checked)
assert(controls.badges and controls.badges.checked and settings.draft.showItemBadges
  and TrinkDB.showItemBadges == nil)
controls.badges:SetChecked(false)
controls.badges.scripts.OnClick(controls.badges)
assert(settings.draft.showItemBadges == false and Trink.itemBadgesPreviewEnabled == false
  and TrinkDB.showItemBadges == nil)
assert(controls.reports.checked and settings.draft.showSwapReports
  and TrinkDB.showSwapReports == nil)
controls.reports:SetChecked(false)
controls.reports.scripts.OnClick(controls.reports)
assert(settings.draft.showSwapReports == false and TrinkDB.showSwapReports == nil)
assert(controls.restoreDefaultsAfterUse.checked and settings.draft.restoreDefaultsAfterUse
  and TrinkDB.restoreDefaultsAfterUse, "new profiles restore defaults after use")
controls.restoreDefaultsAfterUse:SetChecked(false)
controls.restoreDefaultsAfterUse.scripts.OnClick(controls.restoreDefaultsAfterUse)
assert(not settings.draft.restoreDefaultsAfterUse and TrinkDB.restoreDefaultsAfterUse)
controls.minimap:SetChecked(false)
controls.minimap.scripts.OnClick(controls.minimap)
assert(TrinkDB.minimapEnabled == false and TrinkMinimapDB.hide
  and not Trink.minimapButton:IsShown() and not controls.minimap.checked)
controls.minimap:SetChecked(true)
controls.minimap.scripts.OnClick(controls.minimap)
assert(TrinkDB.minimapEnabled and not TrinkMinimapDB.hide
  and Trink.minimapButton:IsShown() and controls.minimap.checked)
assert(controls.save.enabled)
chooseLayout("Vertical")
assert(Trink.bar.height > Trink.bar.width and TrinkDB.barLayout == nil)
do
  local on, off = controls.frame.on, controls.frame.off
  for _, option in ipairs({on, off}) do
    assert(option.sample.height > option.sample.width and option.height >= option.sample.height
        and option.borders[13].anchorX == option.borders[14].anchorX
        and option.borders[13].anchorY > option.borders[14].anchorY, "match vertical bar layout")
  end
  off.scripts.OnClick(off)
  assert(not on.check.shown and off.check.shown and not settings.draft.barFrameVisible)
end
assert(slot1.border.shown and slot2.border.shown and Trink.bar.backdropColor[4] == 0
  and TrinkDB.barFrameVisible == nil)
controls.size.slider:SetValue(48)
assert(slot1.width == 48 and controls.size.label.text == "Icon size (48 px)"
  and TrinkDB.barSize == nil and controls.save.enabled)
  chooseDragModifier("Shift")
  assert(settings.draft.barDragModifier == "shift" and TrinkDB.barDragModifier == nil
    and controls.dragModifier.defaultText == "Shift"
    and controls.layoutHint.text:find("Shift", 1, true))
  ctrlHeld = true
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
  assert(slot1.dragCover.mouseEnabled == false)
  ctrlHeld = false
  shiftHeld = true
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  assert(slot1.dragCover.mouseEnabled and slot2.dragCover.mouseEnabled)
  shiftHeld = false
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
do
  local barHeight, top = settings.height, settings.anchorY
  settings:SelectPage(2)
  assert(not settings.pages[1].shown and settings.pages[2].shown
    and settings.tabs[2].selected.shown and settings.height < barHeight
    and settings.width == 492 and settings.point == "TOP" and settings.anchorY == top,
    "Keybindings shortens the window without moving its header")
  local first, second = controls.keybinds[13], controls.keybinds[14]
  assert(first.label.text == "Use Slot 1" and first.name.text == "item 202" and first.icon.texture == "icon-202"
    and second.label.text == "Use Slot 2" and second.name.text == "item 100" and second.icon.texture == "icon-100")
  assert(first.set.text == "CTRL-1" and second.set.text == "CTRL-2"
    and first.clear.text == "X" and second.clear.text == "X")
  local headings = {}
  for _, widget in ipairs(widgets) do
    if widget.parent == settings.pages[2] and widget.text then headings[widget.text] = widget.anchorX end
  end
  local slotX, keyX, itemX = headings["Trinket slot"], headings.Keybinding, headings["Currently equipped"]
  assert(slotX and keyX and itemX and slotX < keyX and keyX < itemX, "slot, binding and equipment headings in order")
  for _, row in ipairs({first, second}) do
    assert(row.label.anchorX + row.label:GetStringWidth() <= row.set.anchorX
      and row.set.anchorX + row.set.width <= row.clear.anchorX
      and row.clear.anchorX + row.clear.width <= row.icon.anchorX
      and row.icon.anchorX + row.icon.width <= row.name.anchorX,
      "each binding row keeps the slot, set and clear controls, icon and item name separate")
  end
  assert(settings.events.PLAYER_EQUIPMENT_CHANGED)
  local function equip(id)
    inventory[13] = id
    settings.scripts.OnEvent(settings, "PLAYER_EQUIPMENT_CHANGED", 13)
    assert(first.set.text == "CTRL-1" and first.label.text == "Use Slot 1" and second.set.text == "CTRL-2",
      "bindings must stay on their slots across equipment changes")
  end
  equip(260308)
  assert(first.name.text == "item 260308" and first.icon.texture == "icon-260308")
  equip(nil)
  assert(first.name.text == "Empty slot" and first.icon.texture ~= "icon-260308")
  local getName = C_Item.GetItemNameByID
  C_Item.GetItemNameByID = function() return nil end
  equip(20534)
  assert(first.name.text == "Item #20534" and settings.events.GET_ITEM_INFO_RECEIVED)
  C_Item.GetItemNameByID = getName
  settings.scripts.OnEvent(settings, "GET_ITEM_INFO_RECEIVED", 260308, true)
  assert(first.name.text == "Item #20534", "ignore unrelated item loads")
  settings.scripts.OnEvent(settings, "GET_ITEM_INFO_RECEIVED", 20534, true)
  assert(first.name.text == "item 20534" and not settings.events.GET_ITEM_INFO_RECEIVED,
    "stop listening for item data once the equipped trinkets are known")
  equip(202)
  assert(first.name.text == "item 202" and first.icon.texture == "icon-202")
end
bindings.R = "JUMP"
local set2 = controls.keybinds[14].set
set2.scripts.OnClick(set2)
assert(set2.text == "Press a key..." and set2.keyboardEnabled)
set2.scripts.OnKeyDown(set2, "R")
assert(bindings.R == "JUMP" and settings.draft.keys[14][1] == "CTRL-2"
  and controls.status.text:find("bound", 1, true))
set2.scripts.OnKeyDown(set2, "ESCAPE")
assert(set2.text == "CTRL-2" and not set2.keyboardEnabled and not settings.capturing,
  "Escape restores the existing binding after a conflict")
local set1 = controls.keybinds[13].set
set1.scripts.OnClick(set1)
assert(set1.keyboardEnabled and set1.capturing)
set1.scripts.OnKeyDown(set1, "CTRL-2")
assert(set1.capturing and settings.draft.keys[13][1] == "CTRL-1"
  and controls.status.text:find("other Trink slot", 1, true), "keep both keys after rejecting a duplicate")
set1.scripts.OnKeyDown(set1, "Q")
assert(settings.draft.keys[13][1] == "Q" and bindings.Q == nil
  and set1.text == "Q" and not set1.keyboardEnabled and controls.keybinds[13].label.text == "Use Slot 1")
controls.save.scripts.OnClick(controls.save)
assert(settings:IsShown() and settings.selectedPage == 2 and not controls.save.enabled
    and settings.baseKeys[13][1] == "Q" and settings.draft.keys[13][1] == "Q"
    and settings.events.PLAYER_EQUIPMENT_CHANGED and TrinkDB.barLayout == "vertical"
    and TrinkDB.movementDelay == nil
    and TrinkDB.barFrameVisible == false and TrinkDB.barSize == 48
    and TrinkDB.barDragModifier == "shift" and TrinkDB.showItemBadges == false
    and TrinkDB.showSwapReports == false and TrinkDB.restoreDefaultsAfterUse == false
    and Trink.itemBadgesPreviewEnabled == nil)
local quietCount = #messages
Trink:QueueSwapReport("equip", 13, 200)
assert(not Trink.swapReport and #messages == quietCount,
  "disabled swap updates must not queue a chat report")
assert(bindings.Q == "CLICK TrinkSlot1Button:LeftButton" and savedBindingSet == 1
  and bindings.R == "JUMP" and slot1.hotkey.text == "Q")
Trink.addonKeybindingsPage:Show()
local keyPageLabel
for _, widget in ipairs(widgets) do
  if widget.parent == Trink.addonKeybindingsPage and widget.text == "Slot 1: Q" then
    keyPageLabel = widget
  end
end
assert(keyPageLabel)
settings:SelectPage(1)
Trink.addonKeybindingsOpenButton.scripts.OnClick(Trink.addonKeybindingsOpenButton)
assert(settings:IsShown() and settings.selectedPage == 2, "open Keybindings directly from WoW's bindings page")
settings:SelectPage(1)
controls.frame.on.scripts.OnClick(controls.frame.on)
assert(controls.frame.on.check.shown and not controls.frame.off.check.shown
    and Trink.bar.title.shown and TrinkDB.barFrameVisible == false)
controls.badges:SetChecked(true)
controls.badges.scripts.OnClick(controls.badges)
assert(Trink.itemBadgesPreviewEnabled == true and TrinkDB.showItemBadges == false)
controls.reports:SetChecked(true)
controls.reports.scripts.OnClick(controls.reports)
assert(settings.draft.showSwapReports and TrinkDB.showSwapReports == false)
controls.restoreDefaultsAfterUse:SetChecked(true)
controls.restoreDefaultsAfterUse.scripts.OnClick(controls.restoreDefaultsAfterUse)
Trink.barSettingsWindow.controls.cancel.scripts.OnClick(Trink.barSettingsWindow.controls.cancel)
assert(TrinkDB.restoreDefaultsAfterUse == false, "Cancel keeps the saved cooldown preference")
assert(Trink.itemBadgesPreviewEnabled == nil and TrinkDB.showItemBadges == false
  and TrinkDB.showSwapReports == false and not Trink.bar.title.shown and not settings.events.PLAYER_EQUIPMENT_CHANGED)
Trink.addonKeybindingsPage:Hide()
Trink:OpenBarSettings()
assert(settings:IsShown() and not settings.controls.save.enabled)
settings:SelectPage(1)
chooseLayout("Separate")
assert(not Trink.bar.shown and TrinkDB.barLayout == "vertical")
assert(not controls.frame.on.shown and not controls.frame.off.shown and controls.frame.note.shown
  and slot1.border.shown and slot2.border.shown and not settings.events.PLAYER_EQUIPMENT_CHANGED)
do
  local height = settings.height
  controls.frame.on.scripts.OnClick(controls.frame.on)
  assert(not settings.draft.barFrameVisible, "Separate cannot overwrite the grouped frame preference")
  chooseLayout("Horizontal")
  assert(settings.height > height and controls.frame.off.check.shown and controls.frame.off.shown
    and not controls.frame.note.shown and not Trink.bar.title.shown and settings.events.PLAYER_EQUIPMENT_CHANGED)
  chooseLayout("Separate")
end
  chooseDragModifier("Alt")
  assert(settings.draft.barDragModifier == "alt" and TrinkDB.barDragModifier == "shift"
    and controls.layoutHint.text:find("Alt", 1, true))
  altHeld = true
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LALT", 1)
  assert(slot1.dragCover.mouseEnabled)
  local altHolderMoves = Trink.barHolders[13].movingStarts
  slot1.dragCover.scripts.OnDragStart(slot1.dragCover)
  assert(Trink.barHolders[13].movingStarts == altHolderMoves + 1)
  slot1.dragCover.scripts.OnDragStop(slot1.dragCover)
  altHeld = false
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LALT", 0)
settings:SelectPage(2)
controls.keybinds[13].clear.scripts.OnClick(controls.keybinds[13].clear)
assert(#settings.draft.keys[13] == 0 and bindings.Q == "CLICK TrinkSlot1Button:LeftButton"
  and set1.text == "Unbound" and not controls.keybinds[13].clear.enabled)
set1.scripts.OnClick(set1)
settings:SelectPage(1)
assert(not set1.keyboardEnabled and not settings.capturing and set1.text == "Unbound"
  and not settings.events.PLAYER_EQUIPMENT_CHANGED,
  "leaving the tab stops key capture without discarding the draft")
controls.cancel.scripts.OnClick(controls.cancel)
assert(not settings:IsShown() and Trink.bar.shown and slot1.width == 48
    and TrinkDB.barLayout == "vertical" and TrinkDB.barDragModifier == "shift"
    and bindings.Q == "CLICK TrinkSlot1Button:LeftButton")
  ctrlHeld = true
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
  assert(slot1.dragCover.mouseEnabled == false)
  ctrlHeld = false
  shiftHeld = true
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  assert(slot1.dragCover.mouseEnabled)
  shiftHeld = false
  barEvents.scripts.OnEvent(barEvents, "MODIFIER_STATE_CHANGED", "LSHIFT", 0)
local settingsEvents
for _, widget in ipairs(widgets) do
  if widget ~= frame and rawget(widget, "events") and widget.events.PLAYER_REGEN_DISABLED
      and widget.events.UPDATE_BINDINGS then settingsEvents = widget end
end
assert(settingsEvents)
Trink:OpenBarSettings()
do
  -- WoW may change the anchor to the nearest edge on drag stop.
  local top = settings.height + 60
  settings.scripts.OnDragStart(settings)
  settings:ClearAllPoints()
  settings:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 60)
  settings.scripts.OnDragStop(settings)
  settings:SelectPage(2)
  assert(settings.point == "TOPRIGHT" and settings.relativePoint == "BOTTOMRIGHT"
    and settings.anchorX == -100 and settings.anchorY == top,
    "changing tabs after a drag must keep the title bar at its screen position")
  -- Even if WoW has two bindings for a slot, opening the tab cannot clear one.
  bindings["SHIFT-Q"] = bindings.Q
  settingsEvents.scripts.OnEvent(settingsEvents, "UPDATE_BINDINGS")
  assert(set1.text == "Q / SHIFT-Q" and not controls.save.enabled,
    "display both existing bindings without staging any changes")
  set1.scripts.OnEnter(set1)
  assert(GameTooltip.lines:find("replace both bindings", 1, true))
  set1.scripts.OnLeave(set1)
  bindings["SHIFT-Q"] = nil
  settingsEvents.scripts.OnEvent(settingsEvents, "UPDATE_BINDINGS")
  assert(set1.text == "Q" and not controls.save.enabled)
  settings:SelectPage(1)
  assert(settings.anchorY == top and settings.height + 60 == top)
end
chooseLayout("Horizontal")
assert(settings.draft.barLayout == "horizontal")
combat = true
settingsEvents.scripts.OnEvent(settingsEvents, "PLAYER_REGEN_DISABLED")
assert(not settings:IsShown() and settings.draft.barLayout == "horizontal")
combat = false
settingsEvents.scripts.OnEvent(settingsEvents, "PLAYER_REGEN_ENABLED")
assert(settings:IsShown() and settings.draft.barLayout == "horizontal")
controls.cancel.scripts.OnClick(controls.cancel)
assert(TrinkDB.barLayout == "vertical" and Trink.bar.height > Trink.bar.width)
Trink:OpenBarSettings()
assert(not controls.reports.checked and not controls.save.enabled)
controls.reports:SetChecked(true)
controls.reports.scripts.OnClick(controls.reports)
controls.save.scripts.OnClick(controls.save)
assert(TrinkDB.showSwapReports and settings:IsShown() and settings.selectedPage == 1
  and not controls.save.enabled, "saving chat updates keeps the Button Bar tab open")
controls.reports:SetChecked(false)
controls.reports.scripts.OnClick(controls.reports)
assert(controls.save.enabled)
controls.cancel.scripts.OnClick(controls.cancel)
assert(not settings:IsShown() and TrinkDB.showSwapReports, "cancel discards only changes since the last save")
do
  local status, changed, open, original = Trink.TravelGearStatus, Trink.TravelChanged, Trink.OpenTravelTrinket, Trink.db
  Trink.db = setmetatable({ travelMount = true, travelRun = false, travelSwim = false, items = {
    { id = 11122, enabled = true, environment = "mounted" },
    { id = 274648, enabled = true, environment = "desert", mountedOnly = true },
  } }, { __index = original })
  local scans, edits = 0, 0
  local gear = {
    speed = { name = "Swift boots", bonus = 8, icon = 123 },
    minor = { name = "Cloth shoes", bonus = 4, icon = 234, unbound = true },
    belt = { name = "Azure Silk Belt", bonus = 15, icon = 456 },
    cloak = { name = "Cloak of Hermitic Bliss", bonus = 33, icon = 789 },
    ridingSkill = { name = "Riding gloves", icon = 101 },
    clasp = { equipped = true },
    carrot = { equipped = false },
    rose = { equipped = false },
  }
  function Trink:TravelGearStatus(reuse) assert(reuse); scans = scans + 1; return gear end
  local owner = CreateFrame("Frame", nil, UIParent)
  owner:SetSize(766, 600)
  local travel = Trink:CreateLoadoutTravel(owner)
  local switch, items, slider = travel.toggle, travel.items, travel.delay
  local totals, panel = travel.totals, travel.guidePanel
  local function refresh(snapshot)
    local h = travel:Refresh(718, snapshot)
    assert(h == travel.footer.height and h <= 180 and travel.header.height == 36)
    assert(totals.desert.anchorY - totals.desert.height == -h)
    assert(totals.mounted.anchorY - totals.mounted.height == totals.desert.anchorY)
    assert(totals.swim.anchorY - totals.swim.height == totals.mounted.anchorY)
    assert(totals.run.anchorY - totals.run.height == totals.swim.anchorY)
  end
  function Trink:TravelChanged() edits = edits + 1; refresh(gear) end
  assert(scans == 0 and not travel.header.shown and not travel.footer.shown)
  travel.header:Show()
  travel.footer:Show()
  refresh()
  assert(travel.header.events.UNIT_AURA and not settings.events.UNIT_AURA)
  assert(travel.selected == "run" and travel.tabs.run.text == "Running"
    and travel.tabs.swim.text == "Swimming" and travel.tabs.mounted.text == "Riding")
  local function activity(mode)
    local before, tab = scans, travel.tabs[mode]
    assert(tab.parent == panel, "activities belong in the guide")
    if travel.selected ~= mode then
      travel.guide.scripts.OnEnter(travel.guide)
      tab.scripts.OnClick(tab)
      if not panel.pinned then panel.close.scripts.OnClick(panel.close) end
    end
    assert(scans == before and travel.selected == mode, "reuse the gear snapshot when switching guide tabs")
    assert(switch.shown and switch.relative.text == "Auto-equip travel gear" and not travel.checks)
    assert(travel.bonusHeading.label.text == "Speed bonuses" and totals[mode].anchorY < travel.bonusHeading.anchorY)
    for name, row in pairs(totals) do
      assert(row.shown and row.parent == travel.footer, mode .. " summary " .. name)
    end
  end
  local function guide(widget, label)
    local before = scans
    widget.scripts.OnEnter(widget)
    assert(panel.shown and panel.mouseEnabled and panel.clampedToScreen)
    local row
    for _, candidate in ipairs(panel.rows) do
      if candidate.shown and candidate.label.text == label then row = candidate end
    end
    assert(row and row.icon.texture and row.value.text == "+" .. Trink.TRAVEL_BONUSES[row.key] .. "%",
      "show " .. label .. " in the gear guide")
    local item = gear[row.key]
    assert(row.check.shown == (item ~= nil and (not item.count or item.count >= 2)))
    widget.scripts.OnLeave(widget)
    panel.mouseOver = true
    advance(.5)
    assert(panel.shown, "allow moving from the trigger into the guide")
    row.scripts.OnEnter(row)
    assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == row and GameTooltip.text:find(label, 1, true))
    assert(GameTooltip.allLinesWhite and not GameTooltip.lines:find("Equip manually", 1, true))
    local extra = items[row.key].extra
    if extra and extra.pieces then
      for _, id in ipairs(extra.pieces) do
        assert(GameTooltip.lines:find(extra.names[id], 1, true)
          and GameTooltip.lines:find(Trink.TRAVEL_SOURCES[id], 1, true), GameTooltip.lines)
      end
    else
      assert(GameTooltip.lines:find(Trink.TRAVEL_SOURCES[row.key], 1, true), GameTooltip.lines)
    end
    local breakdown, help = GameTooltip.doubleLines, GameTooltip.lines
    assert(breakdown[1][2] == "Total" and breakdown[2][1]:find("Now", 1, true)
      and not help:find("Only the fastest base", 1, true) and not help:find("Up to +", 1, true))
    panel.mouseOver = false
    row.scripts.OnLeave(row)
    advance(.5)
    assert(not GameTooltip:IsShown() and not panel.shown and scans == before)
    return breakdown, help
  end
  activity("run")
  assert(scans == 1 and totals.run.parts.speed.icon.texture == 123 and totals.run.parts.speed.value.text == "+8%")
  assert(totals.run.parts.minor.value.text == "+4%" and totals.run.parts.clasp.shown and totals.swim.parts.clasp.shown)
  assert(totals.run.tint.color[4] ~= totals.swim.tint.color[4]
    and slider.parent.shown and travel.bonusHeading.anchorY < slider.parent.anchorY, "alternate rows below the delay")
  guide(travel.guide, "Nightskulker Ring")
  guide(travel.guide, "Boots - Speed")
  do
    local original, savedZone = gear, zone
    zone = "Elwynn Forest"
    gear = { clasp = { equipped = true }, minor = { name = "Spellbinder Boots", icon = 555, enchant = 911 },
      showLeather = true }
    refresh(gear)
    local rows, help = guide(travel.guide, "Arathi Basin boots")
    assert(#rows == 3 and rows[1][1] == "Running" and rows[2][2] == "+5%" and rows[3][2] == "+8%")
    assert(rows[2][1]:find("Hyjal Postal Clasp", 1, true) and rows[3][1]:find("Arathi Basin boots", 1, true)
      and not rows[3][1]:find("555", 1, true) and help:find("Minor Speed stays on Spellbinder Boots", 1, true)
      and help:find("doesn't stack", 1, true), "never transfer Minor Speed to the proposed Arathi boots")
    gear = { speed = { name = "Enchanted Boots", icon = 556, enchant = 8737 }, showLeather = true }
    refresh(gear)
    rows, help = guide(travel.guide, "Grovewalker Treads")
    assert(#rows == 3 and rows[2][2] == "+8%" and rows[3][2] == "+13%"
      and rows[3][1]:find("Re-enchanted", 1, true) and rows[3][1]:find("+5%", 1, true)
      and rows[3][1]:find("+8%", 1, true) and not rows[3][1]:find("|T556:", 1, true)
      and help:find("Apply Speed", 1, true), "show the compatible enchant as a separate step")
    gear, zone = original, savedZone
    refresh(gear)
  end
  travel.guide.scripts.OnClick(travel.guide)
  travel.guide.scripts.OnLeave(travel.guide)
  advance(1)
  assert(panel.shown and panel.pinned and panel.scroll.ScrollBar.shown)
  panel.scroll.scripts.OnMouseWheel(panel.scroll, -1)
  assert(panel.scroll:GetVerticalScroll() > 0)
  panel.rows[2].scripts.OnEnter(panel.rows[2])
  assert(GameTooltip:IsShown())
  activity("swim")
  assert(panel.shown and panel.pinned and panel.scroll:GetVerticalScroll() == 0 and not panel.scroll.ScrollBar.shown
    and not GameTooltip:IsShown(), "changing activity clears stale tooltips and resets scroll without unpinning")
  panel.pin.scripts.OnClick(panel.pin)
  owner.GetLeft = function() return UIParent:GetWidth() - owner:GetWidth() - 8 end
  travel.guide.scripts.OnEnter(travel.guide)
  assert(panel.point == "TOPRIGHT" and panel.relativePoint == "TOPLEFT" and not panel.scroll.ScrollBar.shown,
    "the short swimming guide fits beside the main window at the right edge")
  panel.pin.scripts.OnClick(panel.pin)
  assert(panel.pinned and panel.shown)
  panel.rows[1].scripts.OnEnter(panel.rows[1])
  panel.close.scripts.OnClick(panel.close)
  assert(not panel.shown and not panel.pinned and not GameTooltip:IsShown())
  owner.GetLeft = nil
  owner:SetSize(UIParent:GetWidth() - 200, 436)
  travel.guide.scripts.OnClick(travel.guide)
  activity("run")
  assert(panel.relative == travel.guide and panel.relativePoint == "BOTTOMRIGHT"
    and panel.height + 175 < owner.height and panel.scroll.ScrollBar.shown,
    "when neither side fits, open below the trigger and limit the guide's height")
  owner:SetSize(766, 600)
  owner.scripts.OnDragStop(owner)
  assert(panel.relative == owner and panel.relativePoint == "TOPRIGHT", "moving the window repositions the guide")
  Trink.db.enabled = false
  refresh(gear)
  assert(not panel.shown and not panel.pinned and travel.header.alpha == .4 and travel.footer.alpha == .4)
  assert(not switch:IsEnabled() and not travel.useAll:IsEnabled(), "master pause covers travel gear")
  Trink.db.enabled = true
  refresh(gear)
  assert(travel.header.alpha == 1 and travel.footer.alpha == 1)
  assert(totals.swim.parts.belt.shown and totals.swim.parts.cloak.value.text == "+33%")
  activity("mounted")
  assert(totals.mounted.parts.carrot.shown and totals.desert.parts.rose.value.text == "+7%"
    and totals.mounted.parts.ridingSkill.value.text == "+2%")
  do
    local rows = guide(travel.guide, "Mithril Spurs")
    assert(rows[1][1] == "Mounted" and rows[2][2] == "+5%" and rows[3][2] == "+9%"
      and rows[4][1] == "Mounted (deserts)" and rows[5][2] == "+12%" and rows[6][2] == "+16%")
  end
  assert(totals.run.caption.text == "Running" and totals.swim.caption.text == "Swimming"
    and totals.mounted.caption.text == "Mounted" and totals.desert.caption.text == "Mounted (deserts)")
  local function bonus(mode, key, counted, hint)
    local part = totals[mode].parts[key]
    assert(part.shown and part.icon.texture and part.value.text == "+" .. Trink.TRAVEL_BONUSES[key] .. "%")
    assert(part.counted == counted and part.icon.desaturated == not counted
      and (part.value.textColor[2] > part.value.textColor[1]) == counted, mode .. " " .. key)
    part.scripts.OnEnter(part)
    assert(GameTooltip.text:find(items[key].label, 1, true)
      and GameTooltip.lines:find(hint, 1, true), GameTooltip.lines)
    part.scripts.OnLeave(part)
  end
  assert(totals.run.amount.text == "+5%" and totals.swim.amount.text == "+5%",
    "the Clasp works independently of the gear switch")
  activity("swim")
  bonus("swim", "cloak", false, "Click Use all to include swimming gear.")
  activity("run")
  bonus("run", "clasp", true, "fastest")
  bonus("run", "minor", false, "bind")
  do
    local id
    function Trink:OpenTravelTrinket(item) id = item end
    for _, info in ipairs({ { "run", "clasp", 260308 }, { "swim", "clasp", 260308 },
      { "mounted", "carrot", 11122 }, { "desert", "rose", 274648 } }) do
      local part = totals[info[1]].parts[info[2]]
      id = nil
      part.scripts.OnClick(part)
      assert(id == info[3], "speed icons lead to their trinket")
    end
    assert(not totals.run.parts.speed.scripts.OnClick)
  end
  assert(switch.thumb and switch.checked and switch.stateLabel.text == "ON")
  assert(travel.activityLabel.shown and travel.activityLabel.text == "Riding only" and travel.useAll.shown
    and not Trink.db.travelRun and not Trink.db.travelSwim and Trink.db.travelMount and edits == 0,
    "opening the tab preserves existing activity preferences")
  switch.scripts.OnEnter(switch)
  assert(GameTooltip.lines:find("Use all"))
  switch.scripts.OnLeave(switch)
  Trink.db.travelRun = true
  refresh(gear)
  assert(travel.activityLabel.text == "Running and riding only" and edits == 0)
  Trink.db.travelRun = false
  refresh(gear)
  assert(slider.minValue == 1 and slider.maxValue == 10 and slider.value == 2)
  slider.scripts.OnEnter(slider)
  assert(slider.caption.text == "Running and swimming gear equip delay (2s)" and slider.help.text == "Excludes trinkets."
    and GameTooltip.lines:find("Running and swimming share this delay.", 1, true)
    and GameTooltip.lines:find("Set trinket delays in Active Trinkets.", 1, true))
  slider.scripts.OnLeave(slider)
  do
    local sample = { clasp = gear.clasp, minor = gear.minor, speed = { pending = true },
      runeblade = { unusable = "Requires weapon training." },
      postmaster = { count = 1, pieces = { [13388] = { id = 13388 } } } }
    refresh(sample)
    assert(not slider.parent.shown and travel.bonusHeading.anchorY == -8,
      "skip the delay and its space for only a trinket, unbound, pending, unusable or incomplete gear")
    sample.belt = { equipped = true }
    refresh(sample)
    assert(slider.parent.shown and slider.caption.text == "Swimming gear equip delay (2s)")
    sample.belt = nil
    sample.postmaster.count, sample.postmaster.pieces[13389] = 2, { id = 13389, unbound = true }
    refresh(sample)
    assert(not slider.parent.shown, "a set needs two usable pieces")
    sample.postmaster.pieces[13389].unbound = nil
    refresh(sample)
    assert(slider.parent.shown and slider.caption.text == "Running gear equip delay (2s)")
    refresh({ spry = { skipRun = true } })
    assert(slider.caption.text == "Swimming gear equip delay (2s)" and not totals.run.parts.spry.shown)
    refresh({ spry = { skipSwim = true } })
    assert(slider.caption.text == "Running gear equip delay (2s)" and not totals.swim.parts.spry.shown)
    refresh(gear)
  end
  local function toggle()
    assert(switch:IsEnabled())
    switch:SetChecked(not switch:GetChecked())
    switch.scripts.OnClick(switch)
    assert(switch.checked == Trink.db.travelRun and switch.checked == Trink.db.travelSwim
      and switch.checked == Trink.db.travelMount and not travel.useAll.shown and not travel.activityLabel.shown)
  end
  travel.useAll.scripts.OnClick(travel.useAll)
  assert(Trink.db.travelRun and Trink.db.travelSwim and Trink.db.travelMount and not travel.useAll.shown
    and not travel.activityLabel.shown and switch.checked and edits == 1, "Use all enables all three in one edit")
  activity("mounted")
  toggle()
  assert(not switch.checked and switch.stateLabel.text == "OFF"
    and totals.run.amount.text == "+5%" and totals.swim.amount.text == "+5%" and totals.mounted.amount.text == "+3%",
    "a gear pause leaves trinket rules active")
  activity("swim")
  toggle()
  assert(totals.run.amount.text == "+8%" and totals.swim.amount.text == "+33%")
  bonus("swim", "belt", false, "Doesn't stack with Cloak of Hermitic Bliss (+33%)")
  bonus("swim", "cloak", true, "fastest")
  slider:SetValue(8)
  assert(slider.parent.shown and slider.caption.text == "Running and swimming gear equip delay (8s)")
  activity("run")
  bonus("run", "clasp", false, "Doesn't stack with Boots - Speed (+8%)")
  bonus("run", "speed", true, "fastest")
  assert(scans == 1 and edits == 4 and slider.value == 8 and Trink.db.travelDelay == 8
    and not TrinkDB.travelRun and not TrinkDB.travelSwim, "switch and delay edit the main draft")
  Trink.db.autoTrinkets = false
  refresh(gear)
  bonus("mounted", "carrot", false, "Turn on Auto-equip trinkets")
  assert(switch.checked and totals.mounted.amount.text == "+2%" and totals.run.amount.text == "+8%",
    "turning off trinkets keeps the travel gear switch and equipment bonuses active")
  Trink.db.autoTrinkets = true
  gear.belt = nil
  gear.minor.unbound, gear.minor.pending = nil, true
  gear.waiting = { [5001] = true }
  refresh()
  assert(scans == 2 and travel.waiting[5001])
  bonus("run", "minor", false, "Waiting for item")
  activity("swim")
  assert(not totals.swim.parts.belt.shown and totals.swim.parts.cloak.shown)
  guide(travel.guide, "Azure Silk Belt")
  activity("run")
  gear.minor.pending, gear.waiting = nil, nil
  refresh()
  assert(scans == 3 and not travel.waiting)
  activity("mounted")
  gear.boots = { name = "Spurred boots", icon = 202 }
  gear.outrider = { name = "Outrider's Gloves", icon = 204 }
  gear.showLeather, gear.showOutrider = true, true
  refresh()
  assert(scans == 4 and totals.mounted.parts.boots.icon.texture == 202 and totals.mounted.parts.boots.value.text == "+4%")
  assert(Trink.db.travelMount and switch.checked)
  assert(totals.mounted.amount.text == "+9%" and totals.desert.amount.text == "+16%" and scans == 4)
  do
    local old = C_UnitAuras
    C_UnitAuras = { GetUnitAuraBySpellID = function(unit, id)
      if unit == "player" and id == 1289654 then return { spellId = id } end
    end }
    travel.header.scripts.OnEvent(travel.header, "UNIT_AURA", "target")
    assert(not totals.mounted.parts.gift.shown)
    travel.header.scripts.OnEvent(travel.header, "UNIT_AURA", "player")
    assert(totals.mounted.parts.gift.shown and scans == 4
      and totals.mounted.amount.text == "+19%" and totals.desert.amount.text == "+26%"
      and totals.mounted.height == 22 and totals.desert.anchorY <= totals.mounted.anchorY - totals.mounted.height)
    bonus("mounted", "gift", true, "Counts")
    C_UnitAuras = old
    travel.header.scripts.OnEvent(travel.header, "UNIT_AURA", "player")
    assert(not totals.mounted.parts.gift.shown and totals.mounted.amount.text == "+9%" and scans == 4,
      "when Gift expires, refresh both totals without a bag scan")
  end
  bonus("mounted", "rose", false, "deserts")
  bonus("desert", "rose", true, "Counts")
  bonus("desert", "outrider", false, "doesn't stack")
  Trink.db.items[1].enabled = false
  refresh(gear)
  bonus("mounted", "carrot", false, "Enable")
  assert(totals.mounted.amount.text == "+6%" and totals.desert.amount.text == "+13%")
  local last = totals.desert.parts.outrider
  assert(last.anchorX + last.width < totals.desert.amount.anchorX
    and totals.desert.caption:GetStringWidth() <= totals.desert.caption.width)
  gear.rose, gear.carrot, gear.clasp, gear.speed = nil, nil, nil, nil
  refresh()
  assert(totals.desert.shown and totals.desert.amount.text == "+6%" and not totals.mounted.parts.rose.shown
    and not totals.desert.parts.rose.shown and not totals.mounted.parts.carrot.shown
    and totals.mounted.amount.text == "+6%" and totals.run.amount.text == "+4%" and scans == 5)
  activity("run")
  bonus("run", "minor", true, "fastest")
  local previousZone = zone
  zone = "Elwynn Forest"
  gear.nightskulker = { name = "Nightskulker Ring", icon = 999 }
  gear.predaceous = { name = "Predaceous Band", icon = 998 }
  refresh()
  assert(scans == 6 and totals.run.parts.nightskulker.shown and totals.run.parts.predaceous.shown
    and totals.run.amount.text == "+6%" and totals.run.parts.predaceous.counted)
  bonus("run", "nightskulker", false, "Duskwood")
  zone = "Duskwood"
  refresh(gear)
  assert(scans == 6 and totals.run.amount.text == "+8%" and totals.run.parts.nightskulker.counted
    and totals.run.parts.predaceous.counted and totals.swim.amount.text == "+33%",
    "both local running bonuses should stack without a bag rescan")
  gear.ringSlots = { [12] = "item:5003" }
  refresh()
  assert(scans == 7 and totals.run.amount.text == "+6%", "preview only one ring if one original is missing")
  gear.ringSlots = nil
  zone = "Tanaris"
  refresh(gear)
  assert(scans == 7 and totals.run.amount.text == "+4%" and not totals.run.parts.nightskulker.counted
    and not totals.run.parts.predaceous.counted)
  do
    local hyjal = { minor = gear.minor, collar = { id = 281598 } }
    refresh(hyjal)
    bonus("run", "collar", false, "Mount Hyjal")
    zone = "Mount Hyjal"
    refresh(hyjal)
    bonus("run", "collar", true, "Counts")
    assert(totals.run.amount.text == "+8%" and scans == 7)
    zone = "Tanaris"
  end
  do
    local original = gear
    gear = { clasp = { equipped = true }, minor = original.minor, showLeather = true,
      spry = { name = "Spry Boots", icon = 301 }, speed = { name = "Fast boots", icon = 302 } }
    for _, ring in ipairs(Trink.TRAVEL_RINGS) do
      gear[ring.key] = { name = ring.name, icon = ring.id }
    end
    gear.postmaster = { count = 1, pieces = { [13388] = { id = 13388 } } }
    refresh()
    assert(totals.run.parts.postmaster.shown)
    guide(travel.guide, "The Postmaster")
    bonus("run", "postmaster", false, "two pieces")
    local positions = {}
    for _, key in ipairs(totals.run.keys) do
      local part = totals.run.parts[key]
      assert(part.shown == (gear[key] ~= nil))
      if part.shown then
        local position = part.anchorX .. "," .. part.anchorY
        assert(not positions[position] and part.anchorX + part.width < totals.run.amount.anchorX,
          "crowded speed preview overlaps " .. key)
        positions[position] = true
      end
    end
    assert(scans == 8 and totals.run.amount.text == "+8%" and not totals.swim.parts.cloak.shown)
    gear = original
    refresh()
  end
  zone = previousZone
  toggle()
  assert(totals.run.amount.text == "+0%" and scans == 9)
  bonus("run", "minor", false, "Turn on Auto-equip travel gear")
  gear.minor, gear.predaceous, gear.nightskulker = nil, nil, nil
  refresh()
  assert(scans == 10 and totals.run.empty.shown and not totals.run.parts.nightskulker.shown
    and slider.parent.shown and slider.caption.text == "Swimming gear equip delay (8s)")
  guide(travel.guide, "Nightskulker Ring")
  activity("swim")
  assert(totals.swim.parts.cloak.shown and not totals.swim.parts.spry.shown)
  refresh({})
  assert(not slider.parent.shown and totals.run.empty.shown and totals.swim.empty.shown
    and totals.mounted.empty.shown and totals.desert.empty.shown)
  travel.guide.scripts.OnClick(travel.guide)
  assert(panel.shown and panel.pinned)
  travel.header:Hide()
  travel.footer:Hide()
  assert(not panel.shown and not panel.pinned and not travel.header.events.UNIT_AURA,
    "leaving Active Travel Gear dismisses the guide and stops watching buffs")
  Trink.TravelGearStatus, Trink.TravelChanged, Trink.OpenTravelTrinket, Trink.db = status, changed, open, original
end
inventory[13] = 200
cooldowns[13] = { 0, 0, 1 }
barEvents.scripts.OnEvent(barEvents, "PLAYER_EQUIPMENT_CHANGED", 13)
assert(slot1.icon.texture == "icon-200")
assert(Trink:SetDefault(13, 200))
assert(Trink:SetDefault(14, 100))
assert(Trink:AddItem(270226))
assert(Trink:AddItem(274648))
assert(Trink:AddItem(19141))
assert(Trink.db.items[1].slotMode == "auto" and Trink.db.items[2].slotMode == "auto"
  and Trink.db.items[3].slotMode == "auto",
  "new rule rows should start with automatic slots")
-- Keep the legacy per-slot scenarios below pinned to their previous Slot 2
-- behavior. The Auto placement and UI are exercised in separate checks.
for index = 1, 3 do assert(Trink:SetRuleSlot(index, 14)) end
assert(Trink.db.items[1].environment == "forest")
assert(Trink.db.items[2].environment == "desert")
assert(Trink.db.items[2].mountedOnly and Trink.db.items[2].unequipOnTarget
    and not Trink.db.items[1].unequipOnTarget and not Trink.db.items[3].unequipOnTarget)
assert(Trink:NormalizeItems({ { id = 274648, environment = "desert" } })[1].mountedOnly)
assert(Trink.db.items[3].environment == "cleanse")
-- Water remains a separate, unconditional choice for pre-equipping Luffa.
Trink.db.items[3].environment = "water"
local buffRagRefreshes = 0
BuffRag = { db = {}, RequestRefresh = function() buffRagRefreshes = buffRagRefreshes + 1 end }
Trink.lastSupportedSignature = ""
Trink:Schedule(0)
assert(buffRagRefreshes == 1)
Trink:Schedule(0)
assert(buffRagRefreshes == 1)
Trink.db.items[3].enabled = false
Trink:Schedule(0)
assert(buffRagRefreshes == 2)
Trink.db.items[3].enabled = true
Trink:Schedule(0)
assert(buffRagRefreshes == 3)
BuffRag = nil
-- The first two identical conditions occupy separate slots; later rows can back up either slot.
local savedItems = Trink.db.items
local savedZone, savedInstance, savedInstanceType, savedInstanceID =
  zone, instanceName, instanceType, instanceID
local commission = Trink:NormalizeItems({
  { id = 12846, environment = "zone", zoneName = "Western Plaguelands", slot = 14, enabled = true },
})[1]
assert(commission and commission.environment == "zone"
  and commission.zoneName == "Western Plaguelands",
  "exact Zone rule must survive saved-item normalization")
local migratedCommission = Trink:NormalizeItems({
  { id = 12846, environment = "zone", zoneName = "WPL", slot = 14, enabled = true },
}, true)[1]
assert(migratedCommission.environment == "argentdawn" and migratedCommission.slot == 14,
  "the old suggested WPL Commission rule must migrate once")
assert(Trink:NormalizeItems({ migratedCommission })[1].environment == "argentdawn",
  "the Argent Dawn areas rule must survive saved-item normalization")
local west = { id = 12846, environment = "zone", zoneName = "Western Plaguelands", slot = 13, enabled = true }
local westSecond = { id = 820, environment = "zone", zoneName = "western plaguelands", slot = 13, enabled = true }
local westKey = Trink:RuleGroupKey(west)
assert(westKey and westKey == Trink:RuleGroupKey(westSecond),
  "Zone grouping must ignore zone-name case")
Trink.db.items = { west, westSecond }
Trink:BalanceRuleSlots()
assert(west.slot == 13 and westSecond.slot == 14,
  "the first two WPL trinkets must occupy different slots")
Trink.db.items = {
  { id = 821, environment = "forest", slot = 14, enabled = true },
  { id = 822, environment = "mounted", slot = 14, enabled = true },
  { id = 823, environment = "water", slot = 14, enabled = true },
  { id = 12846, environment = "zone", zoneName = "Western Plaguelands", slot = 14, enabled = true },
  { id = 824, environment = "instance", instanceName = "Scholomance", slot = 14, enabled = true },
}
for _, id in ipairs({ 12846, 821, 822, 823, 824 }) do bag[#bag + 1] = id end
zone, instanceName, instanceType, instanceID = "Western Plaguelands", "", "none", nil
local wpl = Trink:ReadEnvironment()
assert(Trink:Choose(14, wpl, "", nil).id == 12846,
  "Argent Dawn Commission must win over a broad WPL biome")
wpl.mounted = true
assert(Trink:Choose(14, wpl, "", nil).id == 12846,
  "exact Zone rule must outrank Mounted")
wpl.mounted = false
wpl.water = true
assert(Trink:Choose(14, wpl, "", nil).id == 12846,
  "exact Zone rule must outrank Water")
zone = "Eastern Plaguelands"
local epl = Trink:ReadEnvironment()
assert(Trink:Choose(14, epl, "", nil).id ~= 12846,
  "Western Plaguelands rule must not match Eastern Plaguelands")
zone, instanceName, instanceType = "Western Plaguelands", "Scholomance", "party"
local scholomance = Trink:ReadEnvironment()
assert(Trink:Choose(14, scholomance, instanceName, nil).id == 824,
  "exact dungeon rule must outrank a Zone rule")
Trink.db.items[5].enabled = false
assert(Trink:Choose(14, scholomance, instanceName, nil).id ~= 12846,
  "an outdoor WPL rule must not apply inside Scholomance")
-- Entering WPL must actually equip Commission, then restore the default in EPL.
local beforeZoneInventory = inventory[14]
local beforeZoneBaseline = Trink.db.baseline[14]
local beforeZoneManaged = Trink.db.managed[14]
local beforeZoneSuspend = Trink.db.suspend[14]
local beforeZoneBag = {}
for index, item in ipairs(bag) do beforeZoneBag[index] = item end
for _, entry in ipairs(Trink.db.items) do entry.enabled = entry.id == 12846 end
inventory[14] = 100
Trink.db.baseline[14], Trink.db.managed[14], Trink.db.suspend[14] = nil, nil, nil
zone, instanceName, instanceType, instanceID = "Eastern Plaguelands", "", "none", nil
Trink:Schedule(0)
advance(2)
assert(inventory[14] == 100, "Commission must stay in the bag outside WPL")
zone = "Western Plaguelands"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 12846 and Trink.db.managed[14] == 12846,
  "entering WPL must automatically equip Argent Dawn Commission")
zone = "Eastern Plaguelands"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 100,
  "leaving WPL for EPL must restore the default trinket")
-- The dedicated rule keeps Commission equipped throughout both Plaguelands
-- and the two dungeons, but stops outside those four areas.
Trink.db.items = {
  { id = 12846, environment = "argentdawn", slot = 14, enabled = true },
}
for _, place in ipairs({
  { "Eastern Plaguelands", "", "none" },
  { "Western Plaguelands", "", "none" },
  { "Scholomance", "Scholomance", "party" },
  { "Stratholme", "Stratholme", "party" },
}) do
  zone, instanceName, instanceType = place[1], place[2], place[3]
  local area = Trink:ReadEnvironment()
  assert(area.argentdawn and Trink:Choose(14, area, instanceName, nil).id == 12846,
    "Argent Dawn areas rule must match " .. place[1])
  frame.script(frame, "ZONE_CHANGED_NEW_AREA")
  advance(2)
  assert(inventory[14] == 12846, "Commission must stay equipped in " .. place[1])
end
Trink.db.items[2] = { id = 824, environment = "instance",
  instanceName = "Stratholme", slot = 14, enabled = true }
local stratholme = Trink:ReadEnvironment()
assert(Trink:Choose(14, stratholme, instanceName, nil).id == 824,
  "an exact dungeon rule must outrank Argent Dawn areas")
Trink.db.items[2] = nil
zone, instanceName, instanceType = "Elwynn Forest", "", "none"
local outside = Trink:ReadEnvironment()
assert(not outside.argentdawn and Trink:Choose(14, outside, "", nil) == nil,
  "Argent Dawn areas rule must not match other places")
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 100, "leaving Argent Dawn areas must restore the default trinket")
inventory[14] = beforeZoneInventory
bag = beforeZoneBag
Trink.db.baseline[14], Trink.db.managed[14], Trink.db.suspend[14] =
  beforeZoneBaseline, beforeZoneManaged, beforeZoneSuspend
zone, instanceName, instanceType, instanceID =
  savedZone, savedInstance, savedInstanceType, savedInstanceID
Trink.db.items = savedItems
for index = #bag, 1, -1 do
  if bag[index] == 12846 or (bag[index] >= 820 and bag[index] <= 824) then
    table.remove(bag, index)
  end
end
local mixedRule = Trink:NormalizeItems({
  { id = 19812, environment = "argentdawn", slot = 14, enabled = true,
    extraPlaces = {
      { category = "raid", name = "Naxxramas" },
      { category = "dungeon", name = "Stratholme" },
    } },
})[1]
assert(#mixedRule.extraPlaces == 2 and mixedRule.extraPlaces[1].name == "Naxxramas",
  "multiple selected places must survive saved-item normalization")
bag[#bag + 1] = 19812
Trink.db.items = { mixedRule }
local raidArea = { instanceType = "raid", zoneName = "Eastern Plaguelands",
  argentdawn = false, mounted = false }
assert(Trink:Choose(14, raidArea, "Naxxramas", nil) == mixedRule,
  "Rune must match its selected raid without losing the Argent Dawn rule")
raidArea.forest = true
Trink.db.items = {
  { id = 821, environment = "forest", slot = 14, enabled = true }, mixedRule,
}
bag[#bag + 1] = 821
assert(Trink:Choose(14, raidArea, "Naxxramas", nil) == mixedRule,
  "an exact added raid must outrank an earlier broad biome rule")
table.remove(bag, #bag)
Trink.db.items = { mixedRule }
assert(Trink:Choose(14, raidArea, "Molten Core", nil) == nil,
  "an unselected raid must not match")
local dawnArea = { instanceType = "none", zoneName = "Western Plaguelands",
  argentdawn = true, mounted = false }
assert(Trink:Choose(14, dawnArea, "", nil) == mixedRule,
  "Rune must also match the bundled Argent Dawn areas")
mixedRule.extraPlaces[#mixedRule.extraPlaces + 1] =
  { category = "zone", name = "Western Plaguelands", negative = true }
local restoredNegative = Trink:NormalizeItems({ mixedRule })[1]
assert(restoredNegative.extraPlaces[3].negative
  and Trink:Choose(14, dawnArea, "", nil) == nil,
  "a saved negative zone must override the broad Argent Dawn rule")
local eastDawnArea = { instanceType = "none", zoneName = "Eastern Plaguelands",
  argentdawn = true, mounted = false }
assert(Trink:Choose(14, eastDawnArea, "", nil) == mixedRule,
  "a negative zone must leave the other Argent Dawn areas active")
table.remove(mixedRule.extraPlaces)
mixedRule.extraPlaces[#mixedRule.extraPlaces + 1] =
  { category = "dungeon", name = "Stratholme", negative = true }
local stratArea = { instanceType = "party", zoneName = "Eastern Plaguelands",
  argentdawn = true, mounted = false }
assert(Trink:Choose(14, stratArea, "Stratholme", nil) == nil,
  "a negative dungeon must override an included Argent Dawn dungeon")
table.remove(mixedRule.extraPlaces)
local placesOnly = Trink:NormalizeItems({
  { id = 19812, environment = "places", slot = 14, enabled = true,
    extraPlaces = { { category = "raid", name = "Naxxramas" },
      { category = "raid", name = "Blackwing Lair" } } },
})[1]
Trink.db.items = { placesOnly }
assert(Trink:Choose(14, raidArea, "Blackwing Lair", nil) == placesOnly
  and Trink:Choose(14, raidArea, "Naxxramas", nil) == placesOnly
  and Trink:Choose(14, dawnArea, "", nil) == nil,
  "a places-only rule must match either selected raid and no broad area")
assert(Trink:Choose(14, { instanceType = "party", mounted = false }, "Naxxramas", nil) == nil,
  "raid selections must not match a dungeon with the same name")
placesOnly.extraPlaces[3] = { category = "raid", name = "Temple of Ahn'Qiraj" }
assert(Trink:Choose(14, raidArea, "Ahn'Qiraj", nil) == placesOnly,
  "a saved Ahn'Qiraj raid must still match the shorter instance name")
placesOnly.extraPlaces[4] = { category = "dungeon", name = "The Stockade" }
assert(Trink:Choose(14, { instanceType = "party", mounted = false },
  "Stormwind Stockade", nil) == placesOnly,
  "the Stockade dropdown name must match the longer instance name")
placesOnly.extraPlaces[3] = { category = "battleground", name = "Warsong Gulch" }
local bgArea = { instanceType = "pvp", mounted = false }
assert(Trink:HasBattlegroundRule(bgArea, "Warsong Gulch", 489)
  and Trink:Choose(14, bgArea, "Warsong Gulch", 489, true) == placesOnly,
  "an added battleground must activate the exact battleground loadout")
local excludedBG = Trink:NormalizeItems({
  { id = 19812, environment = "forest", slot = 14, enabled = true,
    extraPlaces = { { category = "battleground", name = "Warsong Gulch",
      negative = true } } },
})[1]
Trink.db.items = { excludedBG }
bgArea.forest = true
assert(not Trink:HasBattlegroundRule(bgArea, "Warsong Gulch", 489)
  and Trink:Choose(14, bgArea, "Warsong Gulch", 489) == nil
  and Trink:Choose(14, { instanceType = "none", zoneName = "Elwynn Forest",
    forest = true, mounted = false }, "", nil) == excludedBG,
  "an excluded battleground must not activate a BG profile or a forest rule")
local negativeOnly = Trink:NormalizeItems({
  { id = 19812, environment = "places", slot = 14, enabled = true,
    extraPlaces = { { category = "zone", name = "Tanaris", negative = true } } },
})[1]
Trink.db.items = { negativeOnly }
assert(Trink:RuleGroupKey(negativeOnly)
  and Trink:Choose(14, { instanceType = "none", zoneName = "Elwynn Forest",
    mounted = false }, "", nil) == negativeOnly
  and Trink:Choose(14, { instanceType = "none", zoneName = "Tanaris",
    mounted = false }, "", nil) == nil,
  "a Specific places rule with only exclusions must apply everywhere else")
for index = #bag, 1, -1 do if bag[index] == 19812 then table.remove(bag, index); break end end
Trink.db.items = {
  { id = 800, environment = "forest", slot = 13, enabled = true },
  { id = 801, environment = "forest", slot = 13, enabled = true },
  { id = 802, environment = "forest", slot = 13, enabled = true },
  { id = 803, environment = "instance", instanceName = "Sunken Temple", slot = 14, enabled = true },
  { id = 804, environment = "instance", instanceName = "The Temple of Atal'Hakkar", slot = 14, enabled = true },
}
for id = 800, 804 do bag[#bag + 1] = id end
Trink:BalanceRuleSlots()
assert(Trink.db.items[1].slot == 13 and Trink.db.items[2].slot == 14)
assert(Trink.db.items[3].slot == 13)
assert(Trink.db.items[4].slot == 14 and Trink.db.items[5].slot == 13)
local pairForest = Trink:Environment("Elwynn Forest", "", "", false, false)
assert(Trink:Choose(13, pairForest, "", nil).id == 800)
assert(Trink:Choose(14, pairForest, "", nil).id == 801)
for index, id in ipairs(bag) do if id == 800 then table.remove(bag, index); break end end
assert(Trink:Choose(13, pairForest, "", nil).id == 802)
assert(Trink:SetRuleSlot(2, 13))
assert(Trink.db.items[2].slot == 13 and Trink.db.items[1].slot == 14)
Trink.db.items[1].enabled = false
Trink:BalanceRuleSlots()
assert(Trink.db.items[2].slot == 13 and Trink.db.items[3].slot == 14)
-- Mounted-only and biome-plus-Mount rules each give their first two enabled rows separate slots.
Trink.db.items = {
  { id = 805, environment = "mounted", slot = 13, enabled = true },
  { id = 806, environment = "mounted", slot = 13, enabled = true },
  { id = 807, environment = "mounted", slot = 13, enabled = true },
  { id = 808, environment = "desert", mountedOnly = true, slot = 14, enabled = true },
  { id = 809, environment = "desert", mountedOnly = true, slot = 14, enabled = true },
  { id = 810, environment = "desert", mountedOnly = true, slot = 14, enabled = true },
}
Trink:BalanceRuleSlots()
assert(Trink.db.items[1].slot == 13 and Trink.db.items[2].slot == 14
  and Trink.db.items[3].slot == 13)
assert(Trink.db.items[4].slot == 14 and Trink.db.items[5].slot == 13
  and Trink.db.items[6].slot == 14)
assert(Trink:SetRuleSlot(2, 13))
assert(Trink.db.items[1].slot == 14 and Trink.db.items[2].slot == 13
  and Trink.db.items[3].slot == 13)
assert(Trink:SetRuleSlot(5, 14))
assert(Trink.db.items[4].slot == 13 and Trink.db.items[5].slot == 14
  and Trink.db.items[6].slot == 14)
Trink.db.items[1].enabled = false
Trink:BalanceRuleSlots()
assert(Trink.db.items[2].slot ~= Trink.db.items[3].slot)
Trink.db.items = {
  { id = 811, environment = "mounted", slot = 13, enabled = true },
  { id = 812, environment = "desert", mountedOnly = true, slot = 13, enabled = true },
  { id = 813, environment = "desert", mountedOnly = true, slot = 13, enabled = true },
}
Trink:BalanceRuleSlots()
assert(Trink.db.items[1].slot == 13 and Trink.db.items[2].slot == 14
  and Trink.db.items[3].slot == 13)
assert(Trink:SetRuleSlot(2, 13))
assert(Trink.db.items[1].slot == 14 and Trink.db.items[2].slot == 13
  and Trink.db.items[3].slot == 14)
Trink.db.items = {
  { id = 814, environment = "forest", mountedOnly = true, slot = 13, enabled = true },
  { id = 815, environment = "desert", mountedOnly = true, slot = 13, enabled = true },
}
Trink:BalanceRuleSlots()
assert(Trink.db.items[1].slot == 13 and Trink.db.items[2].slot == 13)
Trink.db.items = savedItems
for index = #bag, 1, -1 do if bag[index] >= 800 and bag[index] <= 804 then table.remove(bag, index) end end
table.insert(Trink.db.items, 1, table.remove(Trink.db.items, 3)) -- water above biome rules
advance(3)
assert(inventory[14] == 270226 and inventory[13] == 200)
-- Crossing zones on a flight path does not swap gear; landing resumes at the final zone.
taxi = true
zone = "Tanaris"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 270226)
zone = "Unknown"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 270226)
zone = "Tanaris"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 270226)
taxi = false
tick()
advance(2)
assert(inventory[14] == 100)
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(2)
assert(inventory[14] == 274648 and Trink.db.baseline[14] == 100)
water = true
tick()
advance(2)
assert(C_Unit == nil and Trink:ReadEnvironment().water and inventory[14] == 19141,
  "swimming must equip the Water-rule Luffa without C_Unit")

-- A brief jump above the surface must not keep swapping the equipped item.
-- The water rule activates promptly on entry, but leaving water is held for
-- 1.2 seconds; reentry cancels that pending exit.
mounted = false
tick()
advance(2)
assert(inventory[14] == 19141 and not Trink.pending,
  "Luffa must stay equipped while swimming after dismounting")
water = false
tick()
advance(0.6)
assert(inventory[14] == 19141,
  "jumping briefly out of water must not unequip Luffa")
frame.script(frame, "UNIT_AURA", "player")
advance(0.1)
assert(inventory[14] == 19141,
  "an unrelated event during a dry jump must not bypass the water grace period")
assert(not TrinkCleanse.Get(19141).cleanse.Disease,
  "a dry jump must not advertise Luffa's wet Disease cleanse")
water = true
tick()
advance(1.4)
assert(inventory[14] == 19141 and TrinkCleanse.Get(19141).cleanse.Disease,
  "reentering water must cancel the pending Luffa restore")

water = false
tick()
advance(1.1)
assert(inventory[14] == 19141,
  "Luffa must remain equipped during the water-exit grace period")
advance(1.2)
assert(inventory[14] == 100,
  "a sustained water exit must restore the prior trinket")
water = true
tick()
advance(1)
assert(inventory[14] == 19141,
  "reentering water must equip Luffa without an entry delay")

-- A dungeon rule can outrank a biome rule for the same slot.
assert(Trink:AddItem(300))
assert(Trink.db.items[#Trink.db.items].slotMode == "auto")
assert(Trink:SetRuleSlot(#Trink.db.items, 14))
local dungeon = table.remove(Trink.db.items, 4)
dungeon.environment, dungeon.instanceID, dungeon.instanceName = "instance", 43, "Wailing Caverns"
table.insert(Trink.db.items, 1, dungeon)
water, mounted = false, false
zone, instanceName, instanceType, instanceID = "The Barrens", "Wailing Caverns", "party", 43
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 300)

-- Battleground names participate in biome matching.
zone, instanceName, instanceType, instanceID = "Unknown", "Warsong Gulch", "pvp", 489
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 270226)

-- An exact battleground loadout owns both slots, even while mounted or swimming.
-- With just one BG row, the other slot returns to its default instead of
-- taking a mount, water or biome trinket. Normal rules resume on leaving.
local beforeBGItems = Trink.db.items
local bgSlot1 = { id = 901, environment = "argentdawn",
  extraPlaces = { { category = "battleground", name = "Warsong Gulch" } },
  slot = 13, enabled = true }
local bgSlot2 = { id = 902, environment = "instance", instanceName = "Warsong Gulch",
  instanceID = 489, slot = 14, enabled = true }
Trink.db.items = {
  bgSlot1, bgSlot2,
  { id = 903, environment = "mounted", slot = 13, enabled = true },
  { id = 904, environment = "mounted", slot = 14, enabled = true },
  { id = 905, environment = "water", slot = 14, enabled = true },
  { id = 270226, environment = "forest", slot = 14, enabled = true },
}
local noBGEnv, _, _, _, noBGInstance, noBGID, _, noBGProfile = Trink:ReadEnvironment()
assert(not noBGProfile and Trink:Choose(14, noBGEnv, noBGInstance, noBGID, noBGProfile).id == 270226,
  "missing BG trinkets must not suppress the normal biome rule")
bag[#bag + 1] = 901
local partialBGEnv, _, _, _, partialBGInstance, partialBGID, _, partialBGProfile = Trink:ReadEnvironment()
assert(partialBGProfile and Trink:Choose(13, partialBGEnv, partialBGInstance, partialBGID, partialBGProfile).id == 901
  and not Trink:Choose(14, partialBGEnv, partialBGInstance, partialBGID, partialBGProfile),
  "one carried added-place BG trinket must activate its exact-BG loadout")
for id = 902, 905 do bag[#bag + 1] = id end
Trink:BalanceRuleSlots()
Trink:Schedule(0)
advance(4)
assert(inventory[13] == 901 and inventory[14] == 902,
  "BG loadout: " .. tostring(inventory[13]) .. ", " .. tostring(inventory[14]))
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(3)
assert(inventory[13] == 901 and inventory[14] == 902, "mount replaced a BG trinket")
water = true
tick()
advance(3)
assert(inventory[13] == 901 and inventory[14] == 902, "water replaced a BG trinket")
table.remove(Trink.db.items, 2)
Trink:Schedule(0)
advance(4)
assert(inventory[13] == 901 and inventory[14] == 100,
  "partial BG loadout: " .. tostring(inventory[13]) .. ", " .. tostring(inventory[14]))
subzone = "Warsong Gulch Tunnel"
frame.script(frame, "ZONE_CHANGED_INDOORS")
advance(3)
assert(inventory[13] == 901 and inventory[14] == 100,
  "partial BG loadout changed inside the battleground")
-- A deliberate manual change stays in place for this BG, including when mount,
-- water and subzone signals change. The BG trinket remains available in bags,
-- so re-equipping it would expose a broken suspension key.
bag[#bag + 1] = 901
inventory[13] = 906
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", 13)
advance(2)
local bgSuspend = Trink.db.suspend[13]
assert(inventory[13] == 906 and bgSuspend, "manual BG swap was not suspended")
mounted, water = false, false
tick()
advance(2)
assert(inventory[13] == 906 and Trink.db.suspend[13] == bgSuspend,
  "dismount or water change replaced a manual BG trinket")
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(2)
assert(inventory[13] == 906 and Trink.db.suspend[13] == bgSuspend,
  "mount replaced a manual BG trinket")
subzone = "Warsong Gulch Flag Room"
frame.script(frame, "ZONE_CHANGED_INDOORS")
advance(2)
assert(inventory[13] == 906 and Trink.db.suspend[13] == bgSuspend,
  "BG subzone replaced a manual trinket")
zone, subzone, instanceName, instanceType, instanceID = "Unknown", "", "", "none", nil
water = false
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(4)
assert(inventory[13] == 903 and inventory[14] == 904,
  "normal mounted rules did not resume after BG")
mounted = false
tick()
advance(4)
assert(inventory[13] == 200 and inventory[14] == 100,
  "defaults did not return after leaving BG")
Trink.db.items = beforeBGItems
for index = #bag, 1, -1 do
  if bag[index] >= 901 and bag[index] <= 906 then table.remove(bag, index) end
end

-- A named dungeon rule beats a broader biome row even below it, and accepts Sunken Temple.
dungeon.instanceID, dungeon.instanceName = nil, "Sunken Temple"
table.remove(Trink.db.items, 1)
Trink.db.items[#Trink.db.items + 1] = dungeon
zone, instanceName, instanceType, instanceID = "Swamp of Sorrows", "The Temple of Atal'Hakkar", "party", 109
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 300)

combat = true
zone, instanceName, instanceType, instanceID = "Unknown", "", "none", nil
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 300)
combat = false
frame.script(frame, "PLAYER_REGEN_ENABLED")
advance(2)
assert(inventory[14] == 100 and Trink.db.managed[14] == 100)

-- A manual change is respected even when a default was equipped.
inventory[14] = 777
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED")
advance(1)
assert(inventory[14] == 777 and Trink.db.suspend[14])

-- With no configured default, the item displaced before combat is restored.
assert(Trink:SetDefault(14, nil))
inventory[14] = 999
zone = "Elwynn Forest"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 270226 and Trink.db.baseline[14] == 999)
zone = "Unknown"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(2)
assert(inventory[14] == 999)

-- Rules may manage the other slot independently and restore its default.
bag[#bag + 1] = 600
assert(Trink:AddItem(600))
local secondSlot = Trink.db.items[#Trink.db.items]
secondSlot.environment = "forest"
assert(Trink:SetRuleSlot(#Trink.db.items, 13))
zone = "Elwynn Forest"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(3)
assert(inventory[13] == 600 and inventory[14] == 270226)
zone = "Unknown"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(3)
assert(inventory[13] == 200 and inventory[14] == 999,
  "dismounted slots: " .. tostring(inventory[13]) .. ", " .. tostring(inventory[14]))

-- A mounted rule overrides a biome row, then yields when the player dismounts.
bag[#bag + 1] = 700
assert(Trink:AddItem(700))
local mountedRule = Trink.db.items[#Trink.db.items]
mountedRule.environment = "mounted"
assert(Trink:SetRuleSlot(#Trink.db.items, 14))
assert(Trink:NormalizeItems({ mountedRule })[1].environment == "mounted")
zone = "Elwynn Forest"
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(3)
assert(inventory[14] == 700 and inventory[13] == 600)

-- A gathering channel can end just before loot opens, with a swap retry queued.
do
  assert(frame.events.LOOT_READY and frame.events.LOOT_OPENED and frame.events.LOOT_CLOSED)
  local oldChannel, oldGear = UnitChannelInfo, TrinkDB.ridingGearState
  local oldBagLink, oldPickup, oldEquip = C_Container.GetContainerItemLink,
    C_Container.PickupContainerItem, EquipCursorItem
  inventoryLinks[10] = "item:6001:930"
  TrinkDB.ridingGearState = { managed = { [10] = {
    targetKey = inventoryLinks[10], baselineKey = "item:6000:0" } } }
  bag[#bag + 1] = 6000
  C_Container.GetContainerItemLink = function(bagID, slot)
    if bagID == 0 and bag[slot] == 6000 then return "item:6000:0" end
  end
  C_Container.PickupContainerItem = function(bagID, slot)
    assert(bagID == 0)
    bag[slot], cursorID = cursorID, bag[slot]
    cursorKind = cursorID and "item" or nil
  end
  EquipCursorItem = function(slot)
    assert(slot == 10 and cursorID == 6000)
    inventoryLinks[10], cursorID = "item:6000:0", 6001
  end
  UnitChannelInfo = function() return "Gathering" end
  mounted = false
  frame.script(frame, "UNIT_AURA", "player")
  advance(.1)
  assert(Trink.scheduled and inventory[14] == 700, "gathering should defer the dismount swap")
  UnitChannelInfo = oldChannel
  frame.script(frame, "LOOT_READY")
  advance(2)
  tick()
  assert(inventory[14] == 700 and inventoryLinks[10] == "item:6001:930",
    "queued swaps must stop before the loot window appears")
  frame.script(frame, "LOOT_OPENED")
  for i = 1, 4 do
    advance(30)
    frame.script(frame, "BAG_UPDATE_DELAYED")
    frame.script(frame, "UNIT_AURA", "player")
    tick()
    advance(1)
    assert(inventory[14] == 700 and inventoryLinks[10] == "item:6001:930",
      "taking individual items must not end the loot protection")
  end
  frame.script(frame, "LOOT_CLOSED")
  advance(3)
  tick()
  advance(2)
  assert(inventory[14] == 270226 and inventoryLinks[10] == "item:6000:0",
    "closing loot should restore trinkets and riding gear without another bag update")
  C_Container.GetContainerItemLink, C_Container.PickupContainerItem, EquipCursorItem =
    oldBagLink, oldPickup, oldEquip
  for i, id in ipairs(bag) do if id == 6001 then table.remove(bag, i); break end end
  inventoryLinks[10], TrinkDB.ridingGearState = nil, oldGear
end

-- Auto-loot can finish without displaying a window.
frame.script(frame, "LOOT_READY", true)
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(2)
assert(inventory[14] == 270226)
frame.script(frame, "LOOT_CLOSED")
advance(2)
assert(inventory[14] == 700)

-- Some loot frames are still visible when the close event is delivered.
LootFrame = CreateFrame("Frame")
LootFrame:Show()
frame.script(frame, "LOOT_OPENED")
mounted = false
frame.script(frame, "LOOT_CLOSED")
tick()
advance(3)
assert(inventory[14] == 700, "a visible loot window still blocks the swap")
LootFrame:Hide()
tick()
advance(3)
assert(inventory[14] == 270226)
LootFrame = nil
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(3)
assert(inventory[14] == 700)
mounted = false
tick()
advance(3)
assert(inventory[14] == 270226)
zone = "Unknown"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(3)
assert(inventory[13] == 200 and inventory[14] == 999)

-- A mounted trinket and Desert Rose can occupy the two slots together in a desert.
assert(Trink:SetRuleSlot(#Trink.db.items, 13))
zone, mounted = "Tanaris", true
local messagesBeforeMount = #messages
deadOrGhost = true
frame.script(frame, "PLAYER_DEAD")
frame.script(frame, "UNIT_AURA", "player")
advance(1)
assert(inventory[13] == 200 and inventory[14] == 999 and not Trink.pending
  and not Trink.scheduled, "dead characters must not begin trinket swaps")
Trink:TryEquip(13, 700, "mounted")
assert(inventory[13] == 200 and not Trink.pending,
  "direct equip attempts must also stop while dead")
frame.script(frame, "PLAYER_ALIVE")
advance(.2)
assert(inventory[13] == 200 and inventory[14] == 999,
  "PLAYER_ALIVE must not equip while the character is still a ghost")
deadOrGhost = false
frame.script(frame, "PLAYER_UNGHOST")
advance(0)
local firstMountSwap = Trink.pending
assert(firstMountSwap and inventory[firstMountSwap.slot] == firstMountSwap.item)
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", firstMountSwap.slot)
assert(Trink.db.managed[firstMountSwap.slot] == firstMountSwap.item and Trink.pending ~= firstMountSwap,
  "equipment event should confirm the first trinket immediately")
local secondMountSwap = Trink.pending
assert(secondMountSwap and secondMountSwap.slot ~= firstMountSwap.slot
  and inventory[secondMountSwap.slot] == secondMountSwap.item,
  "target-aware riding should start the second swap on confirmation")
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", secondMountSwap.slot)
assert(not Trink.pending, "equipment event should confirm the second trinket immediately")
C_Timer.After(.15, function()
  Trink:QueueSwapReport("equip", 10, 6001,
    "|cff1eff00|Hitem:6001:930|h[Riding gloves]|h|r")
end)
advance(.7)
assert(inventory[13] == 700 and inventory[14] == 274648,
  "desert mounted slots: " .. tostring(inventory[13]) .. ", " .. tostring(inventory[14]))
assert(#messages == messagesBeforeMount + 1
  and messages[#messages]:find("|Hitem:700|h[item 700]|h|r", 1, true)
  and messages[#messages]:find("|Hitem:274648|h[item 274648]|h|r", 1, true)
  and messages[#messages]:find("|Hitem:6001:930|h[Riding gloves]|h|r", 1, true),
  "mount trinkets and riding gear must report promptly in one clickable line")
advance(1.5)
assert(#messages == messagesBeforeMount + 1, "settled mount report must not repeat")
mounted = false
local messagesBeforeDismount = #messages
tick()
advance(4)
assert(inventory[13] == 200 and inventory[14] == 999,
  "dismounted desert slots: " .. tostring(inventory[13]) .. ", " .. tostring(inventory[14]))
assert(#messages == messagesBeforeDismount + 1
  and messages[#messages]:find("Restored |cffffffff|Hitem:200|h[item 200]|h|r", 1, true)
  and messages[#messages]:find("|Hitem:999|h[item 999]|h|r", 1, true),
  "both restored trinkets must share one clickable chat line: count "
    .. (#messages - messagesBeforeDismount) .. ", last " .. tostring(messages[#messages]))
zone = "Unknown"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(1)

-- Combat keeps the mounted trinket locked in place. Once combat ends, the
-- current water rule equips Luffa and tells Buff Rag to rebuild its self icon.
assert(Trink:SetRuleSlot(#Trink.db.items, 14))
local postCombatBuffRagRefreshes = 0
BuffRag = { db = { enabled = true }, TrinkLuffaSlot = function() end,
  RequestRefresh = function() postCombatBuffRagRefreshes = postCombatBuffRagRefreshes + 1 end }
mounted = true
frame.script(frame, "UNIT_AURA", "player")
advance(3)
assert(inventory[13] == 200 and inventory[14] == 700,
  "mounted trinket was not equipped before combat")
combat = true
mounted, water = false, true
assert(C_Unit == nil and Trink:ReadEnvironment().water,
  "post-combat water test must use the global swimming API")
frame.script(frame, "UNIT_AURA", "player")
advance(2)
assert(inventory[14] == 700 and postCombatBuffRagRefreshes == 0,
  "trinket changed or Buff Rag refreshed during combat")
combat = false
frame.script(frame, "PLAYER_REGEN_ENABLED")
local refreshesBeforeLuffaSwap = postCombatBuffRagRefreshes
advance(3)
assert(inventory[14] == 19141 and Trink.db.managed[14] == 19141,
  "Luffa was not equipped after combat ended")
assert(postCombatBuffRagRefreshes > refreshesBeforeLuffaSwap,
  "Buff Rag was not refreshed after Trink equipped Luffa")
-- A player-equipment event must refresh Buff Rag even when Trink did not
-- initiate a swap. This keeps a manually equipped Luffa available on self.
local luffaWaterRule
for _, entry in ipairs(Trink.db.items) do
  if entry.id == 19141 and entry.enabled and entry.environment == "water" then
    luffaWaterRule = entry
    break
  end
end
assert(luffaWaterRule and water and inventory[14] == 19141 and not Trink.pending,
  "manual Luffa refresh test requires an equipped, configured Water trinket")
local refreshesBeforeManualEquip = postCombatBuffRagRefreshes
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", 14)
assert(postCombatBuffRagRefreshes > refreshesBeforeManualEquip,
  "manual Luffa equipment event did not refresh Buff Rag")
local refreshesWithLuffa = postCombatBuffRagRefreshes
water = false
tick()
advance(3)
assert(inventory[14] == 999, "pre-mount trinket did not return after leaving water")
assert(postCombatBuffRagRefreshes > refreshesWithLuffa,
  "Buff Rag was not refreshed after Trink unequipped Luffa")
mountedRule.slot = 13
BuffRag = nil

-- /trink opens the panel and accepts a dragged item as a rule and a default.
SlashCmdList.TRINK("")
assert(TrinkOptions:IsShown())
assert(Trink.editingOptions and Trink.db ~= TrinkDB)
assert(Trink.db.baseline == TrinkDB.baseline and Trink.db.managed == TrinkDB.managed
  and Trink.db.suspend == TrinkDB.suspend)
assert(not Trink:OptionsDirty() and TrinkOptions.saveButton and not TrinkOptions.saveButton.enabled)
local filledDefault, otherDefault, emptyDefault, dropDefault, dropList, preview1, preview2, title, listScroll
local itemLevelLine, bindingLine
for _, widget in ipairs(widgets) do
  if widget.itemID == 200 and widget.scripts.OnMouseUp then filledDefault = widget end
  if rawget(widget, "emptyButton") and rawget(widget, "itemID") == nil then otherDefault = widget end
  if widget.text == "Trink v0.2.63" then title = widget end
  if widget.text == "Use: Test effect 200" then preview1 = widget end
  if widget.text == "Item Level 47" then itemLevelLine = widget end
  if widget.text == "Binds when picked up" then bindingLine = widget end
  if widget.text == "Drop a trinket here" then preview2 = widget end
  if widget.scripts.OnReceiveDrag then dropList = widget end
  if widget.template == "UIPanelScrollFrameTemplate" and widget.parent == TrinkOptions then listScroll = widget end
end
for _, widget in ipairs(widgets) do
  if widget.parent == filledDefault and widget.text == "Load equipped trinket" then emptyDefault = widget end
  if widget.allPoints == filledDefault and widget.scripts.OnUpdate then dropDefault = widget end
end
assert(filledDefault and otherDefault and emptyDefault and dropDefault and dropList and preview1 and preview2 and title,
  "default widget discovery: " .. tostring(filledDefault) .. ", " .. tostring(otherDefault)
    .. ", " .. tostring(emptyDefault) .. ", " .. tostring(dropDefault) .. ", "
    .. tostring(dropList) .. ", " .. tostring(preview1) .. ", " .. tostring(preview2)
    .. ", " .. tostring(title))
assert(itemLevelLine and bindingLine)
assert(TrinkOptions.width == 766 and Trink.db.windowWidth == 766 and TrinkOptions.height == 720)
assert(not emptyDefault.shown and filledDefault.width == 353 and otherDefault.width == 353)
assert(filledDefault.scroll.width == 273 and filledDefault.scrollChild.width == 273,
  "preview text must stay clear of the icon at the narrower default width")
assert(filledDefault.height == 110 and otherDefault.height == 110,
  "default heights: " .. tostring(filledDefault.height) .. ", " .. tostring(otherDefault.height))
assert(listScroll and not listScroll.ScrollBar.shown,
  "list scroll: " .. tostring(listScroll) .. ", shown " .. tostring(listScroll and listScroll.ScrollBar.shown)
  .. ", item count " .. tostring(#Trink.db.items))
assert(listScroll.anchorX == -28)
assert(filledDefault.anchorX == 24 and otherDefault.anchorX == 389)
assert(string.find(filledDefault.backdrop.bgFile, "UI-Tooltip-Background", 1, true))
assert(TrinkOptions.banner.height == 72 and TrinkOptions.portrait.width == 70)
assert(TrinkOptions.settingsButton and TrinkOptions.settingsButton.width == 24
  and TrinkOptions.settingsButton.height == 24
  and TrinkOptions.settingsButton.point == "BOTTOMRIGHT"
  and TrinkOptions.settingsButton.relative == TrinkOptions.banner
  and TrinkOptions.settingsButton.anchorX == -13)
local cogTexture
for _, widget in ipairs(widgets) do
  if widget.parent == TrinkOptions.settingsButton and widget.atlas == "OptionsIcon-Brown" then
    cogTexture = widget
  end
end
assert(cogTexture)
TrinkOptions.settingsButton.scripts.OnClick(TrinkOptions.settingsButton)
assert(Trink.barSettingsWindow:IsShown())
Trink.barSettingsWindow.controls.cancel.scripts.OnClick(Trink.barSettingsWindow.controls.cancel)
assert(not Trink.barSettingsWindow:IsShown())
assert(TrinkOptions.portrait.texture == "item-icon-200" and TrinkOptions.portrait.mask)
assert(filledDefault.icon.texture == "item-icon-200" and not filledDefault.scroll.ScrollBar.shown)
assert(filledDefault.icon.width == 44 and filledDefault.icon.height == 44
  and otherDefault.icon.width == 44 and filledDefault.icon.parent == filledDefault,
  "both default icons should be enlarged and fixed to their panels")
local defaultScrollBar = filledDefault.scroll.ScrollBar
assert(defaultScrollBar.points and defaultScrollBar.points[1][1] == "TOPRIGHT"
  and defaultScrollBar.points[1][2] == filledDefault.icon
  and defaultScrollBar.points[1][3] == "BOTTOMRIGHT"
  and defaultScrollBar.points[1][5] <= -20
  and defaultScrollBar.points[2][1] == "BOTTOMRIGHT"
  and defaultScrollBar.points[2][2] == filledDefault
  and defaultScrollBar.points[2][5] >= 24,
  "the default scrollbar controls should clear the fixed icon and panel edge")
local iconLeft = filledDefault.width + filledDefault.icon.anchorX - filledDefault.icon.width
local textRight = filledDefault.scroll.anchorX + filledDefault.scroll.width
assert(iconLeft - textRight >= 12,
  "default tooltip text must leave a clear gap beside its icon")
assert(otherDefault.icon.texture:find("INV_Jewelry_Trinket_01", 1, true))

-- Missing gear is inactive only while absent. The saved Enabled choice stays
-- intact, equipped trinkets count as available, and a carried backup moves up.
local beforeAvailabilityItems = Trink.db.items
local beforeAvailabilityDefault = Trink.db.defaults[13]
local beforeAvailabilityInventory = inventory[13]
local beforeAvailabilityBag = {}
for index, id in ipairs(bag) do beforeAvailabilityBag[index] = id end
local missingID, partnerID, backupID, missingDefaultID = 91000, 91001, 91002, 91003
assert(not Trink:ItemAvailable(missingID) and Trink:ItemAvailable(inventory[14]),
  "an equipped trinket must count as available even when absent from bags")
bag[#bag + 1], bag[#bag + 2] = partnerID, backupID
Trink.db.items = {
  { id = missingID, environment = "zone", zoneName = "Nowhere", slot = 13, enabled = true },
  { id = partnerID, environment = "zone", zoneName = "Nowhere", slot = 14, enabled = true },
  { id = backupID, environment = "zone", zoneName = "Nowhere", slot = 13, enabled = true },
}
Trink.db.defaults[13] = missingDefaultID
Trink:RefreshPanel()
local missingRow, promotedBackup
for _, widget in ipairs(widgets) do
  if widget.index == 1 and widget.item and widget.item.scripts.OnEnter then missingRow = widget end
  if widget.index == 3 and widget.item and widget.item.scripts.OnEnter then promotedBackup = widget end
end
assert(missingRow and promotedBackup and not missingRow.available
  and Trink.db.items[1].enabled and missingRow.enabled.checked
  and missingRow.enabled:IsEnabled() and missingRow.item.alpha < 1,
  "an uncarried enabled rule must retain its saved choice while appearing inactive")
assert(not promotedBackup.backup and promotedBackup.item.alpha == 1,
  "a carried backup must take over when the higher row is missing")
local beforeAvailabilityZone = zone
zone = "Nowhere"
local availableEnv, _, _, _, availableInstance, availableInstanceID = Trink:ReadEnvironment()
assert(Trink:Choose(13, availableEnv, availableInstance, availableInstanceID).id == backupID,
  "the runtime must select a carried backup instead of a missing preferred trinket")
zone = beforeAvailabilityZone
GameTooltip:Hide()
missingRow.item.scripts.OnEnter(missingRow.item)
assert(GameTooltip.shown and GameTooltip.text == "Drag to reorder or move to a default slot.",
  "hovering a missing trinket's name should show only the drag hint")
assert(GameTooltip.anchor == "ANCHOR_CURSOR_RIGHT" and GameTooltip.offsetX > 0 and GameTooltip.offsetY > 0,
  "the hint should open above and to the right of the cursor")
missingRow.dragGap.scripts.OnEnter(missingRow.dragGap)
assert(GameTooltip:GetOwner() == missingRow.dragGap and GameTooltip.anchor == "ANCHOR_CURSOR_RIGHT")
missingRow.dragGap.scripts.OnLeave(missingRow.dragGap)
assert(not GameTooltip.shown)
missingRow.iconHit.scripts.OnEnter(missingRow.iconHit)
assert(GameTooltip.anchor == "ANCHOR_RIGHT", "the icon keeps its own tooltip anchor")
assert(GameTooltip.lines and GameTooltip.lines:find("Not carried", 1, true),
  "missing rule icon tooltip must explain its inactive state")
missingRow.iconHit.scripts.OnLeave(missingRow.iconHit)
missingRow.item.scripts.OnLeave(missingRow.item)
assert(filledDefault.available == false and filledDefault.alpha < 1,
  "an uncarried default must also appear temporarily inactive")
GameTooltip:Hide()
filledDefault.scripts.OnEnter(filledDefault)
assert(GameTooltip.shown and GameTooltip.owner == filledDefault
  and GameTooltip.lines:find("Left-click to toggle character sheet and bags.", 1, true)
  and not filledDefault.hoverGlow.shown and slot1.previewArt.shown,
  "an uncarried default panel should explain its actions and preview the pair")
local priorEquipped = inventory[13]
inventory[13] = 11122
Trink:UpdateBarSpeed()
assert(GameTooltip.text == "Slot 1 default" and GameTooltip.owner == filledDefault,
  "speed refresh must not replace the default slot tooltip with the equipped trinket")
inventory[13] = priorEquipped
filledDefault.scripts.OnLeave(filledDefault)
assert(not GameTooltip.shown, "leaving a default slot must dismiss its tooltip")

bag[#bag + 1], bag[#bag + 2] = missingID, missingDefaultID
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(missingRow.available and missingRow.enabled.checked and missingRow.enabled:IsEnabled()
  and Trink.db.items[1].enabled and missingRow.item.alpha == 1,
  "returning a trinket to bags must reactivate its saved rule")
assert(promotedBackup.backup and promotedBackup.item.alpha == .65,
  "the third row returns to backup status when the preferred item is carried")
zone = "Nowhere"
availableEnv, _, _, _, availableInstance, availableInstanceID = Trink:ReadEnvironment()
assert(Trink:Choose(13, availableEnv, availableInstance, availableInstanceID).id == missingID,
  "returning the preferred trinket must restore its rule priority")
zone = beforeAvailabilityZone
assert(filledDefault.available and filledDefault.alpha == 1,
  "returning a default to bags must reactivate its preview")
for index = #bag, 1, -1 do if bag[index] == missingID then table.remove(bag, index) end end
inventory[13] = missingID
Trink:RefreshPanel()
assert(Trink:ItemAvailable(missingID) and missingRow.available
  and missingRow.enabled.checked and missingRow.enabled:IsEnabled(),
  "a configured trinket already equipped in slot 1 is available outside bags")
inventory[13] = beforeAvailabilityInventory
bag = beforeAvailabilityBag
Trink.db.items = beforeAvailabilityItems
Trink.db.defaults[13] = beforeAvailabilityDefault
Trink:RefreshPanel()

local overrideHeading, enabledHeading, locationHeading, dropHint
local function checkOverrideHeader()
  local toggle, tabs, divider = TrinkOptions.autoToggle, TrinkOptions.overrideTabs, TrinkOptions.overrideDivider
  local label = TrinkOptions.autoLabel
  assert(label.text == "Auto-equip trinkets" and label == overrideHeading
    and toggle.point == "LEFT" and toggle.relative == label and toggle.relativePoint == "RIGHT"
    and toggle.anchorX == 12 and toggle.anchorY == 0, "the trinket switch follows its own label")
  assert(tabs.enabled.text:find("Active Trinkets (", 1, true) and tabs.disabled.text:find("Disabled (", 1, true)
    and tabs.gear.text:find("Active Travel Gear (", 1, true))
  local x = 24
  for _, tab in ipairs({tabs.enabled, tabs.gear, tabs.disabled}) do
    assert(tab.point == "TOPLEFT" and tab.relative == TrinkOptions and tab.anchorY == -108
      and math.abs(tab.anchorX - x) < .01 and tab.height == 24 and tab.width == tabs.enabled.width)
    x = x + tab.width + 4
  end
  assert(math.abs(x - 4 - (TrinkOptions.width - 24)) < .01
    and divider.anchorX + divider.width == TrinkOptions.width - 24, "keep top tabs aligned when resizing")
end
do
local wordmark, credit, defaultHeading, whereControl
local dividers = {}
for _, widget in ipairs(widgets) do
  if widget.text == "Trink" then wordmark = widget end
  if widget.text == "By Zivany Dots" then credit = widget end
  if widget.text == "Default trinkets" then defaultHeading = widget end
  if widget.text == "Auto-equip trinkets" then overrideHeading = widget end
  if widget.text == "Active" and widget.parent == TrinkOptions then enabledHeading = widget end
  if widget.text == "Equip when" and widget.parent == TrinkOptions then locationHeading = widget end
  if widget.text == "Drag and drop an item to add it manually." then dropHint = widget end
  if widget.text == "Where am I?" and widget.parent == TrinkOptions then whereControl = widget end
  if widget.parent == TrinkOptions and rawget(widget, "color") and widget.color[1] == 1
      and widget.color[2] == .82 and widget.color[3] == 0 and widget.color[4] == .35 then
    dividers[#dividers + 1] = widget
  end
end
assert(wordmark and credit and wordmark.parent == TrinkOptions and credit.parent == TrinkOptions)
assert(overrideHeading and overrideHeading.anchorY == -305)
assert(defaultHeading and dropHint and locationHeading and enabledHeading)
assert(defaultHeading.anchorY == -143)
do
  local priority
  for _, widget in ipairs(widgets) do
    if widget.parent == TrinkOptions then
      if widget.text == "Priority" then priority = widget end
      assert(widget.text ~= "Location / Activity" and widget.text ~= "Rule" and widget.text ~= "Order")
    end
  end
  assert(priority and priority.anchorX == 25 + TrinkOptions.rows[1].up.anchorX)
  assert(dropHint.textColor[3] > 0, "the drop hint should use a softer gold")
end
for _, widget in ipairs(widgets) do
  if widget.parent == TrinkOptions then
    assert(widget.text ~= "Slot 1 (default)" and widget.text ~= "Slot 2 (default)")
  end
end
assert(#dividers == 2 and dividers[1].anchorY == -160 and dividers[2].anchorY == -328)
assert(dividers[1].height == 1 and dividers[1].width == 718 and dividers[2].width == 718)
for _, widget in ipairs(widgets) do
  assert(widget.text ~= "Set your default trinkets to equip when no conditions are met."
    and widget.text ~= "Add additional trinkets and set their conditions for equipping. Dimmed items are backups and higher order takes priority.")
end
TrinkOptions.defaultHeadingHit.scripts.OnEnter(TrinkOptions.defaultHeadingHit)
assert(GameTooltip.shown and GameTooltip.lines:find("Equipped when no auto-equip rule applies.", 1, true))
TrinkOptions.defaultHeadingHit.scripts.OnLeave(TrinkOptions.defaultHeadingHit)
TrinkOptions.overrideHeadingHit.scripts.OnEnter(TrinkOptions.overrideHeadingHit)
assert(GameTooltip.shown and GameTooltip.lines:find("More specific rules take priority.", 1, true))
TrinkOptions.overrideHeadingHit.scripts.OnLeave(TrinkOptions.overrideHeadingHit)
assert(TrinkOptions.featureHeading:IsShown() and TrinkOptions.featureHeadingHit:IsShown())
TrinkOptions.featureHeadingHit.scripts.OnEnter(TrinkOptions.featureHeadingHit)
assert(GameTooltip.text == "Extra features" and GameTooltip.lines == " | Hover over icons for more information"
  and GameTooltip.allLinesWhite)
TrinkOptions.featureHeadingHit.scripts.OnLeave(TrinkOptions.featureHeadingHit)
assert(not GameTooltip.shown and not TrinkOptions.planPreview)
assert(TrinkOptions.overrideDivider == dividers[2] and TrinkOptions.overrideBlocker)
assert(TrinkOptions.autoToggle.checked and TrinkOptions.autoToggle.stateLabel.text == "ON")
checkOverrideHeader()
assert(TrinkOptions.autoToggle.fill and TrinkOptions.autoToggle.thumb)
assert(TrinkOptions.autoLabel.text == "Auto-equip trinkets" and not TrinkOptions.overrideBlocker.shown)
assert(whereControl.anchorX == 24 and whereControl.anchorY == 20)
do
  local previous, flying = messages, taxi
  local savedArea = { zone, subzone, instanceName, instanceType, instanceID }
  local prefix = "|cffedc867Trink:|r "
  zone, subzone, instanceName, instanceType, instanceID = "Scholomance", "The Viewing Room", "Scholomance", "party", 289
  taxi = true
  local function checkWhere()
    assert(#messages == 2 and messages[1] == prefix .. "Area: Scholomance / The Viewing Room."
      and messages[2] == prefix .. "Matches: Haunted, Stronghold & City.",
      "Where reports only the area and matching conditions")
  end
  messages = {}
  whereControl.scripts.OnClick(whereControl)
  checkWhere()
  messages = {}
  SlashCmdList.TRINK("where")
  checkWhere()
  messages = {}
  SlashCmdList.TRINK("status")
  assert(#messages == 7 and messages[1]:find("Target: ", 1, true)
    and messages[2] == prefix .. "Area: Scholomance / The Viewing Room (map 42)."
    and messages[3] == prefix .. "Instance: Scholomance (289)."
    and messages[4] == prefix .. "Matches: Haunted, Stronghold & City; auto on."
    and messages[5]:find("flight path", 1, true)
    and messages[6]:find("Slot 1: ", 1, true) and messages[7]:find("Slot 2: ", 1, true),
    "status retains all diagnostics")
  zone, subzone, instanceName, instanceType, instanceID = "Unknown Isle", "", "", "none", nil
  messages = {}
  whereControl.scripts.OnClick(whereControl)
  assert(#messages == 2 and messages[1] == prefix .. "Area: Unknown Isle."
    and messages[2] == prefix .. "Matches: none.", "Where handles an empty subzone and no matches")
  zone, subzone, instanceName, instanceType, instanceID = table.unpack(savedArea, 1, 5)
  messages, taxi = previous, flying
end
end
assert(TrinkOptions.saveButton.text == "Save" and TrinkOptions.saveButton.point == "BOTTOMRIGHT"
  and TrinkOptions.saveButton.anchorY == 20 and not TrinkOptions.saveButton.enabled)
for _, widget in ipairs(widgets) do assert(widget.text ~= "Changes wait until combat ends") end
local priorAuto = TrinkDB.enabled
TrinkOptions.autoToggle:SetChecked(false)
TrinkOptions.autoToggle.scripts.OnClick(TrinkOptions.autoToggle)
assert(not Trink.db.autoTrinkets and TrinkDB.autoTrinkets and Trink.db.enabled == priorAuto and Trink:OptionsDirty()
  and TrinkOptions.saveButton.enabled and TrinkOptions.autoToggle.stateLabel.text == "OFF")
assert(TrinkOptions.overrideBlocker.shown and listScroll.alpha < 1)
TrinkOptions.overrideTabs.disabled.scripts.OnClick(TrinkOptions.overrideTabs.disabled)
assert(not TrinkOptions.overrideBlocker.shown and listScroll.alpha == 1,
  "bank controls must stay editable when conditional swaps are off")
TrinkOptions.overrideTabs.enabled.scripts.OnClick(TrinkOptions.overrideTabs.enabled)
assert(TrinkOptions.overrideBlocker.shown)
assert(filledDefault:IsEnabled() and otherDefault:IsEnabled()
  and (rawget(filledDefault, "alpha") == nil or filledDefault.alpha == 1))
TrinkOptions.autoToggle:SetChecked(true)
TrinkOptions.autoToggle.scripts.OnClick(TrinkOptions.autoToggle)
assert(Trink.db.autoTrinkets and TrinkDB.enabled == priorAuto and not Trink:OptionsDirty()
  and not TrinkOptions.saveButton.enabled and TrinkOptions.autoToggle.stateLabel.text == "ON")
assert(not TrinkOptions.overrideBlocker.shown and listScroll.alpha == 1)
assert(Trink.db.suspend == TrinkDB.suspend)
assert(dropHint.shown and dropHint.height >= 30)
local existingItems = Trink.db.items
Trink.db.items = {}
Trink:RefreshPanel()
assert(dropHint.shown and dropHint.width == 699 and dropHint.height == 287 and dropHint.anchorY == 0,
  "drop hint: " .. tostring(dropHint.shown) .. ", " .. tostring(dropHint.width)
    .. ", " .. tostring(dropHint.height) .. ", " .. tostring(dropHint.anchorY))
Trink.db.items = existingItems
Trink:RefreshPanel()
assert(dropHint.shown and dropHint.height >= 30)
local luffaRow
for _, widget in ipairs(widgets) do
  if widget.index and Trink.db.items[widget.index] and Trink.db.items[widget.index].id == 19141 then luffaRow = widget end
end
local buffRagRefreshes = 0
BuffRag = { db = { enabled = true }, TrinkCleanseCandidates = function() end,
  RequestRefresh = function() buffRagRefreshes = buffRagRefreshes + 1 end }
bag[#bag + 1] = 17744 -- The saved Buff Rag link is active only while Heart is carried.
Trink.db.defaults[14] = 17744 -- Heart is configured only as a default, without a rule.
Trink:RefreshPanel()
assert(otherDefault.link.shown and otherDefault.link.badgeState == "unsaved"
  and otherDefault.link.text.textColor[1] == .55)
TrinkDB.defaults[14] = 17744
Trink:RefreshPanel()
assert(otherDefault.link.badgeState == "active" and otherDefault.link.text.textColor[1] == 1
  and otherDefault.link.relative == otherDefault.icon and otherDefault.link.anchorX == -6)
otherDefault.link.scripts.OnEnter(otherDefault.link)
assert(GameTooltip.text == "Enabled in Buff Rag"
  and GameTooltip.lines:find(TrinkCleanse.Get(17744).label, 1, true))
otherDefault.link.scripts.OnLeave(otherDefault.link)
Trink.db.defaults[14], TrinkDB.defaults[14] = nil, nil
for index = #bag, 1, -1 do if bag[index] == 17744 then table.remove(bag, index) end end
Trink:RefreshPanel()
assert(not otherDefault.link.shown and otherDefault.itemID == nil and not Trink:OptionsDirty())
Trink:RefreshPanel()
assert(luffaRow and luffaRow.link.shown and luffaRow.up.width == 18 and luffaRow.down.width == 18)
assert(luffaRow.condition.text == "While swimming")
assert(not luffaRow.cog and luffaRow.condition.parent == luffaRow.rule
  and luffaRow.condition.textColor[3] == 1 and not luffaRow.detail.shown)
luffaRow.rule.scripts.OnEnter(luffaRow.rule)
assert(GameTooltip.text == "Water"
  and GameTooltip.lines:find("while swimming.", 1, true)
  and GameTooltip.lines:find("Click to edit this rule.", 1, true)
  and luffaRow.condition.textColor[2] == .82 and luffaRow.condition.textColor[3] == 0)
luffaRow.rule.scripts.OnLeave(luffaRow.rule)
assert(not GameTooltip.shown and luffaRow.condition.textColor[3] == 1)
do
  -- A rule change rebalances pinned slots, including unrelated mounted rows.
  local original = Trink.db.items
  Trink.db.items = Trink:NormalizeItems(original)
  luffaRow.rule.scripts.OnClick(luffaRow.rule)
  local editor = TrinkOptions.ruleEditor
  assert(editor.kind.text == "While swimming" and not editor.movementDelay:IsShown(),
    "saved Water preference changed")
  editor.kind.scripts.OnClick(editor.kind)
  assert(editor.kind.text == "When a debuff can be removed" and #editor.configured == 0
    and editor.extraHeading.text == "Where" and editor.locationMode.text == "No extra locations"
    and not editor.extraPlace:IsShown() and not editor.movementDelay:IsShown())
  assert(not luffaRow.kind and luffaRow.condition.text == "Removable debuff")
  for _, hit in ipairs({ editor.summaryHit, luffaRow.rule }) do
    hit.scripts.OnEnter(hit)
    assert(GameTooltip.text == "Cleanse" and GameTooltip.lines:find("when it can remove a debuff.", 1, true)
      and GameTooltip.lines:find("Luffa removes bleeds anywhere and poison or disease while swimming.", 1, true)
      and not GameTooltip.lines:find("Equips only if", 1, true))
    assert((GameTooltip.lines:find("Click to edit this rule.", 1, true) ~= nil) == (hit == luffaRow.rule))
    hit.scripts.OnLeave(hit)
  end
  editor.done.scripts.OnClick(editor.done)
  local testRow = Trink.db.items[luffaRow.index]
  for id, label in pairs({ [260308] = "Running and swimming", [2820] = "Running" }) do
    testRow.id, testRow.environment = id, "water"
    luffaRow.rule.scripts.OnClick(luffaRow.rule)
    assert(not editor.movementDelay:IsShown())
    editor.kind.scripts.OnClick(editor.kind)
    local activity = id == 260308 and "running or swimming" or "running"
    assert(editor.kind.text == "While " .. activity and luffaRow.rule:IsShown()
      and editor.extraHeading.text == "Where" and editor.locationMode.text == "No extra locations"
      and editor.summary.text:find(activity, 1, true) and editor.summary.text:find("2 seconds", 1, true)
      and editor.movementDelay:IsShown() and editor.movementDelay.value == 2
      and luffaRow.condition.text == label:gsub(" and ", " or ") .. " (2s)", "Movement picker and default delay")
    luffaRow.rule.scripts.OnEnter(luffaRow.rule)
    assert(GameTooltip.text == "Movement"
      and GameTooltip.lines == " | " .. editor.summary.text .. " |   | Click to edit this rule.", GameTooltip.lines)
    assert(GameTooltip.allLinesWhite, "Movement descriptions and edit hints should use the same white text")
    luffaRow.rule.scripts.OnLeave(luffaRow.rule)
    editor.movementDelay.scripts.OnEnter(editor.movementDelay)
    assert(GameTooltip.lines == " | How long you must keep moving before this trinket equips.")
    editor.movementDelay.scripts.OnLeave(editor.movementDelay)
    editor.movementDelay:SetValue(1)
    assert(editor.summary.text:find("1 second", 1, true) and not editor.summary.text:find("1 seconds", 1, true))
    editor.summaryHit.scripts.OnEnter(editor.summaryHit)
    assert(GameTooltip.lines == " | " .. editor.summary.text, GameTooltip.lines)
    editor.summaryHit.scripts.OnLeave(editor.summaryHit)
    editor.movementDelay:SetValue(2)
    editor.done.scripts.OnClick(editor.done)
  end
  Trink.db.items = original
  Trink:RefreshPanel()
end
assert(luffaRow.link.badgeState == "active" and luffaRow.link.text.textColor[1] == 1
  and luffaRow.link.text.textColor[2] == .82)
assert(luffaRow.item.width == 193 and luffaRow.remove.anchorX == 677 and luffaRow.rule.width == 240)
assert(luffaRow.link.parent == luffaRow and luffaRow.link.width == 18)
assert(luffaRow.enabled.anchorX == 36 and luffaRow.link.relative == luffaRow.ride
  and luffaRow.link.anchorX == 0 and luffaRow.item.anchorX + luffaRow.item.width + luffaRow.ride.anchorX == 269)
assert(luffaRow.link.text.justifyH == "LEFT" and luffaRow.name.width == 160)
luffaRow.link.mouseOver = true
assert(luffaRow.link:GetFrameLevel() > luffaRow.item:GetFrameLevel())
luffaRow.link.scripts.OnEnter(luffaRow.link)
assert(GameTooltip.text == "Enabled in Buff Rag")
assert(GameTooltip.lines:find(TrinkCleanse.Get(19141).label, 1, true)
  and GameTooltip.lines:find("Available on Buff Rag's self frame when equipped.", 1, true))
assert(GameTooltip.owner == luffaRow.link and GameTooltip.shown)
luffaRow.item.scripts.OnEnter(luffaRow.item)
luffaRow.item.scripts.OnLeave(luffaRow.item)
assert(GameTooltip.owner == luffaRow.link and GameTooltip.text == "Enabled in Buff Rag" and GameTooltip.shown)
luffaRow.link.mouseOver = false
luffaRow.link.scripts.OnLeave(luffaRow.link)
assert(not GameTooltip.shown)
luffaRow.item.scripts.OnEnter(luffaRow.item)
assert(GameTooltip.shown and GameTooltip.owner == luffaRow.item and luffaRow.hoverGlow.shown,
  "row/name hover should preview the pair and show the drag hint")
luffaRow.iconHit.mouseOver = true
luffaRow.item.scripts.OnLeave(luffaRow.item)
assert(luffaRow.hoverGlow.shown,
  "entering the icon from the row must not clear the pair preview")
luffaRow.iconHit.scripts.OnEnter(luffaRow.iconHit)
assert(not GameTooltip.link and GameTooltip.text == "item 19141" and GameTooltip.owner == luffaRow.iconHit
  and GameTooltip.lines:find("Use: Test effect 19141", 1, true)
  and not GameTooltip.lines:find("Item Level", 1, true)
  and GameTooltip.shown, "show the hovered trinket without invoking equipped comparisons")
luffaRow.iconHit.mouseOver = false
luffaRow.item.mouseOver = true
luffaRow.iconHit.scripts.OnLeave(luffaRow.iconHit)
assert(not GameTooltip.shown and luffaRow.hoverGlow.shown,
  "leaving the icon for the row should close item details but keep the pair preview")
luffaRow.item.mouseOver = false
luffaRow.item.scripts.OnLeave(luffaRow.item)
assert(not GameTooltip.shown and not luffaRow.hoverGlow.shown)
local upStrokes, downStrokes = 0, 0
for _, widget in ipairs(widgets) do
  if widget.parent == luffaRow.up and widget.color then upStrokes = upStrokes + 1 end
  if widget.parent == luffaRow.down and widget.color then downStrokes = downStrokes + 1 end
end
assert(upStrokes == 3 and downStrokes == 3)
local luffaEntry = Trink.db.items[luffaRow.index]
local savedLuffaEntry
for _, entry in ipairs(TrinkDB.items) do
  if entry.id == 19141 then savedLuffaEntry = entry; break end
end
assert(savedLuffaEntry)
for _, id in ipairs({ 17744, 274444, 274445, 765433 }) do bag[#bag + 1] = id end
for _, id in ipairs({ 17744, 274444, 274445, 765433 }) do
  luffaEntry.id, savedLuffaEntry.id = id, id
  Trink:RefreshPanel()
  assert(luffaRow.link.shown and luffaRow.link.badgeState == "active",
    "supported cleanser has no active Buff Rag badge: " .. id)
  luffaRow.link.scripts.OnEnter(luffaRow.link)
  local description = GameTooltip.lines
  assert(description:find(TrinkCleanse.Get(id).label, 1, true),
    "Buff Rag tooltip omitted cleanser ability: " .. id)
  assert(description:find("Available on Buff Rag's self frame when equipped.", 1, true))
  luffaRow.link.scripts.OnLeave(luffaRow.link)
end
BuffRag.TrinkCleanseCandidates = nil
BuffRag.TrinkLuffaSlot = function() end
luffaEntry.id, savedLuffaEntry.id = 17744, 17744
Trink:RefreshPanel()
assert(luffaRow.link.shown and luffaRow.link.badgeState == "incompatible"
  and luffaRow.link.text.textColor[1] == .55,
  "legacy Luffa-only Buff Rag incorrectly linked Heart of Noxxion")
luffaEntry.id, savedLuffaEntry.id = 19141, 19141
Trink:RefreshPanel()
assert(luffaRow.link.badgeState == "active", "legacy Luffa link stopped working")
BuffRag.TrinkCleanseCandidates = function() end
luffaEntry.id, savedLuffaEntry.id = 765432, 765432
Trink:RefreshPanel()
assert(not luffaRow.link.shown, "unknown on-use trinket received a Buff Rag badge")
luffaEntry.id, savedLuffaEntry.id = 19141, 19141
Trink:RefreshPanel()
assert(luffaRow.link.shown and luffaRow.link.badgeState == "active")
local savedLuffaIndex
for index, entry in ipairs(TrinkDB.items) do
  if entry.id == 19141 then savedLuffaIndex = index; break end
end
assert(savedLuffaIndex)
table.remove(TrinkDB.items, savedLuffaIndex)
Trink:RefreshPanel()
assert(luffaRow.link.shown and luffaRow.link.badgeState == "unsaved"
  and luffaRow.link.text.textColor[1] == .55 and Trink:OptionsDirty())
local refreshesBeforeSave = buffRagRefreshes
assert(Trink:SaveOptions())
assert(luffaRow.link.badgeState == "active" and luffaRow.link.text.textColor[1] == 1
  and buffRagRefreshes > refreshesBeforeSave and not Trink:OptionsDirty())
BuffRag.db.enabled = false
Trink:RefreshPanel()
assert(luffaRow.link.shown and luffaRow.link.badgeState == "disabled"
  and luffaRow.link.text.textColor[1] == .55)
luffaRow.link.scripts.OnEnter(luffaRow.link)
assert(GameTooltip.owner == luffaRow.link and GameTooltip.shown
  and GameTooltip.lines:find("Enable Buff Rag", 1, true))
luffaRow.link.scripts.OnLeave(luffaRow.link)
BuffRag = nil
for index = #bag, 1, -1 do
  local id = bag[index]
  if id == 17744 or id == 274444 or id == 274445 or id == 765433 then table.remove(bag, index) end
end
Trink:RefreshPanel()
assert(luffaRow.link.shown and luffaRow.link.badgeState == "missing"
  and luffaRow.link.text.textColor[1] == .55)
luffaRow.link.scripts.OnEnter(luffaRow.link)
assert(GameTooltip.text == "Buff Rag link inactive" and GameTooltip.owner == luffaRow.link
  and GameTooltip.lines:find("Install Buff Rag to enable this integration.", 1, true)
  and GameTooltip.lines:find(TrinkCleanse.Get(19141).label, 1, true))
luffaRow.link.scripts.OnLeave(luffaRow.link)
local roseEntry, roseRow
for _, entry in ipairs(Trink.db.items) do
  if entry.id == 274648 then roseEntry = entry end
end
for _, widget in ipairs(widgets) do
  if widget.index and Trink.db.items[widget.index] == roseEntry then roseRow = widget end
end
assert(roseEntry and roseEntry.mountedOnly and not roseRow.link.shown)
assert(roseRow.ride and roseRow.ride.shown and roseRow.ride.icon.texture
  and roseRow.ride.relative == roseRow.item and roseRow.ride.anchorX == 6
  and roseRow.link.relative == roseRow.ride and roseRow.link.anchorX == 20
  and not roseRow.kind and roseRow.condition.text == "Mounted in a desert"
  and not roseRow.ride.scripts.OnClick,
  "the riding badge stays between the trinket name and the mounted condition")
local oldDefaultForRiding = Trink.db.defaults[13]
local oldSecondDefaultForRiding = Trink.db.defaults[14]
local bagLengthBeforeDefaultHover = #bag
bag[#bag + 1], bag[#bag + 2] = 11122, 100
Trink.db.defaults[13] = 11122
Trink.db.defaults[14] = 100
do
  local rows, snapshot = Trink.TravelRows, Trink.TravelGearStatus
  local db = Trink.db
  local run, swim, mount = db.travelRun, db.travelSwim, db.travelMount
  db.travelRun, db.travelSwim, db.travelMount = true, true, true
  local active, gear, calls = {}, { carrot = {}, rose = {} }, 0
  function Trink:TravelRows() return active, {}, {} end
  function Trink:TravelGearStatus(reuse)
    assert(reuse, "badges reuse the travel inventory")
    calls = calls + 1
    return gear
  end
  local badge, default = roseRow.ride, filledDefault.ride
  local function hover(widget)
    widget.scripts.OnEnter(widget)
    assert(GameTooltip.shown and GameTooltip:GetOwner() == widget
      and GameTooltip.text == "|T132536:22:22|t  Travel Gear")
    return GameTooltip.doubleLines
  end
  Trink:RefreshPanel()
  local gearIcon = badge.icon.texture
  assert(gearIcon == 132536, "use Blizzard's red Boots of Speed icon for Travel Gear")
  assert(badge.icon.width == 16 and badge.icon.height == 16 and badge.icon.width < roseRow.icon.width)
  assert(badge.gearState == "none" and badge.icon.desaturated)
  assert(#hover(badge) == 0 and GameTooltip.lines:find("No riding gear is enabled.", 1, true))
  badge.scripts.OnLeave(badge)
  local function add(key, name, enchant, label)
    local item = { name = name, icon = 123456, gearKey = key, travelKey = key,
      mounted = 5, enchant = enchant, enchantName = label }
    gear[key] = item
    active[#active + 1] = { item = item, carried = true }
    return item
  end
  add("boots", "GlintEye Slippers", 464, "Mithril Spurs")
  add("ridingSkill", "Mystical Gloves", 930, "Riding Skill").equipped = true
  add("outrider", "Outrider's Gloves")
  add("footwraps", "Xorothian Footwraps")
  add("wintersaber", "Wintersaber Hide Lined Gloves")
  add("unused", "Boots with riding unchecked")
  active[#active].rule = { mounted = false }
  active[#active + 1] = { item = { run = 8, name = "Run only" }, carried = true }
  Trink:RefreshPanel()
  assert(calls == 1 and badge.gearState == "ready" and badge.icon.texture == gearIcon and not badge.icon.desaturated)
  local lines = hover(badge)
  assert(#lines == 5 and lines[1][1]:find("|T123456:", 1, true)
    and lines[1][1]:find("GlintEye Slippers (Mithril Spurs)", 1, true) and lines[1][2] == "+4%"
    and lines[2][1]:find("Mystical Gloves (Riding Skill)", 1, true) and lines[2][2] == "+2%"
    and lines[3][1]:find("Outrider's Gloves", 1, true) and lines[3][2] == "Backup"
    and lines[4][1]:find("Xorothian Footwraps", 1, true)
    and lines[5][1]:find("Wintersaber", 1, true) and lines[5][2] == "Other area")
  badge.scripts.OnLeave(badge)
  assert(default.shown and default.icon.texture == gearIcon and default.icon.width == 16 and default.gearState == "ready"
    and hover(default)[1][2] == "+4%" and calls == 1, "default and list badges share the same mounted plans")
  filledDefault.scripts.OnLeave(filledDefault)
  assert(GameTooltip.shown, "leaving a default panel must not close its badge tooltip")
  default.scripts.OnLeave(default)
  db.travelMount = false
  Trink:RefreshPanel()
  assert(badge.gearState == "off" and #hover(badge) == 0 and GameTooltip.lines:find("Use all", 1, true))
  db.travelRun, db.travelSwim = false, false
  Trink:RefreshPanel()
  assert(badge.icon.desaturated and badge.icon.texture == gearIcon and #GameTooltip.doubleLines == 0
    and GameTooltip.lines:find("Auto-equip travel gear is off.", 1, true), "hovered badge must refresh")
  db.travelMount, db.enabled = true, false
  Trink:RefreshPanel()
  assert(default.gearState == "paused" and #hover(default) == 0 and GameTooltip.lines:find("paused", 1, true))
  assert(calls == 1, "skip the gear preview while paused or off")
  default.scripts.OnLeave(default)
  db.enabled = true
  active = { active[3] }
  gear = { carrot = {}, outrider = active[1].item }
  Trink:RefreshPanel()
  assert(default.gearState == "none" and hover(default)[1][2] == "Alternative",
    "Outrider's Gloves beat Carrot alone and do not stack with it")
  default.scripts.OnLeave(default)
  db.enabled, db.travelRun, db.travelSwim, db.travelMount = true, run, swim, mount
  Trink.TravelRows, Trink.TravelGearStatus = rows, snapshot
  Trink:RefreshPanel()
end
local function pulseContrast(glow)
  local started, low, high = GetTime(), 1, 0
  for step = 0, 30 do
    setTestTime(started + step * .05)
    TrinkOptions.scripts.OnUpdate(TrinkOptions)
    low = math.min(low, glow.alpha or 1)
    high = math.max(high, glow.alpha or 0)
  end
  setTestTime(started)
  return high - low
end
filledDefault.scripts.OnEnter(filledDefault)
assert(not filledDefault.hoverGlow.shown and not otherDefault.hoverGlow.shown
  and slot1.previewArt.shown and slot2.previewArt.shown
  and GameTooltip.shown and GameTooltip.owner == filledDefault,
  "hovering a default should preview the pair and explain its actions")
local barPulse = slot1.previewPulse
assert(barPulse and not barPulse.playing and not slot2.previewPulse.playing
  and slot1.previewGlow.alpha == .7
  and slot2.previewGlow.alpha == .7,
  "default hover should show a steady bar preview")
assert(slot1.previewArt.alpha == 1 and slot1.previewIcon.alpha == 1
  and slot1.previewGlow.allPoints == slot1.previewIcon,
  "preview artwork must stay opaque and its border must match the pictured icon")
assert(barPulse.parent == slot1.previewGlow and barPulse.looping == "BOUNCE"
  and barPulse.animations[1].toAlpha - barPulse.animations[1].fromAlpha >= .5
  and barPulse.animations[1].duration <= .7,
  "conditional previews should animate only the gold border")
filledDefault.scripts.OnLeave(filledDefault)
assert(not filledDefault.hoverGlow.shown and not otherDefault.hoverGlow.shown
  and not slot1.previewArt.shown and not slot2.previewArt.shown
  and not slot1.previewPulse.playing,
  "default hover preview must clear on mouse leave")
local priorLuffaMode = luffaEntry.slotMode
luffaEntry.slotMode = "auto"
Trink:RefreshPanel()
local luffaPair, luffaItems = Trink:PreviewRulePair(luffaEntry)
assert(luffaPair[13] == luffaEntry and luffaItems[14] == 100,
  "Luffa should pair with the available Slot 2 default in this preview")
luffaRow.item.scripts.OnEnter(luffaRow.item)
assert(luffaRow.hoverGlow.shown and otherDefault.hoverGlow.shown
  and not filledDefault.hoverGlow.shown,
  "conditional Luffa hover should pulse its default partner, not the unused default")
assert(luffaRow.hoverGlow.width == luffaRow.icon.width
  and otherDefault.hoverGlow.width == otherDefault.icon.width
  and luffaRow.hoverGlow.width == 28 and otherDefault.hoverGlow.width == 44,
  "conditional glow must match each trinket icon's actual size")
local function borderFitsIcon(glow, icon)
  if glow.relative ~= icon or glow.anchorX ~= 0 or glow.anchorY ~= 0
    or not glow.edges or #glow.edges ~= 4 then return false end
  for index, edge in ipairs(glow.edges) do
    if edge.parent ~= glow or not edge.points or #edge.points ~= 2
      or edge.points[1][2] ~= glow or edge.points[2][2] ~= glow then return false end
    if index <= 2 and rawget(edge, "height") ~= 2 then return false end
    if index > 2 and rawget(edge, "width") ~= 2 then return false end
  end
  return true
end
assert(borderFitsIcon(luffaRow.hoverGlow, luffaRow.icon)
  and borderFitsIcon(otherDefault.hoverGlow, otherDefault.icon),
  "flashing borders must be contained within the row and default icon bounds")
assert(pulseContrast(luffaRow.hoverGlow) > .65
  and pulseContrast(otherDefault.hoverGlow) > .65,
  "Luffa and its default partner should pulse together")
assert(slot1.previewIcon.texture == "item-icon-19141" and slot2.previewIcon.texture == "item-icon-100"
  and slot1.previewArt.alpha == 1 and slot1.previewIcon.alpha == 1
  and slot2.previewArt.alpha == 1 and slot2.previewIcon.alpha == 1
  and slot1.previewPulse.playing and slot2.previewPulse.playing,
  "conditional bar preview should keep the planned item pictures solid and pulse their borders")
luffaRow.item.scripts.OnLeave(luffaRow.item)
assert(not luffaRow.hoverGlow.shown and not otherDefault.hoverGlow.shown
  and not slot1.previewArt.shown and not slot1.previewPulse.playing,
  "conditional fallback preview must clear on mouse leave")
luffaEntry.slotMode = priorLuffaMode
Trink.db.defaults[13] = oldDefaultForRiding
Trink.db.defaults[14] = oldSecondDefaultForRiding
while #bag > bagLengthBeforeDefaultHover do table.remove(bag) end
Trink:RefreshPanel()
local beforeHoverCount = #Trink.db.items
local carrot = { id = 11122, environment = "mounted", slot = 14,
  slotMode = "auto", enabled = true }
Trink.db.items[beforeHoverCount + 1] = carrot
bag[#bag + 1] = 11122
Trink:RefreshPanel()
local carrotRow
for _, widget in ipairs(widgets) do
  if widget.index == beforeHoverCount + 1 and widget.item and widget.item.scripts.OnEnter then
    carrotRow = widget
  end
end
assert(carrotRow and not TrinkOptions.planPreview,
  "the redundant plan label should be absent")
local equippedIcon1, equippedIcon2 = slot1.icon.texture, slot2.icon.texture
roseRow.item.scripts.OnEnter(roseRow.item)
assert(roseRow.hoverGlow.shown and carrotRow.hoverGlow.shown
  and slot1.previewArt.shown and slot2.previewArt.shown
  and GameTooltip.shown and GameTooltip.owner == roseRow.item,
  "hovering Desert Rose should highlight its mounted partner and preview the duo")
assert(pulseContrast(roseRow.hoverGlow) > .65
  and pulseContrast(carrotRow.hoverGlow) > .65,
  "both conditional trinket icons should visibly pulse together")
assert(slot1.icon.texture == equippedIcon1 and slot2.icon.texture == equippedIcon2,
  "bar preview must not replace equipped trinket artwork")
roseRow.item.scripts.OnLeave(roseRow.item)
assert(not roseRow.hoverGlow.shown and not carrotRow.hoverGlow.shown
  and not slot1.previewArt.shown and not slot2.previewArt.shown,
  "leaving the row must restore the real bar")
carrot.environment, carrot.mountedOnly, carrot.enabled = "desert", true, false
Trink:RefreshPanel()
TrinkOptions.overrideTabs.disabled.scripts.OnClick(TrinkOptions.overrideTabs.disabled)
for _, widget in ipairs(widgets) do
  if widget.item and Trink.db.items[widget.index] == carrot and widget:IsShown() then carrotRow = widget end
end
carrotRow.item.scripts.OnEnter(carrotRow.item)
assert(not carrotRow.hoverGlow.shown and GameTooltip.shown and GameTooltip.text == "Drag to reorder.",
  "disabled items only offer reordering, without a pair preview")
assert(GameTooltip.anchor == "ANCHOR_CURSOR_RIGHT" and GameTooltip.offsetY > 0)
carrotRow.iconHit.scripts.OnEnter(carrotRow.iconHit)
assert(not GameTooltip.link and GameTooltip.text == "item 11122" and GameTooltip.shown
  and GameTooltip.lines:find("Use: Test effect 11122", 1, true)
  and GameTooltip.lines:find("Disabled", 1, true) and not GameTooltip.lines:find("Right-click", 1, true),
  "a disabled row's icon should show only its own details and status")
carrotRow.iconHit.scripts.OnLeave(carrotRow.iconHit)
TrinkOptions.overrideTabs.enabled.scripts.OnClick(TrinkOptions.overrideTabs.enabled)
carrotRow.item.scripts.OnLeave(carrotRow.item)
Trink.db.items[beforeHoverCount + 1] = nil
for index = #bag, 1, -1 do if bag[index] == 11122 then table.remove(bag, index); break end end
Trink:RefreshPanel()
GameTooltip:Hide()
filledDefault.scripts.OnEnter(filledDefault)
assert(GameTooltip.shown and GameTooltip.owner == filledDefault
  and GameTooltip.lines:find("Right-click for trinket options.", 1, true)
  and not filledDefault.hoverGlow.shown
  and slot1.previewArt.shown,
  "a filled default panel should explain its actions and preview the pair")
filledDefault.scripts.OnLeave(filledDefault)
assert(not GameTooltip.shown)
filledDefault.scripts.OnMouseUp(filledDefault, "LeftButton")
assert(characterOpens == 1 and bagOpens == 1 and CharacterFrame:IsShown())
filledDefault.scripts.OnMouseUp(filledDefault, "LeftButton")
assert(characterOpens == 1 and bagOpens == 1 and bagCloses == 1
  and not CharacterFrame:IsShown(), "a second click should close the character sheet and bags")
clearDefault(filledDefault)
assert(Trink.db.defaults[13] == nil and emptyDefault.shown)
assert(TrinkOptions.portrait.texture:find("INV_Jewelry_Trinket_01", 1, true))
emptyDefault.scripts.OnClick(emptyDefault)
assert(Trink.db.defaults[13] == 200,
  "capture: " .. tostring(Trink.db.defaults[13]) .. ", equipped " .. tostring(inventory[13]))
clearDefault(filledDefault)
assert(Trink.db.defaults[13] == nil, "clear after capture: " .. tostring(Trink.db.defaults[13]))
cursorKind, cursorID = "item", 502
emptyDefault.scripts.OnMouseUp(emptyDefault)
emptyDefault.scripts.OnClick(emptyDefault)
assert(cursorKind == nil and Trink.db.defaults[13] == 502,
  "button drop: " .. tostring(cursorKind) .. ", " .. tostring(Trink.db.defaults[13]))
clearDefault(filledDefault)
assert(Trink.db.defaults[13] == nil)
cursorKind, cursorID = "item", 502
dropDefault.scripts.OnMouseUp(dropDefault)
assert(cursorKind == nil and Trink.db.defaults[13] == 502)
assert(preview1.text == "Use: Test effect 502" and not emptyDefault.shown)
local otherDrop
for _, widget in ipairs(widgets) do
  if widget.allPoints == otherDefault and widget.scripts.OnUpdate then otherDrop = widget end
end
assert(otherDrop and otherDefault.emptyButton.shown)
cursorKind, cursorID = "item", 503
otherDrop.scripts.OnMouseUp(otherDrop)
assert(cursorKind == nil and Trink.db.defaults[14] == 503 and not otherDefault.emptyButton.shown)
assert(not otherDefault.scroll.ScrollBar.shown)
assert(filledDefault.height == otherDefault.height and otherDefault.height > 110
  and otherDefault.height < 175,
  "the default panels should grow together to fit their visible details")
assert(overrideHeading.anchorY == -195 - otherDefault.height)
checkOverrideHeader()
cursorKind, cursorID = "item", 505
otherDrop.scripts.OnMouseUp(otherDrop)
assert(Trink.db.defaults[14] == 505 and not otherDefault.scroll.ScrollBar.shown,
  "invisible tooltip rows must not force a scrollbar when visible text fits")
assert(otherDefault.scrollChild:GetHeight() <= otherDefault.scroll:GetHeight(),
  "a fitted tooltip must not contain a hidden scroll range")
otherDefault.scripts.OnMouseWheel(otherDefault, -1)
assert(otherDefault.scroll:GetVerticalScroll() == 0,
  "a fitted default description should not scroll")
cursorKind, cursorID = "item", 504
otherDrop.scripts.OnMouseUp(otherDrop)
assert(Trink.db.defaults[14] == 504 and otherDefault.scroll.ScrollBar.shown)
assert(filledDefault.height == 175 and otherDefault.height == 175 and listScroll.ScrollBar.shown)
assert(otherDefault.icon.width == 44 and otherDefault.icon.parent == otherDefault
  and otherDefault.scroll.ScrollBar.points[1][2] == otherDefault.icon
  and otherDefault.scroll.width == otherDefault.width - 80,
  "a long default description should scroll beneath a fixed icon with full text width")
otherDefault.scripts.OnMouseWheel(otherDefault, -1)
assert(otherDefault.scroll:GetVerticalScroll() > 0,
  "a genuinely overflowing tooltip should scroll with the mouse wheel")
otherDefault.scripts.OnMouseWheel(otherDefault, 1)
assert(otherDefault.scroll:GetVerticalScroll() == 0,
  "scrolling upward should return the tooltip to its first line")
clearDefault(otherDefault)
assert(Trink.db.defaults[14] == nil and otherDefault.emptyButton.shown)
-- Both bag replacements added defaults to Active. Remove these extra test
-- rows to exercise the short-list layout again.
for _, id in ipairs({ 505, 503 }) do
  local index = #Trink.db.items
  assert(Trink.db.items[index].id == id and Trink.db.items[index].enabled)
  assert(Trink:RemoveItem(index))
end
assert(filledDefault.height == 110 and otherDefault.height == 110 and not listScroll.ScrollBar.shown)
assert(overrideHeading.anchorY == -305 and listScroll.anchorX == -28)
cursorKind, cursorID = "item", 501
dropList.scripts.OnReceiveDrag()
assert(cursorKind == nil and Trink.db.items[#Trink.db.items].id == 501)
assert(listScroll.ScrollBar.shown == (#Trink.db.items * 42 > TrinkOptions.listViewportHeight + .5)
  and listScroll.anchorX == (listScroll.ScrollBar.shown and -55 or -28))
local itemHover, lastRow, enabledCheck
for _, widget in ipairs(widgets) do
  if widget.index == #Trink.db.items then lastRow = widget end
end
itemHover = lastRow and lastRow.item
for _, widget in ipairs(widgets) do
  if widget.parent == lastRow and widget.template == "UICheckButtonTemplate" and not enabledCheck then enabledCheck = widget end
end
assert(itemHover and lastRow and enabledCheck and itemHover.scripts.OnDragStart)
assert(lastRow.number.text == tostring(#Trink.db.items) .. ".")
assert(Trink.db.items[#Trink.db.items].slotMode == "auto" and lastRow.slot.text == "Auto",
  "new conditional trinkets should use automatic slot placement")
assert(lastRow.manualSlot.shown and not lastRow.slot.shown and not lastRow.up.shown
  and not lastRow.down.shown and lastRow.remove.shown, "Manual rows have no automatic controls")
itemHover.scripts.OnEnter(itemHover)
assert(GameTooltip.shown and GameTooltip.text == "Drag to reorder or move to a default slot." and lastRow.iconHit,
  "Manual names show the drag hint, not item details")
lastRow.iconHit.scripts.OnEnter(lastRow.iconHit)
assert(not GameTooltip.link and GameTooltip.text == "item 501" and GameTooltip.shown)
assert(not lastRow.hoverGlow.shown and not slot1.previewArt.shown and not slot2.previewArt.shown,
  "a Manual item keeps the equipped bar intact")
lastRow.iconHit.scripts.OnLeave(lastRow.iconHit)
itemHover.scripts.OnLeave(itemHover)
assert(not GameTooltip.shown)
enabledCheck:SetChecked(false)
enabledCheck.scripts.OnClick(enabledCheck)
assert(not Trink.db.items[#Trink.db.items].enabled)
assert(TrinkOptions.overrideTabs.enabled.background.color[1] == .22
  and TrinkOptions.overrideTabs.enabled.selected.color[1] == .42
  and TrinkOptions.overrideTabs.enabled.selected.shown
  and not TrinkOptions.overrideTabs.disabled.selected.shown,
  "the override tabs must use Buff Rag's flat selected-tab style")
TrinkOptions.overrideTabs.disabled.scripts.OnClick(TrinkOptions.overrideTabs.disabled)
assert(TrinkOptions.overrideTabs.disabled.selected.shown)
local disabledRow
for _, widget in ipairs(widgets) do
  if widget.index == #Trink.db.items and widget:IsShown() then disabledRow = widget end
end
assert(disabledRow and disabledRow.bankLocation.text == "Missing"
  and disabledRow.condition.text == "Manual" and not disabledRow.manualSlot.shown
  and disabledRow.rule.shown and not disabledRow.cog
  and disabledRow.autoBank.shown and disabledRow.autoBank.checked,
  "disabled rows must retain their rule and show bank location and Auto-bank")
disabledRow.bankLocationHit.scripts.OnEnter(disabledRow.bankLocationHit)
assert(GameTooltip.text == "Missing" and GameTooltip.lines:find("bags, equipment or bank", 1, true))
disabledRow.bankLocationHit.scripts.OnLeave(disabledRow.bankLocationHit)
disabledRow.rule.scripts.OnEnter(disabledRow.rule)
assert(GameTooltip.text == "Manual" and GameTooltip.lines:find("Click to add an auto-equip rule.", 1, true))
disabledRow.rule.scripts.OnLeave(disabledRow.rule)
disabledRow.remove.scripts.OnEnter(disabledRow.remove)
assert(GameTooltip.text == "Remove from Trink"
  and GameTooltip.lines == " | " .. C_Item.GetItemNameByID(Trink.db.items[disabledRow.index].id) .. " will not be deleted.")
disabledRow.remove.scripts.OnLeave(disabledRow.remove)
disabledRow.enabled:SetChecked(true)
disabledRow.enabled.scripts.OnClick(disabledRow.enabled)
assert(not Trink.db.items[#Trink.db.items].enabled)
bag[#bag + 1] = 501
Trink:RefreshPanel()
assert(disabledRow.bankLocation.text == "In bags"
  and disabledRow.condition.text == "Manual")
disabledRow.enabled:SetChecked(true)
disabledRow.enabled.scripts.OnClick(disabledRow.enabled)
assert(Trink.db.items[#Trink.db.items].enabled)
TrinkOptions.overrideTabs.enabled.scripts.OnClick(TrinkOptions.overrideTabs.enabled)
assert(not disabledRow.autoBank.shown and not disabledRow.bankStore.shown)

-- Manual is a valid choice, styled like every other completed rule.
lastRow.rule.scripts.OnEnter(lastRow.rule)
assert(lastRow.condition.textColor[2] == .82 and lastRow.condition.textColor[3] == 0)
lastRow.rule.scripts.OnLeave(lastRow.rule)
assert(lastRow.condition.textColor[1] == 1 and lastRow.condition.textColor[3] == 1
  and lastRow.condition.anchorY == 0, "Manual returns to white after hovering")
lastRow.rule.scripts.OnClick(lastRow.rule)
local ruleEditor = TrinkOptions.ruleEditor
assert(ruleEditor and ruleEditor.shown and lastRow.condition.text == "Manual" and ruleEditor.kind.text == "Manual")
assert(TrinkOptions.message.point == "BOTTOMLEFT"
  and TrinkOptions.message.anchorX == 24 and TrinkOptions.message.anchorY == 50
  and TrinkOptions.message.fadeDriver,
  "main-window feedback must sit at the lower left and fade: "
    .. tostring(TrinkOptions.message.point) .. ", "
    .. tostring(TrinkOptions.message.anchorX) .. ", "
    .. tostring(TrinkOptions.message.anchorY) .. ", "
    .. tostring(TrinkOptions.message.fadeDriver))
assert(ruleEditor.width == 492 and ruleEditor.height < 400
  and ruleEditor.backdropColor[1] == .07 and ruleEditor.CloseButton
  and ruleEditor.tableScroll and not ruleEditor.tabs.zone.shown and not ruleEditor.tabs.raid.shown
  and not ruleEditor.extraHeading.shown and not ruleEditor.extraHere.shown and not ruleEditor.locationMode.shown
  and not ruleEditor.tableBacking.shown,
  "the rule editor must size its settings window to its conditions")
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "forest"
  and lastRow.condition.text == "Forest & Grassland" and not ruleEditor.tabs.zone.shown
  and ruleEditor.extraHeading.shown and ruleEditor.extraHeading.text == "Where"
  and ruleEditor.locationMode.text == "No extra locations" and ruleEditor.locationMode.shown)
assert(lastRow.slot.shown and lastRow.up.shown and lastRow.down.shown and not lastRow.manualSlot.shown)
lastRow.slot.scripts.OnEnter(lastRow.slot)
assert(GameTooltip.text == "Auto slot" and GameTooltip.shown
  and GameTooltip.lines:find("Uses either slot.", 1, true)
  and GameTooltip.lines:find("replace a passive trinket", 1, true)
  and GameTooltip.lines:find("Ties go to Slot 2.", 1, true))
lastRow.slot.scripts.OnLeave(lastRow.slot)
lastRow.slot.scripts.OnClick(lastRow.slot)
assert(Trink.db.items[#Trink.db.items].slotMode == "fixed"
  and Trink.db.items[#Trink.db.items].slot == 13 and lastRow.slot.text == "Slot 1")
lastRow.slot.scripts.OnClick(lastRow.slot)
assert(Trink.db.items[#Trink.db.items].slotMode == "fixed"
  and Trink.db.items[#Trink.db.items].slot == 14 and lastRow.slot.text == "Slot 2")
lastRow.slot.scripts.OnClick(lastRow.slot)
assert(Trink.db.items[#Trink.db.items].slotMode == "auto" and lastRow.slot.text == "Auto")
ruleEditor.biome.scripts.OnClick(ruleEditor.biome)
assert(Trink.db.items[#Trink.db.items].environment == "marsh"
  and lastRow.condition.text == "Marsh & Swamp")
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "instance"
  and ruleEditor.kind.text == "In a dungeon" and ruleEditor.conditionLabel.text == "Dungeon"
  and ruleEditor.pick.shown and not ruleEditor.place.shown)
ruleEditor.pick.scripts.OnClick(ruleEditor.pick)
assert(Trink.db.items[#Trink.db.items].instanceName == "Alcaz Prison"
  and ruleEditor.pick.menuCycleOptions == ruleEditor.placeOptions.dungeon
  and ruleEditor.summary.text:find("Alcaz Prison", 1, true) and #ruleEditor.configured == 0
  and lastRow.condition.text == "Alcaz Prison")
ruleEditor.summaryHit.scripts.OnEnter(ruleEditor.summaryHit)
assert(GameTooltip.text == "Dungeon")
ruleEditor.summaryHit.scripts.OnLeave(ruleEditor.summaryHit)
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(ruleEditor.kind.text == "In a raid" and ruleEditor.conditionLabel.text == "Raid"
  and ruleEditor.pick.text == "Choose a raid" and not Trink.db.items[#Trink.db.items].instanceID)
ruleEditor.pick.scripts.OnClick(ruleEditor.pick)
assert(ruleEditor.pick.text == "Barrow Deeps" and ruleEditor.pick.menuCycleOptions == ruleEditor.placeOptions.raid)
ruleEditor.pick.scripts.OnClick(ruleEditor.pick)
assert(Trink.db.items[#Trink.db.items].instanceName == "Hyjal Summit"
  and Trink.db.items[#Trink.db.items].instanceID == nil
  and ruleEditor.summary.text:find("Hyjal Summit", 1, true)
  and lastRow.condition.text == "Hyjal Summit",
  "the raid dropdown must cycle through raids")
ruleEditor.summaryHit.scripts.OnEnter(ruleEditor.summaryHit)
assert(GameTooltip.text == "Raid")
ruleEditor.summaryHit.scripts.OnLeave(ruleEditor.summaryHit)
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(ruleEditor.kind.text == "PvP" and ruleEditor.pvpBG:GetChecked() and not ruleEditor.pvpWorld:GetChecked()
  and ruleEditor.pick.text == "All battlegrounds" and lastRow.condition.text == "All battlegrounds"
  and not Trink.db.items[#Trink.db.items].instanceID, "select all maps immediately outside a battleground")
ruleEditor.pick.scripts.OnClick(ruleEditor.pick)
assert(ruleEditor.pick.text == "Alterac Valley" and ruleEditor.pick.menuCycleOptions == ruleEditor.placeOptions.battleground)
ruleEditor.pvpWorld:SetChecked(true)
ruleEditor.pvpWorld.scripts.OnClick(ruleEditor.pvpWorld)
assert(ruleEditor.pick.text == "Alterac Valley" and ruleEditor.biome.text == "Any class"
  and ruleEditor.conditionLabel.text == "Enemy classes", "the two PvP pickers are independent")
ruleEditor.biome.scripts.OnClick(ruleEditor.biome)
assert(ruleEditor.biome.text == "Druid" and ruleEditor.pick.text == "Alterac Valley",
  "fallback class cycling keeps the map")
local uiSavedZone = zone
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "zone"
  and not Trink.db.items[#Trink.db.items].pvpBattleground
  and not ruleEditor.pvpWorld.shown and not ruleEditor.pvpBG.shown
  and ruleEditor.kind.text == "In a specific zone")
local beforeInvalidHere = Trink.db.items[#Trink.db.items].zoneName
ruleEditor.here.scripts.OnClick(ruleEditor.here)
assert(Trink.db.items[#Trink.db.items].zoneName == beforeInvalidHere,
  "Zone capture must reject a dungeon or battleground")
zone, instanceName, instanceType, instanceID = "Western Plaguelands", "", "none", nil
ruleEditor.here.scripts.OnClick(ruleEditor.here)
assert(Trink.db.items[#Trink.db.items].zoneName == "Western Plaguelands"
  and lastRow.condition.text == "Western Plaguelands")
ruleEditor.place:SetText("Eastern Plaguelands")
ruleEditor.place.scripts.OnEditFocusLost(ruleEditor.place)
assert(Trink.db.items[#Trink.db.items].zoneName == "Eastern Plaguelands"
  and lastRow.condition.text == "Eastern Plaguelands"
  and ruleEditor.summary.text:find("Eastern Plaguelands", 1, true))
zone, instanceName, instanceType, instanceID =
  uiSavedZone, "The Temple of Atal'Hakkar", "party", 109
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "argentdawn"
  and lastRow.rule.shown and not lastRow.detail.shown
  and lastRow.condition.text == "Argent Dawn areas" and not ruleEditor.place.shown)
lastRow.rule.scripts.OnEnter(lastRow.rule)
assert(GameTooltip.shown and GameTooltip.text == "Argent Dawn areas"
  and GameTooltip.lines:find("Western Plaguelands", 1, true)
  and GameTooltip.lines:find("Eastern Plaguelands", 1, true)
  and GameTooltip.lines:find("Scholomance", 1, true)
  and GameTooltip.lines:find("Stratholme", 1, true))
lastRow.rule.scripts.OnLeave(lastRow.rule)
assert(not GameTooltip.shown)
local compactHeight = ruleEditor.height
local mainFeedbackBefore = TrinkOptions.message.text
assert(ruleEditor.locationMode.text == "No extra locations" and not ruleEditor.tabs.zone.shown
  and not ruleEditor.extraHere.shown and not ruleEditor.tableBacking.shown)
contextMenu(ruleEditor.locationMode, "OnClick", "LeftButton")["Also in selected locations"]()
assert(ruleEditor.height > compactHeight and ruleEditor.tabs.zone.shown and not ruleEditor.extraNegative.shown
  and #ruleEditor.configured == 0, "choosing a location mode expands the picker without adding places")
ruleEditor.extraHere.scripts.OnClick(ruleEditor.extraHere)
assert(ruleEditor.extraCategoryValue == "dungeon" and ruleEditor.tabs.dungeon.selected.shown
  and ruleEditor.extraPlace.text == "The Temple of Atal'Hakkar"
  and ruleEditor.pendingInstanceID == 109 and #ruleEditor.configured == 0,
  "Here should select the correct tab and wait for Add")
ruleEditor.tabs.raid.scripts.OnClick(ruleEditor.tabs.raid)
assert(ruleEditor.pendingInstanceID == nil and ruleEditor.extraPlace.text == "")
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(ruleEditor.feedback.text == "Enter or choose a place first."
  and ruleEditor.feedback.point == "BOTTOMLEFT"
  and ruleEditor.feedback.anchorX == 12
  and TrinkOptions.message.text == mainFeedbackBefore,
  "rule feedback must appear at the lower left of the rule editor")
local feedbackStart = GetTime()
setTestTime(feedbackStart + 4.5)
ruleEditor.feedback.fadeDriver.scripts.OnUpdate(ruleEditor.feedback.fadeDriver)
assert(ruleEditor.feedback.alpha > 0 and ruleEditor.feedback.alpha < 1,
  "rule feedback must fade near the end of five seconds")
setTestTime(feedbackStart + 5.1)
ruleEditor.feedback.fadeDriver.scripts.OnUpdate(ruleEditor.feedback.fadeDriver)
assert(ruleEditor.feedback.text == "" and ruleEditor.feedback.alpha == 0
  and not ruleEditor.feedback.fadeDriver.shown,
  "rule feedback must disappear after five seconds")
setTestTime(feedbackStart)
assert(ruleEditor.title.text == "item " .. Trink.db.items[#Trink.db.items].id
    .. " — Equip rules"
  and ruleEditor.icon.texture == "item-icon-" .. Trink.db.items[#Trink.db.items].id
  and ruleEditor.icon.width == 28 and ruleEditor.icon.height == 28
  and ruleEditor.ruleLabel.text == "Equip when"
  and ruleEditor.extraPlace.shown and ruleEditor.extraHere.shown
  and ruleEditor.extraHere.text == "Here"
  and ruleEditor.extraPlace.anchorX == 80 and ruleEditor.extraPick.anchorX == 392
  and ruleEditor.add.anchorX == 422 and not ruleEditor.extraNegative.shown
  and ruleEditor.extraPlaceholder.text == "Select Raid..."
  and ruleEditor.extraPick.text == "v" and not ruleEditor.note
  and ruleEditor.tabs.raid.selected.shown
  and #ruleEditor.configured == 0 and ruleEditor.summary.text:find("Argent Dawn", 1, true))
ruleEditor.summaryHit.scripts.OnEnter(ruleEditor.summaryHit)
assert(GameTooltip.shown and GameTooltip.text == "Argent Dawn areas"
  and GameTooltip.lines:find("Western Plaguelands", 1, true)
  and GameTooltip.lines:find("Eastern Plaguelands", 1, true)
  and GameTooltip.lines:find("Scholomance", 1, true)
  and GameTooltip.lines:find("Stratholme", 1, true),
  "the Argent Dawn summary must show the same areas as the main window")
ruleEditor.summaryHit.scripts.OnLeave(ruleEditor.summaryHit)
assert(not GameTooltip.shown)
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "Barrow Deeps"
  and ruleEditor.extraPick.text == "X"
  and #(Trink.db.items[#Trink.db.items].extraPlaces or {}) == 0,
  "a dropdown selection must only fill the field")
do
  local raids = ruleEditor.extraPick.menuCycleOptions
  local expected = { "Barrow Deeps", "Hyjal Summit", "Onyxia's Lair" }
  assert(#raids == #expected, "only live Forever raids should appear in the Raid tab")
  for index, name in ipairs(expected) do
    assert(raids[index].label == name and raids[index].value == name, "missing raid in picker: " .. name)
  end
end
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "" and ruleEditor.extraPick.text == "v",
  "the X must clear a pending place")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "Hyjal Summit"
  and #(Trink.db.items[#Trink.db.items].extraPlaces or {}) == 0)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[1].name == "Hyjal Summit"
  and lastRow.condition.text == "Argent Dawn areas" and lastRow.detail.text == "Also in Hyjal Summit"
  and ruleEditor.placeRows[1].place.text == "Hyjal Summit"
  and ruleEditor.placeRows[1].remove.text == "X" and ruleEditor.tableBacking.shown
  and ruleEditor.summary.text:find("Hyjal Summit", 1, true)
  and ruleEditor.height > compactHeight,
  "Add must commit the selected place and grow the editor")
ruleEditor.tabs.dungeon.scripts.OnClick(ruleEditor.tabs.dungeon)
assert(ruleEditor.extraPick.shown and ruleEditor.extraPlace.shown
  and ruleEditor.extraPlaceholder.text == "Select Dungeon...")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(#Trink.db.items[#Trink.db.items].extraPlaces == 1)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[2].category == "dungeon"
  and lastRow.condition.text == "Argent Dawn areas" and lastRow.detail.text == "Also in 1 raid, 1 dungeon"
  and Trink.db.items[#Trink.db.items].extraPlaces[2].name == "Alcaz Prison",
  "the dungeon dropdown must include Forever dungeons")
ruleEditor.extraPlace:SetText("Black")
ruleEditor.extraPlace.scripts.OnTextChanged(ruleEditor.extraPlace, true)
assert(ruleEditor.zoneSuggestions.shown
  and ruleEditor.zoneSuggestionRows[1].name == "Blackfathom Deeps",
  "typing a dungeon must offer matching names")
ruleEditor.zoneSuggestionRows[1].scripts.OnClick(ruleEditor.zoneSuggestionRows[1])
assert(ruleEditor.extraPlace.text == "Blackfathom Deeps"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 2)
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "")
ruleEditor.extraHere.scripts.OnClick(ruleEditor.extraHere)
assert(ruleEditor.extraPlace.text == "The Temple of Atal'Hakkar"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 2,
  "Here must fill the field without adding a condition")
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[3].instanceID == 109,
  "Add must retain an instance ID captured by Here")
contextMenu(ruleEditor.locationMode, "OnClick", "LeftButton")["Include and exclude locations"]()
assert(ruleEditor.extraNegative.shown and ruleEditor.extraPick.anchorX == 304
  and ruleEditor.extraNegative.anchorX == 338 and ruleEditor.extraNegativeLabel.shown,
  "mixed mode makes space for the Exclude checkbox")
ruleEditor.tabs.dungeon.scripts.OnClick(ruleEditor.tabs.dungeon)
ruleEditor.extraNegative:SetChecked(true)
ruleEditor.extraPlace:SetText("Stratholme")
ruleEditor.extraPlace.scripts.OnTextChanged(ruleEditor.extraPlace, true)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[4].negative
  and ruleEditor.placeRows[4].action.text == "Exclude"
  and lastRow.detail.text:find("Excludes 1 dungeon", 1, true)
  and not ruleEditor.extraNegative:GetChecked(),
  "the Exclude checkbox must store and display a negative place")
lastRow.rule.scripts.OnEnter(lastRow.rule)
assert(GameTooltip.lines:find("Hyjal Summit", 1, true)
  and GameTooltip.lines:find("except in Stratholme", 1, true),
  "the condition tooltip must distinguish included and excluded places")
lastRow.rule.scripts.OnLeave(lastRow.rule)
ruleEditor.tabs.battleground.scripts.OnClick(ruleEditor.tabs.battleground)
assert(ruleEditor.tabs.battleground.selected.shown
  and ruleEditor.extraCategoryValue == "battleground"
  and ruleEditor.extraPick.shown and ruleEditor.extraPlace.shown
  and ruleEditor.extraPlaceholder.text == "Select Battleground...")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "All battlegrounds" and #Trink.db.items[#Trink.db.items].extraPlaces == 4,
  "All battlegrounds comes first and waits for Add")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
for index = 1, 2 do
  ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
  ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
end
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "Darkspear Islands"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 4)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[5].name == "Darkspear Islands",
  "the battleground dropdown must include all four battlegrounds")
ruleEditor.tabs.zone.scripts.OnClick(ruleEditor.tabs.zone)
assert(ruleEditor.tabs.zone.selected.shown and ruleEditor.extraCategoryValue == "zone"
  and ruleEditor.extraPlace.shown and ruleEditor.extraHere.shown
  and ruleEditor.extraPick.shown and ruleEditor.extraPick.text == "v"
  and ruleEditor.extraPlaceholder.text == "Select Zone...")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "Alterac Mountains"
  and ruleEditor.extraPick.text == "X"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 5,
  "the Zone dropdown must fill the field without adding a condition")
local zoneOptions = ruleEditor.extraPick.menuCycleOptions
assert(#zoneOptions > 40 and #zoneOptions < 60,
  "the Zone dropdown should contain the outdoor and city zones")
local newZones = {}
for _, option in ipairs(zoneOptions) do newZones[option.value] = true end
assert(newZones["Mount Hyjal"] and newZones["Riverglades"]
  and newZones["Shen'dralas"] and newZones["Zephras Isle"],
  "the Zone dropdown must include Forever zones")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(ruleEditor.extraPlace.text == "" and ruleEditor.extraPick.text == "v")
local previousMenuUtil, openedZoneMenu = MenuUtil, nil
MenuUtil = { CreateContextMenu = function(owner, generator)
  local root = { buttons = {} }
  function root:SetScrollMode(height) self.scrollHeight = height end
  function root:CreateTitle(value) self.title = value end
  function root:CreateButton(label, click)
    self.buttons[#self.buttons + 1] = { label = label, click = click }
  end
  generator(owner, root)
  openedZoneMenu = root
end }
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
assert(openedZoneMenu and openedZoneMenu.scrollHeight == 264
  and #openedZoneMenu.buttons == #zoneOptions,
  "the Zone dropdown must scroll while exposing every zone")
for _, option in ipairs(openedZoneMenu.buttons) do
  if option.label == "Zephras Isle" then option.click(); break end
end
assert(ruleEditor.extraPlace.text == "Zephras Isle"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 5,
  "choosing a zone from the menu must still wait for Add")
ruleEditor.extraPick.scripts.OnClick(ruleEditor.extraPick)
MenuUtil = previousMenuUtil
ruleEditor.extraPlace:SetText("Tan")
ruleEditor.extraPlace.scripts.OnTextChanged(ruleEditor.extraPlace, true)
assert(ruleEditor.zoneSuggestions.shown
  and ruleEditor.zoneSuggestionRows[1].name == "Tanaris"
  and ruleEditor.extraPick.shown and ruleEditor.extraPick.text == "X",
  "zone text must offer matching names")
ruleEditor.zoneSuggestionRows[1].scripts.OnClick(ruleEditor.zoneSuggestionRows[1])
assert(#Trink.db.items[#Trink.db.items].extraPlaces == 5)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[6].name == "Tanaris")
zone, instanceName, instanceType, instanceID = "Elwynn Forest", "", "none", nil
ruleEditor.extraHere.scripts.OnClick(ruleEditor.extraHere)
assert(ruleEditor.extraPlace.text == "Elwynn Forest"
  and #Trink.db.items[#Trink.db.items].extraPlaces == 6)
ruleEditor.add.scripts.OnClick(ruleEditor.add)
assert(Trink.db.items[#Trink.db.items].extraPlaces[7].name == "Elwynn Forest"
  and ruleEditor.extraCategoryValue == "zone",
  "Here on the Zone tab must capture only an outdoor zone")
zone, instanceName, instanceType, instanceID = uiSavedZone,
  "The Temple of Atal'Hakkar", "party", 109
assert(ruleEditor.tableScroll.ScrollBar.shown
  and ruleEditor.placeRows[7].place.text == "Elwynn Forest",
  "the configured-place table must scroll when more than five conditions are selected: "
    .. tostring(ruleEditor.tableScroll.ScrollBar.shown) .. ", "
    .. tostring(ruleEditor.placeRows[7] and ruleEditor.placeRows[7].place.text))
for index = #Trink.db.items[#Trink.db.items].extraPlaces, 3, -1 do
  table.remove(Trink.db.items[#Trink.db.items].extraPlaces, index)
end
Trink:RefreshPanel(); ruleEditor:Refresh()
assert(not ruleEditor.tableScroll.ScrollBar.shown)
contextMenu(ruleEditor.kind, "OnClick", "LeftButton")["In a custom list of locations"]()
assert(Trink.db.items[#Trink.db.items].environment == "places"
  and lastRow.condition.text == "1 raid, 1 dungeon" and not lastRow.detail.shown
  and ruleEditor.placeRows[1].category.text == "Raid",
  "removing the broad Argent Dawn condition must retain the selected places")
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "water")
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "murloc" and ruleEditor.kind.text == "Targeting a creature"
  and ruleEditor.biome:IsShown() and ruleEditor.biome.text == "Murloc"
  and ruleEditor.conditionLabel.text == "Creature type" and lastRow.condition.text == "Targeting a Murloc"
  and ruleEditor.extraHeading.text == "Where" and ruleEditor.locationMode.text == "Only in selected locations"
  and ruleEditor.summary.text:find("Murloc", 1, true) and ruleEditor.summary.text:find("Hyjal Summit", 1, true)
  and ruleEditor.summary.text:find("Alcaz Prison", 1, true) and ruleEditor.placeRows[2].action.text == "Limit to",
  "a generic trinket can use target rules with its existing places as limits")
ruleEditor.kind.scripts.OnClick(ruleEditor.kind)
assert(Trink.db.items[#Trink.db.items].environment == "off" and lastRow.condition.text == "Manual"
  and lastRow.manualSlot.shown and not lastRow.slot.shown and not lastRow.up.shown and not lastRow.down.shown,
  "generic trinkets must not offer a redundant Mounted rule")
Trink.db.items[#Trink.db.items].environment = "forest"
Trink.db.items[#Trink.db.items].mountedOnly = true
Trink:RefreshPanel(); ruleEditor:Refresh()
assert(ruleEditor.removeMount.shown
  and lastRow.condition.text:find("Forest & Grassland", 1, true)
  and lastRow.condition.text:find("(mounted)", 1, true))
ruleEditor.removeMount.scripts.OnClick(ruleEditor.removeMount)
assert(not Trink.db.items[#Trink.db.items].mountedOnly and not ruleEditor.removeMount.shown,
  "saved legacy mount combinations must be removable in the editor")
Trink.db.items[#Trink.db.items].environment = "off"
Trink:RefreshPanel()
ruleEditor.CloseButton.scripts.OnClick(ruleEditor.CloseButton)
assert(not ruleEditor.shown and TrinkOptions.shown,
  "closing the compact rule window must leave the main Trink options open")
cursorX, cursorY = 135, 805.5 -- inside the scroll viewport near its first row
itemHover.scripts.OnDragStart(itemHover)
itemHover.scripts.OnDragStop(itemHover)
local firstEnabled
for _, entry in ipairs(Trink.db.items) do
  if entry.enabled then firstEnabled = entry; break end
end
assert(firstEnabled and firstEnabled.id == 501)
for index, entry in ipairs(Trink.db.items) do
  if entry.id == 501 then Trink:MoveRule(index, 1); break end
end
assert(lastRow.number.text == tostring(#Trink.db.items) .. ".")
Trink.db.items[1].environment = "forest"
bag[#bag + 1] = 501
local forest = Trink:Environment("Elwynn Forest", "", "", false, false)
assert(Trink:Choose(13, forest, "", nil).id == 501
  and Trink:Choose(14, forest, "", nil).id == 270226,
  "Auto fills the free slot beside a pinned matching rule")
assert(Trink:MoveRule(1, #Trink.db.items) and Trink.db.items[#Trink.db.items].id == 501)
assert(Trink:Choose(14, forest, "", nil).id == 270226)
local grip
for _, widget in ipairs(widgets) do
  if widget.width == 18 and widget.height == 18 and widget.scripts.OnMouseDown then grip = widget end
end
assert(grip)
cursorX, cursorY = 1000, 600
grip.scripts.OnMouseDown(grip, "LeftButton")
cursorX = 900
grip.scripts.OnUpdate(grip)
assert(TrinkOptions.width == 766 and lastRow.rule.width == 240,
  "the resize grip must clamp to the new minimum width")
cursorX, cursorY = 1090, 510
grip.scripts.OnUpdate(grip)
assert(Trink.db.windowWidth == 866 and Trink.db.windowHeight == 820)
checkOverrideHeader()
assert(not listScroll.ScrollBar.shown and listScroll.anchorX == -28)
assert(dropHint.shown and dropHint.width == 799 and dropHint.height >= 30)
assert(TrinkOptions.banner.width == 858)
assert(filledDefault.width == 403 and otherDefault.width == 403 and otherDefault.anchorX == 439)
assert(lastRow.item.width == 259 and lastRow.name.width == 226)
assert(lastRow.enabled.anchorX == 36 and lastRow.rule.anchorX == 379
  and lastRow.condition.anchorX == 0 and lastRow.condition.width == 266
  and lastRow.rule.width == 274 and lastRow.slot.anchorX == 663)
assert(enabledHeading.anchorX == 50 and locationHeading.anchorX == 404,
  "Active stays on the left while Equip when follows the expanding name column")
grip.scripts.OnMouseUp(grip, "LeftButton")
local liveItems = Trink.db.items
Trink.db.items = {
  { id = 800, environment = "forest", slot = 13, enabled = true },
  { id = 801, environment = "forest", slot = 14, enabled = true },
  { id = 802, environment = "forest", slot = 13, enabled = true },
}
for id = 800, 802 do bag[#bag + 1] = id end
Trink:RefreshPanel()
local backupRow
for _, widget in ipairs(widgets) do
  if widget.index == 3 and widget.item and widget.item.scripts.OnEnter then backupRow = widget end
end
assert(backupRow and backupRow.backup and backupRow.item.alpha == .65)
backupRow.item.scripts.OnEnter(backupRow.item)
assert(GameTooltip.shown and GameTooltip.text == "Drag to reorder or move to a default slot.",
  "backup names show the drag hint, not item details")
backupRow.iconHit.scripts.OnEnter(backupRow.iconHit)
assert(GameTooltip.lines:find("Backup for Slot 1"))
backupRow.iconHit.scripts.OnLeave(backupRow.iconHit)
backupRow.item.scripts.OnLeave(backupRow.item)
Trink.db.items = liveItems
for index = #bag, 1, -1 do if bag[index] >= 800 and bag[index] <= 802 then table.remove(bag, index) end end
Trink:RefreshPanel()
assert(Trink:OptionsDirty() and TrinkOptions.saveButton.enabled)
local savedCount = #TrinkDB.items
assert(savedCount < #Trink.db.items)
TrinkOptions.saveButton.scripts.OnClick(TrinkOptions.saveButton)
assert(#TrinkDB.items == #Trink.db.items and not Trink:OptionsDirty()
  and not TrinkOptions.saveButton.enabled and TrinkOptions:IsShown())

-- An unsaved draft survives combat, then closing can cancel or discard it.
local savedEnabled = TrinkDB.items[1].enabled
Trink:OpenBarSettings()
settings:SelectPage(3)
Trink.db.travelDelay = 7
Trink.db.items[1].enabled = not savedEnabled
Trink:RefreshPanel()
assert(Trink:OptionsDirty() and TrinkOptions.saveButton.enabled)
combat = true
frame.script(frame, "PLAYER_REGEN_DISABLED")
settingsEvents.scripts.OnEvent(settingsEvents, "PLAYER_REGEN_DISABLED")
assert(not settings:IsShown() and settings.draft and Trink.db.travelDelay == 7)
assert(not TrinkOptions:IsShown() and Trink.editingOptions and Trink.db.items[1].enabled ~= savedEnabled)
assert(Trink.bar:IsShown() and slot1:IsShown() and slot2:IsShown())
assert(TrinkDB.items[1].enabled == savedEnabled)
combat = false
frame.script(frame, "PLAYER_REGEN_ENABLED")
settingsEvents.scripts.OnEvent(settingsEvents, "PLAYER_REGEN_ENABLED")
assert(settings:IsShown() and settings.draft and Trink.db.travelDelay == 7)
advance(0)
assert(TrinkOptions:IsShown() and Trink.editingOptions and Trink.db.items[1].enabled ~= savedEnabled)
Trink:RequestPanelClose()
assert(Trink.savePrompt and Trink.savePrompt:IsShown() and TrinkOptions:IsShown())
Trink.savePrompt.cancel.scripts.OnClick(Trink.savePrompt.cancel)
assert(TrinkOptions:IsShown() and not Trink.savePrompt:IsShown())
assert(settings:IsShown() and settings.draft and Trink.db.travelDelay == 7, "cancel keeps settings open")
Trink:RequestPanelClose()
Trink.savePrompt.discard.scripts.OnClick(Trink.savePrompt.discard)
assert(not settings:IsShown() and not settings.draft and Trink:MovementDelay(TrinkDB.travelDelay) == 2,
  "closing the main panel cancels settings previews")
assert(not TrinkOptions:IsShown() and Trink.db == TrinkDB and not Trink.editingOptions)
assert(TrinkDB.items[1].enabled == savedEnabled and TrinkDB.windowWidth == 866
  and TrinkDB.windowHeight == 820)

-- The confirmation's Save path commits the draft and closes the panel.
Trink:TogglePanel()
assert(TrinkOptions:IsShown() and not Trink:OptionsDirty())
assert(Trink:SetDefault(13, 503))
assert(Trink:OptionsDirty() and TrinkOptions.saveButton.enabled)
TrinkOptions.CloseButton.scripts.OnClick(TrinkOptions.CloseButton)
assert(Trink.savePrompt:IsShown())
Trink.savePrompt.save.scripts.OnClick(Trink.savePrompt.save)
assert(not TrinkOptions:IsShown() and Trink.db == TrinkDB and TrinkDB.defaults[13] == 503)
Trink.addonOptionsOpenButton.scripts.OnClick(Trink.addonOptionsOpenButton)
assert(TrinkOptions:IsShown())
Trink:OpenBarSettings()
filledDefault.scripts.OnEnter(filledDefault)
assert(GameTooltip.shown and GameTooltip.owner == filledDefault)
Trink:RequestPanelClose()
assert(not TrinkOptions:IsShown() and not GameTooltip.shown and not settings:IsShown(),
  "closing Trink must dismiss a default slot tooltip")
-- The broker launcher works independently of the main and button settings windows.
local launcher = Trink.launcherBroker
launcher.OnClick(Trink.minimapButton, "LeftButton")
assert(TrinkOptions:IsShown())
launcher.OnClick(Trink.minimapButton, "RightButton")
assert(TrinkDB.enabled == false and Trink.db.enabled == false
  and TrinkOptions.autoToggle.checked and not TrinkOptions.autoToggle:IsEnabled()
  and not rawget(TrinkOptions, "masterToggle") and TrinkOptions.overrideBlocker.shown)
TrinkOptions.overrideBlocker.scripts.OnEnter(TrinkOptions.overrideBlocker)
assert(GameTooltip.lines:find("Right click the minimap icon or type /trink on to resume.", 1, true))
TrinkOptions.overrideBlocker.scripts.OnLeave(TrinkOptions.overrideBlocker)
launcher.OnTooltipShow(GameTooltip)
assert(GameTooltip.text == "Trink" and GameTooltip.lines:find("Auto-equip paused.", 1, true)
  and GameTooltip.lines:find("Left click to open Trink.", 1, true)
  and GameTooltip.lines:find("Right click to resume swaps.", 1, true))
launcher.OnClick(Trink.minimapButton, "RightButton")
assert(TrinkDB.enabled and Trink.db.enabled
  and TrinkOptions.autoToggle:IsEnabled() and not Trink:OptionsDirty())
SlashCmdList.TRINK("off")
assert(not TrinkDB.enabled and not Trink.db.enabled and not Trink:OptionsDirty())
Trink:RequestPanelClose()
assert(not TrinkOptions:IsShown())
SlashCmdList.TRINK("on")
assert(TrinkDB.enabled and Trink.db.enabled)
launcher.OnTooltipShow(GameTooltip)
assert(GameTooltip.lines:find("Right click to pause swaps.", 1, true) and GameTooltip.allLinesWhite)
launcher.OnClick(Trink.minimapButton, "MiddleButton")
assert(TrinkDB.minimapEnabled == false and TrinkMinimapDB.hide
  and not Trink.minimapButton:IsShown())
Trink:OpenBarSettings()
assert(settings:IsShown() and controls.minimap.checked == false)
controls.minimap:SetChecked(true)
controls.minimap.scripts.OnClick(controls.minimap)
assert(TrinkDB.minimapEnabled and Trink.minimapButton:IsShown())
controls.cancel.scripts.OnClick(controls.cancel)
assert(Trink:AddItem(12846))
local suggestedCommission = Trink.db.items[#Trink.db.items]
assert(suggestedCommission.id == 12846 and suggestedCommission.environment == "argentdawn",
  "dropping Argent Dawn Commission must suggest Argent Dawn areas")
assert(Trink:AddItem(13209))
assert(Trink.db.items[#Trink.db.items].environment == "argentdawn",
  "Seal of the Dawn must suggest Argent Dawn areas")
assert(Trink:AddItem(19812))
local rune = Trink.db.items[#Trink.db.items]
assert(rune.environment == "argentdawn",
  "Rune of the Dawn must suggest Argent Dawn areas")
rune.environment, rune.instanceName, rune.instanceID = "instance", "Naxxramas", nil
bag[#bag + 1] = 19812
local raid = { instanceType = "raid", mounted = false }
assert(Trink:Choose(13, raid, "Naxxramas", nil) == rune
  or Trink:Choose(14, raid, "Naxxramas", nil) == rune,
  "Rune of the Dawn must support an exact raid rule")
assert(Trink:AddItem(11122))
assert(Trink.db.items[#Trink.db.items].environment == "mounted" and Trink.db.items[#Trink.db.items].unequipOnTarget,
  "Carrot on a Stick starts with enemy targeting enabled")
assert(Trink:NormalizeItems({ { id = 274648, environment = "desert", unequipOnTarget = false } })[1].unequipOnTarget == false,
  "preserve an explicit Rose opt-out")
local savedMounted = Trink:NormalizeItems({
  { id = 999, environment = "forest", mountedOnly = true },
})[1]
assert(savedMounted.environment == "forest" and savedMounted.mountedOnly,
  "existing mounted combinations must survive normalization")
local savedBankChoices = Trink:NormalizeItems({
  { id = 777, environment = "off", enabled = false, autoStoreInBank = false },
  { id = 778, environment = "off", enabled = false },
})
assert(savedBankChoices[1].autoStoreInBank == false
  and savedBankChoices[2].autoStoreInBank == true,
  "per-item bank choices must persist and older rows must default on")

function testStorage()
if not TrinkOptions:IsShown() then Trink:TogglePanel() end
assert(not TrinkOptions.bankAutoToggle and TrinkDB.autoStoreDisabled == nil,
  "the global bank option must be removed")
-- Moving a listed trinket to a default appends the old default to Active.
Trink.db.defaults = { [13] = 270226, [14] = 100 }
Trink.db.items = { { id = 501, slot = 14, slotMode = "auto",
  environment = "forest", enabled = true } }
TrinkOptions.overrideTabs.enabled.scripts.OnClick(TrinkOptions.overrideTabs.enabled)
Trink:RefreshPanel()
listScroll.GetLeft = function() return 1100 end
otherDefault.GetLeft = function() return 600 end
cursorX, cursorY = 135, 765
transferRow = nil
for _, widget in ipairs(widgets) do
  if widget.index == 1 and widget:IsShown() and widget.item then transferRow = widget end
end
assert(transferRow)
assert(transferRow.scripts.OnDragStart and transferRow.rule.scripts.OnDragStart,
  "blank row and condition summary must both support dragging")
do
  local rule = transferRow.rule
  rule.scripts.OnMouseDown(rule, "LeftButton")
  rule.scripts.OnDragStart(rule)
  assert(filledDefault.dropOutline.shown)
  cursorX = 1050
  rule.scripts.OnDragStop(rule)
  rule.scripts.OnMouseUp(rule, "LeftButton")
  rule.scripts.OnClick(rule, "LeftButton")
  assert(not TrinkOptions.ruleEditor:IsShown(), "a drag must not also open the editor")
  rule.scripts.OnMouseDown(rule, "LeftButton")
  rule.scripts.OnMouseUp(rule, "LeftButton")
  rule.scripts.OnClick(rule, "LeftButton")
  assert(TrinkOptions.ruleEditor:IsShown() and TrinkOptions.ruleEditor.itemID == 501,
    "the next click after a drag must still open the correct rule")
  TrinkOptions.ruleEditor:Hide()
  cursorX = 135
end
transferRow.scripts.OnDragStart(transferRow)
assert(filledDefault.dropOutline.shown and not otherDefault.dropOutline.shown,
  "dragging over Slot 1 must outline the entire default panel")
cursorX = 585
transferRow.item.scripts.OnUpdate(transferRow.item, 0)
assert(not filledDefault.dropOutline.shown and otherDefault.dropOutline.shown,
  "the outline must follow the cursor to Slot 2")
cursorX = 1050
transferRow.item.scripts.OnUpdate(transferRow.item, 0)
assert(not filledDefault.dropOutline.shown and not otherDefault.dropOutline.shown,
  "both default outlines must clear away from the slots")
cursorX = 135
transferRow.scripts.OnDragStop(transferRow)
assert(not filledDefault.dropOutline.shown and not otherDefault.dropOutline.shown,
  "default outlines must clear after dropping")
assert(Trink.db.defaults[13] == 501 and #Trink.db.items == 1
  and Trink.db.items[1].id == 270226 and Trink.db.items[1].enabled
  and Trink.db.items[1].environment == "forest",
  "dragging a rule onto a default keeps the displaced item's recommendation on Active")
do
  local backing, beforeOpens = dropList.allPoints, bagOpens
  backing.GetLeft = function() return 1100 end
  backing.GetHeight = function() return 370 end
  listScroll.GetHeight = function() return 300 end
  local function start(card)
    card.scripts.OnMouseDown(card, "LeftButton")
    card.scripts.OnDragStart(card, "LeftButton")
    assert(card.scripts.OnUpdate and card.alpha == .6 and not GameTooltip.shown)
  end
  local function release(card)
    card.scripts.OnDragStop(card)
    card.scripts.OnMouseUp(card, "LeftButton")
    assert(not card.scripts.OnUpdate and not backing.dropOutline.shown
      and not otherDefault.dropOutline.shown and not filledDefault.dropOutline.shown)
  end
  filledDefault.scripts.OnEnter(filledDefault)
  assert(GameTooltip.lines:find("Drag to Active Trinkets", 1, true))
  start(filledDefault)
  cursorX = 585
  filledDefault.scripts.OnUpdate(filledDefault, 0)
  assert(otherDefault.dropOutline.shown and not backing.dropOutline.shown)
  release(filledDefault)
  assert(Trink.db.defaults[13] == 100 and Trink.db.defaults[14] == 501 and #Trink.db.items == 1,
    "dragging one default to the other swaps just the two defaults")
  cursorX, cursorY = 135, 765
  start(filledDefault)
  cursorX, cursorY = 50, 25
  release(filledDefault)
  assert(Trink.db.defaults[13] == 100 and #Trink.db.items == 1,
    "dropping outside the window must cancel the move")
  cursorX, cursorY = 135, 765
  start(filledDefault)
  cursorX, cursorY = 1050, 500 -- below the scrolling rows, on the drop hint
  filledDefault.scripts.OnUpdate(filledDefault, 0)
  assert(backing.dropOutline.shown, "the entire list is a drop target")
  release(filledDefault)
  assert(not Trink.db.defaults[13] and #Trink.db.items == 2 and Trink.db.items[2].id == 100
    and Trink.db.items[2].enabled and not cursorKind, "dragging a default appends it to Active")
  start(otherDefault)
  cursorY = 740
  otherDefault.scripts.OnMouseUp(otherDefault, "LeftButton")
  otherDefault.scripts.OnDragStop(otherDefault)
  assert(not Trink.db.defaults[14] and #Trink.db.items == 3 and Trink.db.items[3].id == 501
    and Trink.db.items[3].environment == "forest" and not backing.dropOutline.shown,
    "a default retains its previous custom rule and only moves once if MouseUp comes first")
  assert(beforeOpens == bagOpens and not CharacterFrame:IsShown(), "a drag must not open bags or the character sheet")
  assert(Trink:SetDefault(14, 501))
end
assert(not Trink:AddItem(100), "a trinket must have only one list row")

-- Bank operations are explicit and only available for a disabled, carried row.
bankItems, bankShown, activeBankType = {}, false, 0
bankCapacity, bagCapacity = 0, #bag + 1
Enum = { BankType = { Character = 0 } }
BankFrame = { IsShown = function() return bankShown end,
  GetActiveBankType = function() return activeBankType end }
C_Bank = { FetchPurchasedBankTabIDs = function(bankType)
  assert(bankType == 0)
  return { 6 }
end }
C_Container.GetContainerNumSlots = function(bagID)
  return bagID == 0 and #bag or bagID == 6 and bankCapacity or 0
end
C_Container.GetContainerItemID = function(bagID, slot)
  return bagID == 0 and bag[slot] or bagID == 6 and bankItems[slot] or nil
end
C_Container.GetContainerNumFreeSlots = function(bagID)
  return bagID == 0 and math.max(0, bagCapacity - #bag)
    or bagID == 6 and math.max(0, bankCapacity - #bankItems) or 0, 0
end
C_Item.GetItemCount = function(id, includeBank)
  local count = 0
  for _, value in ipairs(bag) do if value == id then count = count + 1 end end
  for _, value in pairs(inventory) do if value == id then count = count + 1 end end
  if includeBank then
    for _, value in ipairs(bankItems) do if value == id then count = count + 1 end end
  end
  return count
end
C_Container.UseContainerItem = function(bagID, slot, _, bankType)
  assert(bankShown and bankType == 0)
  if bagID == 0 then bankItems[#bankItems + 1] = table.remove(bag, slot)
  elseif bagID == 6 then bag[#bag + 1] = table.remove(bankItems, slot)
  else error("Unexpected bank bag") end
end
Trink.db.items = { { id = 777, slot = 14, slotMode = "auto",
  environment = "off", enabled = false } }
bag[#bag + 1] = 777
assert(Trink:ItemLocation(777) == "In bags")
assert(not Trink:StoreDisabledItem(1))
bankShown = true
local stored, storeReason = Trink:StoreDisabledItem(1)
assert(not stored and storeReason == "Your character bank is full."
  and Trink:ItemLocation(777) == "In bags",
  "a full bank must prevent the deposit call")
bankCapacity = 1
assert(Trink:StoreDisabledItem(1) and Trink:ItemLocation(777) == "In bank")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(not Trink.bankTransfer and not Trink.db.items[1].enabled)
bankShown = false
assert(not Trink:CanEnableItem(777))
bankShown = true
assert(Trink:CanEnableItem(777))
bagCapacity = #bag
local recovered, recoverReason = Trink:RecoverDisabledItem(1)
assert(not recovered and recoverReason == "Your bags are full." and #bankItems == 1
  and not Trink.db.items[1].enabled, "full bags must prevent withdrawal")
bagCapacity = #bag + 1
TrinkOptions.overrideTabs.disabled.scripts.OnClick(TrinkOptions.overrideTabs.disabled)
Trink:RefreshPanel()
local bankRow = TrinkOptions.rows[1]
assert(bankRow)
assert(bankRow.autoBank.checked and bankRow.bankLocation.text == "In bank")
assert(bankRow.bankLocationHit.shown and not bankRow.bankStore.shown)
for _, hit in ipairs({ bankRow.bankLocationHit, bankRow.enabled }) do
  hit.scripts.OnEnter(hit)
  assert(GameTooltip.text == "In bank" and GameTooltip.lines == " | Tick Enable to move this trinket to your bags.")
  hit.scripts.OnLeave(hit)
end
bankRow.bankLocationHit.scripts.OnMouseUp(bankRow.bankLocationHit, "LeftButton")
assert(not bankRow.bankLocationHit.scripts.OnClick and Trink:ItemLocation(777) == "In bank"
  and not Trink.bankTransfer and not Trink.db.items[bankRow.index].enabled, "In bank is a status only")
bankRow.autoBank.scripts.OnEnter(bankRow.autoBank)
assert(GameTooltip.text == "Auto-bank" and GameTooltip.lines:find("visit your character bank", 1, true))
bankRow.autoBank.scripts.OnLeave(bankRow.autoBank)
Trink.db.items[1].environment = "forest"
Trink:RefreshPanel()
assert(bankRow.rule.shown and bankRow.condition.text == "Forest & Grassland"
  and bankRow.bankLocation.text == "In bank",
  "disabled items must retain their clickable biome summary")
bankRow.rule.scripts.OnClick(bankRow.rule)
assert(TrinkOptions.ruleEditor:IsShown() and TrinkOptions.ruleEditor.itemID == 777)
TrinkOptions.ruleEditor:Hide()
Trink.db.items[1].environment = "off"
Trink:RefreshPanel()
bankRow.autoBank:SetChecked(false)
bankRow.autoBank.scripts.OnClick(bankRow.autoBank)
assert(Trink.db.items[1].autoStoreInBank == false and not bankRow.autoBank.checked)
bankRow.autoBank:SetChecked(true)
bankRow.autoBank.scripts.OnClick(bankRow.autoBank)
assert(Trink.db.items[1].autoStoreInBank == true,
  "each disabled item must control its own auto-store preference")
bankRow.enabled:SetChecked(true)
bankRow.enabled.scripts.OnClick(bankRow.enabled)
assert(TrinkOptions.overrideTabs.disabled.selected:IsShown(),
  "starting a withdrawal should keep Disabled selected")
assert(not Trink.db.items[1].enabled and Trink.bankTransfer
  and Trink:ItemLocation(777) == "In bags" and not bankRow.enabled:IsEnabled(),
  "re-enabling a banked trinket must wait for bag confirmation: "
    .. tostring(Trink.db.items[1].enabled) .. ", " .. tostring(Trink.bankTransfer ~= nil)
    .. ", " .. Trink:ItemLocation(777) .. ", " .. tostring(bankRow.enabled:IsEnabled()))
Trink:RequestPanelClose()
assert(TrinkOptions:IsShown() and Trink.bankTransfer,
  "closing must wait for a pending bank transfer")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(Trink.db.items[1].enabled and not Trink.bankTransfer
  and #bankItems == 0 and Trink:ItemLocation(777) == "In bags",
  "bank withdrawal must enable the row only after the bag update")
assert(TrinkOptions.overrideTabs.disabled.selected:IsShown(),
  "confirming the withdrawal should keep Disabled selected")
Trink.db.items[1].enabled = false
C_Container.UseContainerItem(0, #bag, nil, 0, false)
assert(Trink:ItemLocation(777) == "In bank")
activeBankType = 2
assert(not Trink:RecoverDisabledItem(1) and not Trink.bankTransfer,
  "an account-bank view must not trigger a character-bank withdrawal")
activeBankType = 0
local workingTransfer = C_Container.UseContainerItem
C_Container.UseContainerItem = function() error("blocked") end
assert(not Trink:RecoverDisabledItem(1) and not Trink.bankTransfer
  and not Trink.db.items[1].enabled, "a blocked client transfer must leave the row disabled")
C_Container.UseContainerItem = function() end
assert(Trink:RecoverDisabledItem(1) and Trink.bankTransfer)
advance(3.1)
assert(not Trink.bankTransfer and not Trink.db.items[1].enabled
  and Trink:ItemLocation(777) == "In bank",
  "an unconfirmed transfer must time out without enabling the row")
C_Container.UseContainerItem = workingTransfer
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
TrinkOptions.overrideTabs.disabled.scripts.OnClick(TrinkOptions.overrideTabs.disabled)
Trink:RefreshPanel()
local queuedRow = TrinkOptions.rows[1]
queuedRow.bankLocationHit.scripts.OnEnter(queuedRow.bankLocationHit)
assert(GameTooltip.lines:find("Enable and save", 1, true))
queuedRow.bankLocationHit.scripts.OnLeave(queuedRow.bankLocationHit)
queuedRow.enabled:SetChecked(true)
queuedRow.enabled.scripts.OnClick(queuedRow.enabled)
assert(Trink.db.items[1].enabled and Trink.db.items[1].recoverOnBankOpen
  and Trink:ItemLocation(777) == "In bank",
  "enabling a banked trinket away from the bank must queue pickup")
assert(TrinkOptions.overrideTabs.disabled.selected:IsShown(),
  "queueing a pickup should keep Disabled selected")
assert(not Trink.db.defaults[13] and Trink:SetDefault(13, 777) and Trink:AddItem(777)
  and Trink.db.items[1].recoverOnBankOpen, "moving a banked default back to Active keeps its pickup queued")
assert(Trink:SaveOptions() and TrinkDB.items[1].recoverOnBankOpen,
  "queued pickup must survive saving")
bagCapacity = #bag
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(not Trink.bankTransfer and Trink.db.items[1].recoverOnBankOpen
  and Trink:ItemLocation(777) == "In bank",
  "full bags must leave a queued pickup safely in the bank")
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
bagCapacity = #bag + 1
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "recover"
  and Trink:ItemLocation(777) == "In bags",
  "the next bank opening must retrieve a queued trinket")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(not Trink.bankTransfer and Trink.db.items[1].enabled
  and not Trink.db.items[1].recoverOnBankOpen
  and not TrinkDB.items[1].recoverOnBankOpen,
  "confirmed pickup must clear the saved queue flag")
assert(TrinkOptions.overrideTabs.disabled.selected:IsShown(),
  "completing the queued pickup should keep Disabled selected")
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
bankItems, bankCapacity = {}, 2
Trink.db.defaults = {}
Trink.db.items = {
  { id = 778, slot = 14, slotMode = "auto", environment = "off", enabled = false },
  { id = 779, slot = 14, slotMode = "auto", environment = "off", enabled = false },
}
bag[#bag + 1], bag[#bag + 2] = 778, 779
assert(Trink:SaveOptions() and TrinkDB.items[1].autoStoreInBank ~= false
  and TrinkDB.items[2].autoStoreInBank ~= false,
  "new disabled items must default to auto-store")
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "store"
  and #bankItems == 1 and #Trink.autoBankQueue == 1,
  "opening the bank must start one disabled-item deposit at a time")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "store"
  and #bankItems == 2 and #Trink.autoBankQueue == 0,
  "the second deposit must wait for confirmation of the first")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(not Trink.bankTransfer and not Trink.autoBankQueue
  and not Trink.db.items[1].enabled and not Trink.db.items[2].enabled,
  "auto-store must leave deposited rows disabled")
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
bag[#bag + 1] = 780
Trink.db.items[3] = { id = 780, slot = 14, slotMode = "auto", environment = "off", enabled = false }
assert(Trink:SaveOptions())
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(not Trink.bankTransfer and not Trink.autoBankQueue
  and #bankItems == 2 and Trink:ItemLocation(780) == "In bags",
  "a full bank must stop auto-store without moving the item")
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
bankCapacity = 4
bag[#bag + 1], bag[#bag + 2] = 781, 782
Trink.db.defaults = { [13] = 782 }
Trink.db.items = {
  { id = 781, slot = 14, slotMode = "auto", environment = "off", enabled = false },
  { id = 781, slot = 14, slotMode = "auto", environment = "water", enabled = true },
  { id = 782, slot = 14, slotMode = "auto", environment = "off", enabled = false },
}
assert(Trink:SaveOptions())
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(not Trink.bankTransfer and #bankItems == 2
  and Trink:ItemLocation(781) == "In bags",
  "auto-store must preserve trinkets used by an enabled rule or default")
bag[#bag + 1] = 783
Trink.db.items[4] = { id = 783, slot = 14, slotMode = "auto",
  environment = "off", enabled = false, autoStoreInBank = false }
assert(Trink:SaveOptions() and TrinkDB.items[4].autoStoreInBank == false)
assert(not Trink.bankTransfer and #bankItems == 2 and Trink:ItemLocation(783) == "In bags",
  "an opted-out disabled item must remain in bags with bank space available")
Trink.db.items[4].autoStoreInBank = true
assert(Trink:SaveOptions() and TrinkDB.items[4].autoStoreInBank == true)
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "store"
  and Trink:ItemLocation(783) == "In bank",
  "saving an opted-in item with the bank open must store that item")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(not Trink.bankTransfer and #bankItems == 3)
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
bankItems, bankCapacity = { 801 }, 2
bag[#bag + 1] = 802
bagCapacity = #bag
Trink.db.defaults = {}
Trink.db.items = {
  { id = 801, slot = 14, slotMode = "auto", environment = "water",
    enabled = true, recoverOnBankOpen = true },
  { id = 802, slot = 14, slotMode = "auto", environment = "off", enabled = false },
}
assert(Trink:SaveOptions())
activeBankType = 2
bankShown = true
frame.script(frame, "BANKFRAME_OPENED")
advance(.21)
assert(not Trink.bankTransfer and #bankItems == 1,
  "automatic transfers must wait for the character-bank view")
activeBankType = 0
frame.script(frame, "BANK_TABS_CHANGED", 0)
advance(.11)
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "store"
  and #bankItems == 2,
  "when bags are full, a disabled deposit must make room for queued pickup")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(Trink.bankTransfer and Trink.bankTransfer.autoBank == "recover"
  and Trink:ItemLocation(801) == "In bags",
  "queued pickup must follow the confirmed deposit")
frame.script(frame, "BAG_UPDATE_DELAYED")
assert(not Trink.bankTransfer and not Trink.db.items[1].recoverOnBankOpen
  and not TrinkDB.items[1].recoverOnBankOpen,
  "mixed bank transfers must finish and clear the pickup flag")
bankShown = false
frame.script(frame, "BANKFRAME_CLOSED")
assert(Trink:ItemLocation(789) == "Missing" and not Trink:CanEnableItem(789))
TrinkDB = { defaults = { [13] = 501, [14] = 501 }, items = {
  { id = 501, environment = "forest" },
  { id = 777, environment = "off" },
  { id = 777, environment = "water" },
} }
frame.script(frame, "ADDON_LOADED", "Trink")
assert(TrinkDB.defaults[13] == nil and TrinkDB.defaults[14] == nil
  and #TrinkDB.items == 3 and TrinkDB.items[1].id == 501
  and TrinkDB.items[2].id == 777 and TrinkDB.items[3].id == 777,
  "loading must clear conflicting defaults without deleting saved rules")
end
testStorage()
do
  local position = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 40, y = 700 }
  TrinkDB = { windowWidth = 820, windowHeight = 749, windowPosition = position }
  frame.script(frame, "ADDON_LOADED", "Trink")
  assert(not TrinkDB.windowWidth and TrinkDB.windowHeight == 749 and TrinkDB.windowPosition == position,
    "only the old saved default width should return to the new default")
  TrinkDB.windowWidth = 820
  frame.script(frame, "ADDON_LOADED", "Trink")
  assert(TrinkDB.windowWidth == 820, "a later explicit resize to 820 must persist")
  TrinkDB = { windowWidth = 937, windowHeight = 800 }
  frame.script(frame, "ADDON_LOADED", "Trink")
  assert(TrinkDB.windowWidth == 937 and TrinkDB.windowHeight == 800, "custom sizes must survive the upgrade")
end
`, 'Trink environment and equipment scenarios');
run(state, fs.readFileSync(path.join(__dirname, 'setup.test.lua'), 'utf8'), '@setup.test.lua');
console.log('First-open defaults, automatic discovery, manual drops and restricted character panel checks passed.');
run(state, fs.readFileSync(path.join(__dirname, 'on-use.test.lua'), 'utf8'), '@on-use.test.lua');
console.log('On-use trinket picker, favourites, cooldowns, PvP overrides and restoration passed.');
run(state, fs.readFileSync(path.join(__dirname, 'fishing.test.lua'), 'utf8'), '@fishing.test.lua');
run(state, fs.readFileSync(path.join(__dirname, 'travel-weapons.test.lua'), 'utf8'), '@travel-weapons.test.lua');
lua.lua_close(state);
console.log('Fishing: pole detection, weapon memory, exact bag slots, restore safeguards, reminders and settings passed.');
console.log(`Trink: ${files.length} Lua 5.1 files parsed; solid bar previews, conditional default pairing, exact-size icon pulses, tooltips, scrolling, Auto slots, riding gear, BG priority, settings, keybindings, cooldown, save and swaps passed.`);
