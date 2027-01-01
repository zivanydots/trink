local _, Trink = ...
local attempts, activeEffects = {}, {}
local COMPASS, COMPASS_SEARCH, COMPASS_COOLDOWN = 4130, 1317740, 180
-- A choice can survive a reload. Only count cooldowns that begin this session.
local compassSince = GetTime()

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function Message(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. text)
end

local function UseSpell(id, checkTooltip)
    if id == COMPASS then return COMPASS_SEARCH end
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
        useEffects[id] = spell
    end
    return not not useEffects[id]
end

-- Cleanse and the Stopwatch's Movement rule already decide exactly when
-- the item is useful. An alternate rule on the same item can still opt in.
function Trink:SupportsCooldownSwap(entry)
    if entry.environment == "cleanse" or (self.STOPWATCH_DURATIONS[entry.id] and entry.environment == "movement") then
        return false
    end
    return self:HasUseEffect(entry.id)
end

-- A missing, restricted or disabled clock is different from a ready item.
-- Return absolute times so an equip lock can overlap the end of a long CD.
local EQUIP_DELAY = Trink.CLEANSE_EQUIP_DELAY or 30
local MIN_USEFUL_TIME = 5
local function Clock(id, slot)
    local start, duration, enabled
    if slot and GetInventoryItemCooldown then
        start, duration, enabled = GetInventoryItemCooldown("player", slot)
    elseif C_Item.GetItemCooldown then
        start, duration, enabled = C_Item.GetItemCooldown(id)
    end
    start, duration, enabled = Public(start), Public(duration), Public(enabled)
    if type(start) ~= "number" or type(duration) ~= "number"
        or (enabled ~= 1 and enabled ~= true) then return end
    return start, start + duration
end

local TIME_UNITS = {
    s = 1, sec = 1, secs = 1, second = 1, seconds = 1,
    m = 60, min = 60, mins = 60, minute = 60, minutes = 60,
    h = 3600, hr = 3600, hrs = 3600, hour = 3600, hours = 3600,
}

-- Read the effect, not the cooldown, periodic tick interval or cast time.
-- Adjacent units form one duration (1 min 5 sec). Separate effects run in parallel.
local function TextDuration(text)
    text = text:gsub("%([^()]-cooldown[^()]*%)", ""):gsub("%([^()]- cd%)", "")
    local longest, total, last, scale = 0, 0
    for pos, amount, unit, after in text:gmatch("()(%d+%.?%d*)[%s%-]*(%a+)()") do
        local factor = TIME_UNITS[unit]
        if factor then
            local prefix, suffix = text:sub(1, pos - 1), text:sub(after)
            local gap = last and text:sub(last, pos - 1)
            if gap and factor < scale and (gap:match("^[%s%.,]*$") or gap:match("^%s+and%s+$")) then
                total = total + tonumber(amount) * factor
            elseif not prefix:match("every%s*$") and not prefix:match("cooldown[%s:]*$")
                and not suffix:match("^%.?%s*cooldown") and not suffix:match("^%.?%s*cast")
                and not suffix:match("^%.?%s*cd%f[%A]") then
                total = tonumber(amount) * factor
            else
                total = 0
            end
            last, scale = after, factor
            longest = math.max(longest, total)
        end
    end
    return longest
end

local function TooltipDuration(data)
    local lines = Public(data) and Public(data.lines)
    local seconds = 0
    for _, line in ipairs(lines or {}) do
        local text = Public(line) and Public(line.leftText)
        if type(text) == "string" then
            text = text:lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text:match("^%s*use%s*:") then seconds = math.max(seconds, TextDuration(text)) end
        end
    end
    return seconds
end

local function EffectDuration(id, slot)
    if id == 270226 then return 30 end -- Golden Banana doubles in Forest & Grassland.
    if Trink.STOPWATCH_DURATIONS[id] then return Trink.STOPWATCH_DURATIONS[id] end
    local seconds = 0
    if C_TooltipInfo then
        if C_TooltipInfo.GetItemByID then seconds = TooltipDuration(C_TooltipInfo.GetItemByID(id)) end
        if seconds == 0 and slot and C_TooltipInfo.GetInventoryItem then
            seconds = TooltipDuration(C_TooltipInfo.GetInventoryItem("player", slot))
        end
    end
    if seconds == 0 and C_Spell and C_Spell.GetSpellDescription then
        local spell = UseSpell(id)
        if type(spell) == "number" then
            local ok, text = pcall(C_Spell.GetSpellDescription, spell)
            if ok and type(Public(text)) == "string" then seconds = TextDuration(text:lower()) end
        end
    end
    if id == 277844 then return math.max(10, seconds) end -- Mirage Mirror, even with private tooltip data.
    return seconds
