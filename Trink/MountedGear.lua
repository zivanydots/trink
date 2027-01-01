local addonName, Trink = ...

-- Outrider's Gloves also work without the Riding Skill enchant.
Trink.OUTRIDER_GLOVES = 287010
local GEAR = {
    [8] = { enchant = 464, location = "INVTYPE_FEET" },
    [10] = { enchant = 930, location = "INVTYPE_HAND" },
}
local GEAR_SLOTS = { 8, 10 }
local SPEED_TRINKETS = { [11122] = true, [274648] = true }
local VERIFY_DELAY = .8
local RETRY_DELAY = 4

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function LinkParts(link)
    link = Public(link)
    if type(link) ~= "string" then return nil end
    local key = link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)")
    if not key then return nil end
    local id, enchant = key:match("^item:(%d+):?(%d*)")
    return key, tonumber(id), tonumber(enchant) or 0
end

local function CurrentLink(slot)
    if not GetInventoryItemLink then return nil end
    return Public(GetInventoryItemLink("player", slot))
end

local function EquippedLinkUnknown(slot, key)
    if key then return false end
    if not GetInventoryItemID then return true end
    local id = GetInventoryItemID("player", slot)
    if issecretvalue and issecretvalue(id) then return true end
    return id ~= nil
end

local function BagLink(bag, slot)
    if not (C_Container and C_Container.GetContainerItemLink) then return nil end
    return Public(C_Container.GetContainerItemLink(bag, slot))
end

local function BagSlots(bag)
    if not (C_Container and C_Container.GetContainerNumSlots) then return 0 end
    return Public(C_Container.GetContainerNumSlots(bag)) or 0
end

local function State()
    if type(TrinkDB) ~= "table" then return nil end
    local state = type(TrinkDB.ridingGearState) == "table" and TrinkDB.ridingGearState or {}
    state.managed = type(state.managed) == "table" and state.managed or {}
    state.suspended = type(state.suspended) == "table" and state.suspended or {}
    TrinkDB.ridingGearState = state
    return state
end

-- A bag can contain both a bound pair and an identical tradeable pair.
local function OutriderBound(bag, slot, info)
    local bound = info and Public(info.isBound)
    if bound ~= nil then return bound end
    if C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        return Public(C_Item.IsBound(ItemLocation:CreateFromBagAndSlot(bag, slot)))
    end
end

-- IsEquippableItem can describe the item type even on cloth-only characters.
local function CanWearOutriders()
    if UnitLevel and (Public(UnitLevel("player")) or 0) < 39 then return false end
    if UnitClass then
        local _, class = UnitClass("player")
        class = Public(class)
        if not class or class == "WARLOCK" or class == "MAGE" or class == "PRIEST" then return false end
    end
    return true
end

local function Candidate(slot, link, bag, bagSlot)
    local gear = GEAR[slot]
    local key, id, enchant = LinkParts(link)
    local outrider = slot == 10 and id == Trink.OUTRIDER_GLOVES
    if not gear or not id or (enchant ~= gear.enchant and not outrider) then return nil end
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, location = C_Item.GetItemInfoInstant(id)
    if Public(location) ~= gear.location then return nil end
    if bag ~= nil and C_Item.IsEquippableItem
        and Public(C_Item.IsEquippableItem(link)) == false then return nil end
    if outrider and bag ~= nil then
        if not CanWearOutriders() then return nil end
        local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, bagSlot))
        local bound = OutriderBound(bag, bagSlot, info)
        if bound ~= true then return nil, bound == false end
    end
    local name = C_Item.GetItemNameByID and Public(C_Item.GetItemNameByID(id))
        or link:match("%[([^%]]+)%]") or ("Item #" .. id)
    return {
        slot = slot, link = link, key = key, id = id, name = name,
        icon = C_Item.GetItemIconByID and Public(C_Item.GetItemIconByID(id)) or nil,
        equipped = bag == nil, bag = bag, bagSlot = bagSlot,
        outrider = outrider, enchanted = enchant == gear.enchant,
    }
end

