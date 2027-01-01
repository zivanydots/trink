local addonName, Trink = ...

local BOE = Enum and Enum.ItemBind and Enum.ItemBind.OnEquip or 2
local MAIN, OFF = 16, 17
local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- false means empty. Missing or restricted data is never treated as empty.
local function ItemAt(bag, slot)
    local id, link
    if bag then
        id = C_Container.GetContainerItemID(bag, slot)
        link = Public(C_Container.GetContainerItemLink(bag, slot))
    else
        id = GetInventoryItemID("player", slot)
        link = Public(GetInventoryItemLink("player", slot))
    end
    if issecretvalue and issecretvalue(id) then return end
    if not id and not link then return false end
    if not id or not link then return end
    local _, key, guid = Trink:TravelGearIdentity(link, bag, slot)
    if key then return { id = id, key = key, guid = guid, link = link, bag = bag, bagSlot = slot } end
end

local function Same(wanted, current)
    if not wanted or not current then return wanted == current end
    if wanted.id ~= current.id then return false end
    if wanted.guid then return wanted.guid == current.guid end
    return wanted.key == current.key
end

local function OriginalInBags(wanted)
    local match
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            if Public(C_Container.GetContainerItemID(bag, slot)) == wanted.id then
                local item = ItemAt(bag, slot)
                if Same(wanted, item) then
                    if match then return end -- Ambiguous identical links without GUIDs.
                    match = item
                end
            end
        end
    end
    if not match then return end
    local info = Public(C_Container.GetContainerItemInfo(match.bag, match.bagSlot))
    if not info or Public(info.isLocked) ~= false then return end
    if Trink.TravelItemBound(match.bag, match.bagSlot, info) == true
        or Trink.TravelItemRestrictions(match.link) == 0 then return match end
end

local function FreeSlot()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local count, family = C_Container.GetContainerNumFreeSlots(bag)
        if (Public(count) or 0) > 0 and Public(family) == 0 then
            for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
                if ItemAt(bag, slot) == false then return bag, slot end
            end
        end
    end
end

local function BagSpace(plan)
    local bag, slot = plan.item.bag, plan.item.bagSlot
    if ItemAt(bag, slot) == false then return bag, slot end
    return FreeSlot()
end

-- A player can pick up something else while a native dialog is open.
-- Only handle the exact item involved in this swap after the click.
local function OnCursor(item)
    if not item then return false end
    local kind, id, link = GetCursorInfo()
    if Public(kind) ~= "item" or Public(id) ~= item.id then return false end
    if item.guid then
        local loc = C_Cursor and C_Cursor.GetCursorItem and Public(C_Cursor.GetCursorItem())
        return loc and Public(C_Item.GetItemGUID(loc)) == item.guid
    end
    return Public(link) == item.link
end

local function ReturnToBag(plan)
    local bag, slot = BagSpace(plan)
    if not bag then return false end
    PickupInventoryItem(plan.slot)
    local kind, id = GetCursorInfo()
    if Public(kind) == "item" and Public(id) == plan.item.id then
        C_Container.PickupContainerItem(bag, slot)
    end
    if GetCursorInfo() then ClearCursor(); return false end
    return true
end

local function Finish(problem)
    Trink.bindingSwap, TrinkDB.bindingRestore = nil, nil
    Trink:InvalidateTravelGear()
    if Trink.RefreshPanel then Trink:RefreshPanel() end
    if Trink.RefreshItemBadges then Trink:RefreshItemBadges() end
    Trink:Schedule(0)
    if problem then DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. problem) end
end

-- Never accept or dismiss the client's binding confirmation. The actual
-- equipped copy, rather than a popup closing, is what starts restoration.
local function ConfirmationOpen()
    local visible = StaticPopup_Visible or StaticPopup_FindVisible
    return visible and (visible("EQUIP_BIND") or visible("AUTOEQUIP_BIND")
        or visible("EQUIP_BIND_TRADEABLE") or visible("AUTOEQUIP_BIND_TRADEABLE"))
end

local function CanReturnCursor(plan)
    if InCombatLockdown() or Trink:PlayerUnavailable(plan) then return false end
    local taxi = UnitOnTaxi and UnitOnTaxi("player")
    if (issecretvalue and issecretvalue(taxi)) or taxi then return false end
    if UnitCastingInfo and UnitCastingInfo("player") then return false end
    if UnitChannelInfo and UnitChannelInfo("player") then return false end
    return true
end

