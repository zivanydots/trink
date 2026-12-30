local _, Trink = ...
local attempts = {}

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function Message(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. text)
end

local function UseSpell(id, checkTooltip)
    local readable = true
    if C_Item.GetItemSpell then
        local name, spell = C_Item.GetItemSpell(id)
        if issecretvalue and issecretvalue(name) then name, readable = nil, false end
        if issecretvalue and issecretvalue(spell) then spell, readable = nil, false end
        if type(spell) == "number" and spell > 0 then return spell end
        if name and name ~= "" then return true end
    end
    if not checkTooltip then return end
    -- Some items expose a Use line before the spell data has loaded.
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
        if readable and C_Item.GetItemSpell and C_Item.GetItemNameByID
            and Public(C_Item.GetItemNameByID(id)) then return false end
        return
    end
    local data = Public(C_TooltipInfo.GetItemByID(id))
    local lines = data and Public(data.lines)
    if not lines then return end
    local details = false
    for index, line in ipairs(lines) do
        if issecretvalue and (issecretvalue(line) or issecretvalue(line.leftText)) then
            readable = false
        elseif type(line.leftText) == "string" then
            if line.leftText:match("^%s*[Uu]se%s*:") then return true end
            if index > 1 and line.leftText ~= "" then details = true end
        end
    end
    if readable and details then return false end
end

-- Only cache known effects for slot planning. Retry incomplete item data later.
local useEffects = {}
function Trink:HasUseEffect(id)
    if issecretvalue and issecretvalue(id) then return nil end
    if not id then return false end
    if useEffects[id] == nil then
        local spell = UseSpell(id, true)
        if spell == nil then return nil end
        useEffects[id] = not not spell
    end
    return useEffects[id]
end

local function Choice(bag, index)
    local id = Public(C_Container.GetContainerItemID(bag, index))
    if not id or not Trink:IsTrinket(id) or id == Public(GetInventoryItemID("player", 13))
        or id == Public(GetInventoryItemID("player", 14)) then return end
    local spell = UseSpell(id, true)
    if not spell then return end
    local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, index))
    local name = Public(C_Item.GetItemNameByID(id)) or ("Item #" .. id)
    local icon = C_Item.GetItemIconByID and Public(C_Item.GetItemIconByID(id))
    local locked = info and Public(info.isLocked) == true
    local link = C_Container.GetContainerItemLink and Public(C_Container.GetContainerItemLink(bag, index))
    return { id = id, name = name, icon = icon, link = link, locked = locked,
        spellID = type(spell) == "number" and spell or nil, bag = bag, index = index }
end

local function IsFavourite(id)
    return TrinkDB.favourites[id] == true
end

