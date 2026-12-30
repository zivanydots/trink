-- Uses the same mock client and the real TOC modules as tools/trink.test.cjs.
advance(4)
combat, taxi, deadOrGhost, mounted = false, false, false, false
ctrlHeld, shiftHeld, altHeld = false, false, false
TrinkDB = { enabled = false, defaults = {}, items = {}, managed = {}, baseline = {}, suspend = {} }
Trink.db = TrinkDB
local events, barEvents
for _, widget in ipairs(widgets) do
    if widget.events and widget.events.MODIFIER_STATE_CHANGED and widget.events.DISPLAY_SIZE_CHANGED then
        barEvents = widget
    end
    if widget.events and widget.events.PLAYER_TARGET_CHANGED and widget.events.PLAYER_EQUIPMENT_CHANGED then
        events = widget
    end
end
assert(events and events.events.PLAYER_LOGOUT)
local function fire(event, value)
    assert(events.events[event], event)
    events.script(events, event, value)
    if barEvents.events[event] then barEvents.script(barEvents, event, value) end
end

local catalog, hands, bags, swaps = {}, {}, {}, {}
local cursor, locked, deferred, delayed, enemy, sounds = nil, nil, nil, false, false, 0
local function item(id, equip, guid, enchant, subclass, class)
    local data = { id = id, guid = guid, equip = equip, icon = "art" .. id,
        link = "|cff00ff00|Hitem:" .. id .. ":" .. (enchant or 0) .. ":0:0:0:0:0:0:53|h[Weapon " .. id .. "]|h|r",
        subclass = subclass or 7, class = class or 2 }
    catalog[id] = data
    return data
end
local sword = item(4101, "INVTYPE_WEAPON", "A", 100)
local twin = item(4101, "INVTYPE_WEAPON", "B", 200)
local copy = item(4101, "INVTYPE_WEAPON", "C", 100)
local shield = item(4102, "INVTYPE_SHIELD", "D", nil, 6, 4)
local holdable = item(4103, "INVTYPE_HOLDABLE", "E", nil, 0, 4)
local staff = item(4104, "INVTYPE_2HWEAPON", "F", nil, 10)
local pole = item(9101, "INVTYPE_2HWEAPON", "P", nil, 20)
local otherPole = item(9102, "INVTYPE_2HWEAPON", "Q", nil, 20)
local hat = item(9103, "INVTYPE_HEAD", "H", nil, 20, 4)
local mainOnly = item(4105, "INVTYPE_WEAPONMAINHAND", "M")
local offOnly = item(4106, "INVTYPE_WEAPONOFFHAND", "O")
local info = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local data = catalog[id]
    if not data then return info(id) end
    return id, "Localized", "Localized", data.equip, data.icon, data.class, data.subclass
end
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return hands[slot] end,
    CreateFromBagAndSlot = function(_, bagID, slot) assert(bagID == 0); return bags[slot] end,
}
C_Item.GetItemGUID = function(location) return location.guid end
C_Cursor = { GetCursorItem = function() return cursor end }
local function setHand(slot, value)
    hands[slot] = value
    inventory[slot] = value and value.id
    inventoryLinks[slot] = value and value.link
end
local function wear(main, off)
    setHand(16, main)
    setHand(17, off)
    fire("PLAYER_EQUIPMENT_CHANGED", 16)
    fire("PLAYER_EQUIPMENT_CHANGED", 17)
end
function GetCursorInfo()
    if cursor then return "item", cursor.id, cursor.link end
end
function ClearCursor() cursor = nil end
function UnitCanAttack(unit, target)
    assert(unit == "player" and target == "target")
    return enemy