-- Keep the swap decision and the speed tooltip on the same bonus rules.
function Trink:RidingBonuses(first, second, spurs, zone, subzone, instance)
    local carrot = (first == 11122 or second == 11122) and 3 or 0
    local desert = (first == 274648 or second == 274648) and self.Environment
        and self:Environment(zone, subzone, instance).desert
    local rose, boots = desert and 7 or 0, spurs and 4 or 0
    return carrot + rose + boots, rose, carrot, boots
end

local function BonusBeforeGloves(spurs)
    local first = GetInventoryItemID and Public(GetInventoryItemID("player", 13))
    local second = GetInventoryItemID and Public(GetInventoryItemID("player", 14))
    local zone, subzone, instance
    if first == 274648 or second == 274648 then
        zone = GetZoneText and Public(GetZoneText())
        subzone = GetSubZoneText and Public(GetSubZoneText())
        instance = GetInstanceInfo and Public(GetInstanceInfo())
    end
    if spurs == nil then
        local _, _, enchant = LinkParts(CurrentLink(8))
        spurs = enchant == GEAR[8].enchant
    end
    return Trink:RidingBonuses(first, second, spurs, zone, subzone, instance)
end

local function GloveSpeed(base, outrider, enchanted)
    -- A Riding Skill enchant can only contribute to the conventional bonus.
    return math.max(outrider and 5 or 0, base + (enchanted and 2 or 0))
end

