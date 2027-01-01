-- Check the TR hints against what the player is wearing and carrying.
local carrot, rose, clasp, watch = 11122, 274648, 260308, 2820
local spurs, gloves, boots, belt = 5001, 5002, 5003, 7052
local names = {
    [carrot] = "Carrot on a Stick", [rose] = "The Desert Rose", [clasp] = "Hyjal Postal Clasp",
    [watch] = "Nifty Stopwatch",
}
local enchants = { [spurs] = 464, [gloves] = 930, [boots] = 911 }
local slots = {
    [spurs] = "INVTYPE_FEET", [gloves] = "INVTYPE_HAND", [boots] = "INVTYPE_FEET", [belt] = "INVTYPE_WAIST",
}
zone = "Tanaris"
inventory[13] = rose
bag = { spurs, gloves, boots, belt, carrot, clasp, watch }
function UnitLevel() return 60 end
function UnitClass() return "Shaman", "SHAMAN" end
function C_Item.GetItemNameByID(id) return names[id] or "item " .. id end
function C_Item.GetItemInfoInstant(id) return id, nil, nil, slots[id] or "INVTYPE_TRINKET" end
function C_Container.GetContainerItemInfo() return { isBound = true } end
function C_Container.GetContainerItemLink(bagID, slot)
    local id = C_Container.GetContainerItemID(bagID, slot)
    if id then return "item:" .. id .. ":" .. (enchants[id] or 0) end
end
TrinkDB = {
    travelMount = true, travelRun = true, travelSwim = true,
    items = {
        { id = carrot, enabled = true, environment = "mounted" },
        { id = rose, enabled = true, environment = "desert", mountedOnly = true },
        { id = clasp, enabled = true, environment = "movement" },
        { id = watch, enabled = true, environment = "off" },
    },
}
frame.script(frame, "ADDON_LOADED", "Trink")
SlashCmdList.TRINK("")
local panel, tabs = TrinkOptions, TrinkOptions.overrideTabs
local function click(button, checked)
    assert(button:IsShown() and button:IsEnabled(), "control unavailable " .. button:GetText())
    if checked ~= nil then button:SetChecked(checked) end
    button.scripts.OnClick(button)
end
local function gearRow(id)
    for _, row in ipairs(panel.gearRows) do
        if row:IsShown() and row.gear.id == id then return row end
    end
    error("No row for " .. id)
end
local function checkBadge(id, expected, hint)
    local row = gearRow(id)
    local badge = row.trinket
    assert(badge:IsShown() and badge.icon.texture == 136229 and not badge.text)
    assert(badge.icon.width == 16 and badge.icon.height == 16 and badge.icon.width < row.art.width)
    assert(badge.width > badge.icon.width and badge.height > badge.icon.height)
    assert(panel.featureHeading.anchorX == 25 + badge.anchorX
        and row.name.anchorX + row.name.width <= badge.anchorX
        and badge.anchorX + badge.width <= row.rule.anchorX, "TR must fit under + between the name and rule")
    badge.scripts.OnEnter(badge)
    assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == badge)
    assert(GameTooltip.text == "|T136229:22:22|t  Travel trinkets")
    if badge.gearState ~= "ready" then
        assert(not GameTooltip.lines:find("Trink will equip", 1, true), "Only promise a swap for a ready pairing")
    end
    if hint then
        assert(GameTooltip.lines:find(hint, 1, true) and badge.icon.desaturated, GameTooltip.lines)
    elseif expected[rose] then
        local label = expected[carrot] and "these trinkets" or "this trinket"
        assert(GameTooltip.lines:find("Trink will equip " .. label .. " with item " .. id .. ".", 1, true), GameTooltip.lines)
        assert(not badge.icon.desaturated)
    else
        assert(GameTooltip.lines:find("fastest available combination", 1, true), GameTooltip.lines)
        assert(badge.icon.desaturated)
    end
    local found = {}
    for _, line in ipairs(GameTooltip.doubleLines) do
        local matched
        for trinket, status in pairs(expected) do
            if line[1]:find(names[trinket], 1, true) then
                assert(not found[trinket] and line[1]:find("|T", 1, true), "one icon per trinket")
                assert(line[2] == status, names[trinket] .. " status " .. tostring(line[2]))
                found[trinket], matched = true, true
            end
        end
        assert(matched, "unrelated trinket on this gear row: " .. line[1])
    end
    for trinket in pairs(expected) do assert(found[trinket], "Missing " .. names[trinket]) end
    badge.scripts.OnLeave(badge)
    assert(not GameTooltip:IsShown())
end

local function trinketBadge(id)
    for _, row in ipairs(panel.rows) do
        if row:IsShown() and Trink.db.items[row.index].id == id then return row.ride end
    end
    error("No trinket row for " .. id)
