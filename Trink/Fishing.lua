local addonName, Trink = ...

local MAIN, OFF = 16, 17
local WEAPON = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local POLE = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole or 20
local TWO_HAND = "INVTYPE_2HWEAPON"
local handName = { [MAIN] = "Main hand", [OFF] = "Off hand" }
local revision, inCombat = 0, false
local waitingForData, waitingForCursor

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function Message(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. text)
end

-- The first eight fields include the permanent enchant, suffix and unique ID.
-- The following fields can change as the character levels.
local function LinkKey(link)
    if type(link) ~= "string" then return end
    local data = link:match("item:([^|]+)")
    if not data then return end
    local parts = {}
    for field in (data .. ":"):gmatch("([^:]*):") do
        parts[#parts + 1] = field ~= "" and field or "0"
        if #parts == 8 then break end
    end
    return table.concat(parts, ":")
end

local function Describe(id, link, location)
    local _, _, _, equip, icon, class, subclass = C_Item.GetItemInfoInstant(id)
    equip, class, subclass = Public(equip), Public(class), Public(subclass)
    if not equip or not class or (class == WEAPON and not subclass) then return end
    local guid
    if location and C_Item.GetItemGUID then
        guid = Public(C_Item.GetItemGUID(location))
    end
    return { id = id, link = link, key = LinkKey(link), guid = guid, equip = equip,
        icon = Public(icon), pole = class == WEAPON and subclass == POLE }
end

-- false is an empty hand. nil means that item data is still loading.
local function Equipped(hand)
    local id = GetInventoryItemID("player", hand)
    if issecretvalue and issecretvalue(id) then return end
    if not id then return false end
    local location = ItemLocation and ItemLocation:CreateFromEquipmentSlot(hand)
    local link = Public(GetInventoryItemLink("player", hand))
    return Describe(id, link, location)
end

local function Fits(item, hand)
    if not item or item.pole then return false end
    local equip = item.equip
    if hand == MAIN then
        return equip == TWO_HAND or equip == "INVTYPE_WEAPON" or equip == "INVTYPE_WEAPONMAINHAND"
    end
    if equip == "INVTYPE_SHIELD" or equip == "INVTYPE_HOLDABLE" then return true end
    return (equip == "INVTYPE_WEAPON" or equip == "INVTYPE_WEAPONOFFHAND")
        and (not CanDualWield or CanDualWield())
end

local function Same(wanted, item)
    if not wanted or not item or wanted.id ~= item.id then return false end
    if wanted.guid then return wanted.guid == item.guid end
    return wanted.key ~= nil and wanted.key == item.key
end

function Trink:WeaponLabel(item)
    if not item then return "Empty" end
    if item.link and item.link:find("|Hitem:", 1, true) then return item.link end
    return Public(C_Item.GetItemNameByID(item.id)) or ("Item #" .. item.id)
end

function Trink:FishingLoadout(settings)
    settings = settings or TrinkDB
    if settings.fishingMode == "specified" then
        return settings.fishingMain, settings.fishingOff
    end
    local last = TrinkDB.fishingWeapons or {}
    return last[MAIN], last[OFF]
end

-- Scan only on demand (picker, tooltip or restore), never from the bar ticker.
local function BagWeapon(bag, slot, mainID, offID)
    local id = Public(C_Container.GetContainerItemID(bag, slot))
    if not id or (mainID and id ~= mainID and id ~= offID) then return end
    if not mainID then
        local _, _, _, equip = C_Item.GetItemInfoInstant(id)
        if not Public(equip) or equip == "" then return end
    end
    local link = Public(C_Container.GetContainerItemLink(bag, slot))
    local location = ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot)
    local item = Describe(id, link, location)
    if not item or not (item.guid or item.key)
        or not (Fits(item, MAIN) or Fits(item, OFF)) then return end
    if C_Item.IsEquippableItem and Public(C_Item.IsEquippableItem(link or id)) == false then return end
    item.bag, item.bagSlot = bag, slot
    return item
end

