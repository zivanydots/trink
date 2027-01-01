local addonName, Trink = ...

-- Mark configured trinkets and favourites in bags, the bank and on the character sheet.
-- Use the gear pickers to distinguish eligible items from identical copies.
local ICON = "Interface\\AddOns\\Trink\\Media\\BagBadge.tga"
local SPEED_TRINKETS = { [11122] = true, [274648] = true }
local EQUIPMENT_BUTTONS = {
    [1] = "CharacterHeadSlot",
    [2] = "CharacterNeckSlot",
    [5] = "CharacterChestSlot",
    [6] = "CharacterWaistSlot",
    [7] = "CharacterLegsSlot",
    [8] = "CharacterFeetSlot",
    [10] = "CharacterHandsSlot",
    [11] = "CharacterFinger0Slot",
    [12] = "CharacterFinger1Slot",
    [13] = "CharacterTrinket0Slot",
    [14] = "CharacterTrinket1Slot",
    [15] = "CharacterBackSlot",
    [16] = "CharacterMainHandSlot",
}
local watchedFrames = setmetatable({}, { __mode = "k" })
local markedTrinkets = setmetatable({}, { __mode = "k" })
local refreshQueued, refreshAfterCombat = false, false

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function CreateBadge(host, ellesmere)
    local icon = host:CreateTexture(nil, "OVERLAY", nil, 7)
    if ellesmere then
        -- Leave the top left clear for item level and scale with the icon in both views.
        icon:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        icon:SetPoint("TOPLEFT", host, "CENTER", -2, 2)
    else
        icon:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        icon:SetSize(22, 22)
    end
    icon:SetTexture(ICON)
    return icon
end

local function Badge(button, trinketID, travelGear)
    if not button then return end
    local show = trinketID ~= nil or travelGear == true
    local icon = button.trinkItemBadge
    if not icon and show then
        icon = CreateBadge(button)
        button.trinkItemBadge = icon
    end
    if icon then
        markedTrinkets[button] = trinketID
        icon:SetShown(show)
    end
end

local function TrackedItems()
    local ids, gearBags, gearEquipped = {}, {}, {}
    local db = Trink.db or TrinkDB
    if type(db) ~= "table" then return ids, gearBags, gearEquipped end
    local visible = Trink.itemBadgesPreviewEnabled
    if visible == nil then visible = db.showItemBadges ~= false end
    if not visible then return ids, gearBags, gearEquipped end
    local riding = db.travelMount
    local function add(id, swaps)
        if type(id) ~= "number" then return end
        ids[id] = true
        if riding == nil and SPEED_TRINKETS[id] then riding = true end
        local replacement = swaps and db.cooldownReplacements and db.cooldownReplacements[id]
        if type(replacement) == "number" then ids[replacement] = true end
    end
    if type(db.defaults) == "table" then
        for _, id in pairs(db.defaults) do add(id, db.defaultCooldowns and db.defaultCooldowns[id]) end
    end
    if type(db.items) == "table" then
        for _, entry in ipairs(db.items) do
            if type(entry) == "table" then add(entry.id, entry.swapOnCooldown) end
        end
    end
    -- Preview a star removed by X until the player saves or discards the draft.
    local favourites = db.favourites or (TrinkDB and TrinkDB.favourites)
    if type(favourites) == "table" then
        for id, starred in pairs(favourites) do
            if starred == true and type(id) == "number" then ids[id] = true end
        end
    end
    -- Older settings linked riding gear to a configured or worn trinket.
    if riding == nil and GetInventoryItemID then
        riding = SPEED_TRINKETS[Public(GetInventoryItemID("player", 13))]
            or SPEED_TRINKETS[Public(GetInventoryItemID("player", 14))] or false
    end
    local function markGear(item)
        if not item then return end
        if item.bag ~= nil then
            gearBags[item.bag] = gearBags[item.bag] or {}
            gearBags[item.bag][item.bagSlot] = item.id
        else
            gearEquipped[item.slot] = item.id
        end
    end
    if riding and Trink.RidingGearCandidates then
        for _, slot in ipairs({ 8, 10 }) do
            for _, candidate in ipairs(Trink:RidingGearCandidates(slot)) do
                markGear(candidate)
            end
        end
    end
    if (db.travelRun or db.travelSwim or db.travelMount) and Trink.FootGearStatus then
        local gear = Trink:FootGearStatus()
        for _, item in ipairs(gear.extra or {}) do
            local mode = Trink.TRAVEL_ITEMS[item.id].mode
            if (mode == "run" and db.travelRun) or (mode == "mounted" and riding) then markGear(item) end
        end
        if db.travelRun then
            markGear(gear.run)
            for _, ring in ipairs(gear.rings or {}) do markGear(ring) end
        end
        if db.travelSwim then
            markGear(gear.swim)
            markGear(gear.cloak)
        end
    end
    return ids, gearBags, gearEquipped