end
assert(not trinketBadge(watch):IsShown(), "a manual Stopwatch in bags has no travel pairing")
assert(trinketBadge(carrot).gearState == "ready" and #trinketBadge(carrot).gear == 2)
local ridingBadge = trinketBadge(carrot)
assert(ridingBadge.icon.texture == 132536 and ridingBadge.icon.width == 16)
ridingBadge.scripts.OnEnter(ridingBadge)
assert(GameTooltip.text == "|T132536:22:22|t  Travel Gear")
assert(GameTooltip.lines:find("Trink will equip this gear with Carrot on a Stick.", 1, true), GameTooltip.lines)
local bonuses = {}
for _, line in ipairs(GameTooltip.doubleLines) do
    assert(not line[2]:find("In bags", 1, true))
    bonuses[line[2]] = line[1]
end
assert(bonuses["+4%"]:find("Mithril Spurs", 1, true) and bonuses["+2%"]:find("Riding Skill", 1, true))
ridingBadge.scripts.OnLeave(ridingBadge)
assert(trinketBadge(clasp).gearState == "none" and #trinketBadge(clasp).gear == 2)

-- Only the enchant on Outrider's Gloves stacks with an active Carrot.
do
    local hand = { id = 287010, slot = 10, gearKey = "hand", travelKey = "outrider",
        mounted = 5, enchant = 930, enchanted = true }
    local travel = { rows = { { item = hand, carried = true } },
        gear = { carrot = {}, outrider = hand, ridingSkill = hand } }
    local info = Trink:TravelBadgeStatus(travel, carrot)
    assert(info[1].active and info[1].status == "+2%", "show only the stacking glove bonus")
end

-- Two identical rings have separate rows even when the total groups them together.
do
    local function ring(key)
        return { id = 285089, gearKey = key, travelKey = "roamer", ring = true, run = 3 }
    end
    local first, second = ring("first"), ring("second")
    first.second = second
    local rows = { { item = first, carried = true }, { item = second, carried = true } }
    local gear = { previewZone = "Dustwallow Marsh", roamer = first, clasp = {},
        watch = { equipped = true }, inverted = { equipped = true } }
    local travel = { rows = rows, gear = gear }
    local info = Trink:TravelBadgeStatus(travel, clasp)
    assert(info[1].status == "+3%" and info[2].status == "+3%")
    Trink:LinkTravelTrinkets(rows, gear, travel.preview)
    local linked = rows[1].trinkets
    assert(linked[1].status == "+5%" and linked[2].status == "+40%" and linked[3].status == "+200%")
    assert(travel.preview.runTotal == 11, "on-use boosts must stay out of passive totals")
end
click(tabs.gear)
assert(panel.featureHeading:GetText() == "+" and panel.featureHeading:IsShown() and panel.featureHeadingHit:IsShown())
local riding = { [carrot] = "+3%", [rose] = "+7%" }
checkBadge(spurs, riding)
checkBadge(gloves, riding)
-- The Clasp competes with these two bonuses. A Manual Stopwatch is not planned.
checkBadge(boots, { [clasp] = "Alternative" })
checkBadge(belt, { [clasp] = "Alternative" })
assert(not Trink:OptionsDirty(), "hovering should leave the gear and trinket rules untouched")
click(panel.travel.toggle, false)
checkBadge(boots, {}, "Auto-equip travel gear is off.")
click(tabs.enabled)
local tg = trinketBadge(carrot)
tg.scripts.OnEnter(tg)
assert(tg.gearState == "off" and #GameTooltip.doubleLines == 0
    and GameTooltip.lines:find("Auto-equip travel gear is off.", 1, true))
tg.scripts.OnLeave(tg)
click(tabs.gear)
click(panel.travel.toggle, true)

-- Turning off automatic trinket swaps must not hide the item the player is wearing.
click(tabs.enabled)
click(panel.autoToggle, false)
click(tabs.gear)
checkBadge(gloves, { [rose] = "Equipped" }, "Auto-equip trinkets is off.")
checkBadge(belt, {}, "Auto-equip trinkets is off.")
click(tabs.enabled)
click(panel.autoToggle, true)
assert(Trink.db.items[panel.rows[1].index].id == carrot)
click(panel.rows[1].enabled, false)
click(tabs.gear)
checkBadge(spurs, { [rose] = "+7%" })

-- Reused rows must lose the TR badge on Disabled and regain it on the active tab.
click(gearRow(gloves).enabled, false)
click(tabs.disabled)
assert(not panel.featureHeading:IsShown() and not panel.featureHeadingHit:IsShown())
assert(not gearRow(gloves).trinket:IsShown())
click(gearRow(gloves).enabled, true)
click(tabs.gear)
assert(panel.featureHeading:IsShown())
checkBadge(gloves, { [rose] = "+7%" })
print("Travel Gear TR badges: activity, equipped and carried trinkets, draft switches and row reuse passed.")