local function BagWeapons(mainID, offID)
    local list = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            local item = BagWeapon(bag, slot, mainID, offID)
            if item then list[#list + 1] = item end
        end
    end
    return list
end

function Trink:FishingWeaponChoices()
    local choices = { [MAIN] = {}, [OFF] = {} }
    for _, item in ipairs(BagWeapons()) do
        for hand, list in pairs(choices) do
            if Fits(item, hand) then list[#list + 1] = item end
        end
    end
    return choices
end

function Trink:ReadWeaponDrop(hand, other)
    local kind, id, link = GetCursorInfo()
    if Public(kind) ~= "item" or not Public(id) then return nil, "Drag a weapon here." end
    local location = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
    local item = Describe(id, Public(link), location)
    if not Fits(item, hand) or (C_Item.IsEquippableItem
        and Public(C_Item.IsEquippableItem(item.link or id)) == false) then
        return nil, "Choose an equippable " .. (hand == MAIN and "main-hand weapon." or "off-hand item.")
    end
    if not item.guid and not item.key then return nil, "Wait for item details and try again." end
    if hand == OFF and other and other.equip == TWO_HAND then
        return nil, "Choose a one-handed weapon first."
    end
    if Same(other, item) then return nil, "Choose a different item for each hand." end
    return item
end

local function FindWeapon(request, hand, list)
    local found
    for _, item in ipairs(list) do
        -- Without a GUID a manual choice is valid only at the chosen bag slot.
        local matchesSlot = request.guid or not request.bag
            or (request.bag == item.bag and request.bagSlot == item.bagSlot)
        if matchesSlot and Fits(item, hand) and Same(request, item) then
            if found then return nil, handName[hand] .. " has multiple matches. Choose one by bag slot." end
            found = item
        end
    end
    if not found then return nil, handName[hand] .. " missing from bags: " .. Trink:WeaponLabel(request) end
    return found
end

local function Locked(item)
    local info = C_Container.GetContainerItemInfo
        and Public(C_Container.GetContainerItemInfo(item.bag, item.bagSlot))
    return info and Public(info.isLocked) == true
end

local function Plan(main, off)
    if not main then return nil, "No main-hand weapon saved." end
    if off and main.equip == TWO_HAND then return nil, "A two-handed weapon needs both hands." end
    local list = BagWeapons(main.id, off and off.id)
    local first, reason = FindWeapon(main, MAIN, list)
    if not first then return nil, reason end
    local second
    if off then
        second, reason = FindWeapon(off, OFF, list)
        if not second then return nil, reason end
        if first == second then return nil, "Choose a different item for each hand." end
    end
    if Locked(first) or (second and Locked(second)) then return nil, "A weapon is locked. Try again shortly." end
    return { [MAIN] = first, [OFF] = second, hand = MAIN }
end

function Trink:ShowFishingTooltip(owner, modifier)
    local pole = self.fishingPole
    if not pole then return end
    local main, off = self:FishingLoadout()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:SetText(self:WeaponLabel(pole), 1, .82, 0)
    GameTooltip:AddLine(" ")
    if main or off then
        GameTooltip:AddLine(TrinkDB.fishingMode == "specified" and "Specified weapons" or "Last equipped weapons", 1, .82, 0)
        GameTooltip:AddDoubleLine("Main hand", self:WeaponLabel(main), 1, 1, 1, 1, 1, 1)
        if not main or main.equip ~= TWO_HAND then
            GameTooltip:AddDoubleLine("Off hand", self:WeaponLabel(off), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
    end
    if InCombatLockdown() then
        GameTooltip:AddLine("Change weapons after combat.", 1, 1, 1)
    else
        local _, problem = Plan(main, off)
        if problem then
            GameTooltip:AddLine(problem, 1, .5, .35, true)
        else
            GameTooltip:AddLine("Left-click to restore weapons.", 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click to choose weapons from your bags.", 1, 1, 1)
        if modifier then GameTooltip:AddLine(modifier .. "-drag to move this button.", 1, 1, 1) end
    end
    GameTooltip:Show()
end

local function Remember(main, off)
    if not Fits(main, MAIN) or not (main.guid or main.key) or off == nil then return end
    if off and (main.equip == TWO_HAND or not Fits(off, OFF) or not (off.guid or off.key)) then return end
    if not off and Same(TrinkDB.interruptedFishingMain, main) then return end
    TrinkDB.interruptedFishingMain = nil
    TrinkDB.fishingWeapons = { [MAIN] = main, [OFF] = off or nil }
end

-- Hand changes are separate events. Never save a partial pair during a swap,
-- when a pole replaces another pole, or while the client is loading links.
local function Refresh(initial, attempt)
    revision = revision + 1
    waitingForData, waitingForCursor = nil, nil
    local token = revision
    local main = Equipped(MAIN)
    Trink.fishingPole = main and main.pole and main or nil
    Trink:UpdateFishingReminder()
    if Trink.weaponPending or Trink.fishingPole or main == false then return end
    local off = Equipped(OFF)
    if not main or off == nil or not (main.guid or main.key)
        or (off and not (off.guid or off.key)) then
        waitingForData = true
        if (attempt or 0) < 4 then
            C_Timer.After(.5, function()
                if revision == token then Refresh(initial, (attempt or 0) + 1) end
            end)
        end
        return
    end
    if initial and (off or main.equip == TWO_HAND or not TrinkDB.fishingWeapons) then
        Remember(main, off)
        return
    end
    local delay = (not off and main.equip ~= TWO_HAND) and 1.5 or .4
    C_Timer.After(delay, function()
        if revision ~= token or Trink.weaponPending then return end
        local current, other = Equipped(MAIN), Equipped(OFF)
        if not Same(main, current) or (off and not Same(off, other)) or (not off and other ~= false) then return end
        if GetCursorInfo() then waitingForCursor = true; return end
        Remember(current, other)
    end)
end

local function Finish(problem)
    local plan = Trink.weaponPending
    Trink.weaponPending = nil
    revision = revision + 1
    if problem then
        if plan[OFF] then
            local item = plan[MAIN]
            TrinkDB.interruptedFishingMain = { id = item.id, guid = item.guid, key = item.key }
        end
        Message(problem)
    else
        TrinkDB.interruptedFishingMain = nil
        Remember(Equipped(MAIN), Equipped(OFF))
    end
    local main = Equipped(MAIN)
    Trink.fishingPole = main and main.pole and main or nil
    Trink:UpdateFishingReminder()
    Trink:Schedule(0)
end

local function Blocked(plan)
    if Trink.bankTransfer or Trink.pending or Trink.ridingGearPending or Trink.weaponPending ~= plan then
        return "Wait for the current equipment or bank transfer to finish."
    end
    if InCombatLockdown() then return "Restore weapons after combat." end
    if Trink:PlayerUnavailable(plan) then
        if Trink.looting or Trink.waitingForLootFrame then return "Finish looting before restoring weapons." end
        return "Restore weapons after returning to life."
    end
    if not Trink:CanSwapGear(plan) then
        return "Finish casting or travelling and clear your cursor before restoring weapons."
    end
end

-- Only a click starts a transaction. Recheck the exact main hand, bag slot and
-- all swap guards before continuing a delayed main-hand confirmation.
local function Verify(timedOut)
    local plan = Trink.weaponPending
    if not plan or plan.equipping then return end
    local main, off = Equipped(MAIN), Equipped(OFF)
    if Same(plan[MAIN], main) then
        if not plan[OFF] or Same(plan[OFF], off) then Finish(); return end
        if off then Finish("Your off hand changed. Check your weapons."); return end
        if not timedOut and plan.hand == MAIN and off == false then
            local reason = Blocked(plan)
            local wanted = plan[OFF]
            local item = BagWeapon(wanted.bag, wanted.bagSlot)
            if reason or not Same(wanted, item) or Locked(item) then
                Finish("Off hand could not be restored. Check your bags and equip it manually.")
                return
            end
            plan.hand, plan.equipping = OFF, true
            local ok = Trink:EquipFromBag(OFF, item)
            plan.equipping = nil
            if not ok then Finish("Equip your off hand manually."); return end
            if Same(wanted, Equipped(OFF)) then Finish(); return end
        end
    elseif main and not Same(plan.pole, main) then
        Finish("Your main hand changed. Check your weapons.")
        return
    end
    if timedOut then Finish("Weapon change unconfirmed. Check your equipment and bags.") end
end

function Trink:RestoreFishingWeapons(main, off)
    local reason = Blocked()
    if reason then Message(reason); return false end
    local pole = Equipped(MAIN)
    if not pole or not pole.pole or TrinkDB.fishingEnabled == false then return false end
    if Equipped(OFF) ~= false then Message("Wait for the off-hand slot to clear."); return false end
    local plan, problem = Plan(main, off)
    if not plan then
        Message(main and problem or problem .. " Right-click to choose from your bags.")
        return false
    end
    plan.pole, plan.equipping = pole, true
    self.weaponPending = plan
    local ok = self:EquipFromBag(MAIN, plan[MAIN])
    plan.equipping = nil
    if not ok then Finish("Couldn't equip the main hand. Check your bags and try again."); return false end
    Verify()
    if self.weaponPending == plan then
        C_Timer.After(2, function()
            if Trink.weaponPending == plan then Verify(true) end
        end)
    end
    return true
end

local warningToken = 0
local function CombatWarning()
    if not Trink.fishingPole or TrinkDB.fishingEnabled == false then return end
    if TrinkDB.fishingSound and PlaySound then
        PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
    if TrinkDB.fishingWarning == false then return end
    if not Trink.fishingWarning then
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetSize(510, 56)
        frame:SetFrameStrata("HIGH")
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 155)
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.08, .01, .01, .85)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        label:SetPoint("CENTER")
        label:SetText("Fishing pole equipped!")
        label:SetTextColor(1, .23, .14)
        frame.label = label
        Trink.fishingWarning = frame
    end
    warningToken = warningToken + 1
    local token = warningToken
    Trink.fishingWarning:Show()
    C_Timer.After(3, function()
        if warningToken == token then Trink.fishingWarning:Hide() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= addonName then return end
        events:UnregisterEvent(event)
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
            "PLAYER_TARGET_CHANGED", "UNIT_FACTION", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT",
            "GET_ITEM_INFO_RECEIVED", "CURSOR_CHANGED" }) do
            events:RegisterEvent(name)
        end
        Refresh(true)
    elseif event == "PLAYER_ENTERING_WORLD" then
        Refresh(true)
    elseif event == "GET_ITEM_INFO_RECEIVED" and waitingForData and Public(arg)
        and (arg == Public(GetInventoryItemID("player", MAIN)) or arg == Public(GetInventoryItemID("player", OFF))) then
        Refresh()
    elseif event == "CURSOR_CHANGED" and waitingForCursor and not GetCursorInfo() then
        Refresh()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" and Public(arg) and (arg == MAIN or arg == OFF) then
        Refresh()
        Verify()
    elseif event == "BAG_UPDATE_DELAYED" then
        if Trink.weaponPending then Verify() end
    elseif event == "PLAYER_TARGET_CHANGED" or (event == "UNIT_FACTION" and (arg == "target" or arg == "player")) then
        if Trink.fishingPole then Trink:UpdateFishingFlash() end
    elseif event == "PLAYER_REGEN_DISABLED" and not inCombat then
        inCombat = true
        if Trink.weaponPending then Finish("Combat interrupted weapon restoration. Check your equipment.") end
        if Trink.fishingPicker then Trink.fishingPicker:Hide() end
        CombatWarning()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        Trink:UpdateFishingReminder()
    elseif event == "PLAYER_LOGOUT" and not Trink.weaponPending then
        local main, off = Equipped(MAIN), Equipped(OFF)
        if main and not main.pole and (off or main.equip == TWO_HAND) then Remember(main, off) end
    end
end)