end

local function AuraUntil(id, now)
    local byIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local list
    if not byIndex then
        if not (C_UnitAuras and C_UnitAuras.GetUnitAuras) then return end
        local ok, data = pcall(C_UnitAuras.GetUnitAuras, "player", "HELPFUL")
        if not ok or not Public(data) then return end
        list = data
    end
    local name, spell
    if C_Item.GetItemSpell then name, spell = C_Item.GetItemSpell(id) end
    name, spell = Public(name), Public(spell)
    local itemName = C_Item.GetItemNameByID and Public(C_Item.GetItemNameByID(id))
    local unreadable = false
    for index = 1, 255 do
        local ok, aura
        if list then ok, aura = true, list[index]
        else ok, aura = pcall(byIndex, "player", index, "HELPFUL") end
        if not ok then return end
        if issecretvalue and issecretvalue(aura) then
            unreadable = true
        elseif not aura then
            if not unreadable then return 0 end
            return
        else
            local key, label = Public(aura.spellId), Public(aura.name)
            if not key and not label then unreadable = true end
            if (key and key == spell) or (label and (label == name or label == itemName)) then
                local expires = Public(aura.expirationTime)
                if type(expires) == "number" and expires > now then return expires end
                if not expires or expires == 0 then unreadable = true end
            end
        end
    end
end

local function EffectUntil(id, slot, start, now, watch)
    if start then
        -- UNIT_AURA can fire repeatedly during a cooldown. Reuse the duration
        -- of this activation, but retry if the tooltip wasn't ready.
        local prior = Trink.cooldownWatch and Trink.cooldownWatch[slot]
        local seconds = prior and prior.id == id and prior.start == start and prior.seconds
        if not seconds then seconds = EffectDuration(id, slot) end
        if seconds > 0 then watch.start, watch.seconds = start, seconds end
        local hold = start + math.max(1, seconds)
        if hold > now then return hold end
    end
    return AuraUntil(id, now)
end

-- Only the live plan requests a wake-up. A hover preview must never start
-- an equipment timer or change which slot will be restored.
local function WakeAt(state, when)
    if when and when > state.now and (not state.due or when < state.due) then state.due = when end
end

function Trink:WatchCooldown(state, id, slot)
    local start, finish = Clock(id, slot)
    if slot then state.watch[slot] = { id = id, finish = finish } end
    return start, finish
end

function Trink:CooldownSwapWindow(state, id, slot, held)
    local start, finish = self:WatchCooldown(state, id, slot)
    -- A newly bagged item can briefly report zero, a shorter shared lock,
    -- or a private clock. Preserve the deadline seen while it was worn.
    if held then finish = math.max(finish or 0, held.finish) end
    if not finish then return end
    local restoreAt = finish - EQUIP_DELAY
    if restoreAt <= state.now or (not held and restoreAt - state.now < MIN_USEFUL_TIME) then return end
    if slot then
        local safe = EffectUntil(id, slot, start, state.now, state.watch[slot])
        if not safe or safe > state.now then
            -- A regular rule may still be waiting when the swap window ends.
            WakeAt(state, safe)
            return nil, true
        end
    end
    WakeAt(state, restoreAt)
    return finish
end

function Trink:CanReplaceDuringCooldown(state, original, finish, id, slot)
    local use = self:HasUseEffect(id)
    if use == false then return true end
    if not use then return false end
    local spell = UseSpell(id)
    if type(spell) == "number" and spell == UseSpell(original) then return false end
    local start, ready = Clock(id, slot)
    if not ready then return false end
    -- A backup already in its slot can be waiting out its own equip lock.
    if slot and ready - start <= EQUIP_DELAY then return true end
    local latest = finish - EQUIP_DELAY * 2 - MIN_USEFUL_TIME
    if not slot and state.now > latest then return false end
    if ready > state.now then
        if ready < latest then WakeAt(state, ready) end
        return false
    end
    return true
end

function Trink:CooldownEffectActive(state, id, slot)
    if self:HasUseEffect(id) == false then return false end
    local start, finish = self:WatchCooldown(state, id, slot)
    if not finish then return true end
    -- A short cooldown alone could be the equip lock. A matching buff
    -- still needs to finish before this slot can be restored.
    local safe = EffectUntil(id, slot, finish - start > EQUIP_DELAY and start or nil, state.now, state.watch[slot])
    WakeAt(state, safe or finish)
    return not safe or safe > state.now
