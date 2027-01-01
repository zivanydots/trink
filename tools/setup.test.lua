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
local function openWithBoundBags()
    local previous = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function() return { isBound = true } end
    open()
    C_Container.GetContainerItemInfo = previous
end
local scroll = panel.trinketsTitle.parent.parent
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
local hint, dropTarget = nil, panel.listDropTarget
for _, widget in ipairs(widgets) do
    assert(widget.text ~= "Load all trinkets from bags", "discovery replaces the setup button")
    if widget.text == "Drag and drop an item to add it manually." then hint = widget end
end
local function checkSetupPrompt()
    assert(hint:IsShown() and hint.text == "Drag and drop an item to add it manually."
        and hint.point == "CENTER" and hint.relative == dropTarget.allPoints, "centre the empty list hint")
end
checkSetupPrompt()
do
    local targets = {}
    for _, widget in ipairs(widgets) do
        if widget.parent == panel and widget.scripts.OnReceiveDrag then
            for slot = 13, 14 do
                if widget.allPoints == preview[slot] then targets[slot] = widget end
            end
        end
    end
    local function checkDefaults(shown)
        assert(panel.defaultHeading:IsShown() == shown and panel.defaultHeadingHit:IsShown() == shown)
        for slot = 13, 14 do
            assert(preview[slot]:IsShown() == shown and targets[slot]:IsShown() == shown,
                "only Active Trinkets should show default previews and their drop targets")
        end
    end
    checkDefaults(true)
    local activeHeight = panel.listViewportHeight
    click(panel.overrideTabs.disabled)
    checkDefaults(false)
    assert(panel.listViewportHeight > activeHeight + panel.defaultHeight,
        "Disabled should reclaim the full default section for the list")
    assert(hint:IsShown() and hint.text == "No disabled items.", "no manual drop hint on Disabled")
    click(panel.overrideTabs.enabled)
    checkDefaults(true)
    assert(panel.listViewportHeight == activeHeight)
end
checkSetupPrompt()
assert(preview[13].itemID == 101 and preview[14].itemID == 102 and not panel.saveButton.enabled)
clearDefault(preview[13])
Trink:FinishOptions(true)
load(TrinkDB, 103, 104)
open()
assert(not Trink.db.defaults[13] and Trink.db.defaults[14] == 102, "saved clear must survive reload")
checkSetupPrompt()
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
Trink:TogglePanel()
inventory[13] = 200
open()
assert(not next(Trink.db.defaults) and hint:IsShown(),
    "closing an empty first visit must end setup")
load({ enabled = true, defaults = {}, items = {} }, 101, 102)
open()
assert(not next(Trink.db.defaults), "leave an existing empty profile alone")
load(nil, 101, 101)
open()
assert(Trink.db.defaults[13] == 101 and not Trink.db.defaults[14], "avoid duplicate defaults")

