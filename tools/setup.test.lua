local panel = TrinkOptions
local function checkSummary(index, primary, detail)
    local row = panel.rows[index]
    assert(row.rule:IsShown() and row.rule:IsEnabled() and row.rule.scripts.OnClick
        and not row.cog and row.condition.parent == row.rule and row.detail.parent == row.rule,
        "both lines should share a clickable text-only rule")
    assert(row.condition.text == primary, "expected main rule: " .. primary)
    if detail then
        assert(row.detail:IsShown() and row.detail.text == detail, "expected rule detail: " .. detail)
        if row.detail.relative == row.condition then
            assert(row.detail.anchorX == 0 and row.detail.relativePoint == "BOTTOMLEFT")
        else
            assert(row.detail.anchorX == row.condition.anchorX and row.detail.anchorY < row.condition.anchorY,
                "align the detail under the main rule")
        end
    else
        assert(not row.detail:IsShown() or row.detail.text == "", "clear the previous rule's details")
    end
end
local originalBags, originalInfo, originalCursor = C_Container, C_Item.GetItemInfoInstant, GetCursorInfo
local oldSecret, oldHealth, oldPower = issecretvalue, UnitHealth, UnitPowerMax
local oldBar, oldToggle, oldHide, oldToggleBags = PlayerFrameHealthBar, ToggleCharacter, HideUIPanel, ToggleAllBags
local secret, bags = {}, {}
issecretvalue = function(value) return rawequal(value, secret) end
GetCursorInfo = function() end
C_Container = {
    GetContainerNumSlots = function(b) return bags[b] and #bags[b] or 0 end,
    GetContainerItemID = function(b, s) return bags[b][s] end,
}
C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, id == 7000 and "INVTYPE_WEAPON" or "INVTYPE_TRINKET"
end
local function load(saved, first, second)
    if Trink.editingOptions then Trink:FinishOptions(false) end
    inventory, inventoryLinks = { [13] = first, [14] = second }, {}
    TrinkDB = saved
    frame.script(frame, "ADDON_LOADED", "Trink")
end
local function open()
    Trink:TogglePanel()
    assert(panel:IsShown() and Trink.editingOptions and not Trink:OptionsDirty())
end
local function click(button) button.scripts.OnClick(button) end
local button = panel.loadBags
local preview = {}
for _, widget in ipairs(widgets) do
    if rawget(widget, "emptyButton") then preview[widget.slot] = widget end
end
local function left(slot) preview[slot].scripts.OnMouseUp(preview[slot], "LeftButton") end

combat, taxi, mounted, water, submerged, deadOrGhost = false, false, false, false, false, false
load(nil, 901, 902)
assert(not next(TrinkDB.defaults), "do not snapshot on addon load")
load(TrinkDB, 911, 912)
combat = true
Trink:TogglePanel()
assert(not panel:IsShown() and not next(TrinkDB.defaults))
combat = false
inventory[13], inventory[14] = 101, 102
open()
assert(TrinkDB.defaults[13] == 101 and TrinkDB.defaults[14] == 102)
local hint, separator, dropTarget
for _, widget in ipairs(widgets) do
    if widget.text == "Drag and drop a trinket to add." then hint = widget end
    if widget.text == "or" and widget.parent == button.parent then separator = widget end
    if hint and widget.allPoints == hint.parent and widget.scripts.OnReceiveDrag then dropTarget = widget end
end
local function checkSetupPrompt()
    assert(button.text == "Load all trinkets from bags" and button:IsShown()
        and separator:IsShown() and hint:IsShown() and hint.text == "Drag and drop a trinket to add.")
    assert(button.relative == button.parent and button.point == "CENTER"
        and button.relativePoint == "CENTER" and button.anchorX == 0)
    assert(separator.relative == button and hint.relative == separator)
    for _, line in ipairs({ separator, hint }) do
        assert(line.point == "TOP" and line.relativePoint == "BOTTOM" and line.anchorX == 0 and line.anchorY < 0)
    end
    local top = button.anchorY + button.height / 2
    local bottom = top - button.height + separator.anchorY - separator.height + hint.anchorY - hint.height
    assert(top == -bottom and top * 2 <= panel.listViewportHeight, "centre both choices inside the empty list")
end
checkSetupPrompt()
click(panel.overrideTabs.disabled)
assert(not button:IsShown() and not separator:IsShown() and hint:IsShown()
    and hint.text == "No disabled trinkets.", "never show the loader on Disabled")
click(panel.overrideTabs.enabled)
checkSetupPrompt()
assert(preview[13].itemID == 101 and preview[14].itemID == 102 and not panel.saveButton.enabled)
clearDefault(preview[13])
Trink:FinishOptions(true)
load(TrinkDB, 103, 104)
open()
assert(not Trink.db.defaults[13] and Trink.db.defaults[14] == 102, "saved clear must survive reload")
assert(not button:IsShown() and not separator:IsShown() and hint:IsShown() and hint.point == "CENTER")
load(nil, nil, 102)
open()
assert(preview[13].emptyButton:IsShown() and preview[14].itemID == 102)
load(nil, 101, nil)
open()
assert(preview[14].emptyButton:IsShown() and preview[13].itemID == 101)
load(nil)
open()
assert(preview[13].emptyButton:IsShown() and preview[14].emptyButton:IsShown())
checkSetupPrompt()
click(button)
assert(panel.message.text:find("No new trinkets") and button:IsShown())
checkSetupPrompt()
Trink:TogglePanel()
inventory[13] = 200
open()
assert(not next(Trink.db.defaults) and not button:IsShown() and hint:IsShown(),
    "closing an empty first visit must end setup")
load({ enabled = true, defaults = {}, items = {} }, 101, 102)
open()
assert(not next(Trink.db.defaults) and not button:IsShown(), "leave an existing empty profile alone")
load(nil, 101, 101)
open()
assert(Trink.db.defaults[13] == 101 and not Trink.db.defaults[14], "avoid duplicate defaults")

-- A lone matching rule at the bottom of the list uses the same tie-break on hover.
do
    local pouch, shard, clasp = 276744, 20534, 260308
    local items = {}
    bags = { [0] = { clasp } }
    for index = 1, 7 do
        items[index] = { id = 8100 + index, enabled = true, environment = "water", slotMode = "auto" }
        table.insert(bags[0], items[index].id)
    end
    items[8] = { id = clasp, enabled = true, environment = "movement", slotMode = "auto" }
    load({ defaults = { [13] = pouch, [14] = shard }, items = items }, pouch, shard)
    open()
    local item = panel.rows[8].item
    item.scripts.OnEnter(item)
    local first, second = Trink.barButtons[13], Trink.barButtons[14]
    assert(preview[13].hoverGlow.shown and not preview[14].hoverGlow.shown
        and first.previewIcon.texture == "item-icon-276744" and second.previewIcon.texture == "item-icon-260308",
        "hover the Clasp to highlight the Pouch and preview the Clasp in Slot 2")
    item.scripts.OnLeave(item)
    assert(not first.previewArt.shown and not second.previewArt.shown
        and inventory[13] == pouch and inventory[14] == shard, "hover must leave both defaults equipped")
    bags = {}
end