end

local function IsTravelItem(gearBags, bag, slot, id)
    return id ~= nil and gearBags[bag] and gearBags[bag][slot] == id
end

-- Keep state off EllesmereUI's secure buttons. The bank reuses its data table
-- between calls, so retain only the values needed to refresh after a Trink edit.
local overlaySlots, overlayIDs, overlayGear

local function PaintOverlay(host, item, locked)
    local show = overlayIDs[item.id] or IsTravelItem(overlayGear, item.bag, item.slot, item.id) or false
    -- A recycled slot can lose its badge immediately. Defer adding one until combat ends.
    if locked then
        refreshAfterCombat = true
        if show then return end
    end
    if show and not item.icon then item.icon = CreateBadge(host, true) end
    if item.icon then item.icon:SetShown(show) end
end

local function UpdateOverlay(button, data)
    local host = button and button._textOverlay
    if not host then return end
    local bag, slot = data and Public(data.bag), data and Public(data.slot)
    local id
    if type(bag) == "number" and type(slot) == "number" and slot > 0 then
        local info = Public(data.info)
        if type(info) == "table" then id = Public(info.itemID) end
        if not id then
            local link = Public(data.itemLink)
            if type(link) == "string" then id = tonumber(link:match("item:(%d+)")) end
        end
    end
    local item = overlaySlots[host]
    if not item then
        if not id then return end
        item = {}
        overlaySlots[host] = item
    end
    item.bag, item.slot, item.id = bag, slot, id
    PaintOverlay(host, item, InCombatLockdown and InCombatLockdown())
end

local function RegisterEllesmereOverlays()
    if overlaySlots or type(EUI_Bags) ~= "table" or type(EUI_Bags.RegisterItemOverlayIcon) ~= "function" then return end
    overlaySlots = setmetatable({}, { __mode = "k" })
    overlayIDs, overlayGear = {}, {}
    EUI_Bags.RegisterItemOverlayIcon(addonName, UpdateOverlay)
end

local function BagAndSlot(button)
    -- A single bank page can contain slots from several bank bags.
    if button.GetBankTabID and button.GetContainerSlotID then
        return Public(button:GetBankTabID()), Public(button:GetContainerSlotID())
    end
    local bag = button.GetBagID and Public(button:GetBagID())
    if bag == nil then
        local parent = button:GetParent()
        bag = parent and parent.GetID and Public(parent:GetID())
    end
    return bag, button.GetID and Public(button:GetID())
end

local function PaintBagButton(button, ids, gearBags)
    if not button or not button.IsShown or not button:IsShown() then
        Badge(button)
        return
    end
    local bag, slot = BagAndSlot(button)
    if type(bag) ~= "number" or type(slot) ~= "number" then
        Badge(button)
        return
    end
    local id = C_Container and C_Container.GetContainerItemID
        and Public(C_Container.GetContainerItemID(bag, slot))
    Badge(button, ids[id] and id, IsTravelItem(gearBags, bag, slot, id))
end