end
function PlaySound(sound) assert(sound); sounds = sounds + 1 end
function CanDualWield() return true end
C_Container = {
    GetContainerNumSlots = function(bagID) return bagID == 0 and 10 or 0 end,
    GetContainerItemID = function(_, slot) return bags[slot] and bags[slot].id end,
    GetContainerItemLink = function(_, slot) return bags[slot] and bags[slot].link end,
    GetContainerItemInfo = function(_, slot) return { isLocked = locked == slot } end,
    PickupContainerItem = function(bagID, slot)
        assert(bagID == 0 and locked ~= slot)
        cursor, bags[slot] = bags[slot], cursor
    end,
}
function EquipCursorItem(slot)
    assert(cursor and not combat and not taxi and not deadOrGhost and not Trink.looting)
    local old, new = hands[slot], cursor
    swaps[#swaps + 1] = new
    cursor = old
    if delayed then
        deferred = function()
            setHand(slot, new)
            fire("PLAYER_EQUIPMENT_CHANGED", slot)
        end
    else setHand(slot, new) end
end
local button, holder = Trink.fishingButton, Trink.barHolders[16]
local function click(target, mouse)
    target.scripts.OnClick(target, mouse or "LeftButton")
end
local function restore() click(button) end
local function savePair(main, off)
    wear(main, off)
    advance(2)
    local remembered = TrinkDB.fishingWeapons
    assert(remembered[16].guid == main.guid)
    assert((not off and not remembered[17]) or remembered[17].guid == off.guid)
end

-- No history and no implicit choice, even with a bag full of valid weapons.
Trink:ApplyBarSettings(TrinkDB)
wear(hat)
assert(not holder:IsShown(), "subclass 20 outside the weapon class is not a pole")
wear(pole)
bags = { sword, shield, staff }
restore()
assert(#swaps == 0 and messages[#messages]:find("Right%-click"))
assert(holder:IsShown() and button.icon.texture == "icon-9101" and button.width == 40)
assert(Trink.bar.width == 136 and holder.anchorX == Trink.barHolders[14].anchorX + 44)
local function firstX()
    return Trink.bar.anchorX - Trink.bar.width / 2 + Trink.barHolders[13].anchorX
end
assert(firstX() == -42, "adding the pole on the right moved the trinkets")
Trink:ApplyBarSettings({ fishingPlacement = "before" })
assert(holder.anchorX + 44 == Trink.barHolders[13].anchorX and firstX() == -42)
wear(staff)
assert(Trink.bar.width == 92 and firstX() == -42)
wear(pole)
assert(Trink.bar.width == 136 and firstX() == -42)
assert(TrinkSlot1Button:GetAttribute("*macrotext1") == "/use 13")
assert(TrinkSlot2Button:GetAttribute("*macrotext1") == "/use 14")
Trink:ApplyBarSettings({ barLayout = "vertical", barSize = 51, barFrameVisible = false })
assert(button.width == 51 and holder.anchorY == -126 and Trink.bar.height == 189)
local top = Trink.bar.anchorY + Trink.bar.height + Trink.barHolders[13].anchorY
Trink:ApplyBarSettings({ barLayout = "vertical", barSize = 51, barFrameVisible = false, fishingPlacement = "before" })
assert(holder.anchorY == 0 and Trink.barHolders[13].anchorY == -63)
assert(Trink.bar.anchorY + Trink.bar.height + Trink.barHolders[13].anchorY == top)
Trink:ApplyBarSettings({ barLayout = "separate", fishingPlacement = "before" })
assert(holder.relative == Trink.barHolders[13] and holder.anchorX == -4)
Trink:ApplyBarSettings({ barLayout = "separate", barSize = 32, barDragModifier = "alt" })
assert(holder.clampedToScreen and holder.relative == Trink.barHolders[14])
button.scripts.OnEnter(button)
assert(GameTooltip.lines:find("Alt-drag to move this button.", 1, true))
assert(GameTooltip.lines:find("No main-hand weapon saved.", 1, true)
    and not GameTooltip.lines:find("Left-click", 1, true))
local _, rightClicks = GameTooltip.lines:gsub("Right%-click", "")
assert(rightClicks == 1, "the weapon picker should be offered just once")
button.scripts.OnLeave(button)
altHeld = true
button.scripts.OnDragStart(button)
holder:SetPoint("CENTER", UIParent, "CENTER", 101, 52)
button.scripts.OnDragStop(button)
altHeld = false
assert(TrinkDB.barButtonPositions[16].x == 101 and TrinkDB.fishingPlacement == "custom")
Trink:ApplyBarSettings({ barLayout = "separate", barSize = 32 })
assert(holder.relative == UIParent and holder.anchorX == 101)
Trink:ApplyBarSettings(TrinkDB)
assert(holder.relative == UIParent and holder.anchorX == 101 and Trink.bar.width == 92)
local function dragPole(x, y)
    local starts = Trink.bar.movingStarts
    ctrlHeld = true
    button.scripts.OnDragStart(button)
    assert(holder.dragging and Trink.bar.movingStarts == starts)
    holder:SetPoint("CENTER", UIParent, "CENTER", x, y)
    button.scripts.OnDragStop(button)
    ctrlHeld = false
    assert(not holder.dragging and holder.anchorX == x and holder.anchorY == y)
end
TrinkDB.fishingPlacement = "before"
Trink:ApplyBarSettings(TrinkDB)
dragPole(272, -30)
assert(TrinkDB.fishingPlacement == "custom" and firstX() == -42)
TrinkDB.barLayout, TrinkDB.fishingPlacement = "vertical", "after"
Trink:ApplyBarSettings(TrinkDB)
dragPole(-57, 83)
wear(staff)
wear(pole)
holder:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
barEvents.script(barEvents, "DISPLAY_SIZE_CHANGED")
assert(holder.relative == UIParent and holder.anchorX == -57 and holder.anchorY == 83
    and Trink.bar.height == 106, "custom placement must survive re-equipping and a display resize")
TrinkDB.barLayout = "horizontal"
Trink:ApplyBarSettings(TrinkDB)
ctrlHeld = true
button.scripts.OnDragStart(button)
holder:SetPoint("CENTER", UIParent, "CENTER", 9, 11)
combat = true
fire("PLAYER_REGEN_DISABLED")
assert(not holder.dragging and not button.dragging and TrinkDB.barButtonPositions[16].x == -57)
ctrlHeld, combat = false, false
fire("PLAYER_REGEN_ENABLED")
assert(holder.anchorX == -57 and holder.anchorY == 83)
advance(3.5)

-- One combat alert per encounter, with independent sound and flash options.
enemy = true
fire("PLAYER_TARGET_CHANGED")
assert(button.pulse.playing and button.glow:IsShown())
enemy = false
fire("UNIT_FACTION", "target")
assert(not button.pulse.playing and not button.glow:IsShown())
combat = true
fire("PLAYER_REGEN_DISABLED")
assert(sounds == 0 and Trink.fishingWarning:IsShown()
    and Trink.fishingWarning.label.text == "Fishing pole equipped!")
advance(3.5)
fire("PLAYER_REGEN_DISABLED")
assert(not Trink.fishingWarning:IsShown(), "a repeated combat event must not restart the warning")
combat = false
fire("PLAYER_REGEN_ENABLED")
TrinkDB.fishingSound = true
combat = true
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_REGEN_DISABLED")
assert(sounds == 1)
wear(staff)
assert(not holder:IsShown() and not Trink.fishingWarning:IsShown())
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(Trink.bar.width == 92)
TrinkDB.fishingSound = nil

-- The off hand disappears first when the player equips a pole.
savePair(sword, shield)
setHand(17, nil)
fire("PLAYER_EQUIPMENT_CHANGED", 17)
advance(.6)
wear(pole)
advance(2)
wear(otherPole)
fire("PLAYER_LOGOUT")
local previous = TrinkDB.fishingWeapons
TrinkDB = { fishingWeapons = previous, enabled = false, defaults = {}, items = {}, managed = {}, baseline = {}, suspend = {} }
Trink.db = TrinkDB
local loadedInfo = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    if id ~= otherPole.id then return loadedInfo(id) end
end
fire("PLAYER_ENTERING_WORLD")
advance(3)
assert(TrinkDB.fishingWeapons == previous, "uncached pole data must not replace the last pair")
C_Item.GetItemInfoInstant = loadedInfo
fire("GET_ITEM_INFO_RECEIVED", otherPole.id)
assert(TrinkDB.fishingWeapons == previous and previous[17].guid == shield.guid)
assert(button.icon.texture == "icon-9102" and #swaps == 0)
bags = { copy, twin, sword }
button.scripts.OnEnter(button)
assert(GameTooltip.text == otherPole.link and GameTooltip.lines:find("Off hand missing"))
assert(not GameTooltip.lines:find("Left%-click") and GameTooltip.lines:find("Right%-click"))
button.scripts.OnLeave(button)
assert(not GameTooltip.shown)
restore()
assert(#swaps == 0 and hands[16] == otherPole, "missing shield must block both swaps")
bags[4], locked = shield, 4
restore()
assert(#swaps == 0)
locked = nil
bags[3] = nil
restore()
assert(#swaps == 0, "same item and enchant with the wrong GUID must not count")
bags[3] = sword
button.mouseOver = true
button.scripts.OnEnter(button)
assert(GameTooltip.lines:find("Left-click to restore weapons.", 1, true)
    and GameTooltip.lines:find("Right-click to choose weapons from your bags.", 1, true))
combat = true
fire("PLAYER_REGEN_DISABLED")
assert(GameTooltip.lines:find("Change weapons after combat.", 1, true)
    and not GameTooltip.lines:find("click") and not GameTooltip.lines:find("drag"))
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(GameTooltip.lines:find("Left-click to restore weapons.", 1, true))
button.scripts.OnLeave(button)
button.mouseOver = false
local function blocked()
    restore()
    assert(#swaps == 0 and hands[16] == otherPole and not Trink.weaponPending)
end
combat = true; blocked(); combat = false
deadOrGhost = true; blocked(); deadOrGhost = false
taxi = true; blocked(); taxi = false
cursor = shield; blocked(); cursor = nil
Trink.pending = {}; blocked(); Trink.pending = nil
Trink.ridingGearPending = {}; blocked(); Trink.ridingGearPending = nil
Trink.bankTransfer = {}; blocked(); Trink.bankTransfer = nil
UnitCastingInfo = function() return "Cast" end; blocked(); UnitCastingInfo = function() end
UnitChannelInfo = function() return "Channel" end; blocked(); UnitChannelInfo = function() end
frame.script(frame, "LOOT_READY")
frame.script(frame, "LOOT_OPENED")
advance(60)
blocked()
frame.script(frame, "LOOT_CLOSED")
advance(1)
assert(#swaps == 0, "closing loot must not retry a blocked click")
restore()
assert(#swaps == 2 and hands[16] == sword and hands[17] == shield and bags[3] == otherPole)
assert(not holder:IsShown() and not cursor and not Trink.weaponPending)

-- Dual-wield identical IDs, falling back to link enchants without GUID support.
ItemLocation = nil
wear(sword, twin)
advance(2)
wear(pole)
bags = { twin, sword }
sword.link = sword.link:gsub(":53|h", ":54|h")
restore()
assert(hands[16] == sword and hands[17] == twin and bags[2] == pole)
wear(pole)
bags = { twin, sword, copy }
restore()
assert(hands[16] == pole, "ambiguous link-only matches require explicit selection")
click(button, "RightButton")
local menu = Trink.fishingPicker
menu.menus[16].radios[3].select()
click(menu.equip)
assert(hands[16] == copy and not hands[17], "the chosen bag slot disambiguates identical links")
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return hands[slot] end,
    CreateFromBagAndSlot = function(_, bagID, slot) return bags[slot] end,
}
savePair(staff)
cursor = shield
wear(mainOnly, offOnly)
advance(1)
assert(TrinkDB.fishingWeapons[16].guid == staff.guid)
cursor = nil
fire("CURSOR_CHANGED")
advance(1)
assert(TrinkDB.fishingWeapons[17].guid == offOnly.guid)
savePair(staff)
wear(pole)
bags = { staff, shield }
restore()
assert(hands[16] == staff and not hands[17] and bags[2] == shield)
savePair(mainOnly, holdable)
wear(otherPole)
bags, delayed = { holdable, mainOnly }, true
restore()
assert(Trink.weaponPending and Trink:PlayerUnavailable())
local count = #swaps
restore()
assert(#swaps == count)
deferred()
assert(#swaps == count + 1 and Trink.weaponPending)
deferred()
assert(hands[16] == mainOnly and hands[17] == holdable and not Trink.weaponPending)
wear(pole)
bags = { mainOnly, holdable }
restore()
frame.script(frame, "LOOT_READY")
deferred()
assert(hands[16] == mainOnly and not hands[17] and not Trink.weaponPending)
frame.script(frame, "LOOT_CLOSED")
fire("PLAYER_ENTERING_WORLD")
advance(3)
assert(not hands[17] and TrinkDB.fishingWeapons[17].guid == holdable.guid,
    "an interrupted restore must not lose the off hand or equip it later")
wear(pole)
bags = { mainOnly, holdable }
restore()
assert(Trink.weaponPending)
advance(3)
assert(not Trink.weaponPending and hands[16] == pole)
deferred()
advance(2)
assert(not hands[17] and TrinkDB.fishingWeapons[17].guid == holdable.guid,
    "late confirmations must not equip another weapon after the request expired")
delayed = false

-- Manual choices and saved preferences use distinct slots and never select a pole.
wear(pole)
bags = { offOnly, mainOnly, staff, hat, otherPole, twin }
click(button, "RightButton")
local picker = Trink.fishingPicker
assert(picker:IsShown() and not picker.equip.enabled and not picker.items[16])
assert(#picker.menus[16].radios == 3 and #picker.menus[17].radios == 3)
picker.menus[16].radios[2].select()
assert(picker.items[16].guid == staff.guid and not picker.menus[17].enabled)
picker.menus[16].radios[1].select()
picker.menus[17].radios[2].select()
assert(picker.items[16].guid == mainOnly.guid and picker.items[17].guid == offOnly.guid)
click(picker.equip)
assert(hands[16] == mainOnly and hands[17] == offOnly and not picker:IsShown())
wear(pole)
Trink:OpenBarSettings()
local settings = Trink.barSettingsWindow
click(settings.tabs[3])
local controls = settings.controls.fishing
assert(settings.pages[3].shown and not settings.pages[1].shown)
assert(controls.checks.fishingEnabled.checked and controls.checks.fishingWarning.checked
    and controls.checks.fishingFlash.checked and not controls.checks.fishingSound.checked)
local reminder = controls.checks.fishingEnabled
assert(reminder.stateLabel.text == "ON" and reminder.relative.text == "Fishing pole reminder")
assert(controls.checks.fishingFlash.caption.text == "Flash on enemy target"
    and controls.checks.fishingWarning.caption.text == "Show combat warning"
    and controls.checks.fishingSound.caption.text == "Play sound on combat entry")
local compactHeight = settings.height
assert(compactHeight < 400 and controls.mode.defaultText == "Last equipped weapons")
assert(not controls.slots[16].shown and not controls.slots[17].shown
    and not controls.slots[16].caption.shown and not controls.status.shown)
assert(controls.placement.defaultText == "Right of Slot 2" and not controls.dragHint.shown)
controls.placement.radios[1].select()
assert(holder.anchorX < Trink.barHolders[13].anchorX and not TrinkDB.fishingPlacement)
settings.controls.layout.radios[2].select()
assert(controls.placement.defaultText == "Above Slot 1" and holder.anchorY > Trink.barHolders[13].anchorY)
controls.placement.radios[2].select()
assert(controls.placement.defaultText == "Below Slot 2" and holder.anchorY < Trink.barHolders[14].anchorY)
controls.placement.radios[3].select()
assert(controls.dragHint.shown and controls.dragHint.text:find("Ctrl") and settings.height > compactHeight,
    "the drag hint needs space only with custom placement")
dragPole(-91, 113)
assert(settings.draft.fishingPosition.x == -91 and not TrinkDB.barButtonPositions)
click(settings.controls.cancel)
assert(not TrinkDB.fishingPlacement and holder.relative == Trink.bar and holder.anchorX > Trink.barHolders[14].anchorX)
Trink:OpenBarSettings()
dragPole(213, 104)
assert(controls.placement.defaultText == "Custom position")
click(settings.controls.save)
assert(TrinkDB.fishingPlacement == "custom" and TrinkDB.barButtonPositions[16].x == 213)
Trink:OpenBarSettings()
dragPole(0, 1)
click(settings.controls.cancel)
assert(holder.anchorX == 213 and holder.anchorY == 104)
Trink:OpenBarSettings()
controls.placement.radios[1].select()
assert(not controls.dragHint.shown and settings.height == compactHeight)
click(settings.controls.save)
assert(TrinkDB.fishingPlacement == "before" and holder.relative == Trink.bar and firstX() == -42)
Trink:OpenBarSettings()
controls.placement.radios[3].select()
assert(holder.relative == UIParent and holder.anchorX == 213 and holder.anchorY == 104)
click(settings.controls.cancel)
Trink:OpenBarSettings()
local function drop(hand, item)
    cursor = item
    controls.slots[hand].scripts.OnReceiveDrag(controls.slots[hand])
end
drop(16, staff)
assert(cursor == staff and not controls.slots[16].item and not controls.slots[17].item,
    "automatic restoration must not display weapon slots or accept drops")
cursor = nil
controls.mode.radios[2].select()
assert(controls.slots[16].shown and controls.slots[17].shown
    and controls.slots[17].caption.shown and controls.status.shown)
local specifiedHeight = settings.height
assert(controls.mode.defaultText == "Specified weapons" and specifiedHeight > compactHeight
    and controls.checks.fishingSound.parent.relative == controls.mode.parent
    and controls.checks.fishingSound.parent.relativePoint == "BOTTOMLEFT",
    "alerts must follow the expanded weapon controls")
controls.placement.radios[3].select()
assert(controls.dragHint.shown and settings.height > specifiedHeight)
controls.placement.radios[1].select()
assert(settings.height == specifiedHeight)
drop(16, pole)
assert(not settings.draft.fishingMain and not cursor)
drop(16, shield)
assert(not settings.draft.fishingMain)
drop(16, sword)
drop(17, sword)
assert(not settings.draft.fishingOff)
drop(17, shield)
drop(16, staff)
assert(not settings.draft.fishingOff, "two-handed selection clears the off hand")
drop(17, twin)
assert(not settings.draft.fishingOff)
drop(16, sword)
drop(17, twin)
controls.mode.radios[1].select()
assert(not controls.slots[16].shown and not controls.slots[17].shown and settings.height == compactHeight)
controls.mode.radios[2].select()
assert(controls.slots[16].item.guid == sword.guid and controls.slots[17].item.guid == twin.guid)
click(settings.controls.cancel)
assert(TrinkDB.fishingMode == "last")
Trink:OpenBarSettings()
controls.mode.radios[2].select()
drop(16, sword)
drop(17, twin)
local function toggle(key, value)
    local check = controls.checks[key]
    check:SetChecked(value)
    click(check)
end
toggle("fishingSound", true)
toggle("fishingFlash", false)
toggle("fishingWarning", false)
click(settings.controls.save)
assert(TrinkDB.fishingMode == "specified" and TrinkDB.fishingMain.guid == "A" and TrinkDB.fishingOff.guid == "B")
enemy = true
fire("PLAYER_TARGET_CHANGED")
fire("PLAYER_REGEN_DISABLED")
assert(not button.pulse.playing and sounds == 2 and not Trink.fishingWarning:IsShown())
fire("PLAYER_REGEN_ENABLED")
bags = { copy, twin, sword }
restore()
assert(hands[16] == sword and hands[17] == twin and not cursor)
wear(pole)
Trink:OpenBarSettings()
toggle("fishingEnabled", false)
assert(reminder.stateLabel.text == "OFF" and not controls.mode:IsEnabled()
    and not controls.placement:IsEnabled() and not controls.checks.fishingFlash:IsEnabled()
    and not controls.checks.fishingWarning:IsEnabled() and not controls.checks.fishingSound:IsEnabled()
    and not controls.slots[16]:IsEnabled() and not controls.slots[17]:IsEnabled())
drop(16, staff)
assert(cursor == staff and settings.draft.fishingMain.guid == "A", "disabled slots ignore drops")
cursor = nil
toggle("fishingEnabled", true)
assert(reminder.stateLabel.text == "ON" and controls.mode:IsEnabled() and controls.placement:IsEnabled()
    and controls.slots[16]:IsEnabled() and controls.slots[17]:IsEnabled()
    and controls.checks.fishingSound:IsEnabled() and controls.checks.fishingSound.checked
    and not controls.checks.fishingWarning.checked, "reenabling preserves chosen weapons and alerts")
toggle("fishingEnabled", false)
click(settings.controls.save)
assert(not holder:IsShown())
fire("PLAYER_REGEN_DISABLED")
assert(sounds == 2 and not Trink.fishingWarning:IsShown())
fire("PLAYER_REGEN_ENABLED")
