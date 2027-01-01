-- Exercise the real secure button hooks, menu callbacks, event handlers and planner.
advance(5)
local first, second = Trink.barButtons[13], Trink.barButtons[14]
local barEvents
for _, widget in ipairs(widgets) do
    if widget.events and widget.events.MODIFIER_STATE_CHANGED and widget.events.DISPLAY_SIZE_CHANGED then
        barEvents = widget
    end
end
assert(barEvents and frame.events.UNIT_SPELLCAST_SUCCEEDED)
local oldMenu, oldBags, oldTooltip = MenuUtil, C_Container, C_TooltipInfo
local oldTemplates, oldTexture = MenuTemplates, C_Texture
local oldItem, oldCursor, oldSpell = C_Item.GetItemInfoInstant, GetCursorInfo, C_Item.GetItemSpell
local oldEquip = C_Item.EquipItemByName
local menu, scans, locked, cursor
local one, two, passive, weapon, unknown = 6201, 6202, 6203, 6204, 6205
local talisman = 1490
local function setup()
    advance(4)
    water, submerged, mounted, combat, taxi, deadOrGhost = false, false, false, false, false, false
    zone, subzone, instanceName, instanceType, instanceID = "Tanaris", "", "", "none", nil
    TrinkDB = { enabled = true, items = {}, defaults = { [13] = 200, [14] = 100 },
        showSwapReports = false }
    cooldowns = { [13] = { 0, 0, 1 }, [14] = { 0, 0, 1 } }
    inventory, inventoryLinks = { [13] = 200, [14] = 100 }, {}
    bag = { two, passive, weapon, one, unknown }
    menu, scans, locked, cursor = nil, 0, nil, nil
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(2)
end
function GetCursorInfo() return cursor end
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
    GetContainerItemID = function(_, i) return bag[i] end,
    GetContainerItemInfo = function(_, i) return { isLocked = locked == bag[i] } end,
}
C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, id == weapon and "INVTYPE_WEAPON" or "INVTYPE_TRINKET"
end
C_Item.GetItemSpell = function(id)
    scans = scans + 1
    if id == one or id == two or id == weapon or id == talisman then return "Spell "..id, id + 100 end