local function PaintFrame(frame, ids, gearBags)
    if not frame or not frame.IsShown or not frame:IsShown() then return end
    if frame.IsVisible and not frame:IsVisible() then return end
    local iterator, state, first
    if frame.EnumerateValidItems then
        iterator, state, first = frame:EnumerateValidItems()
    end
    if type(iterator) == "function" then
        for key, value in iterator, state, first do
            -- Bags return index, button. The bank's active pool uses the button as its key.
            local button = type(key) == "number" and value or key
            PaintBagButton(button, ids, gearBags)
        end
    elseif type(frame.Items) == "table" then
        for _, button in ipairs(frame.Items) do
            PaintBagButton(button, ids, gearBags)
        end
    elseif frame.GetName and frame:GetName() then
        for index = 1, 40 do
            local button = _G[frame:GetName() .. "Item" .. index]
            if not button then break end
            PaintBagButton(button, ids, gearBags)
        end
    end
end

local function BagFrames()
    local frames = {}
    for index = 1, math.max(NUM_CONTAINER_FRAMES or 13, 13) do
        local frame = _G["ContainerFrame" .. index]
        if frame then frames[#frames + 1] = frame end
    end
    if _G.ContainerFrameCombinedBags then
        frames[#frames + 1] = _G.ContainerFrameCombinedBags
    end
    return frames
end

local function QueueRefresh()
    Trink:RefreshItemBadges()
end

local function WatchFrame(frame, ...)
    if watchedFrames[frame] then return end
    watchedFrames[frame] = true
    frame:HookScript("OnShow", QueueRefresh)
    if not hooksecurefunc then return end
    for index = 1, select("#", ...) do
        local method = select(index, ...)
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, QueueRefresh) end
    end
end

local function Refresh()
    refreshQueued = false
    if InCombatLockdown and InCombatLockdown() then
        refreshAfterCombat = true
        return
    end
    refreshAfterCombat = false
    local ids, gearBags, gearEquipped = TrackedItems()
    if overlaySlots then
        overlayIDs, overlayGear = ids, gearBags
        for host, item in pairs(overlaySlots) do PaintOverlay(host, item) end
    end
    for _, frame in ipairs(BagFrames()) do
        WatchFrame(frame, "UpdateItems")
        PaintFrame(frame, ids, gearBags)
    end
    local bank = BankFrame and BankFrame.BankPanel or _G.BankPanel
    if bank then
        WatchFrame(bank, "GenerateItemSlotsForSelectedTab", "RefreshAllItemsForSelectedTab")
        PaintFrame(bank, ids, gearBags)
    end
    for slot, name in pairs(EQUIPMENT_BUTTONS) do
        local button = _G[name]
        if button then
            local id = GetInventoryItemID and Public(GetInventoryItemID("player", slot))
            Badge(button, ids[id] and id, id ~= nil and gearEquipped[slot] == id)
        end
    end
    -- Closed bags and pooled buttons can be missing from this pass.
    for button, id in pairs(markedTrinkets) do
        if not ids[id] then Badge(button) end
    end
end

function Trink:RefreshItemBadges()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(.05, Refresh)
end

local function HookBagActions()
    if not hooksecurefunc then return end
    for _, name in ipairs({ "OpenAllBags", "ToggleAllBags", "OpenBackpack", "ToggleBackpack" }) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, QueueRefresh)
        end
    end
    if type(ContainerFrame_Update) == "function" then
        hooksecurefunc("ContainerFrame_Update", QueueRefresh)
    end
    if type(PaperDollItemSlotButton_Update) == "function" then
        hooksecurefunc("PaperDollItemSlotButton_Update", QueueRefresh)
    end
end

local events = CreateFrame("Frame")
for _, name in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
    "BANKFRAME_OPENED", "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(name)
end
events:SetScript("OnEvent", function(_, event, loaded)
    if event == "ADDON_LOADED" or event == "PLAYER_ENTERING_WORLD" then
        if loaded == addonName then HookBagActions() end
        RegisterEllesmereOverlays()
    elseif event == "PLAYER_REGEN_ENABLED" and not refreshAfterCombat then
        return
    end
    Trink:RefreshItemBadges()
end)