end

function Trink:SetCooldownWatch(state)
    self.cooldownWatch = state and next(state.watch) and state.watch or nil
    self.cooldownSwaps = state and next(state.swaps) and state.swaps or nil
    local due = state and state.due
    if due == self.cooldownDue then return end
    self.cooldownDue = due
    if due then
        C_Timer.After(due - state.now + .05, function()
            if self.cooldownDue ~= due then return end
            self.cooldownDue = nil
            self:Schedule(0)
        end)
    end
end

local function Choice(bag, index)
    local id = Public(C_Container.GetContainerItemID(bag, index))
    if not id or not Trink:IsTrinket(id) or not Trink:CanUseBagTrinket(bag, index, id)
        or id == Public(GetInventoryItemID("player", 13))
        or id == Public(GetInventoryItemID("player", 14)) then return end
    local spell = UseSpell(id, true)
    if not spell then return end
    local info = C_Container.GetContainerItemInfo and Public(C_Container.GetContainerItemInfo(bag, index))
    local name = Public(C_Item.GetItemNameByID(id)) or ("Item #" .. id)
    local locked = info and Public(info.isLocked) == true
    local link = C_Container.GetContainerItemLink and Public(C_Container.GetContainerItemLink(bag, index))
    return { id = id, name = name, link = link, locked = locked,
        spellID = type(spell) == "number" and spell or nil, bag = bag, index = index }
end

local function IsFavourite(id)
    return Trink.db.favourites[id] == true
end