-- Dragging a BoE records the physical copy, without binding it. The link
-- under its name or beside its default slot starts a separate player action.
do
    local probe, slot, calls, bound, dragging = 7521, nil, 0, {}, false
    local oldBind, oldRestrictions, oldGetGUID = Trink.BindOnce, Trink.TravelItemRestrictions, C_Item.GetItemGUID
    local oldLocation, oldCursor, oldInfo, oldLink = ItemLocation, C_Cursor,
        C_Container.GetContainerItemInfo, C_Container.GetContainerItemLink
    local oldContainer = ContainerFrameCombinedBags
    local container = CreateFrame("Frame", nil, UIParent)
    local buttons = {}
    for i = 1, 2 do
        local button = CreateFrame("Button", nil, container)
        button.GetBankTabID = false
        function button:GetBagID() return 0 end
        function button:GetID() return i end
        buttons[i] = button
    end
    function container:IsVisible() return true end
    function container:EnumerateValidItems() return ipairs(buttons) end
    ContainerFrameCombinedBags = container
    local function checkCopyBadge()
        Trink:RefreshItemBadges()
        advance(.1)
        assert(buttons[2].trinkItemBadge and buttons[2].trinkItemBadge:IsShown()
            and not (buttons[1].trinkItemBadge and buttons[1].trinkItemBadge:IsShown()),
            "badge only the manually chosen copy")
    end
    local link = "item:" .. probe .. ":0"
    bags = { [0] = { probe, probe } }
    C_Container.GetContainerItemInfo = function(_, i)
        assert(not dragging, "return the cursor item to its bag before resolving the copy")
        return { isBound = bound[i] == true }
    end
    C_Container.GetContainerItemLink = function() return link end
    Trink.TravelItemRestrictions = function() return 2 end
    ItemLocation = { CreateFromBagAndSlot = function(_, _, i) return { guid = "copy" .. i } end }
    C_Cursor = { GetCursorItem = function() return ItemLocation:CreateFromBagAndSlot(0, 2) end }
    C_Item.GetItemGUID = function(location) return location.guid end
    function Trink:BindOnce(item, requestedSlot)
        assert(item.id == probe and item.guid == "copy2" and item.bag == 0 and item.bagSlot == 2)
        calls, slot = calls + 1, requestedSlot
        return true
    end
    local function drop(target)
        local cursor, clear = GetCursorInfo, ClearCursor
        dragging = true
        GetCursorInfo = function() return "item", probe, link end
        ClearCursor = function()
            assert(dragging, "return the drop to its bag only once")
            dragging = false
        end
        target.scripts.OnReceiveDrag(target)
        GetCursorInfo, ClearCursor = cursor, clear
        assert(not dragging)
    end
    load(nil, 101, 102)
    open()
    assert(#Trink.db.items == 0, "leave both tradeable copies available to sell")
    drop(dropTarget)
    local row = panel.rows[1]
    assert(calls == 0 and row.bindButton:IsShown() and row.item.alpha == 1 and row.rule:IsEnabled())
    assert(Trink.db.bindingTrinkets[probe].guid == "copy2" and not TrinkDB.bindingTrinkets[probe])
    checkCopyBadge()
    row.bindButton.scripts.OnEnter(row.bindButton)
    assert(GameTooltip.text == "Equip once to bind" and GameTooltip.lines:find("Confirm the bind", 1, true))
    click(row.bindButton)
    assert(calls == 1 and not slot and not GameTooltip:IsShown(), "Auto delegates safe slot choice")
    click(row.rule)
    assert(panel.ruleEditor:IsShown() and panel.ruleEditor.itemID == probe)
    click(panel.ruleEditor.done)
    row.enabled:SetChecked(false)
    click(row.enabled)
    click(panel.overrideTabs.disabled)
    assert(not row.bindButton:IsShown() and not row.autoBank:IsEnabled() and not row.bankStore:IsShown())
    row.enabled:SetChecked(true)
    click(row.enabled)
    click(panel.overrideTabs.enabled)
    assert(row.bindButton:IsShown(), "a carried BoE can be re-enabled before binding")
    drop(preview[13])
    assert(calls == 1 and preview[13].bindButton:IsShown() and preview[13].available and not row.bindButton:IsShown())
    click(preview[13].bindButton)
    assert(calls == 2 and slot == 13, "a default uses the chosen slot")
    assert(Trink:AddItem(probe) and Trink:SetDefault(13, probe)
        and Trink.db.bindingTrinkets[probe].guid == "copy2" and calls == 2,
        "dragging between defaults and the list preserves the chosen copy without equipping")
    assert(Trink:SaveOptions() and TrinkDB.bindingTrinkets[probe].guid == "copy2")
    bound[1] = true
    Trink:RefreshPanel()
    checkCopyBadge()
    assert(preview[13].bindButton:IsShown(), "binding the other copy leaves the chosen item unbound")
    bound[2] = true
    Trink:DiscoverTrinkets()
    checkCopyBadge()
    assert(TrinkDB.trinketCopies[probe] == "copy2" and not TrinkDB.bindingTrinkets[probe])
    Trink:RefreshPanel()
    assert(not preview[13].bindButton:IsShown() and preview[13].available, "confirmation removes the link")
    Trink.BindOnce, Trink.TravelItemRestrictions, C_Item.GetItemGUID = oldBind, oldRestrictions, oldGetGUID
    ItemLocation, C_Cursor = oldLocation, oldCursor
    C_Container.GetContainerItemInfo, C_Container.GetContainerItemLink = oldInfo, oldLink
    ContainerFrameCombinedBags = oldContainer
    bags = {}
end

-- Bag drops onto a filled default should move the old item to the end of Active.
do
    local cursor = GetCursorInfo
    GetCursorInfo = originalCursor
    local function drop(slot, id)
        cursorKind, cursorID = "item", id
        preview[slot].scripts.OnReceiveDrag(preview[slot])
        assert(not cursorKind and Trink.db.defaults[slot] == id)
    end
    local banana = 270226
    bags = { [0] = { 511, 512, 513, 514 } }
    load({ defaults = { [13] = banana, [14] = 102 }, items = {
        { id = 511, enabled = true }, { id = 512, enabled = true },
        { id = 513, enabled = false, autoStoreInBank = false },
    } }, banana, 102)
    open()
    drop(13, 514)
    local rows = Trink.db.items
    assert(#rows == 4 and rows[4].id == banana and rows[4].enabled and rows[4].environment == "forest"
        and panel.rows[3].index == 4 and TrinkDB.defaults[13] == banana and #TrinkDB.items == 3,
        "an unlisted replacement should stage the former default with its suggested rule")
    assert(Trink:FinishOptions(false))
    open()
    assert(Trink.db.defaults[13] == banana and #Trink.db.items == 3, "discard both parts of the swap")
    drop(14, 511)
    assert(Trink:SaveOptions())
    rows = TrinkDB.items
    assert(TrinkDB.defaults[14] == 511 and #rows == 3 and rows[1].id == 512 and rows[2].id == 513
        and not rows[2].enabled and not rows[2].autoStoreInBank and rows[3].id == 102
        and rows[3].enabled and rows[3].environment == "off",
        "promoting a listed item preserves the other rows and appends the old default as Manual")
    drop(13, 511)
    assert(Trink.db.defaults[14] == banana and #Trink.db.items == 3, "swapping defaults adds no list row")
    clearDefault(preview[13])
    assert(not Trink.db.defaults[13] and #Trink.db.items == 3, "Clear slot adds no list row")
    drop(13, 512)
    assert(#Trink.db.items == 2 and Trink.db.items[1].id == 513 and Trink.db.items[2].id == 102,
        "filling an empty slot removes only the promoted row")

    local full = {}
    for i = 1, 30 do full[i] = { id = 8200 + i, enabled = true } end
    load({ defaults = { [13] = banana }, items = full }, banana, nil)
    open()
    drop(13, 514)
    assert(#Trink.db.items == 31 and Trink.db.items[31].id == banana,
        "a list with thirty items can still accept a displaced default")
    assert(Trink:FinishOptions(false))
    open()
    drop(13, 8201)
    assert(scroll:GetVerticalScroll() == 30 * 42 - panel.listViewportHeight
        and #Trink.db.items == 30 and Trink.db.items[1].id == 8202 and Trink.db.items[30].id == banana
        and Trink.db.items[30].enabled, "a listed replacement frees the space needed for the old default")

    -- A custom rule is dormant while defaulted. Editing its cooldown mode
    -- from the default menu must take precedence when it returns to Active.
    load({ items = {
        { id = 511, enabled = false, environment = "zone", zoneName = "Westfall", customRule = true,
          slotMode = "fixed", slot = 13, swapOnCooldown = true, autoStoreInBank = false,
          extraPlaces = { { category = "zone", name = "Duskwood" } } },
    }, cooldownReplacements = { [511] = 512 } }, 101, 102)
    open()
    drop(14, 511)
    assert(Trink.db.defaultCooldowns[511] and not next(Trink.db.items) and Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    open()
    Trink.db.defaultCooldowns[511] = nil
    drop(14, 514)
    local restored = Trink.db.items[1]
    assert(restored.enabled and restored.customRule and restored.zoneName == "Westfall"
        and restored.slotMode == "fixed" and restored.slot == 13 and not restored.autoStoreInBank
        and restored.extraPlaces[1].name == "Duskwood" and not restored.swapOnCooldown,
        "restoring a custom rule after reload must retain settings and respect cooldown edits")
    restored.extraPlaces[1].name = "Elwynn Forest"
    assert(Trink:FinishOptions(false))
    open()
    drop(14, 514)
    assert(Trink.db.items[1].extraPlaces[1].name == "Duskwood" and Trink.db.items[1].swapOnCooldown
        and Trink.db.cooldownReplacements[511] == 512, "discard must restore parked rule and cooldown settings")
    GetCursorInfo, bags = cursor, {}
end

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

-- Active rows are filtered. A disabled item above the winner must never
-- shift its glow to the next Manual row or count as a priority step.
do
    local clasp, pouch, passive = 260308, 276744, 503
    bags = { [0] = { clasp, pouch, passive, 19141 } }
    load({ items = {
        { id = 501, enabled = false, environment = "forest" },
        { id = clasp, enabled = true, environment = "movement", slotMode = "auto" },
        { id = pouch, enabled = true, environment = "off", slotMode = "auto" },
        { id = 502, enabled = false, environment = "water" },
        { id = passive, enabled = true, environment = "off", slotMode = "auto" },
        { id = 19141, enabled = true, environment = "cleanse", slotMode = "auto" },
    } }, 101, 102)
    open()
    local first, manual, other, last = panel.rows[1], panel.rows[2], panel.rows[3], panel.rows[4]
    first.item.scripts.OnEnter(first.item)
    assert(first.hoverGlow.shown and not manual.hoverGlow.shown, "highlight the visible winner")
    local hint = "Drag to reorder or move to a default slot."
    assert(GameTooltip:GetOwner() == first.item and GameTooltip.text == hint)
    first.item.scripts.OnLeave(first.item)
    assert(not GameTooltip:IsShown() and not first.hoverGlow.shown)
    local gap = first.dragGap
    gap.scripts.OnEnter(gap)
    assert(GameTooltip:GetOwner() == gap and GameTooltip.text == hint and not first.hoverGlow.shown)
    local previousX, previousY = cursorX, cursorY
    cursorX, cursorY = 0, 0
    gap.scripts.OnDragStart(gap)
    assert(first.item.scripts.OnUpdate and not GameTooltip:IsShown())
    manual.item.scripts.OnEnter(manual.item)
    manual.dragGap.scripts.OnEnter(manual.dragGap)
    assert(not GameTooltip:IsShown(), "dragging across rows must not bring the hint back")
    gap.scripts.OnDragStop(gap)
    cursorX, cursorY = previousX, previousY
    assert(not first.item.scripts.OnUpdate)
    manual.rule.scripts.OnEnter(manual.rule)
    gap.scripts.OnLeave(gap)
    assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == manual.rule)
    assert(GameTooltip.lines:find("right-click a Trink button", 1, true))
    manual.rule.scripts.OnLeave(manual.rule)
    other.rule.scripts.OnEnter(other.rule)
    assert(not GameTooltip.lines:find("right-click", 1, true), "passive items have no on-use menu entry")
    other.rule.scripts.OnLeave(other.rule)
    click(first.down)
    assert(Trink.db.items[last.index].id == clasp and Trink.db.items[first.index].id == 19141
        and Trink.db.items[3].id == pouch and Trink.db.items[4].id == 502 and Trink.db.items[5].id == passive,
        "one priority click passes both Manual entries and the disabled rule")
    click(last.up)
    assert(Trink.db.items[first.index].id == clasp and first.slot:IsShown() and manual.manualSlot:IsShown(),
        "priority changes refresh the correct controls on reused rows")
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
assert(#Trink.db.items == 3 and Trink.db.defaults[13] == 101)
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
Trink:DiscoverTrinkets()
assert(#Trink.db.items == 3 and not Trink:OptionsDirty(), "unknown binding data must not edit an existing list")
clearDefault(preview[13])
click(preview[13].emptyButton)
left(13)
assert(not Trink.db.defaults[13] and panel.message.text:find("Already in Active Trinkets"))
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
assert(#Trink.db.items == 1 and not next(Trink.db.defaults),
    "an empty enabled tab with a disabled rule is not a new profile")

local function heading(text)
    for _, widget in ipairs(widgets) do
        if widget.parent == panel and widget.text == text then return widget end
    end
    error("missing column heading " .. text)
end
local function checkRowLayout(disabled, hasScroll, itemWidth, ruleWidth, hasFeatures)
    local row = panel.rows[1]
    assert(scroll.ScrollBar:IsShown() == hasScroll and scroll.anchorX == (hasScroll and -55 or -28))
    assert(row.width == panel:GetWidth() - (hasScroll and 94 or 67))
    local active, features = heading(disabled and "Enable" or "Active"), heading("+")
    assert(features:IsShown() == (hasFeatures == true) and panel.featureHeadingHit:IsShown() == features:IsShown(),
        "show the + heading and its tooltip only when Active contains badges")
    local nameSpace = itemWidth + (hasFeatures and 0 or 44)
    assert(row.item.width == nameSpace and row.name.width == nameSpace - 33,
        "use the whole badge column for names when it is hidden")
    assert(row.number.anchorX + row.number.width < row.enabled.anchorX
        and row.enabled.anchorX + row.enabled.width < row.item.anchorX
        and row.item.anchorX == 70 and row.icon.anchorX + row.icon.width < row.name.anchorX)
    assert(active.anchorX + active.width / 2 == 25 + row.enabled.anchorX + row.enabled.width / 2
        and heading(disabled and "Item" or "Trinket").anchorX == 25 + row.item.anchorX + row.name.anchorX,
        "keep the checkbox beside the number and the trinket heading above the name")
    local badgeLeft = row.item.anchorX + itemWidth + 6
    assert(row.rule.anchorX == badgeLeft + 44 and heading("Equip when").anchorX == 25 + row.rule.anchorX,
        "collapsing the column must not move Equip when")
    if hasFeatures then
        assert(row.ride.relative == row.item and row.ride.relativePoint == "TOPRIGHT" and row.ride.anchorX == 6
            and features.anchorX == 25 + badgeLeft and features.width == row.ride.width
            and row.link.relative == row.ride and row.rule.anchorX >= badgeLeft + 38,
            "keep both badges under + and clear of the rule when resizing or changing tabs")
    else
        for _, visible in ipairs(panel.rows) do
            if visible:IsShown() then
                assert(not visible.ride:IsShown() and not visible.link:IsShown(), "clear badges on reused rows")
            end
        end
    end
    assert(row.rule.width == ruleWidth and row.condition.width == ruleWidth - 8
        and row.detail.width == ruleWidth - 8, "both lines must fit the rule column")
    local gap = row.dragGap
    assert(row.item.hitInsets[1] == row.icon.width and gap.relative == row.item and gap.relativePoint == "TOPRIGHT"
        and gap:GetFrameLevel() < row.rule:GetFrameLevel() and gap:GetFrameLevel() < row.ride:GetFrameLevel()
        and gap:GetFrameLevel() < row.link:GetFrameLevel(), "keep the icon, rule and badges above the drag area")
    local textWidth = math.max(row.condition:GetUnboundedStringWidth(), row.detail:GetUnboundedStringWidth())
    assert(row.rule.hitInsets[2] == math.max(0, ruleWidth - textWidth - 4),
        "limit the rule's click and tooltip area to the longer summary line")
    local controls = disabled and { row.bankLocation, row.bankStore, row.autoBank, row.remove }
        or { row.slot, row.up, row.down, row.remove }
    assert(row.item.anchorX + row.item.width + gap.width == controls[1].anchorX,
        "stop the drag hint at Slot or Location, including when resizing and toggling badges")
    if disabled then
        heading("Enable")
        heading("Location")
        local autoBank = heading("Auto-bank")
        assert(autoBank.point == "TOP" and autoBank.anchorX == 25 + row.autoBank.anchorX + row.autoBank.width / 2,
            "centre the Auto-bank heading over the checkbox at every width")
    else
        heading("Active")
        heading("Priority")
    end
    assert(controls[1].anchorX == row.width - (disabled and 144 or 136))
    local right = row.rule.anchorX + row.rule.width
    local manual = not disabled and Trink.db.items[row.index].environment == "off"
    assert(row.manualSlot:IsShown() == manual and row.manualSlot.text == "—"
        and row.manualSlot.relative == row.slot, "only active Manual rows show a slot placeholder")
    for _, control in ipairs(controls) do
        assert(control:IsShown() == (control ~= row.bankStore and (not manual or control == row.remove)),
            "hide Store away from the bank, and hide slot and priority controls for Manual rows")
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
assert(Trink.db.items[1].id == 19141
    and hint:IsShown() and hint.point == "BOTTOM", "a manual drop must restore the ordinary hint")
assert(Trink.db.defaults[13] == 504 and Trink.db.defaults[14] == 102)
checkRowLayout(false, false, 193, 240, true)
assert(panel.rows[1].link:IsShown(), "Luffa's BR badge alone needs the column")
Trink.db.items[1].enabled = false
click(panel.overrideTabs.disabled)
checkRowLayout(true, false, 193, 240)
panel:SetSize(856, 600)
Trink:RefreshPanel()
checkRowLayout(true, false, 253, 270)
Trink.db.items[1].enabled = true
panel:SetSize(oldWidth, oldHeight)
click(panel.overrideTabs.enabled)
click(panel.rows[1].remove)
assert(Trink.removePrompt:IsShown() and Trink.db.items[1].id == 19141)
click(Trink.removePrompt.remove)
assert(not next(Trink.db.items) and hint:IsShown(),
    "removing the last manually added rule must not restart setup")
assert(not heading("+"):IsShown() and not panel.featureHeadingHit:IsShown())

-- A badge below the fold counts, but a default-slot badge or a disabled trinket does not.
do
    local oldBags = bags
    bags = { [0] = { 11122 } }
    local items = {}
    for i = 1, 7 do items[i] = { id = 8000 + i } end
    items[8] = { id = 11122 }
    load({ items = items, defaults = { [13] = 19141, [14] = 102 } }, 19141, 102)
    panel:SetSize(766, 600)
    open()
    assert(scroll:GetVerticalScroll() == 0 and 7 * 42 > panel.listViewportHeight
        and panel.rows[8].ride:IsShown() and preview[13].link:IsShown())
    checkRowLayout(false, true, 166, 240, true)
    panel.rows[8].enabled:SetChecked(false)
    click(panel.rows[8].enabled)
    checkRowLayout(false, true, 166, 240)
    click(panel.overrideTabs.disabled)
    checkRowLayout(true, false, 193, 240)
    panel.rows[1].enabled:SetChecked(true)
    click(panel.rows[1].enabled)
    assert(not heading("+"):IsShown() and not panel.featureHeadingHit:IsShown())
    click(panel.overrideTabs.enabled)
    checkRowLayout(false, true, 166, 240, true)
    assert(panel.rows[8].ride:IsShown())
    panel:SetSize(oldWidth, oldHeight)
    bags = oldBags
end

-- Each successful drop reveals the last Active row, excluding hidden Disabled rows.
do
    local disabled, disabledCount = {}, 13
    for i = 1, disabledCount do disabled[i] = { id = 8100 + i, enabled = false } end
    load({ items = disabled }, 101, 102)
    panel:SetSize(766, 600)
    open()
    local function drop(id)
        GetCursorInfo = function() return "item", id end
        dropTarget.scripts.OnReceiveDrag(dropTarget)
        GetCursorInfo = function() end
    end
    for i = 1, 8 do
        drop(8200 + i)
        assert(scroll:GetVerticalScroll() == math.max(0, i * 42 - panel.listViewportHeight),
            "scroll only as far as needed to show added row " .. i)
    end
    click(panel.overrideTabs.disabled)
    assert(scroll.ScrollBar:IsShown() and (disabledCount - 2) * 42 >= panel.listViewportHeight + 42,
        "keep a full row of scroll range even after re-enabling two trinkets")
    scroll:SetVerticalScroll(42)
    drop(8201)
    assert(panel.overrideTabs.disabled.selected:IsShown() and scroll:GetVerticalScroll() == 42
        and #Trink.db.items == disabledCount + 8, "rejecting a duplicate should preserve the tab and scroll offset")
    drop(8209)
    assert(panel.overrideTabs.enabled.selected:IsShown() and Trink.db.items[panel.rows[9].index].id == 8209
        and scroll:GetVerticalScroll() == 9 * 42 - panel.listViewportHeight,
        "dropping a new bag item on Disabled should reveal the new row at the bottom of Active")

    -- Re-enable two existing trinkets in place as the next row moves up.
    local oldBags = bags
    bags = { [0] = { 8102, 8103 } }
    click(panel.overrideTabs.disabled)
    scroll:SetVerticalScroll(42)
    for index = 2, 3 do
        local row = panel.rows[2]
        assert(row.index == index and not row.enabled:GetChecked())
        row.enabled:SetChecked(true)
        click(row.enabled)
        assert(Trink.db.items[index].enabled and panel.overrideTabs.disabled.selected:IsShown()
            and scroll:GetVerticalScroll() == 42 and row.index == index + 1,
            "re-enabling a trinket should keep the next Disabled row under the cursor")
    end
    bags = oldBags
    panel:SetSize(oldWidth, oldHeight)
end

-- Exercise X with the real badge refresh and a visible bag button.
do
    local previous = ContainerFrameCombinedBags
    local container = CreateFrame("Frame", nil, UIParent)
    local slot = CreateFrame("Button", nil, container)
    slot.GetBankTabID = false -- Widgets otherwise supply a no-op for every API method.
    function container:IsVisible() return true end
    function container:EnumerateValidItems() return ipairs({ slot }) end
    function slot:GetBagID() return 0 end
    function slot:GetID() return 1 end
    ContainerFrameCombinedBags = container
    bags = { [0] = { 2820 } }
    local function marked()
        advance(.1)
        return slot.trinkItemBadge and slot.trinkItemBadge:IsShown()
    end
    load({ items = { { id = 2820, enabled = true } } }, 101, 102)
    open()
    local remove = panel.rows[1].remove
    assert(marked(), "the bag should mark a manual trinket")
    for _, action in ipairs({ "cancel", "CloseButton" }) do
        click(remove)
        local prompt = Trink.removePrompt
        assert(prompt:IsShown() and prompt.disable:IsShown() and marked() and not Trink:OptionsDirty())
        assert(prompt.help.text:find(C_Item.GetItemNameByID(2820), 1, true)
            and prompt:GetFrameStrata() == "FULLSCREEN_DIALOG" and prompt:GetWidth() == 420)
        click(prompt[action])
        assert(not prompt:IsShown() and not Trink:OptionsDirty(), "dismissal must keep the trinket")
    end
    click(remove)
    Trink:FinishOptions(false)
    assert(not Trink.removePrompt:IsShown(), "closing Trink must also dismiss the prompt")
    open()
    click(Trink.removePrompt.remove)
    assert(not Trink:OptionsDirty() and marked(), "a closed prompt must not affect a new draft")
    click(remove)
    click(Trink.removePrompt.remove)
    assert(not Trink.removePrompt:IsShown() and not marked() and TrinkDB.items[1],
        "only confirmed removal should clear TR while editing")
    Trink:FinishOptions(false)
    assert(marked(), "discarding an X removal should restore TR")
    open()
    click(remove)
    click(Trink.removePrompt.remove)
    assert(Trink:SaveOptions() and not marked(), "saving the removal should leave TR hidden")
    load({
        items = { { id = 2820, enabled = true, environment = "water", autoStoreInBank = false },
            { id = 19141, enabled = true, swapOnCooldown = true } },
        defaults = { [13] = 101, [14] = 102 },
        defaultCooldowns = { [101] = true, [102] = true, [2820] = true },
        cooldownReplacements = { [101] = 2820, [19141] = 2820, [2820] = 504, [102] = 505 },
        hiddenSpeedItems = { [2820] = true, [260308] = true },
        favourites = { [2820] = true, [1490] = true },
    }, 101, 102)
    open()
    click(remove)
    click(Trink.removePrompt.disable)
    assert(not Trink.removePrompt:IsShown() and not Trink.db.items[1].enabled and TrinkDB.items[1].enabled,
        "Disable must only change the draft until Save")
    assert(Trink:SaveOptions() and marked() and not TrinkDB.items[1].enabled
        and TrinkDB.items[1].environment == "water" and not TrinkDB.items[1].autoStoreInBank
        and TrinkDB.favourites[2820] and TrinkDB.cooldownReplacements[101] == 2820,
        "Disable keeps the rule, bank preference, favourite, backup and TR badge")
    click(panel.overrideTabs.disabled)
    assert(marked())
    remove.scripts.OnEnter(remove)
    assert(GameTooltip.text == "Remove from Trink"
        and GameTooltip.lines == " | " .. C_Item.GetItemNameByID(2820) .. " will not be deleted.")
    combat = true; click(remove); combat = false
    assert(not Trink.removePrompt:IsShown() and not Trink:OptionsDirty())
    click(remove)
    assert(Trink.removePrompt:IsShown() and not Trink.removePrompt.disable:IsShown(),
        "already disabled trinkets only need Remove and Cancel")
    assert(Trink.removePrompt:GetWidth() == 288 and Trink.removePrompt.cancel.anchorX == 152)
    click(Trink.removePrompt.remove)
    assert(not marked() and TrinkDB.favourites[2820] and TrinkDB.cooldownReplacements[101] == 2820,
        "removing a starred backup should preview the change without altering saved settings")
    assert(Trink:FinishOptions(false) and marked() and TrinkDB.hiddenSpeedItems[2820])
    open()
    click(panel.overrideTabs.disabled)
    click(remove)
    click(Trink.removePrompt.remove)
    assert(Trink:SaveOptions() and not marked() and not Trink:OptionsDirty())
    assert(not TrinkDB.favourites[2820] and not TrinkDB.hiddenSpeedItems[2820]
        and not TrinkDB.defaultCooldowns[2820] and not TrinkDB.cooldownReplacements[2820])
    assert(not TrinkDB.cooldownReplacements[101] and not TrinkDB.cooldownReplacements[19141]
        and TrinkDB.defaultCooldowns[101] and TrinkDB.items[1].id == 19141 and #TrinkDB.items == 1)
    assert(TrinkDB.cooldownReplacements[102] == 505 and TrinkDB.favourites[1490]
        and TrinkDB.hiddenSpeedItems[260308] and bags[0][1] == 2820, "leave other choices and the bag item alone")
    assert(Trink:AddItem(2820) and Trink.db.items[2].environment == "off" and Trink.db.items[2].autoStoreInBank,
        "adding it again should start with fresh settings")
    ContainerFrameCombinedBags = previous
end

bags = { [0] = { 7000, 101, 19141, 19141 }, [1] = { 274648, 102, secret },
    [4] = { 260308, 11122, 7080 }, [5] = { 7100 }, [-1] = { 7200 } }
load(nil, 101, 102)
openWithBoundBags()
local items = Trink.db.items
assert(#items == 5 and panel.overrideTabs.enabled.selected:IsShown())
assert(Trink.db.defaults[13] == 101 and Trink.db.defaults[14] == 102)
assert(items[1].environment == "cleanse" and items[2].mountedOnly and items[2].environment == "desert")
assert(items[3].environment == "movement" and items[3].movementDelay == 2 and items[4].environment == "mounted")
assert(items[5].id == 7080 and items[5].environment == "off" and items[5].slotMode == "auto")
assert(not panel.saveButton.enabled and #TrinkDB.items == 5, "discovery is automatic before draft edits")
bags[0][1] = 19142
Trink:FinishOptions(false)
openWithBoundBags()
assert(#Trink.db.items == 6 and Trink.db.items[6].id == 19142, "discover later drops after existing rules")
bags = { [0] = {} }
for i = 1, 30 do bags[0][i] = 8000 + i end
load(nil, 101, 102)
openWithBoundBags()
assert(#Trink.db.items == 30)
assert(scroll.ScrollBar:IsShown() and scroll.anchorY == 70 + hint.height)
do
    local width, height = panel:GetWidth(), panel:GetHeight()
    panel:SetSize(766, 600)
    Trink:RefreshPanel()
    checkRowLayout(false, true, 166, 240)
    panel:SetSize(856, 600)
    Trink:RefreshPanel()
    checkRowLayout(false, true, 226, 270)
    panel:SetSize(766, 600)
    for _, entry in ipairs(Trink.db.items) do entry.enabled = false end
    click(panel.overrideTabs.disabled)
    checkRowLayout(true, true, 166, 240)
    for _, entry in ipairs(Trink.db.items) do entry.enabled = true end
    panel:SetSize(width, height)
    click(panel.overrideTabs.enabled)
end
for _, offset in ipairs({ 0, 420, 30 * 42 - panel.listViewportHeight }) do
    scroll:SetVerticalScroll(offset)
    assert(hint:IsShown() and hint.point == "BOTTOM" and hint.relative == dropTarget.allPoints
        and hint.parent == hint.relative and hint.anchorY == 6,
        "drag reminder stays in the drop area below the scrolling rows")
end
Trink:FinishOptions(true)
assert(#TrinkDB.items == 30 and TrinkDB.items[30].id == 8030)

-- Both lists must scroll so an empty or short list cannot mask a stale offset.
open()
for i = 15, 30 do Trink.db.items[i].enabled = false end
click(panel.overrideTabs.disabled)
assert(scroll.ScrollBar:IsShown() and panel.rows[1].index == 15 and 16 * 42 - panel.listViewportHeight >= 84)
scroll:SetVerticalScroll(84)
Trink:RefreshPanel()
assert(panel.overrideTabs.disabled.selected:IsShown(), "refresh should keep Disabled open")
assert(Trink:SaveOptions() and panel.overrideTabs.disabled.selected:IsShown(),
    "saving should keep Disabled open")
combat = true
Trink:HidePanelForCombat()
assert(not panel:IsShown())
combat = false
Trink:RestorePanelAfterCombat()
assert(panel:IsShown() and panel.overrideTabs.disabled.selected:IsShown() and scroll:GetVerticalScroll() == 84,
    "combat should resume the same list and scroll position")
Trink:TogglePanel()
open()
assert(panel.overrideTabs.enabled.selected:IsShown() and panel.rows[1].index == 1
    and scroll.ScrollBar:IsShown() and scroll:GetVerticalScroll() == 0,
    "reopening Trink should start at the top of Active after closing on Disabled")
Trink:FinishOptions(false)

-- Reuse the character bank from the transfer scenarios while exercising the list.
do
    local containers, carried, stored, capacity = C_Container, bag, bankItems, bankCapacity
    local width, height = panel:GetWidth(), panel:GetHeight()
    C_Container, bag, bankItems, bankCapacity = originalBags, { 8701 }, { 8704 }, 2
    local disabled = {
        { id = 8701, enabled = false, autoStoreInBank = false },
        { id = 8702, enabled = false },
        { id = 8703, enabled = false },
    }
    for id = 8705, 8712 do disabled[#disabled + 1] = { id = id, enabled = false } end
    local bankRow = #disabled + 1
    disabled[bankRow] = { id = 8704, enabled = false }
    load({ items = disabled }, 8702, 102)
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
    checkLocation(bankRow, "In bank")
    assert((bankRow - 1) * 42 > panel.listViewportHeight
        and scroll.ScrollBar:IsShown() and scroll.anchorY == 70 + hint.height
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
    for index = 2, bankRow do assert(not panel.rows[index].bankStore:IsShown()) end
    Trink.bankTransfer = {}
    Trink:RefreshPanel()
    assert(not store:IsShown(), "no second deposit during a pending transfer")
    Trink.bankTransfer, bankShown = nil, false
    bag[2], bankItems[1] = 8704, nil
    Trink:RefreshPanel()
    checkLocation(bankRow, "In bags")
    assert(not hint:IsShown() and scroll.anchorY == 70, "reclaim the footer after the last banked item leaves")
    assert(not Trink:OptionsDirty(), "switching bank views should leave saved rules untouched")
    panel:SetSize(width, height)
    click(panel.overrideTabs.enabled)
    Trink:FinishOptions(false)
    C_Container, bag, bankItems, bankCapacity = containers, carried, stored, capacity
end

-- Clicking the main list can raise it even while a rule is being edited.
do
    bags = { [0] = { 260308, 270226 } }
    load({ items = {
        { id = 260308, environment = "movement", slotMode = "auto" },
        { id = 270226, environment = "forest", slotMode = "auto" },
    } }, 101, 102)
    open()
    click(panel.rows[1].rule)
    local editor = panel.ruleEditor
    assert(panel:GetFrameStrata() == "HIGH" and editor:GetFrameStrata() == "DIALOG",
        "raising the main panel must never cover the rule editor")
    for _, index in ipairs({ 1, 2 }) do
        panel:Raise()
        local raised = editor.raiseCount or 0
        click(panel.rows[index].rule)
        assert(editor:IsShown() and editor.itemID == Trink.db.items[index].id and editor.raiseCount > raised,
            "reselecting a rule or changing rows must bring the existing editor forward")
    end
    assert(not Trink:OptionsDirty())
    click(panel.rows[2].slot)
    Trink:RequestPanelClose()
    assert(Trink.savePrompt:IsShown() and Trink.savePrompt:GetFrameStrata() == "FULLSCREEN_DIALOG",
        "the save prompt must still appear above the editor")
    click(Trink.savePrompt.discard)
    assert(not panel:IsShown() and not editor:IsShown())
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
local onlyPlaces, exceptPlaces = "Only in selected locations", "Except in selected locations"
local alsoPlaces, mixedPlaces = "Also in selected locations", "Include and exclude locations"
local function checkHint(widget, line)
    widget.scripts.OnEnter(widget)
    assert(GameTooltip.shown and GameTooltip:GetOwner() == widget and GameTooltip.lines:find(line, 1, true),
        "missing tooltip text " .. line)
    local lines = GameTooltip.lines
    widget.scripts.OnLeave(widget)
    assert(not GameTooltip.shown)
    return lines
end
local function checkRuleHints(index, sentence, cooldown)
    assert(editor.summary.text:sub(1, #sentence) == sentence, editor.summary.text)
    local expected = " | " .. sentence .. (cooldown and " | " .. cooldown or "")
    local summary = checkHint(editor.summaryHit, sentence)
    assert(summary == expected and GameTooltip.allLinesWhite, summary)
    local row = checkHint(panel.rows[index].rule, sentence)
    assert(row == expected .. " |   | Click to edit this rule." and GameTooltip.allLinesWhite, row)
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
local function checkRemove(row)
    local remove = row.remove
    assert(remove:IsShown() and remove.text == "X" and remove:IsEnabled(), "places are always removable")
end
local function menu(button)
    return contextMenu(button, "OnClick", "LeftButton")
end
local function checkMode(mode)
    local expanded = mode ~= "No extra locations"
    local mixed = mode == mixedPlaces or mode == "Include and exclude zones"
    assert(editor.extraHeading.text == "Where" and editor.locationMode:IsShown()
        and editor.locationMode.text == mode, "expected location mode " .. mode)
    assert(editor.add:IsShown() == expanded and editor.extraPlace:IsShown() == expanded
        and editor.extraPick:IsShown() == expanded and editor.extraHere:IsShown() == expanded)
    assert(editor.extraNegative:IsShown() == mixed)
    if expanded then
        assert(editor.extraPick.anchorX == (mixed and 304 or 392)
            and editor.extraPick.anchorX + editor.extraPick.width <= editor.add.anchorX,
            "wide location picker except when Exclude is needed")
    else
        for _, tab in pairs(editor.tabs) do assert(not tab:IsShown()) end
        assert(not editor.tableBacking:IsShown() and #editor.configured == 0)
    end
end
local function chooseMode(mode)
    local choices = menu(editor.locationMode)
    assert(choices[mode], "missing location option " .. mode)()
    checkMode(mode)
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
    section("Location", { "In a specific biome", "In a specific zone", "In a dungeon", "In a raid",
        "In Argent Dawn areas", "In a custom list of locations" })
    local water = "While swimming"
    section("Activity", activity and { activity, water } or { water })
    if combatOptions then section("Combat", combatOptions) end
    section("Other", { "Manual" })
    assert(#choices.titles == sections and table.concat(choices.order, "|") == table.concat(expected, "|"),
        "only applicable rules, with one divider between visible groups")
    return choices
end
local function togglePvP(check)
    assert(check:IsShown() and check:IsEnabled())
    check:SetChecked(not check:GetChecked())
    click(check)
end
local function checkPvP(bg, world)
    assert(editor.kind.text == "PvP" and editor.pvpBG:IsShown() and editor.pvpWorld:IsShown())
    assert(editor.pvpBG.caption.text == "Battlegrounds" and editor.pvpWorld.caption.text == "Open-world PvP")
    assert((editor.pvpBG:GetChecked() == true) == bg and editor.pick:IsShown() == bg)
    assert((editor.pvpWorld:GetChecked() == true) == world and editor.biome:IsShown() == world)
    if world then
        assert(editor.conditionLabel:IsShown() and editor.conditionLabel.text == "Enemy classes"
            and editor.locationMode:IsShown())
    end
end
local function chooseWorldOnly()
    menu(editor.kind).PvP()
    checkPvP(true, false)
    togglePvP(editor.pvpWorld)
    checkPvP(true, true)
    togglePvP(editor.pvpBG)
    checkPvP(false, true)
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
local function checkRecommended(caption, choice)
    checkRulePicker()
    assert(editor.kind.text == caption, "expected rule " .. caption .. ", got " .. editor.kind.text)
    assert(editor.biome:IsShown() == (choice ~= nil) and editor.conditionLabel:IsShown() == (choice ~= nil))
    if choice then assert(editor.biome.text == choice, "expected recommendation " .. choice) end
    assert(not editor.customise and not editor.resetRule:IsShown())
    assert(editor.summary.text ~= "" and #editor.configured == #(Trink.db.items[editor.index].extraPlaces or {}),
        "the summary replaces the duplicated main condition row")
end
local function checkCustom()
    checkRulePicker()
    assert(editor.resetRule:IsShown() and editor.resetRule.text == "Reset to recommended")
    checkHint(editor.resetRule, "Restore this trinket's recommended rule.")
end
local function checkManualReset()
    assert(editor.resetRule:IsShown() and editor.resetRule.text == "Reset to Manual")
    checkHint(editor.resetRule, "Clear this trinket's rule and locations and return to Manual.")
end
checkRecommended("While running or swimming")
checkMode("No extra locations")
checkHint(editor.kind, "Click to choose a rule.")
checkHint(slider, "How long you must keep moving before this trinket equips.")
menu(editor.kind)["While running or swimming"]()
assert(Trink.db.items[1].environment == "movement" and not Trink:OptionsDirty())
assert(slider:IsShown() and slider.parent == editor and slider.anchorX == 254
    and slider.anchorX + slider.width <= editor.width - 12 and not editor.conditionLabel:IsShown())
assert(slider.minValue == 1 and slider.maxValue == 10 and slider.valueStep == 1
    and TrinkMovementDelaySliderLow.text == "1s" and TrinkMovementDelaySliderHigh.text == "10s"
    and slider.value == 2 and TrinkMovementDelaySliderText.text == "Movement delay (2s)")
assert(not Trink:OptionsDirty(), "opening the editor must not change a rule")
assert(speedCheck:IsShown() and not speedCheck:GetChecked() and speedCheck.caption.text == "Show movement speed")
assert(speedCheck.anchorX == 12 and speedCheck.anchorY < editor.topDivider.anchorY
    and slider.anchorY < editor.topDivider.anchorY, "movement settings are together below the main condition")
checkHint(speedCheck, "percentage on this trinket's icon")
speedCheck:SetChecked(true)
click(speedCheck)
assert(Trink:OptionsDirty() and panel.saveButton.enabled and not Trink.db.hiddenSpeedItems[260308]
    and TrinkDB.hiddenSpeedItems[260308] and Trink.db.hiddenSpeedItems[2820],
    "editing the Clasp previews only that item in the draft")
slider:SetValue(1)
checkRuleHints(1, "Equip item 260308 after running or swimming for 1 second.")
assert(editor.summary.text:find("1 second", 1, true) and not editor.summary.text:find("1 seconds", 1, true))
slider:SetValue(5)
assert(Trink.db.items[1].movementDelay == 5 and TrinkDB.items[1].movementDelay == 2
    and Trink:OptionsDirty() and panel.saveButton.enabled)
assert(TrinkMovementDelaySliderText.text == "Movement delay (5s)"
    and editor.summary.text:find("running or swimming for 5 seconds", 1, true))
checkSummary(1, "Running or swimming (5s)")
checkRuleHints(1, "Equip item 260308 after running or swimming for 5 seconds.")
click(editor.done)
click(panel.overrideTabs.disabled)
assert(not hint:IsShown() and scroll.anchorY == 70, "disabled rows use the full list height")
click(panel.rows[1].rule)
assert(editor.kind.text == "While running", "preserve the saved Stopwatch rule")
checkManualReset()
assert(speedCheck:IsShown() and not speedCheck:GetChecked(), "the disabled Stopwatch keeps its own setting")
assert(slider.value == 2 and editor.summary.text:find("running for 2 seconds", 1, true))
checkRuleMenu("While running", { "Targeting a creature type", "PvP" })["While running"]()
checkManualReset()
slider:SetValue(8)
click(editor.done)
Trink:FinishOptions(true)
load(TrinkDB, 101, 102)
open()
click(panel.overrideTabs.disabled)
click(panel.rows[1].rule)
checkManualReset()
assert(editor.kind.text == "While running" and slider.value == 8, "the saved running rule keeps its delay")
click(editor.done)
click(panel.overrideTabs.enabled)
click(panel.rows[1].rule)
assert(slider.value == 5 and Trink.db.items[2].movementDelay == 8,
    "each rule retains its chosen delay across reloads, even a deliberate five seconds")
assert(speedCheck:GetChecked() and not TrinkDB.hiddenSpeedItems[260308] and TrinkDB.hiddenSpeedItems[2820]
    and not Trink:OptionsDirty(), "speed preferences survive save and reload")
speedCheck:SetChecked(false)
click(speedCheck)
checkRuleMenu("While running or swimming", { "Targeting a creature type", "PvP" })["Manual"]()
checkCustom()
assert(Trink.db.items[1].environment == "off" and editor.kind.text == "Manual"
    and not editor.locationMode:IsShown() and panel.rows[1].manualSlot:IsShown(),
    "Manual removes the condition and hides locations")
click(editor.kind) -- Biome
assert(not slider:IsShown() and editor.biome:IsShown())
assert(speedCheck:IsShown() and not speedCheck:GetChecked() and speedCheck.anchorY < editor.biome.anchorY,
    "custom rules still allow changing the badge without covering the biome control")
click(editor.resetRule)
checkRecommended("While running or swimming")
assert(slider:IsShown() and slider.value == 5 and not editor.biome:IsShown())
slider:SetValue(4)
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].movementDelay == 5 and TrinkDB.items[2].movementDelay == 8,
    "discard must leave both saved delays alone")
assert(not TrinkDB.hiddenSpeedItems[260308], "discard leaves the saved badge visible")

-- Discovery recommends Movement only for the Clasp. The Stopwatch can opt in.
load(nil, 101, 102)
openWithBoundBags()
checkSummary(1, "Running or swimming (2s)")
checkSummary(2, "Manual")
click(panel.rows[2].rule)
assert(editor.kind.text == "Manual" and not slider:IsShown() and not editor.resetRule:IsShown())
menu(editor.kind)["While running"]()
checkSummary(2, "Running (2s)")
checkManualReset()
assert(slider:IsShown() and slider.value == 2)
click(editor.resetRule)
checkSummary(2, "Manual")
assert(not slider:IsShown() and not editor.resetRule:IsShown() and speedCheck:IsShown())
click(editor.done)
click(panel.rows[1].rule)
checkRecommended("While running or swimming")
click(editor.done)
Trink:FinishOptions(false)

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
checkRecommended("While mounted")
do
    local carrot = checkRuleMenu("While mounted", { "PvP" })
    checkRecommended("While mounted")
    assert(not Trink:OptionsDirty(), "opening the rule list must keep the recommendation")
    combat = true
    carrot["In a specific biome"]()
    combat = false
    checkRecommended("While mounted")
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
    assert(editor.biome:IsShown() and Trink.db.items[1].environment == "forest" and Trink:OptionsDirty(),
        "selecting a different rule type applies it immediately")
    click(editor.resetRule)
    checkRecommended("While mounted")
end
assert(speedCheck:IsShown() and speedCheck:GetChecked() and speedCheck.anchorY == targetCheck.anchorY
    and speedCheck.anchorX == 12 and targetCheck.anchorX == 244
    and speedCheck.anchorY < editor.topDivider.anchorY, "show Carrot's options side by side")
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
checkRuleHints(1, "Equip item 11122 while mounted. Unequip when targeting an enemy.")
targetCheck:SetChecked(false)
click(targetCheck)
assert(Trink.db.items[1].unequipOnTarget == false and TrinkDB.items[1].unequipOnTarget
    and panel.saveButton.enabled and Trink:OptionsDirty())
click(editor.done)
click(panel.rows[2].rule)
checkCustom()
assert(editor.kind.text == "While mounted", "preserve a Rose deliberately set to Mounted everywhere")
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

-- Recommendations from discovery are directly editable. Locations and
-- trinket options leave the main recommendation intact.
bags = { [0] = { 274648, 11122, banana, 19812, 19141, 7080 } }
load(nil, 101, 102)
openWithBoundBags()
checkSummary(1, "Mounted in a desert")
checkSummary(2, "While mounted")
checkSummary(6, "Manual")
checkHint(panel.rows[6].rule, "Click to add an auto-equip rule.")
checkHint(panel.rows[1].rule, "while mounted in a desert")
local function addZone(name, exclude, expectedAction)
    click(editor.tabs.zone)
    editor.extraPlace:SetText(name)
    if editor.extraNegative:IsShown() then editor.extraNegative:SetChecked(exclude) end
    click(editor.add)
    local added = editor.placeRows[#editor.configured]
    assert(added.place.text == name)
    checkAction(added, expectedAction)
    checkRemove(added)
    assert(not editor.resetRule:IsShown(), "location edits keep the recommended condition")
end
click(panel.rows[1].rule)
checkRecommended("While mounted in a biome", "Desert")
checkMode("No extra locations")
assert(speedCheck:IsShown() and speedCheck:GetChecked() and speedCheck.anchorY == targetCheck.anchorY,
    "the recommended Desert Rose rule also has its own speed option")
editor.extraHeadingHit.scripts.OnEnter(editor.extraHeadingHit)
assert(GameTooltip:GetOwner() == editor.extraHeadingHit and GameTooltip.text == "Where"
    and #GameTooltip.lines > 3)
editor.extraHeadingHit.scripts.OnLeave(editor.extraHeadingHit)
assert(not GameTooltip.shown)
chooseMode(exceptPlaces)
checkHint(editor.extraHere, "Select your current location.")
assert(editor.title.text == "item 274648 — Equip rules" and editor.ruleLabel.text == "Equip when")
assert(not editor.tableBacking:IsShown() and #editor.configured == 0)
assert(targetCheck:IsShown() and targetCheck:GetChecked() and not slider:IsShown())
checkTabs(false)
assert(editor.extraCategoryValue == "zone")
editor.extraPlace:SetText("Elwynn Forest")
click(editor.add)
assert(#editor.configured == 0 and editor.feedback.text:find("desert area"), "reject impossible Rose limits")
click(editor.tabs.dungeon)
click(editor.extraPick)
assert(editor.extraPlace.text == "Uldaman")
click(editor.extraPick)
click(editor.extraPick)
assert(editor.extraPlace.text == "Zul'Farrak")
assert(not editor.tabs.raid:IsEnabled() and #editor.placeOptions.raid == 0,
    "no live Forever raid is a desert location")
local oldZone, oldSubzone, oldInstance, oldType, oldID = zone, subzone, instanceName, instanceType, instanceID
zone, subzone, instanceName, instanceType, instanceID = "Onyxia's Lair", "", "Onyxia's Lair", "raid", 249
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.extraPlace.text == "Zul'Farrak"
    and editor.locationMode.text == exceptPlaces and editor.feedback.text:find("desert area"),
    "Here in a raid must retain the pending desert dungeon")
zone, subzone, instanceName, instanceType, instanceID = "Warsong Gulch", "", "Warsong Gulch", "pvp", 489
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.extraPlace.text == "Zul'Farrak"
    and editor.locationMode.text == exceptPlaces and editor.feedback.text:find("desert area"),
    "Here must not switch to a hidden tab or overwrite a valid pending choice")
zone, subzone, instanceName, instanceType, instanceID = "Elwynn Forest", "", "", "none", nil
click(editor.extraHere)
assert(editor.extraCategoryValue == "dungeon" and editor.feedback.text:find("desert area"))
zone, subzone, instanceName, instanceType, instanceID = "Tanaris", "", "", "none", nil
click(editor.extraHere)
assert(editor.extraCategoryValue == "zone" and editor.tabs.zone.selected:IsShown()
    and editor.extraPlace.text == "Tanaris" and editor.locationMode.text == exceptPlaces
    and not editor.pendingInstanceID and #editor.configured == 0,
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
checkMode(exceptPlaces)
chooseMode(mixedPlaces)
checkHint(editor.extraNegative, "Prevent this trinket from equipping in the selected location.")
assert(editor.extraPick.anchorX + editor.extraPick.width <= editor.extraNegative.anchorX
    and editor.extraNegative.anchorX + editor.extraNegative.width + editor.extraNegativeLabel:GetStringWidth()
        <= editor.add.anchorX and editor.add.anchorX + editor.add.width <= editor.width,
    "the Exclude control should fit between the place picker and Add")
addZone("Silithus", false, "Limit to")
checkMode(mixedPlaces)
checkAction(editor.placeRows[1], "Exclude")
checkSummary(1, "Mounted in a desert", "Only in Silithus · Excludes 1 zone")
assert(Trink.db.items[1].unequipOnTarget and Trink.db.items[2].unequipOnTarget,
    "discovery defaults both riding trinkets to on")
click(editor.done)
click(panel.rows[2].rule)
checkRecommended("While mounted")
checkMode("No extra locations")
chooseMode(onlyPlaces)
checkTabs(true)
assert(editor.tabs.battleground:IsEnabled(), "Carrot still has the full location picker")
addZone("Elwynn Forest", false, "Limit to")
checkSummary(2, "While mounted", "Only in Elwynn Forest")
click(editor.placeRows[1].remove)
assert(#Trink.db.items[2].extraPlaces == 0 and Trink.db.items[2].environment == "mounted")
checkSummary(2, "While mounted")
click(editor.done)
for index, spec in ipairs({
    { "In a specific biome", "Forest & Grassland" },
    { "In Argent Dawn areas" },
    { "When a debuff can be removed" },
}) do
    click(panel.rows[index + 2].rule)
    checkRecommended(spec[1], spec[2])
    assert(not targetCheck:IsShown() and not slider:IsShown())
    assert(not speedCheck:IsShown(), "unrelated trinkets do not offer speed settings")
    if index == 3 then
        checkRuleMenu(nil, { "Targeting a creature type", "PvP", "When a debuff can be removed" })
        checkRecommended(spec[1], spec[2])
        checkMode("No extra locations")
        chooseMode(onlyPlaces)
    else
        checkMode("No extra locations")
        chooseMode(alsoPlaces)
        addZone("Tanaris", false, "Equip")
    end
    checkTabs(true)
    click(editor.done)
end
checkSummary(3, "Forest & Grassland", "Also in Tanaris")
click(panel.rows[6].rule)
checkRulePicker()
assert(editor.kind.text == "Manual" and not editor.resetRule:IsShown())
click(editor.kind)
assert(editor.biome:IsShown(), "unknown items keep the full editor")
checkManualReset()
chooseMode(alsoPlaces)
checkTabs(true)
assert(#editor.configured == 0 and not editor.tableBacking:IsShown())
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
checkRecommended("While mounted in a biome", "Desert")
checkMode(mixedPlaces)
menu(editor.kind)["In a specific biome"]()
checkRecommended("While mounted in a biome", "Desert")
assert(not Trink:OptionsDirty(), "choosing the current rule is a no-op")
checkSummary(1, "Mounted in a desert", "Only in Silithus · Excludes 1 zone")
assert(editor.biome:IsShown() and editor.biome.text == "Desert" and Trink.db.items[1].environment == "desert",
    "the recommended Rose shows the current biome immediately")
assert(speedCheck:IsShown() and speedCheck.anchorY == targetCheck.anchorY
    and speedCheck.anchorX < targetCheck.anchorX and speedCheck.anchorY < editor.biome.anchorY,
    "Rose speed and enemy targeting controls fit side by side below the biome")
click(editor.biome)
checkCustom()
local customBiome = Trink.db.items[1].environment
assert(customBiome ~= "desert" and Trink:OptionsDirty())
click(editor.done)
Trink:FinishOptions(true)
reopenRose()
checkCustom()
click(editor.resetRule)
checkRecommended("While mounted in a biome", "Desert")
assert(Trink.db.items[1].environment == "desert" and Trink:OptionsDirty())
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].environment == customBiome, "discard cancels the reset")
reopenRose()
click(editor.resetRule)
click(editor.done)
Trink:FinishOptions(true)
reopenRose()
checkRecommended("While mounted in a biome", "Desert")
click(editor.done)
Trink:FinishOptions(false)

-- A trinket without a recommendation resets to Manual, including on Disabled.
do
    load({ items = { { id = 7080, enabled = false, autoStoreInBank = false, slot = 13,
        swapOnCooldown = true, environment = "instance", instanceCategory = "battleground",
        instanceName = "Warsong Gulch", instanceID = 489, zoneName = "Tanaris",
        extraPlaces = { { category = "zone", name = "Elwynn Forest", negative = true } },
    } } }, 101, 102)
    for _, save in ipairs({ false, true }) do
        open()
        click(panel.overrideTabs.disabled)
        click(panel.rows[1].rule)
        checkManualReset()
        combat = true
        click(editor.resetRule)
        combat = false
        assert(not Trink:OptionsDirty(), "reset is unavailable in combat")
        click(editor.resetRule)
        local item = Trink.db.items[1]
        assert(item.environment == "off" and not item.instanceCategory and not item.instanceName
            and not item.instanceID and not item.zoneName and #(item.extraPlaces or {}) == 0,
            "reset must clear all of this item's location choices")
        checkSummary(1, "Manual")
        assert(editor.kind.text == "Manual" and not editor.resetRule:IsShown()
            and not editor.locationMode:IsShown() and not editor.pick:IsShown() and #editor.configured == 0)
        assert(Trink:OptionsDirty() and panel.saveButton.enabled and TrinkDB.items[1].instanceID == 489,
            "reset should change only the draft until Save")
        click(editor.done)
        click(panel.overrideTabs.enabled)
        Trink:FinishOptions(save)
        load(TrinkDB, 101, 102)
        local saved = TrinkDB.items[1]
        assert(saved.id == 7080 and not saved.enabled and not saved.autoStoreInBank
            and saved.slot == 13 and saved.swapOnCooldown, "reset must preserve unrelated item preferences")
        if save then
            assert(saved.environment == "off" and not saved.instanceID and #saved.extraPlaces == 0)
        else
            assert(saved.instanceID == 489 and saved.extraPlaces[1].negative, "discard restores custom locations")
        end
    end
end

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
assert(editor.kind.text == "While swimming" and #editor.configured == 0)
click(editor.done)
click(panel.rows[2].rule)
checkCustom()
checkMode(onlyPlaces)
checkAction(editor.placeRows[1], "Equip")
assert(editor.kind.text == "In a custom list of locations" and editor.placeRows[1].place.text == "Naxxramas"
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
assert(editor.pick.text == "Naxxramas" and editor.kind.text == "In a raid"
    and editor.summary.text:find("Naxxramas", 1, true) and not Trink:OptionsDirty(),
    "a saved instance name without a category or ID must retain its name")
assert(not menu(editor.pick)["Naxxramas"], "legacy raid rules do not add retired raids to the menu")
click(editor.done)
click(panel.rows[3].rule)
checkCustom()
checkMode(alsoPlaces)
assert(editor.placeRows[1].place.text == "Elwynn Forest"
    and not Trink:OptionsDirty(), "a legacy Rose with extra places must keep its additive rule")
checkAction(editor.placeRows[1], "Equip")
-- Cycle a custom Rose back to Desert without resetting the recommendation.
for _ = 1, #Trink.BIOMES do click(editor.biome) end
assert(Trink.db.items[3].environment ~= "desert" and editor.feedback.text:find("Remove Elwynn Forest")
    and editor.placeRows[1].place.text == "Elwynn Forest",
    "an incompatible custom place must not silently become an impossible restriction")
checkAction(editor.placeRows[1], "Equip")
click(editor.resetRule)
checkRecommended("While mounted in a biome", "Desert")
checkMode("No extra locations")
assert(#Trink.db.items[3].extraPlaces == 0 and editor.feedback.text:find("non%-desert")
    and #TrinkDB.items[3].extraPlaces == 1, "reset must not turn an old extra into an impossible limit")
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[3].extraPlaces[1].name == "Elwynn Forest", "discard keeps the original custom place")

-- Each primary location has its own list. Switching categories must never
-- retain another category's map ID or accept a stale item from the old menu.
do
    bags = { [0] = { 7080, 7081 } }
    load({ items = {
        { id = 7080, environment = "instance", instanceName = "Sunken Temple", instanceID = 109,
            extraPlaces = { { category = "zone", name = "Tanaris", negative = true } } },
        { id = 7081, environment = "instance", instanceID = 76543 },
    } }, 101, 102)
    open()
    click(panel.rows[2].rule)
    assert(editor.kind.text == "Instance #76543" and not editor.pick:IsShown() and not Trink:OptionsDirty(),
        "an unclassified ID-only rule stays intact")
    click(editor.done)
    click(panel.rows[1].rule)
    assert(editor.kind.text == "In a dungeon" and editor.pick.text == "Sunken Temple" and not Trink:OptionsDirty())
    local dungeons = menu(editor.pick)
    assert(dungeons["Dire Maul"] and not dungeons["Warsong Gulch"] and not dungeons["Onyxia's Lair"])
    zone, instanceName, instanceType, instanceID = "Warsong Gulch", "Warsong Gulch", "pvp", 489
    menu(editor.kind)["In a raid"]()
    local draft = Trink.db.items[1]
    assert(draft.instanceCategory == "raid" and not draft.instanceName and not draft.instanceID
        and editor.pick.text == "Choose a raid" and editor.summary.text:find("Select a raid", 1, true))
    dungeons["Dire Maul"]()
    assert(not draft.instanceName and not draft.instanceID)
    local raids = menu(editor.pick)
    assert(raids["Onyxia's Lair"] and not raids["Dire Maul"] and not raids["Warsong Gulch"])
    raids["Onyxia's Lair"]()
    checkSummary(1, "Onyxia's Lair", "Excludes Tanaris")
    menu(editor.kind).PvP()
    checkPvP(true, false)
    assert(draft.instanceName == "All battlegrounds" and not draft.instanceID and draft.instanceCategory == "battleground"
        and editor.pick.text == "All battlegrounds", "default to all maps even while inside Warsong Gulch")
    checkSummary(1, "All battlegrounds", "Excludes Tanaris")
    local bgs = menu(editor.pick)
    assert(bgs.order[1] == "All battlegrounds" and bgs["Warsong Gulch"] and not bgs["Dire Maul"] and not bgs["Onyxia's Lair"])
    bgs["Warsong Gulch"]()
    checkSummary(1, "Warsong Gulch", "Excludes Tanaris")
    menu(editor.kind)["In a dungeon"]()
    assert(not draft.instanceID and not draft.instanceName and editor.pick.text == "Choose a dungeon")
    menu(editor.pick)["Dire Maul"]()
    click(editor.done)
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    open()
    click(panel.rows[1].rule)
    assert(editor.kind.text == "In a dungeon" and editor.pick.text == "Dire Maul"
        and Trink.db.items[1].instanceCategory == "dungeon" and not Trink:OptionsDirty())
    checkSummary(1, "Dire Maul", "Excludes Tanaris")
    click(editor.done)
    Trink:FinishOptions(false)
    zone, subzone, instanceName, instanceType, instanceID = oldZone, oldSubzone, oldInstance, oldType, oldID
end

-- The primary and extra-place pickers both store one all-BG selection.
do
    local all = "All battlegrounds"
    bags = { [0] = { 7080, 7081 } }
    load({ items = {
        { id = 7080, environment = "instance", instanceName = "Warsong Gulch", instanceID = 489 },
        { id = 7081, environment = "places" },
    } }, 101, 102)
    open()
    click(panel.rows[1].rule)
    checkPvP(true, false)
    menu(editor.kind).PvP()
    menu(editor.pick)["Warsong Gulch"]()
    assert(Trink.db.items[1].instanceID == 489 and not Trink:OptionsDirty(), "retain captured ID on reselect")
    menu(editor.pick)[all]()
    assert(editor.pick.text == all and not Trink.db.items[1].instanceID
        and editor.summary.text:find("in all battlegrounds.", 1, true))
    checkSummary(1, all)
    click(editor.done)
    click(panel.rows[2].rule)
    click(editor.tabs.dungeon)
    editor.extraPlace:SetText(all)
    click(editor.add)
    assert(#editor.configured == 0 and editor.feedback.text:find("Battleground tab", 1, true))
    click(editor.tabs.battleground)
    menu(editor.extraPick)[all]()
    assert(editor.extraPlace.text == all and #editor.configured == 0, "wait for Add")
    click(editor.add)
    assert(#editor.configured == 1 and editor.placeRows[1].place.text == all)
    checkSummary(2, all)
    editor.extraPlace:SetText("all BATTLEGROUNDS")
    click(editor.add)
    assert(#editor.configured == 1, "ignore duplicate typed selection")
    chooseMode(mixedPlaces)
    click(editor.tabs.battleground)
    menu(editor.extraPick)["Warsong Gulch"]()
    editor.extraNegative:SetChecked(true)
    click(editor.add)
    assert(editor.summary.text:find("in all battlegrounds except in Warsong Gulch.", 1, true))
    checkSummary(2, all, "Excludes Warsong Gulch")
    checkAction(editor.placeRows[2], "Exclude")
    click(editor.done)
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    local places = Trink.db.items[2].extraPlaces
    assert(Trink.db.items[1].instanceName == all and #places == 2 and places[1].name == all
        and places[1].category == "battleground" and not places[1].instanceID
        and places[2].name == "Warsong Gulch" and places[2].negative, "persist All and the map exception")
end

-- A short list fits directly in the rule sentence. Keep the built-in Argent Dawn areas too.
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
    local lines = checkHint(cell, "in Argent Dawn areas or in Naxxramas, Zul'Gurub or Dire Maul.")
    for _, name in ipairs({ "Western Plaguelands", "Eastern Plaguelands", "Scholomance", "Stratholme",
        "Naxxramas", "Zul'Gurub", "Dire Maul" }) do
        local _, last = lines:find(name, 1, true)
        assert(last and not lines:find(name, last + 1, true), "show " .. name .. " once")
    end
    assert(not GameTooltip.shown and not Trink:OptionsDirty())
end
click(panel.rows[2].rule)
checkMode("Except in selected locations")
checkRuleHints(2, "Equip " .. C_Item.GetItemNameByID(banana)
    .. " in Forest & Grassland areas except in Elwynn Forest or Duskwood.")
chooseMode("No extra locations")
checkSummary(2, "Forest & Grassland")
assert(#Trink.db.items[2].extraPlaces == 0 and #TrinkDB.items[2].extraPlaces == 2,
    "clearing exclusions changes only the draft")
chooseMode("Except in selected locations")
checkSummary(2, "Forest & Grassland", "Excludes 2 zones")
assert(not Trink:OptionsDirty(), "restoring the same exclusions in the editor shouldn't change the saved rule")
click(editor.done)
Trink:FinishOptions(false)

-- The Medallion and Icon have separate item IDs despite sharing a biome.
do
    local medal = 270275
    bags = { [0] = { medal } }
    load(nil, 101, 102)
    openWithBoundBags()
    checkSummary(1, "Forest & Grassland")
    click(panel.rows[1].rule)
    checkRecommended("In a specific biome", "Forest & Grassland")
    click(editor.done)
    Trink:FinishOptions(false)
    load({ recommendationRevision = 2, defaults = { [13] = 101 } }, 101, 102)
    open()
    assert(Trink:AddItem(medal))
    checkSummary(1, "Forest & Grassland")
    assert(Trink:SetDefault(13, medal))
    assert(Trink:SetDefault(13, 101))
    checkSummary(1, "Forest & Grassland")
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    local displaced = TrinkDB.items[1]
    assert(displaced.id == medal and displaced.enabled and Trink:UsesRecommendedRule(displaced),
        "a displaced Medallion keeps its suggested biome on Active after saving and reloading")
    load({ targetDefaultsApplied = true, items = {
        { id = medal, environment = "off", enabled = false, autoStoreInBank = false, slot = 13 }
    } }, 101, 102)
    local row = TrinkDB.items[1]
    assert(row.environment == "forest" and not row.enabled and not row.autoStoreInBank and row.slot == 13,
        "suggest the Medallion's biome on existing unconfigured rows without enabling them")
    row.environment = "off"
    load(TrinkDB, 101, 102)
    assert(TrinkDB.items[1].environment == "off", "keep a later opt-out")
    load({ items = { { id = medal, environment = "zone", zoneName = "Tanaris" } } }, 101, 102)
    assert(TrinkDB.items[1].environment == "zone" and TrinkDB.items[1].zoneName == "Tanaris")
end

-- Cleansed Vilebranch Icon has the same suggested biome as Golden Banana.
local icon = 270276
bags = { [0] = { icon } }
load({ items = { { id = icon, environment = "forest", slot = 14, extraPlaces = {
    { category = "raid", name = "Naxxramas", instanceID = 533 },
    { category = "zone", name = "Elwynn Forest", negative = true },
} } } }, 101, 102)
open()
click(panel.rows[1].rule)
checkRecommended("In a specific biome", "Forest & Grassland")
checkMode(mixedPlaces)
checkTabs(true)
assert(not targetCheck:IsShown() and not slider:IsShown() and not Trink:OptionsDirty())
assert(editor.placeRows[1].place.text == "Naxxramas" and editor.placeRows[2].place.text == "Elwynn Forest")
checkAction(editor.placeRows[1], "Equip")
checkAction(editor.placeRows[2], "Exclude")
assert(Trink:PlanRules({ instanceType = "raid" }, "Naxxramas", 533)[14].id == icon
    and not next(Trink:PlanRules({ forest = true, instanceType = "none", zoneName = "Elwynn Forest" }, "")),
    "recognising an existing Icon must preserve additional raids and exclusions")
chooseMode(alsoPlaces)
checkAction(editor.placeRows[2], "Equip")
chooseMode(mixedPlaces)
checkAction(editor.placeRows[1], "Equip")
checkAction(editor.placeRows[2], "Exclude")
assert(Trink.db.items[1].extraPlaces[1].instanceID == 533 and not Trink:OptionsDirty(),
    "returning to mixed mode preserves signs and instance IDs")
click(editor.done)
Trink:FinishOptions(false)

load(nil, 101, 102)
open()
assert(Trink:AddItem(icon) and Trink.db.items[1].environment == "forest")
click(panel.rows[1].rule)
checkRecommended("In a specific biome", "Forest & Grassland")
menu(editor.kind)["In a specific biome"]()
menu(editor.biome)["Forest & Grassland"]()
checkRecommended("In a specific biome", "Forest & Grassland")
click(editor.biome)
checkCustom()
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
checkRecommended("In a specific biome", "Forest & Grassland")
click(editor.done)
Trink:FinishOptions(false)
assert(TrinkDB.items[1].environment == iconBiome, "discard keeps the Icon's saved custom biome")

-- Target recommendations use the normal editor and can be customised on any
-- non-riding trinket. Test the menu a player sees as well as the fallback cycle.
do
    bags = { [0] = { 269741 } }
    load(nil, 101, 102)
    openWithBoundBags()
    checkSummary(1, "Targeting a Furbolg")
    click(panel.rows[1].rule)
    checkRecommended("Targeting a creature", "Furbolg")
    assert(editor.summary.text:find("Furbolg", 1, true))
    click(editor.done)
    Trink:FinishOptions(false)

    bags = { [0] = { 260205 } }
    load(nil, 101, 102)
    openWithBoundBags()
    checkSummary(1, "Targeting Naga or Satyrs")
    click(panel.rows[1].rule)
    checkRecommended("Targeting a creature", "Naga or Satyr")
    menu(editor.kind)["Targeting a creature type"]()
    assert(editor.biome.text == "Naga or Satyr")
    local species = menu(editor.biome)
    assert(species.Naga and species.Satyr and species["Naga or Satyr"])
    species.Satyr()
    checkCustom()
    checkSummary(1, "Targeting a Satyr")
    click(editor.resetRule)
    checkRecommended("Targeting a creature", "Naga or Satyr")
    click(editor.done)
    Trink:FinishOptions(false)

    bags = { [0] = { 273840, 275347, 10455, 7080, 11122, 274648 } }
    load(nil, 101, 102)
    openWithBoundBags()
    for index, key in ipairs({ "murloc", "undead", "troll" }) do
        local caption = Trink.TARGET_SUMMARIES[key]
        checkSummary(index, caption)
        click(panel.rows[index].rule)
        checkRecommended("Targeting a creature", Trink.TARGET_LABELS[key])
        checkMode("No extra locations")
        assert(editor.conditionLabel.text == "Creature type"
            and not targetCheck:IsShown() and not slider:IsShown())
        local sentence = "Equip " .. C_Item.GetItemNameByID(Trink.db.items[index].id)
            .. " " .. caption:gsub("^Targeting ", "when targeting ") .. " anywhere."
        checkRuleHints(index, sentence, "On cooldown, Trink will re-equip the slot's default if available.")
        assert(GameTooltip.text == "Target" and GameTooltip.allLinesWhite)
        click(editor.done)
    end
    click(panel.rows[4].rule)
    menu(editor.kind)["Targeting a creature type"]()
    local types = menu(editor.biome)
    for _, option in ipairs(Trink.TARGET_TYPES) do assert(types[option.label]) end
    types.Beast()
    checkSummary(4, Trink.TARGET_SUMMARIES.beast)
    assert(editor.biome.text == "Beast")
    checkManualReset()
    click(editor.done)
    for index = 5, 6 do
        click(panel.rows[index].rule)
        local choices = menu(editor.kind)
        assert(not choices["Targeting a creature type"] and not choices["Targeting an enemy player"] and choices.PvP,
            "riding rules already have an enemy target option")
        choices.PvP()
        assert(editor.pick:IsShown() and not editor.pvpWorld:IsShown() and not editor.biome:IsShown(),
            "riding trinkets keep battlegrounds without conflicting enemy-player controls")
        click(editor.resetRule)
        click(editor.done)
    end
    Trink:FinishOptions(true)
    load(TrinkDB, 101, 102)
    open()
    checkSummary(4, Trink.TARGET_SUMMARIES.beast)
    Trink:FinishOptions(false)

    -- An existing Essence setup stays intact. An explicit reset turns its
    -- selected raid and dungeon into limits without enabling or unbanking it.
    local previousName = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function(id)
        return id == 10455 and "Chained Essence of Eranikus" or previousName(id)
    end
    local restricted = "Equip Chained Essence of Eranikus when targeting a Troll in Zul'Gurub or Zul'Farrak."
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
    assert(editor.kind.text == "In a custom list of locations" and not Trink:OptionsDirty())
    checkRuleHints(1, "Equip Chained Essence of Eranikus in Zul'Gurub or Zul'Farrak.")
    click(editor.resetRule)
    checkRecommended("Targeting a creature", "Troll")
    checkMode(onlyPlaces)
    checkSummary(1, Trink.TARGET_SUMMARIES.troll, "Only in 1 raid, 1 dungeon")
    checkRuleHints(1, restricted)
    checkAction(editor.placeRows[1], "Limit to")
    checkAction(editor.placeRows[2], "Limit to")
    menu(editor.kind)["Targeting a creature type"]()
    checkRecommended("Targeting a creature", "Troll")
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
    open()
    click(panel.overrideTabs.disabled)
    click(panel.rows[1].rule)
    checkRuleHints(1, restricted)
    assert(not Trink:OptionsDirty(), "updated tooltips must not modify saved rules")
    Trink:FinishOptions(false)
    C_Item.GetItemNameByID = previousName
end

-- Enemy-player rules apply to open-world PvP. Only zones can narrow the location.
do
    local creature = "Targeting a creature type"
    local onlyZones, exceptZones = "Only in selected zones", "Except in selected zones"
    local function checkPlayerHint(index, condition)
        local sentence = "Equip " .. C_Item.GetItemNameByID(Trink.db.items[index].id)
            .. " before combat when targeting " .. condition .. "."
        checkRuleHints(index, sentence, "On cooldown, Trink will re-equip the slot's default if available.")
        assert(GameTooltip.text == "PvP")
    end
    bags = { [0] = { 7080, 275347 } }
    load(nil, 101, 102)
    openWithBoundBags()
    click(panel.rows[1].rule)
    chooseWorldOnly()
    checkManualReset()
    checkMode("No extra locations")
    assert(editor.summary.text:find("open-world PvP", 1, true),
        "the unrestricted summary should explain where enemy-player rules apply")
    assert(editor.conditionLabel:IsShown() and editor.conditionLabel.text == "Enemy classes"
        and editor.biome:IsShown() and editor.biome.text == "Any class")
    local classes = menu(editor.biome)
    assert(classes.title == "Enemy classes" and #classes.order == 11
        and classes.order[1] == "Any class" and classes.order[2] == "-" and not classes.Undead)
    assert(classes["Any class"].selected())
    for _, class in ipairs({ "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior" }) do
        assert(classes[class].toggle and not classes[class].selected(), "missing enemy class " .. class)
    end
    assert(classes.Hunter.toggle() == nil, "keep the menu's native checkbox refresh response")
    assert(classes.Hunter.selected() and not classes["Any class"].selected())
    checkPlayerHint(1, "an enemy Hunter in open-world PvP")
    classes.Mage.toggle()
    assert(editor.biome.text == "Hunter, Mage" and classes.Hunter.selected() and classes.Mage.selected())
    checkSummary(1, "Targeting 2 enemy classes")
    checkPlayerHint(1, "an enemy Hunter or Mage in open-world PvP")
    classes["Any class"].toggle()
    assert(Trink.db.items[1].environment == "enemyPlayer" and not Trink.db.items[1].extraClasses
        and not classes.Hunter.selected() and not classes.Mage.selected() and classes["Any class"].selected())
    checkSummary(1, "Targeting an enemy player")
    checkPlayerHint(1, "an enemy player in open-world PvP")
    chooseMode(exceptZones)
    menu(editor.extraPick).Westfall()
    click(editor.add)
    local zone = Trink.db.items[1].extraPlaces[1]
    assert(zone.category == "zone" and zone.name == "Westfall" and zone.negative)
    chooseMode(onlyZones)
    assert(not zone.negative)
    chooseMode("Include and exclude zones")
    chooseMode("No extra locations")
    assert(#Trink.db.items[1].extraPlaces == 0)
    checkPlayerHint(1, "an enemy player in open-world PvP")
    classes = menu(editor.biome)
    classes.Warrior.toggle()
    classes.Rogue.toggle()
    classes.Paladin.toggle()
    assert(editor.biome.text == "3 classes selected")
    checkSummary(1, "Targeting 3 enemy classes")
    checkPlayerHint(1, "an enemy Paladin, Rogue or Warrior in open-world PvP")
    click(editor.done)
    classes.Druid.toggle()
    assert(not classes.Druid.selected(), "ignore checkboxes after closing the editor")

    click(panel.rows[2].rule)
    checkRecommended("Targeting a creature", "Undead")
    chooseWorldOnly()
    checkCustom()
    menu(editor.biome).Mage.toggle()
    checkSummary(2, "Targeting an enemy Mage")
    chooseMode(onlyZones)
    assert(editor.tabs.zone:IsShown() and not editor.tabs.battleground:IsShown()
        and not editor.tabs.dungeon:IsShown() and not editor.tabs.raid:IsShown(),
        "only the Zone tab applies to an enemy player")
    menu(editor.extraPick).Westfall()
    click(editor.add)
    checkAction(editor.placeRows[1], "Limit to")
    checkSummary(2, "Targeting an enemy Mage", "Only in Westfall")
    checkPlayerHint(2, "an enemy Mage in Westfall (open-world PvP only)")
    assert(editor.summary.text:find("After use, re-equip", 1, true), "keep after-use details in the editor")
    checkHint(editor.kind, editor.summary.text)
    click(editor.done)
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    open()
    assert(TrinkDB.items[1].environment == "enemyPlayerPALADIN"
        and table.concat(TrinkDB.items[1].extraClasses, ",") == "enemyPlayerROGUE,enemyPlayerWARRIOR"
        and TrinkDB.items[2].environment == "enemyPlayerMAGE" and not TrinkDB.items[2].extraClasses)
    assert(TrinkDB.items[2].extraPlaces[1].category == "zone")
    checkSummary(1, "Targeting 3 enemy classes")
    click(panel.rows[1].rule)
    checkPvP(false, true)
    classes = menu(editor.biome)
    assert(classes.Paladin.selected() and classes.Rogue.selected() and classes.Warrior.selected()
        and not classes["Any class"].selected() and not Trink:OptionsDirty())
    classes.Paladin.toggle()
    assert(editor.biome.text == "Rogue, Warrior" and Trink:OptionsDirty())
    classes.Warrior.toggle()
    assert(editor.biome.text == "Rogue")
    classes.Rogue.toggle()
    assert(editor.biome.text == "Any class" and classes["Any class"].selected())
    Trink:FinishOptions(false)
    open()
    checkSummary(1, "Targeting 3 enemy classes")
    checkSummary(2, "Targeting an enemy Mage", "Only in Westfall")
    click(panel.rows[2].rule)
    checkPvP(false, true)
    checkMode(onlyZones)
    assert(editor.conditionLabel.text == "Enemy classes" and editor.biome.text == "Mage")
    togglePvP(editor.pvpBG)
    checkPvP(true, true)
    checkMode(onlyZones)
    assert(editor.pick.text == "All battlegrounds" and editor.biome.text == "Mage"
        and Trink.db.items[2].extraPlaces[1].name == "Westfall",
        "adding BGs to an existing player rule keeps its class and zone")
    togglePvP(editor.pvpBG)
    assert(not Trink:OptionsDirty(), "undoing the extra branch restores the original player rule")
    classes = menu(editor.biome)
    assert(classes.Mage.selected(), "preserve the saved single-class rule")
    classes.Warlock.toggle()
    checkMode(onlyZones)
    checkSummary(2, "Targeting 2 enemy classes", "Only in Westfall")
    checkPlayerHint(2, "an enemy Mage or Warlock in Westfall (open-world PvP only)")
    click(editor.resetRule)
    assert(not Trink.db.items[2].extraClasses)
    checkRecommended("Targeting a creature", "Undead")
    assert(editor.conditionLabel.text == "Creature type")
    click(editor.done)
    click(panel.rows[1].rule)
    menu(editor.kind)[creature]()
    assert(not Trink.db.items[1].extraClasses)
    local types = menu(editor.biome)
    assert(types.Undead and not types.Mage and not types["Any class"])
    chooseWorldOnly()
    assert(editor.biome.text == "Any class")
    click(editor.resetRule)
    checkSummary(1, "Manual")
    assert(not editor.biome:IsShown() and not editor.conditionLabel:IsShown())
    Trink:FinishOptions(false)
end

-- A saved BG trinket can also target enemy players, without a second item or
-- a second slot preference. Check both ways of returning to a single rule.
do
    local all, map = "All battlegrounds", "Warsong Gulch"
    local both, only = "Battlegrounds & open-world PvP", "Only in selected zones"
    bags = { [0] = { 2820 } }
    load({ items = { { id = 2820, slot = 13, environment = "instance", instanceCategory = "battleground",
        instanceName = map, instanceID = 489, restoreDefault = false } } }, 101, 102)
    open()
    click(panel.rows[1].rule)
    checkPvP(true, false)
    assert(editor.pick.text == map and not Trink:OptionsDirty())
    combat = true
    togglePvP(editor.pvpWorld)
    combat = false
    checkPvP(true, false)
    assert(not Trink:OptionsDirty(), "combat prevents enabling a second PvP branch")
    togglePvP(editor.pvpWorld)
    checkPvP(true, true)
    checkMode("No extra locations")
    local draft = Trink.db.items[1]
    assert(#Trink.db.items == 1 and draft.pvpBattleground.instanceID == 489 and editor.pick.text == map
        and editor.biome.text == "Any class" and not TrinkDB.items[1].pvpBattleground)
    local classes = menu(editor.biome)
    classes.Mage.toggle()
    menu(editor.pick)[all]()
    assert(not draft.pvpBattleground.instanceID and editor.biome.text == "Mage")
    checkSummary(1, both)
    checkRuleHints(1, "Equip " .. C_Item.GetItemNameByID(2820)
        .. " in all battlegrounds or before combat when targeting an enemy Mage in open-world PvP.")
    assert(GameTooltip.text == "PvP")
    menu(editor.biome).Rogue.toggle()
    chooseMode(only)
    menu(editor.extraPick).Westfall()
    click(editor.add)
    menu(editor.pick)[map]()
    checkMode(only)
    assert(editor.summary.text:find(map, 1, true) and editor.summary.text:find("Mage or Rogue", 1, true)
        and editor.summary.text:find("Westfall", 1, true) and panel.rows[1].condition.text == both)
    local maps = menu(editor.pick)
    togglePvP(editor.pvpBG)
    checkPvP(false, true)
    maps[all]()
    checkSummary(1, "Targeting 2 enemy classes", "Only in Westfall")
    assert(not draft.pvpBattleground and not draft.instanceName and not draft.instanceID)
    togglePvP(editor.pvpBG)
    checkPvP(true, true)
    assert(editor.pick.text == map, "reopening the BG section keeps the map")
    classes = menu(editor.biome)
    togglePvP(editor.pvpWorld)
    checkPvP(true, false)
    classes.Paladin.toggle()
    checkSummary(1, map)
    assert(draft.environment == "instance" and not draft.pvpBattleground and not draft.extraClasses
        and #(draft.extraPlaces or {}) == 0, "no target or zone limits on the battleground branch")
    togglePvP(editor.pvpWorld)
    checkPvP(true, true)
    checkMode(only)
    assert(editor.biome.text == "Mage, Rogue" and draft.extraPlaces[1].name == "Westfall",
        "reopening the world section keeps the class picks and zones")
    click(editor.done)
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    local saved = TrinkDB.items[1]
    assert(#TrinkDB.items == 1 and saved.id == 2820 and saved.slot == 13 and saved.restoreDefault == false
        and saved.environment == "enemyPlayerMAGE" and saved.extraClasses[1] == "enemyPlayerROGUE"
        and saved.extraPlaces[1].name == "Westfall" and saved.pvpBattleground.instanceName == map)
    open()
    click(panel.rows[1].rule)
    checkPvP(true, true)
    checkMode(only)
    assert(editor.pick.text == map and editor.biome.text == "Mage, Rogue" and not Trink:OptionsDirty())
    menu(editor.pick)[all]()
    assert(Trink:OptionsDirty() and saved.pvpBattleground.instanceName == map, "map edits stay in the draft")
    togglePvP(editor.pvpWorld)
    togglePvP(editor.pvpBG)
    checkSummary(1, "Manual")
    assert(not editor.pick:IsShown() and not editor.biome:IsShown() and not editor.locationMode:IsShown())
    Trink:FinishOptions(false)
    open()
    click(panel.rows[1].rule)
    checkPvP(true, true)
    checkMode(only)
    assert(editor.pick.text == map and editor.biome.text == "Mage, Rogue", "discard restores both branches")
    click(editor.resetRule)
    checkSummary(1, "Manual")
    assert(not Trink.db.items[1].pvpBattleground and not Trink.db.items[1].extraClasses
        and not editor.pvpWorld:IsShown() and not editor.pvpBG:IsShown())
    Trink:FinishOptions(false)
end

-- A pre-existing map exception must never become a player zone filter.
do
    load({ items = { { id = 2820, environment = "instance", instanceName = "All battlegrounds",
        extraPlaces = { { category = "battleground", name = "Arathi Basin", negative = true } } } } }, 101, 102)
    open()
    click(panel.rows[1].rule)
    checkPvP(true, false)
    assert(editor.tableBacking:IsShown() and editor.pvpWorld.anchorY < editor.tableBacking.anchorY)
    togglePvP(editor.pvpWorld)
    checkPvP(true, true)
    checkMode("No extra locations")
    assert(editor.summary.text:find("in all battlegrounds except in Arathi Basin or before combat", 1, true))
    chooseMode("Only in selected zones")
    menu(editor.extraPick).Westfall()
    click(editor.add)
    click(editor.done)
    assert(Trink:FinishOptions(true))
    load(TrinkDB, 101, 102)
    open()
    click(panel.rows[1].rule)
    local draft = Trink.db.items[1]
    assert(draft.extraPlaces[1].name == "Westfall" and draft.pvpBattleground.extraPlaces[1].negative
        and draft.pvpBattleground.extraPlaces[1].name == "Arathi Basin")
    togglePvP(editor.pvpWorld)
    assert(#editor.configured == 1 and editor.placeRows[1].place.text == "Arathi Basin")
    togglePvP(editor.pvpBG)
    checkPvP(false, false)
    togglePvP(editor.pvpWorld)
    checkPvP(false, true)
    assert(#editor.configured == 1 and editor.placeRows[1].place.text == "Westfall")
    Trink:FinishOptions(false)
end

-- A new item needs only a required biome to inherit the matching tabs and limits.
-- Snowy locations have a battleground but no matching raids or dungeons.
Trink.REQUIRED_BIOMES[7080] = "snowy"
bags = { [0] = { 7080 } }
load(nil, 101, 102)
openWithBoundBags()
click(panel.rows[1].rule)
checkRecommended("In a specific biome", "Snowy")
checkMode("No extra locations")
chooseMode(onlyPlaces)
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
    and editor.extraPlace.text == "Alterac Valley" and #editor.configured == 0)
assert(#editor.placeOptions.battleground == 1 and editor.placeOptions.battleground[1].value == "Alterac Valley",
    "a required biome still limits the picker to eligible maps")
click(editor.add)
checkAction(editor.placeRows[1], "Limit to")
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
assert(not editor.tabs.raid:IsShown() and editor.locationMode.text == onlyPlaces,
    "choosing the current rule must not change which locations apply")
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
