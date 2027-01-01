local addonName, Trink = ...

-- Each badge follows the selected physical copy, including after a bag sort.
local ICON = "Interface\\AddOns\\Trink\\Media\\BagBadge.tga"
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

local function Badge(button, trinketID, travelGear, bag, slot)
    if not button then return end
    local show = trinketID ~= nil or travelGear == true
    local icon = button.trinkItemBadge
    if not icon and show then
        icon = CreateBadge(button)
        button.trinkItemBadge = icon
    end
    if icon then
        markedTrinkets[button] = trinketID and {id = trinketID, bag = bag, slot = slot} or nil
        icon:SetShown(show)
    end
end

local function EligibleCopy(id, bag, slot)
    if not Trink.CanUseBagTrinket or Trink:CanUseBagTrinket(bag, slot, id) then return true end
    local selected = Trink:UnboundTrinket(id)
    return selected and selected.bag == bag and selected.bagSlot == slot
end

-- Resolve each ID once per refresh, rather than scanning the bags from
-- each button's paint callback. The same slot can have several views.
local function SelectCopies(ids)
    if not next(ids) then return end
    for slot = 13, 14 do
        local id = GetInventoryItemID and Public(GetInventoryItemID("player", slot))
        if ids[id] == true then ids[id] = { slot = slot } end
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return end
    local function scan(bag)
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            local id = Public(C_Container.GetContainerItemID(bag, slot))
            if ids[id] == true and EligibleCopy(id, bag, slot) then
                ids[id] = { bag = bag, slot = slot }
            end
        end
    end
    for bag = 0, NUM_BAG_SLOTS or 4 do scan(bag) end
    if BankFrame and BankFrame:IsShown() and C_Bank and C_Bank.FetchPurchasedBankTabIDs then
        local bankType = Enum and Enum.BankType and Enum.BankType.Character or 0
        for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(bankType) or {}) do scan(bag) end
    end
end

local function TrackedItems()
    local ids, gearBags, gearEquipped = {}, {}, {}
    local db = Trink.db or TrinkDB
    if type(db) ~= "table" then return ids, gearBags, gearEquipped end
    local visible = Trink.itemBadgesPreviewEnabled
    if visible == nil then visible = db.showItemBadges ~= false end
    if not visible then return ids, gearBags, gearEquipped end
    local function add(id, swaps)
        if type(id) ~= "number" then return end
        ids[id] = true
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
    SelectCopies(ids)
    -- Activity switches control swapping only. An explicit rule, even a
    -- disabled one, keeps the item marked unless it was removed from Trink.
    local function markGear(item)
        local rule = Trink:TravelGearRule(item)
        if rule then
            if rule.ignored then return end
        elseif item.unusable or item.unbound or item.pending then
            return
        end
        if item.bag ~= nil then
            gearBags[item.bag] = gearBags[item.bag] or {}
            gearBags[item.bag][item.bagSlot] = item.id
        else
            gearEquipped[item.slot] = item.id
        end
    end
    for _, item in ipairs(Trink:DiscoverTravelGear()) do markGear(item) end
    for _, item in ipairs(Trink:TravelBankSlots()) do markGear(item) end
    return ids, gearBags, gearEquipped
end

local function IsTravelItem(gearBags, bag, slot, id)
    return id ~= nil and gearBags[bag] and gearBags[bag][slot] == id
end

local function TrackedTrinket(ids, bag, slot, id)
    local copy = ids[id]
    if not copy then return end
    if copy == true then
        -- A newly opened bank page can appear before the next item refresh.
        if not bag or (Trink.CanUseBagTrinket and
            (Public(C_Container.GetContainerItemID(bag, slot)) ~= id or not EligibleCopy(id, bag, slot))) then return end
        copy = {bag = bag, slot = slot}
        ids[id] = copy
    end
    if copy.bag == bag and copy.slot == slot then return id end
end

-- Keep state off EllesmereUI's secure buttons. The bank reuses its data table
-- between calls, so retain only the values needed to refresh after a Trink edit.
local overlaySlots, overlayIDs, overlayGear

local function PaintOverlay(host, item, locked)
    local show = TrackedTrinket(overlayIDs, item.bag, item.slot, item.id) ~= nil
        or IsTravelItem(overlayGear, item.bag, item.slot, item.id) or false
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
    Badge(button, TrackedTrinket(ids, bag, slot, id), IsTravelItem(gearBags, bag, slot, id), bag, slot)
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
            Badge(button, TrackedTrinket(ids, nil, slot, id), id ~= nil and gearEquipped[slot] == id, nil, slot)
        end
    end
    -- Closed bags and pooled buttons can be missing from this pass.
    for button, previous in pairs(markedTrinkets) do
        local current = ids[previous.id]
        if not current or current == true or current.slot ~= previous.slot or current.bag ~= previous.bag then
            Badge(button)
        end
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