function Trink:RidingGearCandidates(slot, base)
    local found, unbound = {}, false
    if not GEAR[slot] then return found end
    if slot == 10 and not base then base = BonusBeforeGloves() end
    local equipped = Candidate(slot, CurrentLink(slot))
    if equipped then found[#found + 1] = equipped end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for bagSlot = 1, BagSlots(bag) do
            local item, needsBinding = Candidate(slot, BagLink(bag, bagSlot), bag, bagSlot)
            if needsBinding then unbound = true end
            if item then
                local best = found[1]
                if slot == 10 and best and GloveSpeed(base, item.outrider, item.enchanted)
                    > GloveSpeed(base, best.outrider, best.enchanted) then
                    table.insert(found, 1, item)
                else
                    found[#found + 1] = item
                end
            end
        end
    end
    return found, unbound
end

function Trink:RidingGearStatus()
    local count, details = 0, {}
    for _, slot in ipairs(GEAR_SLOTS) do
        local base = slot == 10 and BonusBeforeGloves(details[8] ~= nil)
        local candidates, unbound = self:RidingGearCandidates(slot, base)
        details[slot] = candidates[1]
        if details[slot] then count = count + 1 end
        if slot == 10 then
            -- Show each usable pair once, even when Outrider's are enchanted.
            details.showOutrider = CanWearOutriders()
            for _, item in ipairs(candidates) do
                if item.outrider and not details.outrider then details.outrider = item end
                if not item.outrider and item.enchanted and not details.ridingSkill then
                    details.ridingSkill = item
                end
            end
            details.unboundOutrider = unbound and not details.outrider
        end
    end
    return count == 2 and "all" or count == 1 and "some" or "none", count, 2, details
end

local function FindBagKey(key)
    if not key then return nil end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for bagSlot = 1, BagSlots(bag) do
            local link = BagLink(bag, bagSlot)
            local itemKey, id = LinkParts(link)
            if itemKey == key then
                if id ~= Trink.OUTRIDER_GLOVES then
                    return { link = link, key = key, bag = bag, bagSlot = bagSlot }
                end
                -- An identical unbound pair can appear before the original.
                local gloves = Candidate(10, link, bag, bagSlot)
                if gloves then return gloves end
            end
        end
    end
end

local function OnTaxi()
    if not UnitOnTaxi then return false end
    local taxi = UnitOnTaxi("player")
    if issecretvalue and issecretvalue(taxi) then return true end
    return taxi == true
end

local function ActiveKey()
    if not Trink.db or not IsMounted or not GetInventoryItemID then return nil, true end
    local mounted = IsMounted()
    if issecretvalue and issecretvalue(mounted) then return nil, true end
    if Trink.db.enabled == false then return nil end
    if mounted ~= true then return nil end
    -- Riding gear is shared. Another speed trinket can still be equipped
    -- while a Mounted rule has paused for a potential pull.
    if Trink.movementState and Trink.movementState.pauseGear then return nil end
    local first = GetInventoryItemID("player", 13)
    local second = GetInventoryItemID("player", 14)
    if issecretvalue and (issecretvalue(first) or issecretvalue(second)) then return nil, true end
    if not (SPEED_TRINKETS[first] or SPEED_TRINKETS[second]) then return nil end
    return tostring(first or "") .. ":" .. tostring(second or "")
end

local function CursorOccupied()
    if not GetCursorInfo then return true end
    local kind = GetCursorInfo()
    if issecretvalue and issecretvalue(kind) then return true end
    return kind ~= nil
end

function Trink:CanSwapGear(weaponPlan)
    if InCombatLockdown() or OnTaxi() or Trink:PlayerUnavailable(weaponPlan)
        or Trink.pending or Trink.ridingGearPending then return false end
    if CursorOccupied() or not (C_Container and C_Container.PickupContainerItem)
        or not EquipCursorItem or not GetInventoryItemLink then return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then return false end
    return true
end

local function RecoverPending(state)
    local pending = state.pending
    if type(pending) ~= "table" then return true end
    if not GetInventoryItemLink then return false end
    local currentLink = CurrentLink(pending.slot)
    local currentKey = LinkParts(currentLink)
    -- Equipment can be briefly present before its hyperlink is populated on
    -- login. Keep the saved baseline until that item can be identified.
    if EquippedLinkUnknown(pending.slot, currentKey) then return false end
    if currentKey == pending.targetKey then
        if pending.action == "equip" then
            state.managed[pending.slot] = {
                targetKey = pending.targetKey,
                baselineLink = pending.baselineLink,
                baselineKey = pending.baselineKey,
            }
        elseif pending.action == "restore" then
            state.managed[pending.slot] = nil
        end
    end
    state.pending = nil
    return true
end

function Trink:VerifyRidingGearSwap()
    local pending = self.ridingGearPending
    if not pending then return end
    self.ridingGearPending = nil
    local state = State()
    if not state then return end
    if not RecoverPending(state) then
        self.ridingGearPending = pending
        C_Timer.After(VERIFY_DELAY, function()
            if Trink.ridingGearPending == pending then Trink:VerifyRidingGearSwap() end
        end)
        return
    end
    local currentKey = LinkParts(CurrentLink(pending.slot))
    if currentKey == pending.targetKey then
        local _, id = LinkParts(CurrentLink(pending.slot))
        self:QueueSwapReport(pending.action, pending.slot, id, CurrentLink(pending.slot))
    else
        self.ridingGearRetryAt = GetTime() + RETRY_DELAY
    end
    if self.recheckAfterGear then
        self.recheckAfterGear = nil
        self:Evaluate()
    end
    self:EvaluateRidingGear(self.movementState and self.movementState.watchMounted)
end

-- Start with a verified bag slot and put any displaced item back in that slot.
-- The caller tracks and verifies the resulting equipment change.
function Trink:EquipFromBag(slot, candidate)
    C_Container.PickupContainerItem(candidate.bag, candidate.bagSlot)
    local kind, itemID = GetCursorInfo()
    if Public(kind) ~= "item" or (candidate.id and Public(itemID) ~= candidate.id) then
        if CursorOccupied() and ClearCursor then ClearCursor() end
        return false
    end
    EquipCursorItem(slot)
    if CursorOccupied() then
        C_Container.PickupContainerItem(candidate.bag, candidate.bagSlot)
        if CursorOccupied() and ClearCursor then ClearCursor() end
    end
    return not CursorOccupied()
end

local function TrySwap(slot, candidate, action, baselineLink)
    if not Trink:CanSwapGear() or not candidate or candidate.bag == nil then return false end
    if LinkParts(BagLink(candidate.bag, candidate.bagSlot)) ~= candidate.key then return false end
    local info = C_Container.GetContainerItemInfo
        and C_Container.GetContainerItemInfo(candidate.bag, candidate.bagSlot)
    info = Public(info)
    if type(info) == "table" and Public(info.isLocked) == true then return false end
    if candidate.outrider and OutriderBound(candidate.bag, candidate.bagSlot, info) ~= true then return false end
    local state = State()
    if not state then return false end
    local pending = {
        action = action, slot = slot, targetKey = candidate.key,
        baselineLink = baselineLink, baselineKey = LinkParts(baselineLink),
    }
    Trink.ridingGearPending = pending
    state.pending = pending
    if not Trink:EquipFromBag(slot, candidate) then
        Trink.ridingGearPending, state.pending = nil, nil
        return false
    end
    C_Timer.After(VERIFY_DELAY, function()
        if Trink.ridingGearPending == pending then Trink:VerifyRidingGearSwap() end
    end)
    return true
end

local function RidingUpgrade(slot, id, enchant)
    if slot ~= 10 then return Trink:RidingGearCandidates(slot)[1] end

    -- Compare against the actual boots after any swap or manual override.
    -- Skip scanning bags on every aura update when already at maximum speed.
    local base = BonusBeforeGloves()
    local worn = GloveSpeed(base, id == Trink.OUTRIDER_GLOVES, enchant == GEAR[10].enchant)
    if worn == GloveSpeed(base, true, true) then return end
    local gloves = Trink:RidingGearCandidates(10, base)[1]
    if gloves and GloveSpeed(base, gloves.outrider, gloves.enchanted) > worn then return gloves end
end

function Trink:EvaluateRidingGear(continueSwap)
    local state = State()
    if not state or self.ridingGearPending or self.pending or (self.scheduled and not continueSwap)
        or InCombatLockdown() or OnTaxi() or self:PlayerUnavailable() then return end
    if self.ridingGearRetryAt and GetTime() < self.ridingGearRetryAt then return end
    if not RecoverPending(state) then return end
    local activeKey, unknown = ActiveKey()
    if unknown then return end
    if state.activeKey ~= activeKey then
        state.activeKey = activeKey
        state.suspended = {}
    end
    for _, slot in ipairs(GEAR_SLOTS) do
        local currentLink = CurrentLink(slot)
        local currentKey, id, enchant = LinkParts(currentLink)
        local managed = state.managed[slot]
        if managed and EquippedLinkUnknown(slot, currentKey) then return end
        if managed and currentKey ~= managed.targetKey then
            -- A player or another addon changed this slot. Do not undo it.
            state.managed[slot] = nil
            managed = nil
            if activeKey then state.suspended[slot] = activeKey end
        end
        if activeKey then
            if state.suspended[slot] ~= activeKey and currentKey and (not managed or slot == 10) then
                local chosen = RidingUpgrade(slot, id, enchant)
                if chosen and not chosen.equipped then
                    -- Re-evaluating gloves mid-ride must preserve the pre-mount pair.
                    local baseline = managed and managed.baselineLink or currentLink
                    local action = managed and chosen.key == managed.baselineKey and "restore" or "equip"
                    if TrySwap(slot, chosen, action, baseline) then return end
                end
            end
        elseif managed then
            local original = FindBagKey(managed.baselineKey)
            if original and TrySwap(slot, original, "restore") then return end
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        State()
        frame:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE",
            "PLAYER_UNGHOST", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
            "PLAYER_REGEN_ENABLED", "UNIT_AURA" }) do
            frame:RegisterEvent(name)
        end
        C_Timer.NewTicker(1, function() Trink:EvaluateRidingGear() end)
    else
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            local slot = ...
            local pending = Trink.ridingGearPending
            local confirmed = false
            if pending and slot == pending.slot
                and LinkParts(CurrentLink(slot)) == pending.targetKey then
                Trink:VerifyRidingGearSwap()
                confirmed = true
            end
            local state = State()
            if not confirmed and (slot == 8 or slot == 10) and state and not Trink.ridingGearPending
                and state.activeKey and state.activeKey == ActiveKey() then
                state.suspended[slot] = state.activeKey
            end
        elseif event == "UNIT_AURA" and ... ~= "player" then
            return
        end
        Trink:EvaluateRidingGear()
    end
end)