end
C_TooltipInfo = { GetItemByID = function(id)
    return { lines = { { leftText = "Item" }, { leftText = id == unknown and "Use: A test" or "Equip: A test" } } }
end }
MenuTemplates = { AttachBasicButton = function(row, width, height)
    local star = CreateFrame("Button", nil, row)
    star:SetSize(width, height)
    function star:AttachTexture()
        self.icon = self:CreateTexture()
        function self.icon:SetDesaturated(value) self.desaturated = value end
        return self.icon
    end
    row.star = star
    return star
end }
local menuX, menuY = 140, 530
MenuUtil = { CreateContextMenu = function(owner, build)
    menu = CreateFrame("Frame")
    menu.owner, menu.buttons, menu.titles, menu.dividers = owner, {}, {}, {}
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", menuX, menuY)
    function menu:GetPoint(index)
        assert(index == nil or index == 1)
        return self.point, self.relative, self.relativePoint, self.anchorX, self.anchorY
    end
    function menu:CreateTitle(label) table.insert(self.titles, label) end
    function menu:CreateDivider() table.insert(self.dividers, #self.buttons) end
    function menu:CreateButton(label, pick)
        local option = { label = label, pick = pick, enabled = true }
        function option:SetTooltip(fn) self.tooltip = fn end
        function option:SetEnabled(value) self.enabled = value end
        function option:AddInitializer(init)
            local row = CreateFrame("Button")
            row.fontString = row:CreateFontString()
            row.fontString:SetText(label)
            row.fontString.GetUnboundedStringWidth = row.fontString.GetStringWidth
            local width, height = init(row, self, menu)
            assert(width >= row.fontString:GetStringWidth() + 18 and height >= 18)
            self.star = row.star
        end
        self.buttons[#self.buttons+1] = option
        return option
    end
    build(owner, menu)
    return menu
end }
local function open(button)
    menu = nil
    button.scripts.PostClick(button, "RightButton", true)
    return menu
end
local function option(button, id)
    local label = id and "item "..id or "Return to normal"
    for _, entry in ipairs(open(button).buttons) do
        if entry.label:find(label, 1, true) then return entry end
    end
    error("Missing option "..label)
end
local function choose(button, id, entry)
    local choice = entry or option(button, id)
    choice.pick()
    assert(Trink.pending and Trink.pending.slot == button.slot and inventory[button.slot] == id)
    frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", button.slot)
    advance(1)
    assert(Trink:OnUsePick(button.slot) and not Trink.pending)
end
local function cast(id, unit)
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", unit or "player", "cast", id+100)
    advance(1.5)
end
local function cooldown()
    barEvents.script(barEvents, "BAG_UPDATE_COOLDOWN")
    advance(1)
end

-- Starring a bag item is independent of picking it, of the open options
-- draft, and of the character's enabled/disabled rule list.
do
    setup()
    local oldRefresh, refreshes = Trink.RefreshItemBadges, 0
    Trink.RefreshItemBadges = function() refreshes = refreshes + 1 end
    C_Texture = { GetAtlasInfo = function() return {} end }
    bag = { two, one, talisman, talisman, passive }
    local choices = open(first)
    assert(#choices.buttons == 3 and #choices.titles == 1, "deduplicate on-use items before grouping")
    local star = choices.buttons[3].star
    assert(star.icon.atlas == "auctionhouse-icon-favorite-off")
    star.scripts.OnEnter(star)
    assert(GameTooltip.text == "Add to Favourites" and GameTooltip.allLinesWhite)
    star.scripts.OnClick(star, "RightButton")
    assert(not next(TrinkDB.favourites) and refreshes == 0 and menu == choices)
    local before = scans
    menuX, menuY = 375, 430 -- The cursor is on the star, away from the original menu anchor.
    star.scripts.OnClick(star, "LeftButton")
    assert(menu.owner == first and #menu.points == 1 and menu.point == "TOPLEFT" and menu.relative == UIParent
        and menu.relativePoint == "BOTTOMLEFT" and menu.anchorX == 140 and menu.anchorY == 530,
        "the refreshed menu must stay anchored at its original position")
    assert(scans == before and not GameTooltip:IsShown(), "regroup without rescanning bags or leaving a stale tooltip")
    assert(menu.titles[2] == "Favourites" and menu.titles[3] == "Other trinkets" and menu.dividers[1] == 1
        and menu.buttons[1].label:find("item "..two, 1, true), "the first favourite moves up in one click")
    star = menu.buttons[1].star
    star.scripts.OnEnter(star)
    assert(star.icon.atlas == "auctionhouse-icon-favorite" and GameTooltip.text == "Remove from Favourites")
    assert(TrinkDB.favourites[two] and refreshes == 1 and not Trink.pending
        and not next(TrinkDB.onUseSlots) and inventory[13] == 200 and inventory[14] == 100)
    star.scripts.OnLeave(star)
    assert(not GameTooltip:IsShown())
    choices = open(second)
    assert(choices.titles[2] == "Favourites" and choices.titles[3] == "Other trinkets"
        and choices.dividers[1] == 1 and choices.buttons[1].label:find("item "..two, 1, true))
    assert(choices.buttons[1].star.icon.atlas == "auctionhouse-icon-favorite")
    assert(choices.buttons[2].label:find("item "..talisman, 1, true))
    Trink:BeginOptions()
    C_Texture = nil
    star = option(first, talisman).star
    assert(star.icon.atlas == "friendslist-favorite" and star.icon.desaturated)
    star.scripts.OnClick(star, "LeftButton")
    assert(TrinkDB.favourites[talisman] and not menu.buttons[1].star.icon.desaturated and not Trink:OptionsDirty())
    assert(#TrinkDB.items == 0 and #Trink.db.items == 0 and TrinkDB.defaults[13] == 200)
    before = scans
    star = menu.buttons[3].star
    star.scripts.OnClick(star, "LeftButton")
    assert(menu.buttons[1].label:find("item "..one, 1, true) and menu.titles[2] == "Favourites"
        and #menu.titles == 2 and #menu.dividers == 0,
        "the newest favourite appears above earlier names and hides the empty other group")
    star = menu.buttons[1].star
    star.scripts.OnClick(star, "LeftButton")
    assert(menu.buttons[3].label:find("item "..one, 1, true) and menu.titles[3] == "Other trinkets"
        and menu.dividers[1] == 2 and scans == before and not Trink.pending,
        "unstarring immediately restores the other group")
    Trink:FinishOptions(false)
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(2)
    choices = open(first)
    assert(choices.dividers[1] == 2 and choices.buttons[1].label:find("item "..talisman, 1, true)
        and choices.buttons[2].label:find("item "..two, 1, true), "reload preserves sorted favourites")
    -- Ignore a stale click if combat started while the menu was open.
    combat = true
    star = choices.buttons[1].star
    star.scripts.OnClick(star, "LeftButton")
    combat = false
    assert(TrinkDB.favourites[talisman])
    locked = talisman
    assert(not option(first, talisman).star:IsEnabled())
    locked = nil
    bag = { two, one, talisman }
    choose(second, talisman)
    assert(not open(second).buttons[1].star and TrinkDB.favourites[talisman], "no star on Return to normal")
    cast(talisman)
    assert(inventory[14] == 100 and TrinkDB.favourites[talisman] and #TrinkDB.items == 0)
    star = option(second, talisman).star
    star.scripts.OnClick(star, "LeftButton")
    assert(not TrinkDB.favourites[talisman] and TrinkDB.favourites[two] and not Trink.pending)
    assert(menu.owner == second and menu.dividers[1] == 1 and menu.buttons[2].label:find("item "..talisman, 1, true)
        and menu.buttons[3].label:find("item "..one, 1, true), "unstarred trinkets return to alphabetical order")
    star = option(first, two).star
    star.scripts.OnClick(star, "LeftButton")
    assert(not next(TrinkDB.favourites) and #menu.titles == 1 and #menu.dividers == 0)
    star = menu.buttons[3].star
    star.scripts.OnClick(star, "LeftButton")
    assert(TrinkDB.favourites[two] and not Trink.pending)
    choose(first, two, menu.buttons[1])
    cast(two)
    assert(inventory[13] == 200, "the refreshed row equips the correct item until used")
    Trink.RefreshItemBadges = oldRefresh
end

-- Manual rows are independent of favourites and only carried on-use items are selectable.
do
    setup()
    bag = { talisman, one, passive }
    Trink:BeginOptions()
    assert(Trink:AddItem(talisman))
    assert(Trink:AddItem(one))
    assert(Trink:AddItem(passive))
    Trink.db.items[2].enabled = false
    assert(Trink:FinishOptions(true))
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(2)
    assert(TrinkDB.items[1].id == talisman and TrinkDB.items[1].enabled
        and TrinkDB.items[1].environment == "off" and not next(TrinkDB.favourites))
    assert(inventory[13] == 200 and inventory[14] == 100 and #open(first).buttons == 2)

    local star = option(first, one).star
    star.scripts.OnClick(star, "LeftButton")
    bag = { talisman, passive }
    local choices = open(first)
    assert(#choices.buttons == 1 and #choices.titles == 1, "no banked favourite or passive in the picker")
    choose(first, talisman)
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(2)
    assert(Trink:OnUsePick(13) and inventory[13] == talisman)
    cast(talisman)
    assert(not Trink:OnUsePick(13) and inventory[13] == 200 and inventory[14] == 100)
    assert(TrinkDB.items[1].environment == "off" and not TrinkDB.items[2].enabled and TrinkDB.favourites[one])
    bag[#bag+1] = one
    choices = open(second)
    assert(choices.titles[2] == "Favourites" and choices.buttons[1].label:find("item "..one, 1, true))
end

-- Removing a Manual row is a draft edit. Explicit star clicks still take effect immediately.
do
    setup()
    bag = { talisman, one }
    local function toggleStar(id)
        local star = option(first, id).star
        star.scripts.OnClick(star, "LeftButton")
    end
    assert(Trink:AddItem(talisman) and TrinkDB.items[1].environment == "off")
    toggleStar(talisman)
    Trink:BeginOptions()
    Trink:RemoveItem(1)
    assert(option(first, talisman).star.icon.desaturated and TrinkDB.favourites[talisman],
        "X should unstar the draft only")
    toggleStar(one)
    assert(Trink:FinishOptions(false) and not option(first, talisman).star.icon.desaturated
        and TrinkDB.favourites[one], "discard restores the removed favourite and keeps unrelated clicks")

    Trink:BeginOptions()
    Trink:RemoveItem(1)
    toggleStar(talisman)
    assert(TrinkDB.favourites[talisman] and not option(second, talisman).star.icon.desaturated,
        "re-starring immediately overrides the pending removal in both menus")
    toggleStar(one)
    assert(Trink:FinishOptions(true) and #TrinkDB.items == 0 and TrinkDB.favourites[talisman]
        and not TrinkDB.favourites[one], "saving the removal must respect explicit star changes")
end

setup()
assert(not next(TrinkDB.favourites), "a different character starts with no favourites")
first.scripts.OnEnter(first)
assert(GameTooltip.lines:find("Right-click to choose an on-use trinket.", 1, true))
first.scripts.OnLeave(first)
first.scripts.PostClick(first, "LeftButton", true)
assert(not menu and scans == 0, "left-click should not scan or open the picker")
local oldCooldown = C_Item.GetItemCooldown
C_Item.GetItemCooldown = function(id)
    if id == two then return GetTime(), 75, true end
    return 0, 0, true
end
local m = open(first)
C_Item.GetItemCooldown = oldCooldown
assert(m.owner == first and #m.buttons == 3 and m.titles[1]:find("Slot 1"))
assert(m.buttons[2].label:find("1:15", 1, true), "remaining cooldown at menu open")
assert(m.buttons[1].label:find("item 6201") and m.buttons[2].label:find("item 6202")
    and m.buttons[3].label:find("item 6205"), "only on-use trinkets in name order")
m.buttons[1].tooltip(GameTooltip)
assert(not GameTooltip.link and GameTooltip.text == "item "..one
    and GameTooltip.lines:find("Equip: A test", 1, true), "no equipped comparisons in the trinket picker")
local stale = m.buttons[1]
bag[4], bag[2] = bag[2], bag[4]
stale.pick()
assert(not Trink.pending and inventory[13] == 200, "a moved bag slot must not equip the wrong item")
locked = one
assert(not option(first, one).enabled)
locked = nil
local target = option(first, one)
combat = true
target.pick()
assert(not open(first) and not Trink.pending)
first.scripts.OnEnter(first)
assert(not GameTooltip.lines:find("Right-click", 1, true))
first.scripts.OnLeave(first)
combat = false
local function blocked()
    target.pick()
    assert(not Trink.pending and inventory[13] == 200 and not Trink:OnUsePick(13))
end
deadOrGhost = true; blocked(); deadOrGhost = false
Trink.looting = true; blocked(); Trink.looting = nil
Trink.bankTransfer = {}; blocked(); Trink.bankTransfer = nil
Trink.ridingGearPending = {}; blocked(); Trink.ridingGearPending = nil
Trink.weaponPending = {}; blocked(); Trink.weaponPending = nil
taxi = true; blocked(); taxi = false
cursor = "item"; blocked(); cursor = nil
UnitChannelInfo = function() return "Channel" end; blocked(); UnitChannelInfo = function() end
C_Item.EquipItemByName = function() end
target.pick()
advance(2)
assert(not Trink:OnUsePick(13) and inventory[13] == 200, "failed equip must not pin the slot")
C_Item.EquipItemByName = oldEquip
choose(first, one)
first.mouseOver = true
first.scripts.OnEnter(first)
assert(GameTooltip.lines:find("Equipped until used")
    and GameTooltip.lines:find("Right-click to change or cancel.", 1, true))
combat = true
barEvents.script(barEvents, "PLAYER_REGEN_DISABLED")
assert(GameTooltip.lines:find("Equipped until used") and not GameTooltip.lines:find("Right-click", 1, true))
combat = false
barEvents.script(barEvents, "PLAYER_REGEN_ENABLED")
assert(GameTooltip.lines:find("Right-click to change or cancel.", 1, true))
first.scripts.OnLeave(first)
first.mouseOver = false
cooldowns[13] = { GetTime(), 30, 1 }
cooldown()
first.scripts.PreClick(first, "LeftButton")
cooldown()
cast(one, "target")
cast(two)
assert(Trink:OnUsePick(13), "equip cooldown, failed click and unrelated casts must not release")
local before = scans
advance(35)
cooldowns[13] = { 0, 0, 1 }
first.scripts.PreClick(first, "LeftButton")
cooldown()
assert(Trink:OnUsePick(13) and scans == before, "no use on a bare click and no background bag scans")
frame.script(frame, "ADDON_LOADED", "Trink")
advance(2)
assert(inventory[13] == one and Trink:OnUsePick(13), "hold survives reload")

-- The other slot remains under automatic control when the preferred PvP gear changes.
Trink.db.items = {
    { id = 500, enabled = true, slot = 13, slotMode = "fixed", environment = "instance",
        instanceName = "Warsong Gulch" },
    { id = 501, enabled = true, slot = 14, slotMode = "fixed", environment = "instance",
        instanceName = "Warsong Gulch" },
}
bag[#bag+1], bag[#bag+2] = 500, 501
instanceType, instanceName = "pvp", "Warsong Gulch"
frame.script(frame, "ZONE_CHANGED_NEW_AREA")
advance(3)
assert(inventory[13] == one and inventory[14] == 501, "temporary selection wins only its own BG slot")
choose(second, two)
combat = true
frame.script(frame, "PLAYER_REGEN_DISABLED")
cast(one)
assert(not Trink:OnUsePick(13) and inventory[13] == one and Trink:OnUsePick(14))
combat = false
frame.script(frame, "PLAYER_REGEN_ENABLED")
advance(3)
assert(inventory[13] == 500 and inventory[14] == two, "restore current BG rule after combat")
frame.script(frame, "LOOT_READY")
cast(two)
assert(inventory[14] == two)
frame.script(frame, "LOOT_CLOSED")
advance(2)
assert(inventory[14] == 501 and #TrinkDB.items == 2 and TrinkDB.defaults[13] == 200)

setup()
choose(first, one)
cast(one)
assert(inventory[13] == 200 and not Trink:OnUsePick(13), "restore the default after use outside combat")
choose(second, one)
SlashCmdList.TRINK("forget")
advance(2)
assert(inventory[14] == one and not Trink:OnUsePick(14), "forget releases the slot without a swap")

setup()
Trink.db.defaults = {}
choose(second, one)
choose(second, two)
option(second, nil).pick()
advance(3)
assert(inventory[14] == 100 and not Trink:OnUsePick(14), "cancel restores original displaced item")
choose(first, unknown)
first.scripts.PreClick(first, "LeftButton")
second.scripts.PreClick(second, "LeftButton")
cooldowns[13] = { GetTime(), 20, 1 }
cooldown()
assert(Trink:OnUsePick(13), "the other slot's shared cooldown must not release a failed click")
advance(21)
cooldowns[13] = { 0, 0, 1 }
first.scripts.PreClick(first, "LeftButton")
cooldowns[13] = { GetTime(), 1.5, 1 }
cooldown()
assert(Trink:OnUsePick(13), "global cooldown is not a use")
advance(2)
cooldowns[13] = { 0, 0, 1 }
first.scripts.PreClick(first, "LeftButton")
cooldowns[13] = { GetTime(), 120, 1 }
cooldown()
assert(not Trink:OnUsePick(13) and inventory[13] == 200, "confirmed click cooldown fallback")
choose(second, one)
inventory[14] = 700
frame.script(frame, "PLAYER_EQUIPMENT_CHANGED", 14)
advance(2)
assert(not Trink:OnUsePick(14) and inventory[14] == 700, "respect outside gear changes")
bag = { passive, weapon }
assert(#open(first).buttons == 0 and menu.titles[2]:find("No on%-use trinkets"))

-- A timed Use effect can have no readable player buff. The cooldown is a separate duration.
do
    local tooltip, auras = C_TooltipInfo.GetItemByID, C_UnitAuras
    C_UnitAuras = { GetAuraDataByIndex = function() end, GetUnitAuras = function() return {} end }
    C_TooltipInfo.GetItemByID = function(id)
        if id ~= one and id ~= unknown then return tooltip(id) end
        return { lines = { { leftText = "Item" },
            { leftText = "Use: Increases your agility for 20 sec. (5 Min Cooldown)" } } }
    end
    for _, id in ipairs({ one, unknown }) do
        setup()
        choose(first, id)
        local used = GetTime()
        if id == one then
            cast(id)
        else
            first.scripts.PreClick(first, "LeftButton")
            cooldowns[13] = { used, 300, 1 }
            cooldown()
        end
        advance(used + 19.9 - GetTime())
        assert(inventory[13] == id and Trink:OnUsePick(13), "keep the item through its 20-second effect")
        advance(1.5)
        assert(inventory[13] == 200 and not Trink:OnUsePick(13), "restore after the effect, not the cooldown")
    end

    setup()
    choose(first, one)
    cast(one)
    choose(first, two)
    advance(21)
    assert(inventory[13] == two and Trink:OnUsePick(13), "an old effect timer must not release a later choice")
    cast(two)
    C_TooltipInfo.GetItemByID, C_UnitAuras = tooltip, auras
end

-- The Inverted Stopwatch is selected manually. Its buff lasts two seconds
-- longer than Nifty's, even when the tooltip doesn't include the duration.
do
    local inverted, spell = 278975, 1309283
    local previous = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == inverted then return "!deepS", spell end
        return previous(id)
    end
    setup()
    bag = { inverted, two }
    choose(first, inverted)
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
    advance(11.9)
    assert(inventory[13] == inverted and Trink:OnUsePick(13), "keep the full backpedal boost")
    advance(1.5)
    assert(inventory[13] == 200 and not Trink:OnUsePick(13), "release the Inverted Stopwatch after use")
    C_Item.GetItemSpell = previous
end

-- Mirage Mirror's tooltip can be private. Keep the entire effect even after a
-- zone change, then respect combat. A longer, visible buff extends the hold.
do
    local mirror, spell = 277844, 1302833
    local getSpell, tooltip, auras = C_Item.GetItemSpell, C_TooltipInfo.GetItemByID, C_UnitAuras
    local oldSecret, hidden = issecretvalue, {}
    issecretvalue = function(value) return rawequal(value, hidden) end
    C_Item.GetItemSpell = function(id)
        if id == mirror then return "Mirage Mirror", spell end
        return getSpell(id)
    end
    C_TooltipInfo.GetItemByID = function(id)
        if id == mirror then return { lines = { hidden, { leftText = hidden } } } end
        return tooltip(id)
    end
    setup()
    bag = { mirror, two }
    choose(first, mirror)
    local used = GetTime()
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
    advance(3)
    zone = "Badlands"
    frame.script(frame, "ZONE_CHANGED_NEW_AREA")
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "duplicate", spell)
    advance(6.99)
    assert(inventory[13] == mirror and Trink:OnUsePick(13), "Mirage Mirror must get the full ten seconds")
    combat = true
    frame.script(frame, "PLAYER_REGEN_DISABLED")
    advance(.5)
    assert(inventory[13] == mirror and not Trink:OnUsePick(13), "duplicate confirmation must not extend the effect")
    combat = false
    frame.script(frame, "PLAYER_REGEN_ENABLED")
    advance(1.5)
    assert(inventory[13] == 200 and GetTime() < used + 13, "restore after combat")

    setup()
    bag = { mirror, two }
    choose(second, mirror)
    local expires = GetTime() + 14
    C_UnitAuras = { GetAuraDataByIndex = function(_, index)
        if index == 1 then return hidden end
        if index == 2 and GetTime() < expires then return { spellId = spell, expirationTime = expires } end
    end }
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spell)
    advance(13.99)
    assert(inventory[14] == mirror and Trink:OnUsePick(14), "a hidden aura must not mask the extended effect")
    advance(1.5)
    assert(inventory[14] == 100 and not Trink:OnUsePick(14), "restore after the longer aura expires")
    C_Item.GetItemSpell, C_TooltipInfo.GetItemByID, C_UnitAuras, issecretvalue = getSpell, tooltip, auras, oldSecret
end

-- Reload after activation must use the remaining time rather than waiting for a second cast.
do
    local server = GetServerTime
    GetServerTime = function() return 100000 + math.floor(GetTime()) end
    setup()
    inventory[13], bag = one, { 200, two }
    TrinkDB.managed[13] = one
    TrinkDB.onUseSlots[13] = { id = one, previous = 200, spellID = one + 100, effectExpires = GetServerTime() + 5 }
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(4.99)
    assert(inventory[13] == one and Trink:OnUsePick(13), "reload must keep the remaining effect")
    advance(1.5)
    assert(inventory[13] == 200 and not Trink:OnUsePick(13), "reload should finish the original use")

    setup()
    inventory[14], bag = two, { 100 }
    TrinkDB.managed[14] = two
    TrinkDB.cooldownEffects[14] = { id = two, effectExpires = GetServerTime() + 4 }
    frame.script(frame, "ADDON_LOADED", "Trink")
    advance(3.99)
    assert(inventory[14] == two, "reload also protects a recently used cooldown backup")
    advance(2)
    assert(inventory[14] == 100 and not TrinkDB.cooldownEffects[14], "clear the saved cooldown hold")
    GetServerTime = server
end

-- Spell text can supply the duration when a Use tooltip is missing.
do
    local spells = C_Spell
    C_Spell = { GetSpellDescription = function(id)
        if id == one + 100 then return "You gain an absorption shield for 6 sec." end
    end }
    setup()
    choose(first, one)
    cast(one)
    first.scripts.OnEnter(first)
    assert(GameTooltip.lines:find("Waiting for the effect to end.", 1, true))
    first.scripts.OnLeave(first)
    advance(4.4)
    assert(inventory[13] == one, "honour the use spell's duration")
    advance(1.5)
    assert(inventory[13] == 200)
    choose(second, one)
    cast(one)
    option(second, nil).pick()
    advance(1.5)
    assert(inventory[14] == 100 and not Trink:OnUsePick(14), "Return to normal cancels a timed choice")
    C_Spell = spells
end

-- Smotts' Compass has a passive effect as well as its outdoor treasure search.
do
    local compass, search = 4130, 1317740
    local getSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == compass then return "Other effect", 999888 end
        return getSpell(id)
    end
    setup()
    bag = { compass, one }
    choose(first, compass)
    choose(second, one)
    Trink:OnUsePick(13).spellID = 999888 -- A stale selection saved before the fix.
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 999888)
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "target", "cast", search)
    assert(Trink:OnUsePick(13), "only the player's actual Compass use counts")
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", search)
    advance(2)
    assert(not Trink:OnUsePick(13) and inventory[13] == 200 and Trink:OnUsePick(14),
        "the search spell restores only the temporary Compass slot")

    setup()
    bag = { compass }
    local previous = GetTime() - 10
    choose(second, compass)
    cooldowns[14] = { previous, 180, 1 }
    cooldown()
    assert(Trink:OnUsePick(14), "an old Compass cooldown is not a new use")
    cooldowns[14] = { 0, 0, 1 }
    second.scripts.PreClick(second, "LeftButton")
    cooldowns[14] = { GetTime(), 20, 1 }
    cooldown()
    assert(Trink:OnUsePick(14), "a failed click followed by a shared lock must keep the Compass")
    advance(21)
    cooldowns[14] = { GetTime(), 180, 1 }
    frame.script(frame, "LOOT_READY")
    cooldown()
    assert(not Trink:OnUsePick(14) and inventory[14] == compass,
        "a new Compass cooldown confirms use outside the Trink bar but looting defers the swap")
    frame.script(frame, "LOOT_CLOSED")
    advance(2)
    assert(inventory[14] == 100, "resume normal rules when looting is done")

    setup()
    bag = { compass }
    choose(first, compass)
    first.scripts.PreClick(first, "LeftButton")
    local start = GetTime()
    local oldSecret, hidden = issecretvalue, {}
    issecretvalue = function(value) return rawequal(value, hidden) end
    frame.script(frame, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", hidden)
    assert(Trink:OnUsePick(13), "a hidden spell alone cannot confirm a use")
    C_Item.GetItemCooldown = function(id)
        if id == compass then return start, 180, true end
    end
    cooldown()
    assert(not Trink:OnUsePick(13) and inventory[13] == 200,
        "the item clock can confirm the Compass use when the slot clock hasn't updated")
    C_Item.GetItemCooldown, C_Item.GetItemSpell, issecretvalue = oldCooldown, getSpell, oldSecret
end

MenuUtil, C_Container, C_TooltipInfo = oldMenu, oldBags, oldTooltip
MenuTemplates, C_Texture = oldTemplates, oldTexture
C_Item.GetItemInfoInstant, GetCursorInfo, C_Item.GetItemSpell = oldItem, oldCursor, oldSpell