local function Check(plan)
    if Trink.bindingSwap ~= plan then return end
    local function later(delay)
        C_Timer.After(delay, function() Check(plan) end)
    end
    if ConfirmationOpen() then
        plan.promptSeen = true
        plan.deadline = GetTime() + 3
        return later(.25)
    end
    local slot = plan.slot
    local current = ItemAt(nil, slot)
    if current == nil and not CanReturnCursor(plan) then
        plan.deadline = GetTime() + 4
        return later(.5)
    end
    if not plan.confirmed then
        if not Same(plan.item, current) then
            if GetTime() >= plan.deadline then
                -- Some clients leave the original drag active on cancellation.
                if plan.promptSeen and OnCursor(plan.item) and CanReturnCursor(plan) then ClearCursor() end
                return Finish()
            end
            return later(.15)
        end
        plan.confirmed, plan.deadline = true, GetTime() + 4
    end
    local original = plan.original
    if Same(original, current) then
        if not plan.off or slot == OFF then return Finish() end
        -- A two-hander can displace a second item into a different bag.
        plan.slot, plan.original, plan.sent = OFF, plan.off, nil
        plan.deadline = GetTime() + 4
        return later(.1)
    end
    -- On some clients accepting the prompt leaves the displaced item on the
    -- cursor. Put it away before using the ordinary, verified gear swap path.
    if slot ~= OFF and Same(plan.item, current) and OnCursor(original) and CanReturnCursor(plan) then
        local bag, free = BagSpace(plan)
        if GetTime() >= plan.deadline then return Finish("Check your bags and restore your original item.") end
        if bag then C_Container.PickupContainerItem(bag, free) end
        return later(.1)
    end
    if not Trink:CanSwapGear(plan) then
        plan.deadline = GetTime() + 4
        return later(.5)
    end
    if GetTime() >= plan.deadline then
        return Finish("Check your equipment. Trink couldn't restore the original item.")
    end
    if current == nil or plan.sent then return later(.15) end
    if slot == OFF then
        if current or not Same(plan.main, ItemAt(nil, MAIN)) then return Finish() end
    elseif not Same(plan.item, current) then
        return Finish() -- A manual equipment change wins.
    end
    if original then
        local previous = OriginalInBags(original)
        if not previous then return later(.25) end
        plan.sent = Trink:EquipFromBag(slot, previous)
    else
        plan.sent = ReturnToBag(plan)
    end
    return later(.15)
end

local function Protected(slot)
    local db = Trink.db
    return db.onUseSlots and db.onUseSlots[slot] or db.cooldownEffects and db.cooldownEffects[slot]
        or Trink.cooldownSwaps and Trink.cooldownSwaps[slot]
end

local function TrinketSlot()
    local best, highest
    for slot = 14, 13, -1 do
        local current = ItemAt(nil, slot)
        if current ~= nil and not Protected(slot) then
            local score = not current and 3 or Trink:HasUseEffect(current.id) == false and 2 or 1
            if not best or score > highest then best, highest = slot, score end
        end
    end
    return best
end

function Trink:BindOnce(item, slot)
    if self.bindingSwap or self.weaponPending or self.bankTransfer or not self:CanSwapGear() then
        return false, "Wait until you can change equipment."
    end
    if not item or not item.bag or item.bag < 0 or item.bag > (NUM_BAG_SLOTS or 4)
        or not item.bagSlot or item.pending or item.unusable or ConfirmationOpen() then
        return false, "Check the item in your bags."
    end
    local live = ItemAt(item.bag, item.bagSlot)
    local info = Public(C_Container.GetContainerItemInfo(item.bag, item.bagSlot))
    local bind, level
    if live then bind, level = self.TravelItemRestrictions(live.link) end
    if not live or live.id ~= item.id or (item.guid and live.guid ~= item.guid)
        or (item.key and live.key ~= item.key) or (not item.guid and not item.key and item.link ~= live.link)
        or not info or Public(info.isLocked) ~= false or bind ~= BOE
        or self.TravelItemBound(item.bag, item.bagSlot, info) ~= false then
        return false, "Check the unbound item in your bags."
    end
    if (level and UnitLevel and level > (Public(UnitLevel("player")) or 0))
        or (C_Item.IsEquippableItem and Public(C_Item.IsEquippableItem(live.link)) ~= true) then
        return false, "You can't equip this item yet."
    end
    local _, _, _, location = C_Item.GetItemInfoInstant(live.id)
    location = Public(location)
    if location == "INVTYPE_TRINKET" then
        slot = slot or TrinketSlot()
        if not (slot == 13 or slot == 14) or Protected(slot) then
            return false, "Wait for the current trinket effect to finish."
        end
    elseif not location or not slot or slot ~= item.slot or slot == 13 or slot == 14 then
        return false, "Check the equipment slot."
    end
    local original = ItemAt(nil, slot)
    if original == nil or (original == false and not PickupInventoryItem) or Same(live, original) then
        return false, "Wait for your equipment to load."
    end
    local plan = { item = live, slot = slot, original = original, deadline = GetTime() + 3 }
    if slot == MAIN then
        if self.fishingPole or not self:TravelWeaponTrained(live.id) then
            return false, "Equip your usual weapon first and check your weapon skill."
        end
        if location == "INVTYPE_2HWEAPON" then
            plan.main, plan.off = original, ItemAt(nil, OFF)
            if plan.off == nil or (plan.off and not FreeSlot()) then
                return false, "Keep a free bag slot for your off hand."
            end
        end
    end
    -- Don't use EquipFromBag to begin a bind. Its normal cursor cleanup can
    -- cancel the native prompt by returning the still-unbound item too soon.
    self.bindingSwap, TrinkDB.bindingRestore = plan, plan
    C_Container.PickupContainerItem(live.bag, live.bagSlot)
    local kind, id = GetCursorInfo()
    if Public(kind) ~= "item" or Public(id) ~= live.id then
        self.bindingSwap, TrinkDB.bindingRestore = nil, nil
        return false, "Couldn't equip this item."
    end
    EquipCursorItem(slot)
    C_Timer.After(.1, function() Check(plan) end)
    return true
end

-- Resume only restoration after /reload. Never reissue the binding request.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(frame, event, name)
    if event == "ADDON_LOADED" then
        if name ~= addonName then return end
        frame:UnregisterEvent(event)
        local plan = TrinkDB and TrinkDB.bindingRestore
        if type(plan) ~= "table" or type(plan.item) ~= "table" or not plan.slot then return end
        Trink.bindingSwap = plan
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        frame:UnregisterEvent(event)
        local plan = Trink.bindingSwap
        if not plan then return end
        plan.sent, plan.promptSeen, plan.deadline = nil, nil, GetTime() + 6
        C_Timer.After(.3, function() Check(plan) end)
    end
end)
