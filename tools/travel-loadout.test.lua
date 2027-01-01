local boots, belt, spry, carrot = 5001, 7052, 18411, 11122
local links = { [boots] = "item:5001:911", [belt] = "item:7052:0", [spry] = "item:18411:464" }
bag = { boots, belt, spry, carrot }
local bank = {}
function UnitLevel() return 60 end
function UnitClass() return "Shaman", "SHAMAN" end
local function contents(b) return b == 0 and bag or b == 6 and bank or {} end
function C_Container.GetContainerItemLink(b, s) return links[contents(b)[s]] end
function C_Container.GetContainerItemID(b, s) return contents(b)[s] end
function C_Container.GetContainerNumSlots(b) return #contents(b) end
function C_Container.GetContainerItemInfo() return {isBound = true} end
function C_Container.GetContainerNumFreeSlots(b) return 16 - #contents(b), 0 end
local transfers = 0
function C_Container.UseContainerItem(b, s)
    local dest = b == 0 and bank or bag
    dest[#dest+1] = table.remove(contents(b), s)
    transfers = transfers + 1
end
function C_Item.GetItemInfoInstant(id)
    local slot = id == belt and "INVTYPE_WAIST" or links[id] and "INVTYPE_FEET" or "INVTYPE_TRINKET"
    return id, nil, nil, slot
end
BankFrame = {GetActiveBankType = function() return 0 end}
C_Bank = {FetchPurchasedBankTabIDs = function() return {6} end}
TrinkDB = {items = {{id = 19141, enabled = false}, {id = carrot, enabled = true, environment = "mounted"}},
    travelMount = true, travelRun = true, travelSwim = true}
frame.script(frame, "ADDON_LOADED", "Trink")
Trink:CreateMinimapLauncher()
assert(not TrinkOptions and type(Trink.CreatePanel) == "function")
Trink.launcherBroker.OnClick(Trink.minimapButton, "LeftButton")
local p = TrinkOptions
assert(p and p:IsShown(), "first minimap click must create and show the panel")
local function click(b, checked)
    assert(b:IsShown() and b:IsEnabled(), "control unavailable " .. b:GetText())
    if checked ~= nil then b:SetChecked(checked) end
    b.scripts.OnClick(b)
end
local function find(id)
    for _, row in ipairs(p.gearRows) do
        if row:IsShown() and row.gear.id == id then return row end
    end
end
local tabs = p.overrideTabs
assert(tabs.enabled.selected:IsShown() and tabs.gear.text == "Active Travel Gear (3)" and not Trink:OptionsDirty())
click(tabs.gear)
local c = p.travel
assert(c.header:IsShown() and c.footer:IsShown() and c.footer.point == "BOTTOMLEFT")
assert(p.listViewportHeight >= 3 * 42 and not p.defaultHeading:IsShown() and not p.rows[1]:IsShown())
assert(not p.gearTitle:IsShown() and not p.trinketsTitle:IsShown())
assert(c.totals.run.amount.text == "+8%" and c.totals.swim.amount.text == "+15%")
assert(find(boots).sub.text == "Minor Speed" and find(boots).name.text == "item 5001")
assert(find(spry).sub.text == "Mithril Spurs" and find(spry).bonus.text:find("+4%", 1, true))
assert(not find(carrot), "speed trinkets only appear in the speed summary")
click(c.totals.mounted.parts.carrot)
assert(p.ruleEditor:IsShown() and p.ruleEditor.itemID == carrot)
p.ruleEditor:Hide()
click(find(spry).rule)
local e = p.gearRows.editor
assert(e:IsShown() and e.modes.run:IsShown() and e.modes.swim:IsShown() and e.modes.mounted:IsShown())
click(e.modes.run, false)
assert(c.totals.run.amount.text == "+4%" and Trink:OptionsDirty())
click(e.target, false)
assert(Trink.db.travelItems[links[spry]].unequipOnTarget == false)
contextMenu(e.where, "OnClick")["Except in selected locations"]()
contextMenu(e.placeButton, "OnClick").Dungeon.Scholomance()
assert(not Trink.db.travelItems[links[spry]].exclude)
click(e.add)
assert(Trink.db.travelItems[links[spry]].exclude.scholomance and e.summary.text:find("except in Scholomance"))
click(e.placeRows[1].remove)
click(e.here)
click(e.add)
assert(Trink.db.travelItems[links[spry]].exclude["elwynn forest"])
click(e.reset)
assert(not Trink.db.travelItems[links[spry]].exclude and c.totals.run.amount.text == "+8%")
click(e.done)
click(c.toggle, false)
assert(not Trink.db.travelRun and not Trink.db.travelSwim and not Trink.db.travelMount
    and Trink:AutoTrinketsEnabled() and not Trink.bankTransfer and not next(TrinkDB.travelItems))
c.delay:SetValue(5)
Trink:FinishOptions(false)
assert(Trink.db.travelSwim and Trink.db.travelDelay == 2 and not next(Trink.db.travelItems))
Trink:TogglePanel()
click(p.autoToggle, false)
assert(not Trink:AutoTrinketsEnabled() and Trink.db.enabled and TrinkDB.autoTrinkets and Trink.db.travelSwim)
click(tabs.gear)
assert(not p.autoToggle:IsShown() and not p.overrideBlocker:IsShown() and c.toggle:GetChecked())
Trink.launcherBroker.OnClick(Trink.minimapButton, "RightButton")
assert(not TrinkDB.enabled and not c.toggle:IsEnabled() and c.toggle:GetChecked() and not Trink.db.autoTrinkets)
Trink.launcherBroker.OnClick(Trink.minimapButton, "RightButton")
assert(TrinkDB.enabled and c.toggle:IsEnabled() and c.toggle:GetChecked() and not Trink.db.autoTrinkets)
click(p.saveButton)
assert(not TrinkDB.autoTrinkets and TrinkDB.travelRun and TrinkDB.travelSwim and TrinkDB.travelMount)
click(tabs.enabled)
click(p.autoToggle, true)
click(p.saveButton)
click(tabs.gear)
Trink.bankOpen = true
click(find(belt).enabled, false)
click(tabs.disabled)
local disabled = find(belt)
assert(p.trinketsTitle:IsShown() and p.gearTitle:IsShown() and p.gearTitle.anchorY < p.rows[1].anchorY
    and disabled.anchorY < p.gearTitle.anchorY and disabled.autoBank.checked and not disabled.store.shown)
assert(Trink.db.travelItems[links[belt]].enabled == false and not next(TrinkDB.travelItems))
assert(transfers == 0 and disabled.location.text == "In bags")
click(disabled.autoBank, false)
click(p.saveButton)
assert(transfers == 0 and disabled.store.shown and not disabled.autoBank.checked)
click(disabled.autoBank, true)
click(p.saveButton)
assert(transfers == 1 and bank[1] == belt)
Trink:InvalidateTravelGear()
Trink:CheckBankTransfer()
assert(find(belt).location.text == "In bank" and not Trink:OptionsDirty())
Trink.bankOpen = false
click(find(belt).enabled, true)
click(p.saveButton)
assert(tabs.disabled.selected:IsShown() and not find(belt) and not p.gearTitle:IsShown()
    and TrinkDB.travelItems[links[belt]].recoverOnBankOpen)
click(tabs.gear)
assert(find(belt).sub.text == "In bank - pickup queued")
Trink.bankOpen = true
Trink:StartBankQueue(true)
Trink:InvalidateTravelGear()
Trink:CheckBankTransfer()
assert(#bank == 0 and transfers == 2 and not TrinkDB.travelItems[links[belt]].recoverOnBankOpen)
click(find(boots).remove)
click(Trink.removePrompt.remove)
click(p.saveButton)
assert(not find(boots) and #bank == 0 and p.gearRows.restore:IsShown())
local choices = contextMenu(p.gearRows.restore, "OnClick")
choices[choices.order[1]]()
assert(find(boots) and not p.gearRows.restore:IsShown())
do
    local function drop(id)
        cursorKind, cursorID = "item", id
        p.listDropTarget.scripts.OnUpdate(p.listDropTarget)
        p.listDropTarget.scripts.OnReceiveDrag(p.listDropTarget)
        assert(not cursorKind)
    end
    click(find(boots).remove)
    click(Trink.removePrompt.remove)
    assert(not find(boots))
    drop(boots)
    assert(find(boots) and not p.gearRows.restore:IsShown(), "dropping removed gear restores it")

    local gloves, bound = 6001, false
    local instant, bindOnce = C_Item.GetItemInfoInstant, Trink.BindOnce
    links[gloves] = "item:6001:930"
    bag[#bag + 1] = gloves
    function C_Item.GetItemInfoInstant(id)
        if id == gloves then return id, nil, nil, "INVTYPE_HAND" end
        return instant(id)
    end
    function C_Item.GetItemInfo(id)
        if id == gloves or id == links[gloves] then
            return "Gloves", links[gloves], 2, 35, 30, "Armor", "Cloth", 1, "INVTYPE_HAND", 1, 1, 4, 1, 2
        end
    end
    function C_Container.GetContainerItemInfo(b, s)
        return { isBound = contents(b)[s] ~= gloves or bound }
    end
    Trink:TravelChanged()
    assert(not find(gloves) and not TrinkDB.travelItems[links[gloves]], "skip tradeable gear during discovery")
    drop(gloves)
    local added = assert(find(gloves))
    assert(added.bindButton:IsShown() and added.sub.text == "" and Trink:OptionsDirty())
    assert(Trink.db.travelItems[links[gloves]] and not TrinkDB.travelItems[links[gloves]],
        "a deliberate BoE drop edits only the draft")
    click(added.rule)
    assert(e:IsShown() and e.modes.mounted:IsShown(), "the gear rule is editable before binding")
    click(e.done)
    click(p.saveButton)
    assert(TrinkDB.travelItems[links[gloves]].enabled and not Trink:OptionsDirty())
    click(added.enabled, false)
    click(tabs.disabled)
    local inactive = assert(find(gloves))
    assert(not inactive.bindButton:IsShown() and not inactive.autoBank:IsEnabled() and not inactive.store:IsShown())
    click(inactive.enabled, true)
    click(tabs.gear)
    local calls = 0
    function Trink:BindOnce(item, slot)
        assert(item.id == gloves and item.link == links[gloves] and slot == 10 and item.bag == 0
            and bag[item.bagSlot] == gloves and item.unbound, "bind the physical gloves the player clicked")
        calls = calls + 1
        return true
    end
    click(find(gloves).bindButton)
    assert(calls == 1 and transfers == 2)
    bound = true
    Trink:TravelChanged()
    assert(not find(gloves).bindButton:IsShown() and find(gloves).sub.text == "Riding Skill",
        "the row resumes displaying its enchant after confirmation")
    Trink.BindOnce = bindOnce
end
do
    local band = 287043
    local instant = C_Item.GetItemInfoInstant
    links[band] = "item:287043:0"
    local first = #bag + 1
    bag[first], bag[first + 1], bag[first + 2] = band, band, band
    inventoryLinks[11], inventoryLinks[12] = "item:6004:0", "item:6005:0"
    function C_Item.GetItemInfoInstant(id)
        if id == band then return id, nil, nil, "INVTYPE_FINGER" end
        return instant(id)
    end
    ItemLocation = { CreateFromBagAndSlot = function(_, b, s)
        if b == 0 and bag[s] == band then return "band" .. (s - first + 1) end
    end }
    function C_Item.GetItemGUID(location) return location end
    Trink.bankOpen = false
    Trink:TravelChanged()
    local function checkBands(count)
        local visible = {}
        for _, row in ipairs(p.gearRows) do
            if row:IsShown() and row.gear.id == band then visible[row.gear.guid] = row end
        end
        assert(visible.band1 and (visible.band2 ~= nil) == (count == 2) and not visible.band3)
        assert(Trink:TravelBonusPreview(Trink:TravelGearStatus(), Trink.db).rings.predaceous == count * 2,
            "only the chosen bands contribute to speed")
        return visible.band2
    end
    checkBands(1)
    assert(not Trink:AddTravelGear(band, links[band], "band1"), "a tracked copy cannot be added twice")
    assert(not Trink:AddTravelGear(band, links[band]), "the second copy needs a unique identity")
    assert(Trink:AddTravelGear(band, links[band], "band2"))
    assert(not Trink:AddTravelGear(band, links[band], "band3"))
    click(p.saveButton)
    assert(TrinkDB.travelItems.band1 and TrinkDB.travelItems.band2.secondCopy and not TrinkDB.travelItems.band3)
    click(checkBands(2).enabled, false)
    click(p.saveButton)
    checkBands(1)
    click(tabs.disabled)
    local second = assert(find(band))
    assert(second.gear.guid == "band2")
    click(second.enabled, true)
    click(tabs.gear)
    click(checkBands(2).remove)
    click(Trink.removePrompt.remove)
    click(p.saveButton)
    checkBands(1)
    assert(Trink:AddTravelGear(band, links[band], "band2"))
    checkBands(2)
end
click(tabs.enabled)
assert(not c.footer:IsShown() and p.defaultHeading:IsShown() and not find(boots))
print("Travel Gear UI: discovery, filters, summaries, saved edits, split lists, auto-bank, retrieval, removal and BoE drops passed.")