local function SortChoices(items, promoted)
    table.sort(items, function(a, b)
        if b == promoted then return false end
        if a == promoted then return true end
        local first, second = IsFavourite(a.id), IsFavourite(b.id)
        if first ~= second then return first end
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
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
    SortChoices(items)
    return items
end

function Trink:OnUsePick(slot)
    if slot ~= 13 and slot ~= 14 then return end
    local picks = self.db and self.db.onUseSlots
    local pick = picks and picks[slot]
    if type(pick) == "table" and type(pick.id) == "number"
        and pick.id == Public(GetInventoryItemID("player", slot)) then return pick end
end

local function ClearEffect(slot)
    activeEffects[slot] = nil
    if Trink.db.cooldownEffects then Trink.db.cooldownEffects[slot] = nil end
end

-- A bag item becomes a temporary choice only once the client confirms the swap.
function Trink:ConfirmOnUse(pending)
    local slot = pending.slot
    local picks = self.db.onUseSlots
    local prior = picks[slot]
    local previous = pending.base
    if type(prior) == "table" and prior.id == previous then previous = prior.previous end
    picks[slot] = { id = pending.item, spellID = pending.pick.spellID, previous = previous }
    if pending.item == COMPASS then compassSince = GetTime() end
    self.db.suspend[slot], attempts[slot] = nil, nil
    ClearEffect(slot)
end

local function Release(slot, pick)
    if Trink.db.onUseSlots[slot] ~= pick then return end
    Trink.db.onUseSlots[slot], attempts[slot] = nil, nil
    ClearEffect(slot)
    if not InCombatLockdown() then Trink:Schedule(0) end
end

local function ServerTime()
    return GetServerTime and GetServerTime() or GetTime()
end

-- A confirmed use is distinct from an attempt. Keep its slot protected even
-- if the normal rule changes or the other slot is ready to swap first.
local function WaitForEffect(slot, effect, delay, resuming)
    activeEffects[slot] = effect
    if not resuming then
        -- Server time is in whole seconds. Round up so a reload cannot shorten the effect.
        local expires = ServerTime() + math.ceil(delay) + (GetServerTime and 1 or 0)
        if effect.pick then
            effect.pick.effectExpires = expires
        elseif Trink.db.cooldownEffects then
            Trink.db.cooldownEffects[slot] = { id = effect.id, effectExpires = expires }
        end
    end
    C_Timer.After(delay + .05, function()
        if activeEffects[slot] ~= effect then return end
        if effect.id ~= Public(GetInventoryItemID("player", slot))
            or effect.pick ~= Trink:OnUsePick(slot) then
            ClearEffect(slot)
            return
        end
        local now = GetTime()
        local expires = AuraUntil(effect.id, now) or 0
        if effect.retry then
            expires = math.max(expires, effect.retry + EffectDuration(effect.id, slot))
            effect.retry = nil
        end
        if expires > now then
            WaitForEffect(slot, effect, expires - now)
        elseif effect.pick then
            Release(slot, effect.pick)
        else
            ClearEffect(slot)
            if not InCombatLockdown() then Trink:Schedule(0) end
        end
    end)
end

local function ConfirmUse(slot, id, pick)
    attempts[slot] = nil
    if id == COMPASS then
        if pick then Release(slot, pick) end
        return
    end
    local current = activeEffects[slot]
    if current and current.id == id and current.pick == pick then return end
    local seconds = EffectDuration(id, slot)
    local effect = { id = id, pick = pick }
    -- A buff or uncached tooltip can arrive just after the successful cast.
    if seconds == 0 then effect.retry = GetTime() end
    WaitForEffect(slot, effect, math.max(.1, seconds))
end

function Trink:UseEffectActive(slot, id, pick)
    local effect = activeEffects[slot]
    if effect and (effect.id ~= id or effect.pick ~= pick) then
        ClearEffect(slot)
        effect = nil
    end
    if not effect then
        -- Resume a confirmed use after /reload without restarting its duration.
        local saved = pick or (self.db.cooldownEffects and self.db.cooldownEffects[slot])
        if not saved then return false end
        if type(saved) ~= "table" or saved.id ~= id then ClearEffect(slot); return false end
        if type(saved.effectExpires) ~= "number" then return false end
        WaitForEffect(slot, { id = id, pick = pick }, math.max(0, saved.effectExpires - ServerTime()), true)
    end
    return true
end

-- Only monitor normal slots already involved in cooldown swapping.
local function RotationItem(slot)
    local watch = Trink.cooldownWatch and Trink.cooldownWatch[slot]
    local swap = Trink.cooldownSwaps and Trink.cooldownSwaps[slot]
    if not watch and not swap then return end
    local id = Public(GetInventoryItemID("player", slot))
    if (watch and watch.id == id) or (swap and swap.backup == id) then return id end
end

-- Player spell successes cover the bar, a keybind, a macro and other action bars.
function Trink:OnUseSucceeded(spellID)
    spellID = Public(spellID)
    if not spellID or not self.db or not self.db.onUseSlots then return end
    local matched
    for slot, pick in pairs(self.db.onUseSlots) do
        if self:OnUsePick(slot) == pick then
            if not pick.spellID or pick.id == COMPASS then
                local spell = UseSpell(pick.id)
                if type(spell) == "number" then pick.spellID = spell end
            end
            if pick.spellID == spellID then
                if attempts[slot] and GetTime() - attempts[slot].time < 1 then
                    ConfirmUse(slot, pick.id, pick)
                    return
                end
                if matched then return end
                matched = slot
            end
        end
    end
    if matched then
        local pick = self.db.onUseSlots[matched]
        ConfirmUse(matched, pick.id, pick)
    elseif self.cooldownWatch or self.cooldownSwaps then
        for slot = 13, 14 do
            local id = RotationItem(slot)
            if id and not self:OnUsePick(slot) then
                -- Use the same spell cache as the planner, without scanning
                -- item tooltips on unrelated player casts.
                local spell = useEffects[id]
                if spell == nil or spell == true then
                    spell = UseSpell(id)
                    if type(spell) == "number" then useEffects[id] = spell end
                end
                if spell == spellID then ConfirmUse(slot, id) end
            end
        end
    end
end

-- A macro or action bar need not fire Trink's PreClick. The Compass's full
-- search cooldown is distinct from the equip delay and short shared locks.
local function CompassUsed(slot)
    local start, finish = Clock(COMPASS, slot)
    return start and start > compassSince and start <= GetTime() and finish == start + COMPASS_COOLDOWN
end

-- A click alone is not a use. If the client doesn't expose a matching spell,
-- require a ready slot and a new cooldown starting at that click. Ignore GCDs,
-- equip delays already in progress and shared cooldowns without a click.
function Trink:CheckOnUseCooldowns()
    -- Reuse the bar's existing notifications. No bag scans on a global cooldown.
    if self.cooldownWatch and not self.scheduled and not InCombatLockdown() then
        for slot, watch in pairs(self.cooldownWatch) do
            if Public(GetInventoryItemID("player", slot)) == watch.id then
                local start, finish = Clock(watch.id, slot)
                if finish and finish ~= watch.finish and (finish - start > EQUIP_DELAY
                    or not watch.finish or watch.finish > GetTime() + EQUIP_DELAY) then
                    self:Schedule(.1)
                    break
                end
            end
        end
    end
    local picks = self.db and self.db.onUseSlots
    if picks then
        for slot, pick in pairs(picks) do
            if type(pick) == "table" and pick.id == COMPASS and self:OnUsePick(slot) == pick
                and (CompassUsed(slot) or CompassUsed()) then
                Release(slot, pick)
            end
        end
    end
    for slot, attempt in pairs(attempts) do
        local pick = self:OnUsePick(slot)
        if pick ~= attempt.pick or (not pick and RotationItem(slot) ~= attempt.id) then
            attempts[slot] = nil
        else
            local start, duration = GetInventoryItemCooldown("player", slot)
            start, duration = Public(start), Public(duration)
            if start and duration and duration > 2 and start >= attempt.time - .1
                and start <= attempt.time + 1 then
                ConfirmUse(slot, attempt.id, pick)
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
    local id = pick and pick.id or RotationItem(slot)
    if not id or id == COMPASS or not GetInventoryItemCooldown then return end
    local start, duration, enabled = GetInventoryItemCooldown("player", slot)
    start, duration, enabled = Public(start), Public(duration), Public(enabled)
    if not start or not duration or enabled == false or enabled == 0
        or start + duration > GetTime() then return end
    attempts[slot] = { time = GetTime(), id = id, pick = pick }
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

-- Format after sorting so texture IDs never affect the order of item names.
function Trink:TrinketMenuLabel(id, name, showCooldown)
    if not id then return name end
    local icon = C_Item.GetItemIconByID and Public(C_Item.GetItemIconByID(id))
    local label = icon and ("|T" .. icon .. ":16:16|t  " .. name) or name
    if showCooldown and C_Item.GetItemCooldown then
        local start, duration = C_Item.GetItemCooldown(id)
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

function Trink:SetTrinketMenuTooltip(option, id, link)
    if id and option and option.SetTooltip then
        option:SetTooltip(function(tooltip) self:SetTrinketDetails(tooltip, id, link) end)
    end
end

-- Use the menu's pooled child controls. The star handles its own click,
-- leaving the rest of the row available for the normal equip action.
local function AddStar(row, item, regroup)
    local star = MenuTemplates.AttachBasicButton(row, 18, 18)
    star:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    star:SetEnabled(not item.locked)
    local icon = star:AttachTexture()
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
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
        HideTooltip()
        -- Direct star clicks save immediately, even during a draft removal.
        local starred = not IsFavourite(item.id) or nil
        TrinkDB.favourites[item.id] = starred
        if Trink.editingOptions then
            Trink.db.favourites[item.id] = starred
            Trink:UpdateSaveButton()
        end
        Trink:RefreshItemBadges()
        regroup(item)
    end)
    return math.ceil(row.fontString:GetUnboundedStringWidth()) + 28, 20