-- No standing bag cache. A name appears once even if several copies are held.
local function Choices()
    local byID, items = {}, {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for index = 1, Public(C_Container.GetContainerNumSlots(bag)) or 0 do
            local item = Choice(bag, index)
            if item and (not byID[item.id] or byID[item.id].locked) then byID[item.id] = item end
        end
    end
    for _, item in pairs(byID) do items[#items + 1] = item end
    table.sort(items, function(a, b)
        local first, second = IsFavourite(a.id), IsFavourite(b.id)
        if first ~= second then return first end
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return items
end

function Trink:OnUsePick(slot)
    if slot ~= 13 and slot ~= 14 then return end
    local picks = self.db and self.db.onUseSlots
    local pick = picks and picks[slot]
    if type(pick) == "table" and type(pick.id) == "number"
        and pick.id == Public(GetInventoryItemID("player", slot)) then return pick end
end

-- A bag item becomes a temporary choice only once the client confirms the swap.
function Trink:ConfirmOnUse(pending)
    local slot = pending.slot
    local picks = self.db.onUseSlots
    local prior = picks[slot]
    local previous = pending.base
    if type(prior) == "table" and prior.id == previous then previous = prior.previous end
    picks[slot] = { id = pending.item, spellID = pending.pick.spellID, previous = previous }
    self.db.suspend[slot], attempts[slot] = nil, nil
end

local function Release(slot, pick)
    if Trink.db.onUseSlots[slot] ~= pick then return end
    Trink.db.onUseSlots[slot], attempts[slot] = nil, nil
    if not InCombatLockdown() then Trink:Schedule(0) end
end

-- Player spell successes cover the bar, a keybind, a macro and other action bars.
function Trink:OnUseSucceeded(spellID)
    spellID = Public(spellID)
    if not spellID or not self.db or not self.db.onUseSlots then return end
    local matched
    for slot, pick in pairs(self.db.onUseSlots) do
        if self:OnUsePick(slot) == pick then
            if not pick.spellID then
                local spell = UseSpell(pick.id)
                if type(spell) == "number" then pick.spellID = spell end
            end
            if pick.spellID == spellID then
                if attempts[slot] and GetTime() - attempts[slot].time < 1 then
                    Release(slot, pick)
                    return
                end
                if matched then return end
                matched = slot
            end
        end
    end
    if matched then Release(matched, self.db.onUseSlots[matched]) end
end

-- A click alone is not a use. If the client doesn't expose a matching spell,
-- require a ready slot and a new cooldown starting at that click. Ignore GCDs,
-- equip delays already in progress and shared cooldowns without a click.
function Trink:CheckOnUseCooldowns()
    for slot, attempt in pairs(attempts) do
        local pick = self:OnUsePick(slot)
        if pick ~= attempt.pick then
            attempts[slot] = nil
        else
            local start, duration = GetInventoryItemCooldown("player", slot)
            start, duration = Public(start), Public(duration)
            if start and duration and duration > 2 and start >= attempt.time - .1
                and start <= attempt.time + 1 then
                Release(slot, pick)
            elseif GetTime() - attempt.time > 1 and not InCombatLockdown() then
                attempts[slot] = nil
            end
        end
    end
end

function Trink:OnUsePressed(slot)
    -- A normal trinket in the other slot can also trigger a shared cooldown.
    attempts[slot == 13 and 14 or 13] = nil
    local pick = self:OnUsePick(slot)
    if not pick or not GetInventoryItemCooldown then return end
    local start, duration, enabled = GetInventoryItemCooldown("player", slot)
    start, duration, enabled = Public(start), Public(duration), Public(enabled)
    if not start or not duration or enabled == false or enabled == 0
        or start + duration > GetTime() then return end
    attempts[slot] = { time = GetTime(), pick = pick }
end

local function Select(slot, item)
    if InCombatLockdown() then Message("Equip trinkets outside combat."); return end
    if Trink.pending or Trink.ridingGearPending or Trink.bankTransfer or Trink:PlayerUnavailable() then
        Message("Wait for looting or equipment changes to finish and try again.")
        return
    end
    local current = Choice(item.bag, item.index)
    if not current or current.id ~= item.id or current.locked then
        Message("That trinket moved or is locked. Reopen the menu and try again.")
        return
    end
    if not Trink:TryEquip(slot, current.id, "onUse", current) then
        Message("Finish casting or travelling and clear your cursor before swapping.")
    end
end

local function ItemLabel(item)
    local icon = item.icon and ("|T" .. item.icon .. ":16:16|t  ") or ""
    local label = icon .. item.name
    if item.locked then return label .. " (locked)" end
    if C_Item.GetItemCooldown then
        local start, duration = C_Item.GetItemCooldown(item.id)
        start, duration = Public(start), Public(duration)
        if start and duration then
            local remaining = math.ceil(start + duration - GetTime())
            if remaining > 0 then
                return label .. string.format("  |cffffcc66%d:%02d|r", math.floor(remaining / 60), remaining % 60)
            end
        end
    end
    return label
end

-- Use the menu's pooled child controls. The star handles its own click,
-- leaving the rest of the row available for the normal equip action.
local function AddStar(row, item)
    local star = MenuTemplates.AttachBasicButton(row, 18, 18)
    star:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    star:SetEnabled(not item.locked)
    local icon = star:AttachTexture()
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    local function Update()
        local favourite = IsFavourite(item.id)
        local atlas = favourite and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            icon:SetAtlas(atlas)
        else
            -- The Forever friends list also provides a star on clients
            -- without the auction house atlas pair.
            icon.noRecurseHierarchy = true
            icon:SetAtlas("friendslist-favorite")
            icon:SetDesaturated(not favourite)
            icon:SetAlpha(favourite and 1 or .6)
        end
    end
    local function ShowTooltip()
        GameTooltip:SetOwner(star, "ANCHOR_RIGHT")
        GameTooltip:SetText(IsFavourite(item.id) and "Remove from Favourites" or "Add to Favourites", 1, .82, 0)
        GameTooltip:AddLine("Favourites appear first in both slot menus.", 1, 1, 1)
        GameTooltip:Show()
    end
    local function HideTooltip()
        if GameTooltip:GetOwner() == star then GameTooltip:Hide() end
    end
    star:SetScript("OnEnter", ShowTooltip)
    star:SetScript("OnLeave", HideTooltip)
    star:SetScript("OnHide", HideTooltip)
    star:SetScript("OnClick", function(_, mouseButton)
        if mouseButton ~= "LeftButton" or InCombatLockdown() or item.locked then return end
        -- Save independently of any open rules draft. Regroup on next
        -- open so the player can still click this row without it moving.
        TrinkDB.favourites[item.id] = not IsFavourite(item.id) or nil
        Update()
        if GameTooltip:GetOwner() == star then ShowTooltip() end
        Trink:RefreshItemBadges()
    end)
    Update()
    return math.ceil(row.fontString:GetUnboundedStringWidth()) + 28, 20
end

function Trink:OpenOnUseMenu(button)
    if InCombatLockdown() then Message("Equip trinkets outside combat."); return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local slot = button.slot
    local pick = self:OnUsePick(slot)
    local items = Choices()
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(button, function(_, root)
        if #items > 10 and root.SetScrollMode then root:SetScrollMode(260) end
        root:CreateTitle("Slot " .. (slot - 12) .. " - Equip until used")
        if pick then
            root:CreateButton("Return to normal", function()
                if not InCombatLockdown() then Release(slot, pick) end
            end)
            if root.CreateDivider then root:CreateDivider() end
        end
        if #items == 0 then root:CreateTitle("No on-use trinkets in bags") end
        local favourites = items[1] and IsFavourite(items[1].id)
        if favourites then root:CreateTitle("Favourites") end
        for _, item in ipairs(items) do
            if favourites and not IsFavourite(item.id) then
                favourites = false
                if root.CreateDivider then root:CreateDivider() end
                root:CreateTitle("Other trinkets")
            end
            local option = root:CreateButton(ItemLabel(item), function() Select(slot, item) end)
            if option and option.SetEnabled and item.locked then option:SetEnabled(false) end
            if option and option.AddInitializer and MenuTemplates and MenuTemplates.AttachBasicButton then
                option:AddInitializer(function(row) return AddStar(row, item) end)
            end
            if option and option.SetTooltip then
                option:SetTooltip(function(tooltip)
                    Trink:SetTrinketDetails(tooltip, item.id, item.link)
                end)
            end
        end
    end)
end