-- An equipped Golden Banana can be a live Forest override. Loading a default
-- must not silently take it out of the rule list.
local banana = 270226
load({ defaults = { [13] = 101, [14] = 102 }, items = {
    { id = 501, enabled = false, environment = "forest", autoStoreInBank = false },
    { id = banana, enabled = true, environment = "forest", slotMode = "auto", slot = 14 },
    { id = 502, enabled = true, environment = "water", slot = 13 },
} }, banana, 102)
open()
assert(not button:IsShown() and #Trink.db.items == 3 and Trink.db.defaults[13] == 101)
do
    local icon = panel.rows[1].iconHit
    local hyperlink = GameTooltip.SetHyperlink
    GameTooltip.SetHyperlink = function() error("Item links trigger equipped comparisons") end
    icon.scripts.OnEnter(icon)
    assert(GameTooltip:GetOwner() == icon and GameTooltip.text == "item " .. banana
        and GameTooltip.lines:find("Use: Test effect " .. banana, 1, true)
        and not GameTooltip.lines:find("Use: Test effect 102", 1, true),
        "hovering the equipped Golden Banana should show only its own details")
    icon.scripts.OnLeave(icon)
    assert(not GameTooltip.shown)
    GameTooltip.SetHyperlink = hyperlink
end
bags = { [0] = { 19141 } }
click(button)
assert(#Trink.db.items == 3 and not Trink:OptionsDirty(), "stale callback must not edit an existing list")
clearDefault(preview[13])
click(preview[13].emptyButton)
left(13)
assert(not Trink.db.defaults[13] and panel.message.text:find("already has a rule"))
assert(Trink:SetDefault(13, 101))
Trink:FinishOptions(true)
load(TrinkDB, banana, 102)
open()
local existing = Trink.db.items
assert(#existing == 3 and existing[2].id == banana and existing[2].environment == "forest"
    and existing[2].enabled and existing[2].slotMode == "auto")
assert(existing[1].id == 501 and not existing[1].enabled and not existing[1].autoStoreInBank
    and existing[3].id == 502 and existing[3].environment == "water" and existing[3].slot == 13)
load({ firstOpenPending = true, items = { [2] = existing[1] } }, banana, 102)
open()
assert(#Trink.db.items == 1 and not next(Trink.db.defaults) and not button:IsShown(),
    "an empty enabled tab with a disabled rule is not a new profile")

local scroll = button.parent.parent
local function heading(text)
    for _, widget in ipairs(widgets) do
        if widget.parent == panel and widget.text == text then return widget end
    end
    error("missing column heading " .. text)
end
local function checkRowLayout(disabled, hasScroll, itemWidth, ruleWidth)
    local row = panel.rows[1]
    assert(scroll.ScrollBar:IsShown() == hasScroll and scroll.anchorX == (hasScroll and -55 or -28))
    assert(row.width == panel:GetWidth() - (hasScroll and 94 or 67))
    assert(row.item.width == itemWidth and row.name.width == itemWidth - 62)
    assert(row.enabled.anchorX > row.item.width and row.rule.anchorX >= row.enabled.anchorX + 64)
    assert(row.rule.width == ruleWidth and row.condition.width == ruleWidth - 8
        and row.detail.width == ruleWidth - 8, "both lines must fit the rule column")
    local controls = disabled and { row.bankLocation, row.bankStore, row.autoBank, row.remove }
        or { row.slot, row.up, row.down, row.remove }
    if disabled then
        heading("Enable")
        heading("Location")
        local autoBank = heading("Auto-bank")
        assert(autoBank.point == "TOP" and autoBank.anchorX == 25 + row.autoBank.anchorX + row.autoBank.width / 2,
            "centre the Auto-bank heading over the checkbox at every width")
    else
        heading("Enabled")
        heading("Priority")
    end
    assert(controls[1].anchorX == row.width - (disabled and 144 or 136))
    local right = row.rule.anchorX + row.rule.width
    for _, control in ipairs(controls) do
        assert(control:IsShown() == (control ~= row.bankStore), "hide Store away from the bank")
        assert(control.anchorX >= right, "row controls must not overlap, even when Store is hidden")
        right = control.anchorX + control.width
    end
    assert(right == row.width, "the remove button must end at the row edge")
end

load(nil, 504, 102)
local oldWidth, oldHeight = panel:GetWidth(), panel:GetHeight()
panel:SetSize(766, 600)
open()
assert(panel.defaultHeight == 175 and panel.listViewportHeight == 102)
checkSetupPrompt()
GetCursorInfo = function() return "item", 19141 end
dropTarget.scripts.OnReceiveDrag(dropTarget)
GetCursorInfo = function() end
assert(Trink.db.items[1].id == 19141 and not button:IsShown() and not separator:IsShown()
    and hint:IsShown() and hint.point == "BOTTOM", "a manual drop must restore the ordinary hint")
assert(Trink.db.defaults[13] == 504 and Trink.db.defaults[14] == 102)
checkRowLayout(false, false, 241, 240)
Trink.db.items[1].enabled = false
click(panel.overrideTabs.disabled)
checkRowLayout(true, false, 241, 240)
panel:SetSize(856, 600)
Trink:RefreshPanel()
checkRowLayout(true, false, 301, 270)
Trink.db.items[1].enabled = true
panel:SetSize(oldWidth, oldHeight)
click(panel.overrideTabs.enabled)
click(panel.rows[1].remove)
assert(not next(Trink.db.items) and not button:IsShown() and hint:IsShown(),
    "removing the last manually added rule must not restart setup")
load(nil, 101, 102)
open()
bags = { [0] = { 7000, 101, 19141, 19141 }, [1] = { 274648, 102, secret },
    [4] = { 260308, 11122, 7080 }, [5] = { 7100 }, [-1] = { 7200 } }
assert(button:IsShown())
combat = true; click(button); combat = false
Trink.bankTransfer = {}; click(button); Trink.bankTransfer = nil
Trink.db.enabled = false; Trink:RefreshPanel(); click(button)
assert(not button:IsShown() and #Trink.db.items == 0)
Trink.db.enabled = true; Trink:RefreshPanel()
local refresh, count = Trink.RefreshPanel, 0
Trink.RefreshPanel = function(self) count = count + 1; refresh(self) end
click(button)
local items = Trink.db.items
assert(count == 1 and #items == 5 and not button:IsShown() and not separator:IsShown()
    and panel.overrideTabs.enabled.selected:IsShown())
assert(Trink.db.defaults[13] == 101 and Trink.db.defaults[14] == 102)
assert(items[1].environment == "cleanse" and items[2].mountedOnly and items[2].environment == "desert")
assert(items[3].environment == "movement" and items[3].movementDelay == 2 and items[4].environment == "mounted")
assert(items[5].id == 7080 and items[5].environment == "off" and items[5].slotMode == "auto")
assert(panel.saveButton.enabled and #TrinkDB.items == 0 and panel.message.text:find("Added 5"))
bags[0][1] = 19142
click(button)
assert(count == 1 and #items == 5, "bag loading must be single use")
Trink.RefreshPanel = refresh
Trink:FinishOptions(false)
open()
assert(#Trink.db.items == 0 and not button:IsShown() and hint:IsShown(), "discard must end setup")
load(nil, 101, 102)
open()
bags = { [0] = {} }
for i = 1, 33 do bags[0][i] = 8000 + i end
click(button)
assert(#Trink.db.items == 30 and panel.message.text:find("Skipped 3") and panel.message.text:find("30%-rule"))
assert(scroll.ScrollBar:IsShown() and scroll.anchorY == 70 + hint.height)
do
    local width, height = panel:GetWidth(), panel:GetHeight()
    panel:SetSize(766, 600)
    Trink:RefreshPanel()
    checkRowLayout(false, true, 214, 240)
    panel:SetSize(856, 600)
    Trink:RefreshPanel()
    checkRowLayout(false, true, 274, 270)
    panel:SetSize(766, 600)
    for _, entry in ipairs(Trink.db.items) do entry.enabled = false end
    click(panel.overrideTabs.disabled)
    checkRowLayout(true, true, 214, 240)
    for _, entry in ipairs(Trink.db.items) do entry.enabled = true end
    panel:SetSize(width, height)
    click(panel.overrideTabs.enabled)
end
for _, offset in ipairs({ 0, 420, 30 * 42 - panel.listViewportHeight }) do
    scroll:SetVerticalScroll(offset)
    assert(hint:IsShown() and hint.point == "BOTTOM" and hint.relative == dropTarget.allPoints
        and hint.parent == hint.relative and hint.anchorY == 6 and not button:IsShown(),
        "drag reminder stays in the drop area below the scrolling rows")
end
Trink:FinishOptions(true)
assert(#TrinkDB.items == 30 and TrinkDB.items[30].id == 8030)

-- Reuse the character bank from the transfer scenarios while exercising the list.
do
    local containers, carried, stored, capacity = C_Container, bag, bankItems, bankCapacity
    local width, height = panel:GetWidth(), panel:GetHeight()
    C_Container, bag, bankItems, bankCapacity = originalBags, { 8701 }, { 8704 }, 2
    load({ items = {
        { id = 8701, enabled = false, autoStoreInBank = false },
        { id = 8702, enabled = false },
        { id = 8703, enabled = false },
        { id = 8704, enabled = false },
    } }, 8702, 102)
    panel:SetSize(766, 600)
    open()
    click(panel.overrideTabs.disabled)
    local function checkLocation(index, location)
        local row = panel.rows[index]
        assert(row.bankLocation.text == location and not row.bankStore:IsShown())
        local color = row.bankLocation.textColor
        local red, green, blue = color[1], color[2], color[3]
        if location == "In bank" then
            assert(blue > green and green > red, "banked items should be light blue")
        elseif location == "Missing" then
            assert(red > green and red > blue, "missing items should be red")
        else
            assert(green > red and green > blue, "carried items should be green")
        end
        assert((row.item.alpha == 1) == (location ~= "Missing"), "dim only missing disabled items")
    end
    checkLocation(1, "In bags")
    checkLocation(2, "Equipped")
    checkLocation(3, "Missing")
    checkLocation(4, "In bank")
    assert(scroll.ScrollBar:IsShown() and scroll.anchorY == 70 + hint.height
        and hint:IsShown() and hint.point == "BOTTOM"
        and hint.text == "Enable a trinket and save to retrieve it on your next bank visit.",
        "a banked item below the fold must still show the pickup reminder")
    local store = panel.rows[1].bankStore
    bankShown, activeBankType = true, 2
    Trink:RefreshPanel()
    assert(not store:IsShown(), "the account bank cannot take a character-bank deposit")
    activeBankType = 0
    Trink:RefreshPanel()
    assert(store:IsShown() and store:IsEnabled() and hint:IsShown()
        and hint.text == "Enable a trinket to retrieve it from the bank.")
    for index = 2, 4 do assert(not panel.rows[index].bankStore:IsShown()) end
    Trink.bankTransfer = {}
    Trink:RefreshPanel()
    assert(not store:IsShown(), "no second deposit during a pending transfer")
    Trink.bankTransfer, bankShown = nil, false
    bag[2], bankItems[1] = 8704, nil
    Trink:RefreshPanel()
    checkLocation(4, "In bags")
    assert(not hint:IsShown() and scroll.anchorY == 70, "reclaim the footer after the last banked item leaves")
    assert(not Trink:OptionsDirty(), "switching bank views should leave saved rules untouched")
    panel:SetSize(width, height)
    click(panel.overrideTabs.enabled)
    Trink:FinishOptions(false)
    C_Container, bag, bankItems, bankCapacity = containers, carried, stored, capacity
end

-- Retire the old five-second setting even on characters with disabled rules.
bags = { [0] = { 260308, 2820 } }
load({ movementDelay = 5, showSpeedOnBar = false, items = {
    { id = 260308, environment = "movement", slotMode = "auto" },
    { id = 2820, environment = "movement", slotMode = "auto", enabled = false },
} }, 101, 102)
open()
assert(TrinkDB.movementDelay == nil and TrinkDB.items[1].movementDelay == 2
    and TrinkDB.items[2].movementDelay == 2)
click(panel.overrideTabs.enabled)
checkSummary(1, "Running or swimming (2s)")
click(panel.rows[1].rule)
local editor = panel.ruleEditor
local slider = editor.movementDelay
local speedCheck = editor.showMovementSpeed
assert(TrinkDB.showSpeedOnBar == nil and TrinkDB.hiddenSpeedItems[260308] and TrinkDB.hiddenSpeedItems[2820]
    and TrinkDB.hiddenSpeedItems[11122] and TrinkDB.hiddenSpeedItems[274648],
    "the old opt-out applies to every supported item, even those without a rule")
local restrictedHeading = "Location restrictions (optional)"
local function checkHint(widget, line)
    widget.scripts.OnEnter(widget)
    assert(GameTooltip.shown and GameTooltip:GetOwner() == widget and GameTooltip.lines:find(line, 1, true),
        "missing tooltip text " .. line)
    local lines = GameTooltip.lines
    widget.scripts.OnLeave(widget)
    assert(not GameTooltip.shown)
    return lines
end
local function checkAction(row, expected)
    local action = row.action
    assert(action.text == expected, "expected action " .. expected)
    local red, green, blue = action.textColor[1], action.textColor[2], action.textColor[3]
    if expected == "Equip" then
        assert(green > red and green > blue, "Equip should be green")
    elseif expected == "Limit to" then
        assert(red >= green and green > blue and green > .6, "Limit to should be gold")
    else
        assert(expected == "Exclude" and red > green and red > blue and green < .6, "Exclude should be red")
    end
end
local function checkTabs(showAll)
    assert(editor.tabs.raid:IsShown() == showAll and editor.tabs.battleground:IsShown() == showAll)
    local right = 0
    for _, key in ipairs({ "zone", "dungeon", "raid", "battleground" }) do
        local tab = editor.tabs[key]
        if key == "zone" or key == "dungeon" or showAll then
            assert(tab:IsShown() and tab.anchorX >= right and tab.anchorY == editor.tabs.zone.anchorY,
                "unexpected tab position for " .. key)
            right = tab.anchorX + tab.width
        end
    end
    assert(right == editor.width - 12, "visible tabs should fill the row right up to the margin")
end
local function checkRemove(row, locked)
    local remove = row.remove
    assert(remove:IsShown() and remove.text == "X" and remove:IsEnabled() == not locked
        and remove.alpha == (locked and .55 or 1), "only a recommended main rule has a dimmed, disabled X")
end
local function menu(button)
    return contextMenu(button, "OnClick", "LeftButton")
end
local function checkRuleMenu(activity, combatOptions)
    local choices = menu(editor.kind)
    local expected, sections = {}, 0
    local function section(title, options)
        if #expected > 0 then expected[#expected + 1] = "-" end
        sections = sections + 1
        assert(choices.titleAt[#expected + 1] == title, "expected " .. title .. " above its rule choices")
        for _, label in ipairs(options) do
            assert(type(choices[label]) == "function", "missing rule action: " .. label)
            expected[#expected + 1] = label
        end
    end
    section("Location", { "In a specific biome", "In a specific zone", "In a dungeon, raid or battleground",
        "In Argent Dawn areas", "In a custom list of locations" })
    local water = "While swimming or submerged"
    section("Activity", activity and { activity, water } or { water })
    if combatOptions then section("Combat", combatOptions) end
    section("Other", { "No auto-equip rule" })
    assert(#choices.titles == sections and table.concat(choices.order, "|") == table.concat(expected, "|"),
        "only applicable rules, with one divider between visible groups")
    return choices
end
local function checkRulePicker()
    local rule = editor.kind
    assert(not editor.recommendedRule and rule:IsShown() and rule:IsEnabled() and rule.scripts.OnClick)
    assert(rule.label.text == rule.text and rule.label.width == rule.width - 20
        and rule.width == math.min(216, math.ceil(rule.label:GetUnboundedStringWidth()) + 20),
        "the rule type and recommendation use one clickable value with arrow space")
    rule.scripts.OnEnter(rule)
    assert(rule.label.textColor[2] == .82 and rule.label.textColor[3] == 0)
    rule.scripts.OnLeave(rule)
    assert(rule.label.textColor[2] == 1 and rule.label.textColor[3] == 1)
end
local function checkRecommended(caption, placesHeading)
    checkRulePicker()
    assert(editor.kind.text == caption, "expected a clickable recommendation: " .. caption)
    assert(not editor.biome:IsShown() and not editor.conditionLabel:IsShown())
    assert(not editor.customise and not editor.resetRule:IsShown())
    checkRemove(editor.placeRows[1], true)
    checkAction(editor.placeRows[1], "Equip")
    assert(editor.extraHeading.text == placesHeading and editor.add:IsShown() and editor.extraPlace:IsShown())
end
local function checkCustom()
    checkRulePicker()
    assert(editor.resetRule:IsShown() and editor.resetRule.text == "Reset to recommended")
    checkRemove(editor.placeRows[1], false)
end
checkRecommended("Running and swimming", restrictedHeading)
checkHint(editor.kind, "Click to choose a rule.")
checkHint(slider, "How long you must keep moving before this trinket equips.")
click(editor.placeRows[1].remove) -- Invoke the callback even though a real click is disabled.
assert(Trink.db.items[1].environment == "movement" and not Trink:OptionsDirty())
assert(slider:IsShown() and slider.parent == editor and slider.anchorX > editor.kind.anchorX + editor.kind.width
    and slider.anchorX + slider.width <= editor.width - 12 and not editor.conditionLabel:IsShown())
assert(slider.minValue == 1 and slider.maxValue == 10 and slider.valueStep == 1
    and TrinkMovementDelaySliderLow.text == "1s" and TrinkMovementDelaySliderHigh.text == "10s"
    and slider.value == 2 and TrinkMovementDelaySliderText.text == "Movement delay (2s)")
assert(not Trink:OptionsDirty(), "opening the editor must not change a rule")
assert(speedCheck:IsShown() and not speedCheck:GetChecked() and speedCheck.caption.text == "Show movement speed")
assert(speedCheck.anchorY < slider.anchorY - slider.height
    and speedCheck.anchorY - speedCheck.height > editor.topDivider.anchorY)
checkHint(speedCheck, "percentage on this trinket's icon")
speedCheck:SetChecked(true)
click(speedCheck)
assert(Trink:OptionsDirty() and panel.saveButton.enabled and not Trink.db.hiddenSpeedItems[260308]
    and TrinkDB.hiddenSpeedItems[260308] and Trink.db.hiddenSpeedItems[2820],
    "editing the Clasp previews only that item in the draft")
slider:SetValue(1)
checkHint(editor.placeRows[1], "Equips after 1 second of running or swimming.")
slider:SetValue(5)
assert(Trink.db.items[1].movementDelay == 5 and TrinkDB.items[1].movementDelay == 2
    and Trink:OptionsDirty() and panel.saveButton.enabled)
assert(TrinkMovementDelaySliderText.text == "Movement delay (5s)"
    and editor.placeRows[1].place.text == "Running and swimming (5s)")
checkSummary(1, "Running or swimming (5s)")
assert(not checkHint(editor.placeRows[1], "Equips after 5 seconds of running or swimming."):find("Click to edit"),
    "the Active rules table is read-only")
click(editor.done)
checkHint(panel.rows[1].rule, "Click to edit this rule.")
click(panel.overrideTabs.disabled)
assert(not hint:IsShown() and scroll.anchorY == 70, "disabled rows use the full list height")
click(panel.rows[1].rule)
checkRecommended("Running", restrictedHeading)
assert(speedCheck:IsShown() and not speedCheck:GetChecked(), "the disabled Stopwatch keeps its own setting")
assert(slider.value == 2 and editor.placeRows[1].place.text == "Running (2s)")
checkRuleMenu("While running", { "Targeting a creature type" })["While running"]()
checkCustom()
assert(editor.kind.text == "Movement", "the custom rule value stays short after picking a descriptive option")
checkHint(editor.resetRule, "Restore this trinket's recommended rule.")
slider:SetValue(8)
click(editor.done)
Trink:FinishOptions(true)
load(TrinkDB, 101, 102)
open()
click(panel.overrideTabs.disabled)
click(panel.rows[1].rule)
checkCustom()
assert(slider.value == 8, "custom mode persists even when the rule still matches the recommendation")
click(editor.done)
click(panel.overrideTabs.enabled)
click(panel.rows[1].rule)
assert(slider.value == 5 and Trink.db.items[2].movementDelay == 8,
    "each rule retains its chosen delay across reloads, even a deliberate five seconds")
assert(speedCheck:GetChecked() and not TrinkDB.hiddenSpeedItems[260308] and TrinkDB.hiddenSpeedItems[2820]
    and not Trink:OptionsDirty(), "speed preferences survive save and reload")
speedCheck:SetChecked(false)
click(speedCheck)
checkRuleMenu("While running or swimming", { "Targeting a creature type" })["While running or swimming"]()
checkCustom()
click(editor.placeRows[1].remove)
assert(Trink.db.items[1].environment == "off", "unlocked main rule can be removed")
click(editor.kind) -- Biome
assert(not slider:IsShown() and editor.biome:IsShown())
assert(speedCheck:IsShown() and not speedCheck:GetChecked() and speedCheck.anchorY < editor.biome.anchorY,
    "custom rules still allow changing the badge without covering the biome control")
click(editor.resetRule)
checkRecommended("Running and swimming", restrictedHeading)
assert(slider:IsShown() and slider.value == 5 and not editor.biome:IsShown())
slider:SetValue(4)
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].movementDelay == 5 and TrinkDB.items[2].movementDelay == 8,
    "discard must leave both saved delays alone")
assert(not TrinkDB.hiddenSpeedItems[260308], "discard leaves the saved badge visible")

bags = { [0] = { 11122, 274648, 260308 } }
load({ items = {
    { id = 11122, environment = "mounted", unequipOnTarget = false },
    { id = 274648, environment = "desert", enabled = false, unequipOnTarget = false },
    { id = 7080, environment = "mounted" },
} }, 101, 102)
assert(TrinkDB.ridingTargetDefaultsApplied and TrinkDB.items[1].unequipOnTarget
    and TrinkDB.items[2].unequipOnTarget and not TrinkDB.items[2].enabled
    and not TrinkDB.items[3].unequipOnTarget, "upgrade only Carrot and Rose, including disabled rules")
TrinkDB.items[1].unequipOnTarget, TrinkDB.items[2].unequipOnTarget = false, false
load(TrinkDB, 101, 102)
assert(TrinkDB.items[1].unequipOnTarget == false and TrinkDB.items[2].unequipOnTarget == false
    and not TrinkDB.items[2].enabled, "the upgrade must run only once per character")
load({ items = { { id = 11122, environment = "mounted" },
    { id = 274648, environment = "mounted" }, { id = 260308, environment = "movement" } } }, 101, 102)
open()
click(panel.rows[1].rule)
local targetCheck = editor.unequipOnTarget
checkRecommended("Mounted", restrictedHeading)
do
    local carrot = checkRuleMenu("While mounted") -- Riding rules have no Combat choices.
    checkRecommended("Mounted", restrictedHeading)
    assert(not Trink:OptionsDirty(), "opening the rule list must leave the recommendation locked")
    combat = true
    carrot["In a specific biome"]()
    combat = false
    checkRecommended("Mounted", restrictedHeading)
    click(editor.done)
    carrot["In a specific biome"]()
    assert(not Trink:OptionsDirty(), "combat and a closed editor invalidate pending rule changes")
    click(panel.rows[3].rule)
    carrot["In a specific biome"]()
    assert(slider:IsShown() and not Trink:OptionsDirty(), "a stale menu cannot edit another trinket")
    click(editor.done)
    click(panel.rows[1].rule)
    menu(editor.kind)["In a specific biome"]()
    checkCustom()
    assert(editor.biome:IsShown() and editor.kind.text == "Biome" and Trink:OptionsDirty(),
        "selecting a different rule type applies it immediately")
    click(editor.resetRule)
    checkRecommended("Mounted", restrictedHeading)
end
assert(speedCheck:IsShown() and speedCheck:GetChecked() and speedCheck.anchorY < targetCheck.anchorY - targetCheck.height,
    "the speed checkbox starts on below the targeting option for Carrot")
speedCheck:SetChecked(false)
click(speedCheck)
assert(Trink.db.hiddenSpeedItems[11122] and not Trink.db.hiddenSpeedItems[274648])
speedCheck:SetChecked(true)
click(speedCheck)
assert(targetCheck:IsShown() and targetCheck:GetChecked() and not slider:IsShown()
    and targetCheck.anchorX > editor.kind.anchorX + editor.kind.width
    and not editor.conditionLabel:IsShown() and not Trink:OptionsDirty())
targetCheck.scripts.OnEnter(targetCheck)
local mountedHelp = " | Restores your usual trinkets and riding gear when you target an enemy."
assert(GameTooltip.text == "Unequip when targeting enemy" and GameTooltip.lines == mountedHelp)
targetCheck.scripts.OnLeave(targetCheck)
editor.placeRows[1].scripts.OnEnter(editor.placeRows[1])
assert(GameTooltip.lines == " | Equips while mounted." .. mountedHelp, "show the main rule and targeting option")
editor.placeRows[1].scripts.OnLeave(editor.placeRows[1])
targetCheck:SetChecked(false)
click(targetCheck)
assert(Trink.db.items[1].unequipOnTarget == false and TrinkDB.items[1].unequipOnTarget
    and panel.saveButton.enabled and Trink:OptionsDirty())
click(editor.done)
click(panel.rows[2].rule)
checkCustom()
assert(editor.kind.text == "Mounted", "preserve a Rose deliberately set to Mounted everywhere")
assert(targetCheck:IsShown() and targetCheck:GetChecked(), "both riding trinkets start enabled independently")
click(editor.done)
click(panel.rows[3].rule)
assert(not targetCheck:IsShown() and slider:IsShown(), "Mounted option must not overlap another rule")
click(editor.done)
Trink:FinishOptions(true)
load(TrinkDB, 101, 102)
open()
click(panel.rows[1].rule)
assert(not targetCheck:GetChecked() and not Trink:OptionsDirty(), "Carrot opt-out survives reload")
targetCheck:SetChecked(true)
click(targetCheck)
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].unequipOnTarget == false, "discard restores the saved Mounted opt-out")

-- Recognised items loaded from bags receive protected recommendations. Places
-- and per-trinket controls remain editable without enabling custom rules.
bags = { [0] = { 274648, 11122, banana, 19812, 19141, 7080 } }
load(nil, 101, 102)
open()
click(button)
checkSummary(1, "Mounted in a desert")
checkSummary(2, "While mounted")
checkSummary(6, "Configure rule...")
checkHint(panel.rows[6].rule, "Click to configure this rule.")
checkHint(panel.rows[1].rule, "Equips while mounted in desert areas.")
local function addZone(name, exclude, expectedAction)
    click(editor.tabs.zone)
    editor.extraPlace:SetText(name)
    editor.extraNegative:SetChecked(exclude)
    click(editor.add)
    local added = editor.placeRows[#editor.configured]
    assert(added.place.text == name)
    checkAction(added, expectedAction)
    checkRemove(added, false)
    checkRemove(editor.placeRows[1], true)
end
click(panel.rows[1].rule)
checkRecommended("Mounted in a desert", restrictedHeading)
assert(speedCheck:IsShown() and speedCheck:GetChecked() and speedCheck.anchorY < targetCheck.anchorY,
    "the recommended Desert Rose rule also has its own speed option")
editor.extraHeadingHit.scripts.OnEnter(editor.extraHeadingHit)
assert(GameTooltip:GetOwner() == editor.extraHeadingHit and GameTooltip.text == restrictedHeading
    and GameTooltip.lines:find("Leave empty", 1, true) and GameTooltip.lines:find("Add locations", 1, true))
editor.extraHeadingHit.scripts.OnLeave(editor.extraHeadingHit)
assert(not GameTooltip.shown)
checkHint(editor.extraNegative, "Prevent this trinket from equipping in the selected location.")
checkHint(editor.extraHere, "Select your current location.")
assert(editor.title.text == "item 274648 — Equip rules" and editor.ruleLabel.text == "Equip when")
assert(editor.configuredHeading.text == "Active rules" and editor.categoryHeading.text == "Type"
    and editor.placeHeading.text == "Location / Activity" and editor.actionHeading.text == "Action")
assert(editor.categoryHeading.anchorX < editor.placeHeading.anchorX
    and editor.placeHeading.anchorX < editor.actionHeading.anchorX)
assert(editor.placeRows[1].category.text == "Mounted" and editor.placeRows[1].place.text == "Desert areas")
assert(editor.extraPick.anchorX + editor.extraPick.width <= editor.extraNegative.anchorX
    and editor.extraNegative.anchorX + editor.extraNegative.width + editor.extraNegativeLabel:GetStringWidth()
        <= editor.add.anchorX and editor.add.anchorX + editor.add.width <= editor.width,
    "the Exclude control should fit between the place picker and Add")
assert(targetCheck:IsShown() and targetCheck:GetChecked() and not slider:IsShown())
checkTabs(false)
assert(editor.extraCategoryValue == "zone")
editor.extraPlace:SetText("Elwynn Forest")
click(editor.add)
assert(#editor.configured == 1 and editor.feedback.text:find("desert area"), "reject impossible Rose limits")
click(editor.tabs.dungeon)
click(editor.extraPick)
assert(editor.extraPlace.text == "Uldaman")
click(editor.extraPick)
click(editor.extraPick)
assert(editor.extraPlace.text == "Zul'Farrak")
assert(not editor.tabs.raid:IsEnabled() and #editor.placeOptions.raid == 0,
    "no live Forever raid is a desert location")
local oldZone, oldSubzone, oldInstance, oldType, oldID = zone, subzone, instanceName, instanceType, instanceID
editor.extraNegative:SetChecked(true)
zone, subzone, instanceName, instanceType, instanceID = "Onyxia's Lair", "", "Onyxia's Lair", "raid", 249
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.extraPlace.text == "Zul'Farrak"
    and editor.extraNegative:GetChecked() and editor.feedback.text:find("desert area"),
    "Here in a raid must retain the pending desert dungeon")
zone, subzone, instanceName, instanceType, instanceID = "Warsong Gulch", "", "Warsong Gulch", "pvp", 489
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.extraPlace.text == "Zul'Farrak"
    and editor.extraNegative:GetChecked() and editor.feedback.text:find("desert area"),
    "Here must not switch to a hidden tab or overwrite a valid pending choice")
zone, subzone, instanceName, instanceType, instanceID = "Elwynn Forest", "", "", "none", nil
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.feedback.text:find("desert area"))
zone, subzone, instanceName, instanceType, instanceID = "Tanaris", "", "", "none", nil
click(editor.extraHere)
assert(editor.extraCategoryValue == "zone" and editor.tabs.zone.selected:IsShown()
    and editor.extraPlace.text == "Tanaris" and editor.extraNegative:GetChecked()
    and not editor.pendingInstanceID and #editor.configured == 1,
    "Here switches from Dungeon to the current zone without adding a rule")
zone, subzone, instanceName, instanceType, instanceID = oldZone, oldSubzone, oldInstance, oldType, oldID
click(editor.tabs.zone)
editor.extraPlace:SetText("Elw")
editor.extraPlace.scripts.OnTextChanged(editor.extraPlace, true)
assert(not editor.zoneSuggestions:IsShown(), "hide non-desert location suggestions")
editor.extraPlace:SetText("Tan")
editor.extraPlace.scripts.OnTextChanged(editor.extraPlace, true)
assert(editor.zoneSuggestions:IsShown() and editor.zoneSuggestionRows[1].name == "Tanaris")
addZone("Tanaris", true, "Exclude")
checkSummary(1, "Mounted in a desert", "Excludes Tanaris")
addZone("Silithus", false, "Limit to")
checkSummary(1, "Mounted in a desert", "Only in Silithus · Excludes 1 zone")
assert(Trink.db.items[1].unequipOnTarget and Trink.db.items[2].unequipOnTarget,
    "bulk loading defaults both riding trinkets to on")
click(editor.done)
click(panel.rows[2].rule)
checkRecommended("Mounted", restrictedHeading)
checkTabs(true)
assert(editor.tabs.battleground:IsEnabled(), "Carrot still has the full location picker")
addZone("Elwynn Forest", false, "Limit to")
checkSummary(2, "While mounted", "Only in Elwynn Forest")
click(editor.placeRows[2].remove)
assert(#Trink.db.items[2].extraPlaces == 0 and Trink.db.items[2].environment == "mounted")
checkSummary(2, "While mounted")
click(editor.done)
for index, spec in ipairs({
    { "Forest & Grassland", "Also use in" },
    { "Argent Dawn areas", "Also use in" },
    { "Removable debuff", restrictedHeading },
}) do
    click(panel.rows[index + 2].rule)
    checkRecommended(spec[1], spec[2])
    checkTabs(true)
    assert(not targetCheck:IsShown() and not slider:IsShown())
    assert(not speedCheck:IsShown(), "unrelated trinkets do not offer speed settings")
    if spec[1] == "Removable debuff" then
        checkRuleMenu(nil, { "Targeting a creature type", "When a debuff can be removed" })
        checkRecommended(spec[1], spec[2])
    end
    if spec[2] == "Also use in" then addZone("Tanaris", false, "Equip") end
    click(editor.done)
end
checkSummary(3, "Forest & Grassland", "Also in Tanaris")
click(panel.rows[6].rule)
checkRulePicker()
assert(not editor.resetRule:IsShown())
click(editor.kind)
assert(editor.biome:IsShown() and not editor.resetRule:IsShown(), "unknown items keep the full editor")
checkTabs(true)
checkRemove(editor.placeRows[1], false)
click(editor.done)
Trink:FinishOptions(true)

local function reopenRose()
    load(TrinkDB, 101, 102)
    open()
    click(panel.rows[1].rule)
    local rose = Trink.db.items[1]
    assert(rose.mountedOnly and rose.unequipOnTarget and targetCheck:GetChecked()
        and rose.extraPlaces[1].name == "Tanaris" and rose.extraPlaces[1].negative
        and rose.extraPlaces[2].name == "Silithus" and not rose.extraPlaces[2].negative)
    assert(not Trink:OptionsDirty())
end
reopenRose()
checkSummary(1, "Mounted in a desert", "Only in Silithus · Excludes 1 zone")
checkSummary(3, "Forest & Grassland", "Also in Tanaris")
checkRecommended("Mounted in a desert", restrictedHeading)
menu(editor.kind)["In a specific biome"]()
checkCustom()
checkSummary(1, "Mounted in a desert", "Only in Silithus · Excludes 1 zone")
assert(editor.biome:IsShown() and editor.biome.text == "Desert" and Trink.db.items[1].environment == "desert",
    "choosing Biome on the recommended Rose reveals the current biome")
assert(speedCheck:IsShown() and speedCheck.anchorY == targetCheck.anchorY
    and speedCheck.anchorX < targetCheck.anchorX and speedCheck.anchorY < editor.biome.anchorY,
    "custom Rose speed and enemy targeting controls fit side by side below the biome")
click(editor.biome)
local customBiome = Trink.db.items[1].environment
assert(customBiome ~= "desert" and Trink:OptionsDirty())
click(editor.done)
Trink:FinishOptions(true)
reopenRose()
checkCustom()
click(editor.resetRule)
checkRecommended("Mounted in a desert", restrictedHeading)
assert(Trink.db.items[1].environment == "desert" and Trink:OptionsDirty())
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].environment == customBiome, "discard cancels the reset")
reopenRose()
click(editor.resetRule)
click(editor.done)
Trink:FinishOptions(true)
reopenRose()
checkRecommended("Mounted in a desert", restrictedHeading)
click(editor.done)
Trink:FinishOptions(false)

load({ luffaCleanseMigrated = true, items = {
    { id = 19141, environment = "water" },
    { id = 19812, environment = "places", extraPlaces = { { category = "raid", name = "Naxxramas" } } },
    { id = 274648, environment = "desert", mountedOnly = true,
        extraPlaces = { { category = "zone", name = "Elwynn Forest" } } },
    { id = 7080, environment = "instance", instanceName = "Naxxramas" },
} })
open()
click(panel.rows[1].rule)
checkCustom()
assert(editor.kind.text == "Water" and editor.placeRows[1].remove:IsShown())
click(editor.done)
click(panel.rows[2].rule)
checkCustom()
assert(editor.extraHeading.text == "Use in")
checkAction(editor.placeRows[1], "Equip")
assert(editor.kind.text == "Specific places" and editor.placeRows[1].place.text == "Naxxramas"
    and editor.placeRows[1].remove:IsShown() and not Trink:OptionsDirty())
click(editor.tabs.raid)
editor.extraPlace:SetText("Hyj")
editor.extraPlace.scripts.OnTextChanged(editor.extraPlace, true)
assert(editor.zoneSuggestions:IsShown() and editor.zoneSuggestionRows[1].name == "Hyjal Summit")
editor.extraPlace:SetText("Naxx")
editor.extraPlace.scripts.OnTextChanged(editor.extraPlace, true)
assert(not editor.zoneSuggestions:IsShown() and editor.placeRows[1].place.text == "Naxxramas"
    and not Trink:OptionsDirty(), "saved legacy raids stay editable without returning to autocomplete")
click(editor.done)
click(panel.rows[4].rule)
assert(editor.pick.text == "Naxxramas" and editor.placeRows[1].category.text == "Raid"
    and editor.placeRows[1].place.text == "Naxxramas" and not Trink:OptionsDirty(),
    "a saved instance name without a category or ID must retain its Raid label")
click(editor.done)
click(panel.rows[3].rule)
checkCustom()
assert(editor.extraHeading.text == "Also use in" and editor.placeRows[2].place.text == "Elwynn Forest"
    and not Trink:OptionsDirty(), "a legacy Rose with extra places must keep its additive rule")
checkAction(editor.placeRows[2], "Equip")
-- Cycle a custom Rose back to Desert without resetting the recommendation.
for _ = 1, #Trink.BIOMES do click(editor.biome) end
assert(Trink.db.items[3].environment ~= "desert" and editor.feedback.text:find("Remove Elwynn Forest")
    and editor.placeRows[2].place.text == "Elwynn Forest",
    "an incompatible custom place must not silently become an impossible restriction")
checkAction(editor.placeRows[2], "Equip")
click(editor.resetRule)
checkRecommended("Mounted in a desert", restrictedHeading)
assert(#Trink.db.items[3].extraPlaces == 0 and editor.feedback.text:find("non%-desert")
    and #TrinkDB.items[3].extraPlaces == 1, "reset must not turn an old extra into an impossible limit")
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[3].extraPlaces[1].name == "Elwynn Forest", "discard keeps the original custom place")

-- Multiple places roll up by type without hiding the names from the tooltip.
load({ items = {
    { id = 19812, environment = "argentdawn", extraPlaces = {
        { category = "raid", name = "Naxxramas" }, { category = "raid", name = "Zul'Gurub" },
        { category = "dungeon", name = "Dire Maul" } } },
    { id = banana, environment = "forest", extraPlaces = {
        { category = "zone", name = "Elwynn Forest", negative = true },
        { category = "zone", name = "Duskwood", negative = true } } },
} }, 101, 102)
open()
checkSummary(1, "Argent Dawn areas", "Also in 2 raids, 1 dungeon")
checkSummary(2, "Forest & Grassland", "Excludes 2 zones")
do
    local cell = panel.rows[1].rule
    cell.scripts.OnEnter(cell)
    for _, name in ipairs({ "Naxxramas", "Zul'Gurub", "Dire Maul" }) do
        assert(GameTooltip.lines:find(name, 1, true))
    end
    cell.scripts.OnLeave(cell)
    assert(not GameTooltip.shown and not Trink:OptionsDirty())
end
Trink:FinishOptions(false)

-- Cleansed Vilebranch Icon has the same suggested biome as Golden Banana.
local icon = 270276
bags = { [0] = { icon } }
load({ items = { { id = icon, environment = "forest", slot = 14, extraPlaces = {
    { category = "raid", name = "Naxxramas", instanceID = 533 },
    { category = "zone", name = "Elwynn Forest", negative = true },
} } } }, 101, 102)
open()
click(panel.rows[1].rule)
checkRecommended("Forest & Grassland", "Also use in")
checkTabs(true)
assert(not targetCheck:IsShown() and not slider:IsShown() and not Trink:OptionsDirty())
assert(editor.placeRows[2].place.text == "Naxxramas" and editor.placeRows[3].place.text == "Elwynn Forest")
checkAction(editor.placeRows[2], "Equip")
checkAction(editor.placeRows[3], "Exclude")
assert(Trink:PlanRules({ instanceType = "raid" }, "Naxxramas", 533)[14].id == icon
    and not next(Trink:PlanRules({ forest = true, instanceType = "none", zoneName = "Elwynn Forest" }, "")),
    "recognising an existing Icon must preserve additional raids and exclusions")
click(editor.done)
Trink:FinishOptions(false)

load(nil, 101, 102)
open()
assert(Trink:AddItem(icon) and Trink.db.items[1].environment == "forest")
click(panel.rows[1].rule)
checkRecommended("Forest & Grassland", "Also use in")
menu(editor.kind)["In a specific biome"]()
checkCustom()
assert(editor.biome:IsShown() and editor.biome.text == "Forest & Grassland")
click(editor.biome)
local iconBiome = Trink.db.items[1].environment
assert(iconBiome ~= "forest")
click(editor.done)
Trink:FinishOptions(true)
load(TrinkDB, 101, 102)
open()
click(panel.rows[1].rule)
checkCustom()
assert(editor.biome:IsShown() and Trink.db.items[1].environment == iconBiome)
click(editor.resetRule)
checkRecommended("Forest & Grassland", "Also use in")
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].environment == iconBiome, "discard keeps the Icon's saved custom biome")

-- Target recommendations use the normal editor and can be customised on any
-- non-riding trinket. Test the menu a player sees as well as the fallback cycle.
do
    bags = { [0] = { 273840, 275347, 10455, 7080, 11122, 274648 } }
    load(nil, 101, 102)
    open()
    click(button)
    for index, key in ipairs({ "murloc", "undead", "troll" }) do
        local caption = Trink.TARGET_SUMMARIES[key]
        checkSummary(index, caption)
        click(panel.rows[index].rule)
        checkRecommended(caption, restrictedHeading)
        assert(editor.placeHeading.text == "Target / Location"
            and editor.placeRows[1].category.text == "Target"
            and editor.placeRows[1].place.text == Trink.TARGET_LABELS[key]
            and not targetCheck:IsShown() and not slider:IsShown())
        checkHint(editor.placeRows[1], caption)
        assert(GameTooltip.text == "Target" and GameTooltip.allLinesWhite)
        click(editor.done)
    end
    click(panel.rows[4].rule)
    menu(editor.kind)["Targeting a creature type"]()
    local types = menu(editor.biome)
    for _, option in ipairs(Trink.TARGET_TYPES) do assert(types[option.label]) end
    types.Beast()
    checkSummary(4, Trink.TARGET_SUMMARIES.beast)
    assert(editor.biome.text == "Beast" and not editor.resetRule:IsShown())
    click(editor.done)
    for index = 5, 6 do
        click(panel.rows[index].rule)
        assert(not menu(editor.kind)["Targeting a creature type"], "riding rules already have an enemy target option")
        click(editor.done)
    end
    Trink:FinishOptions(true)
    load(TrinkDB, 101, 102)
    open()
    checkSummary(4, Trink.TARGET_SUMMARIES.beast)
    Trink:FinishOptions(false)

    -- An existing Essence setup stays intact. An explicit reset turns its
    -- selected raid and dungeon into limits without enabling or unbanking it.
    load({ items = { { id = 10455, enabled = false, slot = 13, autoStoreInBank = false,
        environment = "places", extraPlaces = {
            { category = "raid", name = "Zul'Gurub", instanceID = 309 },
            { category = "dungeon", name = "Zul'Farrak" },
        } } } }, 101, 102)
    open()
    click(panel.overrideTabs.disabled)
    checkSummary(1, "1 raid, 1 dungeon")
    click(panel.rows[1].rule)
    checkCustom()
    assert(editor.kind.text == "Specific places" and not Trink:OptionsDirty())
    click(editor.resetRule)
    checkRecommended(Trink.TARGET_SUMMARIES.troll, restrictedHeading)
    checkSummary(1, Trink.TARGET_SUMMARIES.troll, "Only in 1 raid, 1 dungeon")
    checkAction(editor.placeRows[2], "Limit to")
    checkAction(editor.placeRows[3], "Limit to")
    menu(editor.kind)["Targeting a creature type"]()
    checkCustom()
    assert(editor.biome.text == "Troll" and editor.conditionLabel.text == "Creature type")
    click(editor.resetRule)
    click(editor.done)
    click(panel.overrideTabs.enabled)
    Trink:FinishOptions(true)
    load(TrinkDB, 101, 102)
    local saved = TrinkDB.items[1]
    assert(saved.environment == "troll" and not saved.enabled and not saved.autoStoreInBank
        and not saved.recoverOnBankOpen and saved.slot == 13
        and saved.extraPlaces[1].instanceID == 309 and saved.extraPlaces[2].name == "Zul'Farrak")
end

-- A new item needs only a required biome to inherit the matching tabs and limits.
-- Snowy locations have a battleground but no matching raids or dungeons.
Trink.REQUIRED_BIOMES[7080] = "snowy"
bags = { [0] = { 7080 } }
load(nil, 101, 102)
open()
click(button)
click(panel.rows[1].rule)
checkRecommended("Snowy", restrictedHeading)
assert(editor.tabs.zone.selected:IsShown() and not editor.tabs.dungeon:IsShown()
    and not editor.tabs.raid:IsShown() and editor.tabs.battleground:IsShown()
    and editor.tabs.zone.width == 232 and editor.tabs.battleground.anchorX == 248)
zone, subzone, instanceName, instanceType, instanceID = "Winterspring", "", "Unsupported", "arena", 123
click(editor.extraHere)
assert(editor.extraPlace.text == "" and editor.feedback.text:find("No supported location"),
    "unsupported instances should not be treated as outdoor zones")
zone, instanceName, instanceType, instanceID = "Alterac Valley", "Alterac Valley", "pvp", 30
click(editor.extraHere)
assert(editor.tabs.battleground.selected:IsShown() and editor.pendingInstanceID == 30
    and editor.extraPlace.text == "Alterac Valley" and #editor.configured == 1)
click(editor.add)
checkAction(editor.placeRows[2], "Limit to")
local snowBG = { snowy = true, instanceType = "pvp", zoneName = "Alterac Valley" }
assert(Trink:HasBattlegroundRule(snowBG, "Alterac Valley", 30)
    and Trink:PlanRules(snowBG, "Alterac Valley", 30, true)[14].id == 7080)
snowBG.snowy = false
assert(not Trink:HasBattlegroundRule(snowBG, "Alterac Valley", 30)
    and not next(Trink:PlanRules(snowBG, "Alterac Valley", 30, false)),
    "a matching location must never override a required biome")
assert(not next(Trink:PlanRules({ snowy = true, zoneName = "Winterspring", instanceType = "none" }, "", nil, false)),
    "positive restrictions must narrow the required biome")
menu(editor.kind)["In a specific biome"]()
assert(not editor.tabs.raid:IsShown() and editor.extraHeading.text == restrictedHeading,
    "unlocking alone should not change which locations apply")
click(editor.done)
Trink:FinishOptions(false)
Trink.REQUIRED_BIOMES[7080] = nil
zone, subzone, instanceName, instanceType, instanceID = oldZone, oldSubzone, oldInstance, oldType, oldID

-- Both opening and hiding the character sheet must be avoided with hidden values.
bags = {}
load(nil, 101, 102)
open()
local toggles = 0
ToggleAllBags = function() toggles = toggles + 1 end
ToggleCharacter = function() error("unsafe ToggleCharacter") end
HideUIPanel = function() error("unsafe HideUIPanel") end
CharacterFrame:Hide()
taxi = true
preview[13].scripts.OnEnter(preview[13])
assert(GameTooltip.lines:find("bags only"))
preview[13].scripts.OnLeave(preview[13])
left(13)
assert(toggles == 1 and not CharacterFrame:IsShown() and panel.message.text:find("Bags only"))
CharacterFrame:Show()
left(14)
assert(toggles == 2 and CharacterFrame:IsShown())
Trink:SetDefault(13, 103)
Trink:FinishOptions(true)
assert(not panel:IsShown() and TrinkDB.defaults[13] == 103 and CharacterFrame:IsShown())
open()
taxi = secret; left(13)
taxi = false
UnitHealth = function() return secret end; left(13); UnitHealth = oldHealth
UnitPowerMax = function() return secret end; left(14); UnitPowerMax = oldPower
PlayerFrameHealthBar = { currValue = secret }; left(13)
PlayerFrameHealthBar = { GetMinMaxValues = function() return 0, secret end }; left(14)
assert(toggles == 7 and CharacterFrame:IsShown())
PlayerFrameHealthBar, ToggleCharacter, HideUIPanel, ToggleAllBags = oldBar, oldToggle, oldHide, oldToggleBags
issecretvalue = oldSecret
left(13)
assert(not CharacterFrame:IsShown(), "normal toggle should resume after landing")
left(14)
assert(CharacterFrame:IsShown())
left(14)
Trink:FinishOptions(false)
C_Container, C_Item.GetItemInfoInstant, GetCursorInfo = originalBags, originalInfo, originalCursor