end

function Trink:OpenOnUseMenu(button)
    if InCombatLockdown() then Message("Equip trinkets outside combat."); return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local slot = button.slot
    local items = Choices()
    local menu
    local function BuildMenu(_, root)
        local function Regroup(item)
            -- Headers and dividers change too. Rebuild from the open list at
            -- its original anchor, before the next frame is drawn.
            SortChoices(items, IsFavourite(item.id) and item or nil)
            local point, relative, relativePoint, x, y
            if menu and menu.GetPoint then
                point, relative, relativePoint, x, y = menu:GetPoint(1)
            end
            menu = MenuUtil.CreateContextMenu(button, BuildMenu)
            if menu and point then
                menu:ClearAllPoints()
                menu:SetPoint(point, relative, relativePoint, x, y)
            end
        end
        local pick = self:OnUsePick(slot)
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
            local label = self:TrinketMenuLabel(item.id, item.name, not item.locked)
            if item.locked then label = label .. " (locked)" end
            local option = root:CreateButton(label, function() Select(slot, item) end)
            if option and option.SetEnabled and item.locked then option:SetEnabled(false) end
            if option and option.AddInitializer and MenuTemplates and MenuTemplates.AttachBasicButton then
                option:AddInitializer(function(row) return AddStar(row, item, Regroup) end)
            end
            self:SetTrinketMenuTooltip(option, item.id, item.link)
        end
        if self.AddBarCooldownMenu then self:AddBarCooldownMenu(root, slot) end
    end
    GameTooltip:Hide()
    menu = MenuUtil.CreateContextMenu(button, BuildMenu)
end
