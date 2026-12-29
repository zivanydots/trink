-- Optional, read-only item metadata shared with Buff Rag. This file never uses
-- an item; a consumer must still prepare its own secure action before combat.
local _, Trink = ...
TrinkCleanse = TrinkCleanse or {}

local inferred = {}
local negativeUntil = {}
local scanTooltip
local TYPES = { "Bleed", "Poison", "Disease", "Curse", "Magic" }

local function Public(value)
    return not (issecretvalue and issecretvalue(value))
end

local function ItemID(value)
    if not Public(value) or type(value) ~= "number" or value <= 0 or value > 2147483647
        or value ~= math.floor(value) then return nil end
    return value
end

local function ReadBoolean(fn)
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, "player")
    return ok and Public(value) and value == true
end

local function Known(itemID)
    if itemID == 19141 then
        local cleanse = { Bleed = true }
        local swimming = ReadBoolean(IsSwimming)
        local submerged = ReadBoolean(IsSubmerged)
        if swimming or submerged then cleanse.Poison, cleanse.Disease = true, true end
        return { cleanse = cleanse, control = false,
            label = (swimming or submerged) and "Bleed, Poison and Disease cleanse" or "Bleed cleanse" }
    elseif itemID == 17744 then
        return { cleanse = { Poison = true }, control = false, label = "Poison cleanse" }
    elseif itemID == 274444 or itemID == 274445 then
        return { cleanse = {}, control = true, label = "Movement and control break" }
    end
end

local function Has(text, phrase)
    return text:find(" " .. phrase .. " ", 1, true) ~= nil
end

local function Any(text, phrases)
    for _, phrase in ipairs(phrases) do
        if Has(text, phrase) then return true end
    end
    return false
end

local function Classify(text)
    if not Public(text) or type(text) ~= "string" then return nil end
    local normalized = " " .. text:lower():gsub("[%p%c]", " "):gsub("%s+", " ") .. " "
    -- A generic 'target' or group effect is not safe to advertise as self-only.
    if Any(normalized, { "ally", "allies", "friendly", "party", "raid", "enemy", "enemies" })
        or ((Has(normalized, "target") or Has(normalized, "targets"))
            and not Has(normalized, "target yourself")) then return nil end
    if not Any(normalized, { "yourself", "from you", "on you", "your own", "your character",
        "from the wearer", "on the wearer", "from the user", "on the user",
        "from self", "on self", "you free" }) then return nil end
    if not Any(normalized, { "remove", "removes", "removed", "dispel", "dispels",
        "cure", "cures", "cleanse", "cleanses", "clear", "clears",
        "purge", "purges", "break", "breaks", "free", "frees" }) then return nil end

    local cleanse = {}
    if Any(normalized, { "bleed", "bleeds", "bleeding" }) then cleanse.Bleed = true end
    if Any(normalized, { "poison", "poisons", "poisoned" }) then cleanse.Poison = true end
    if Any(normalized, { "disease", "diseases", "diseased" }) then cleanse.Disease = true end
    if Any(normalized, { "curse", "curses", "cursed" }) then cleanse.Curse = true end
    if Any(normalized, { "magic", "magical" }) then cleanse.Magic = true end
    local control = Any(normalized, { "loss of control", "movement impairing",
        "movement impairment", "stun", "stuns", "stunned", "fear", "feared",
        "root", "rooted", "snare", "snared", "charm", "charmed",
        "sleep", "asleep", "polymorph", "silence", "silenced" })
    if not control and not next(cleanse) then return nil end
    local names = {}
    for _, name in ipairs(TYPES) do if cleanse[name] then names[#names + 1] = name end end
    local label = control and (#names > 0 and "Self cleanse and control break" or "Movement and control break")
        or table.concat(names, ", ") .. " cleanse"
    return { cleanse = cleanse, control = control == true, label = label }
end

local function Trinket(itemID)
    if not (C_Item and type(C_Item.GetItemInfoInstant) == "function") then return false end
    local ok, _, _, _, location = pcall(C_Item.GetItemInfoInstant, itemID)
    return ok and Public(location) and location == "INVTYPE_TRINKET"
end

local function TooltipLines(itemID)
    if C_TooltipInfo and type(C_TooltipInfo.GetItemByID) == "function" then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and Public(data) and type(data) == "table" then
            local read, lines = pcall(function() return data.lines end)
            if read and Public(lines) and type(lines) == "table" and #lines > 0 then
                return lines, false
            end
        end
    end
    if not (CreateFrame and GameTooltip and UIParent) then return nil end
    if not scanTooltip then
        scanTooltip = CreateFrame("GameTooltip", "TrinkCleanseScanTooltip", UIParent, "GameTooltipTemplate")
    end
    local ok = pcall(function()
        scanTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        scanTooltip:ClearLines()
        scanTooltip:SetHyperlink("item:" .. itemID)
    end)
    if not ok then return nil end
    local lines = {}
    local count = scanTooltip:NumLines()
    for index = 1, count do
        local region = _G["TrinkCleanseScanTooltipTextLeft" .. index]
        local text = region and region:GetText()
        if Public(text) and type(text) == "string" then
            lines[#lines + 1] = { leftText = text }
        end
    end
    scanTooltip:Hide()
    return #lines > 0 and lines or nil, true
end

local function Infer(itemID)
    if InCombatLockdown and InCombatLockdown() then return nil end
    if not Trinket(itemID) then return nil end
    local lines, untyped = TooltipLines(itemID)
    if not lines then return nil end
    local complete = true
    local result
    for _, line in ipairs(lines) do
        local ok, kind, text = pcall(function() return line.type, line.leftText end)
        if not ok or not Public(kind) or not Public(text) then
            complete = false
        elseif type(text) == "string" then
            local isUse = kind == 44 or ((untyped or kind == nil or kind == 0)
                and text:match("^%s*[Uu]se%s*:"))
            if isUse then
                local candidate = Classify(text)
                if candidate then
                    if not result then result = candidate
                    else
                        for category in pairs(candidate.cleanse) do result.cleanse[category] = true end
                        result.control = result.control or candidate.control
                        result.label = result.control and "Self cleanse and control break"
                            or "Self debuff cleanse"
                    end
                end
            end
        end
    end
    if complete then
        if result then inferred[itemID], negativeUntil[itemID] = result, nil
        elseif type(GetTime) == "function" then
            -- A cold tooltip may be partial. Throttle misses, then retry.
            negativeUntil[itemID] = GetTime() + 5
        end
    end
    return result
end

function TrinkCleanse.Get(itemID)
    itemID = ItemID(itemID)
    if not itemID then return nil end
    local known = Known(itemID)
    if known then return known end
    if negativeUntil[itemID] and type(GetTime) == "function"
        and GetTime() < negativeUntil[itemID] then return nil end
    local metadata = inferred[itemID]
    if metadata == nil then metadata = Infer(itemID) end
    if not metadata then return nil end
    local cleanse = {}
    for category, supported in pairs(metadata.cleanse) do
        if supported then cleanse[category] = true end
    end
    return { cleanse = cleanse, control = metadata.control, label = metadata.label }
end

-- The rule uses the same capabilities as the optional Buff Rag integration.
-- Control breaks have no typed dispel to match.
function Trink:CleanseTypes(id)
    local info = TrinkCleanse.Get(id)
    if info and info.cleanse and next(info.cleanse) then return info.cleanse end
end

local EQUIP_DELAY = 30
Trink.CLEANSE_EQUIP_DELAY = EQUIP_DELAY
local DISPELS = { [1] = "Magic", [2] = "Curse", [3] = "Disease", [4] = "Poison" }

local function Bleeding(aura, index)
    -- Some Forever bleeds have no dispel type. Only accept explicit wording
    -- on the active debuff, never infer bleeding from physical damage alone.
    if not C_TooltipInfo then return false end
    local data
    if C_TooltipInfo.GetUnitDebuffByAuraInstanceID and Public(aura.auraInstanceID)
        and aura.auraInstanceID then
        local ok, result = pcall(C_TooltipInfo.GetUnitDebuffByAuraInstanceID, "player", aura.auraInstanceID)
        if ok and Public(result) then data = result end
    end
    if not data and index and C_TooltipInfo.GetUnitDebuff then
        data = C_TooltipInfo.GetUnitDebuff("player", index)
    end
    if not Public(data) or not data or not Public(data.lines) then return false end
    for _, line in ipairs(data.lines or {}) do
        local text = line.leftText
        if Public(text) and type(text) == "string" then
            text = text:lower()
            if text == "bleeding" or text == "bleeding." or text:match("^bleeding for ")
                or text:match("^bleeding,? taking ") or text:match("^bleeds? for ")
                or text:find("bleed damage every", 1, true) or text:find("bleed damage over", 1, true) then
                return true
            end
        end
    end
    return false
end

local function Collect(snapshot, aura, index)
    if not Public(aura) or type(aura) ~= "table" then return end
    local expires = aura.expirationTime
    if not Public(expires) then return end
    if expires == 0 or (expires == nil and Public(aura.duration) and aura.duration == 0) then
        expires = math.huge
    end
    if type(expires) ~= "number" or expires <= snapshot.now then return end
    local kind = aura.dispelName
    if not Public(kind) then return end
    if not kind or kind == "" or kind == "None" then kind = aura.dispelType end
    if not Public(kind) then return end
    if not kind or kind == "" or kind == "None" or kind == 0 then
        snapshot.untyped = snapshot.untyped or {}
        table.insert(snapshot.untyped, { aura = aura, index = index, expires = expires })
        return
    elseif type(kind) == "number" then
        local enum = Enum and Enum.DispelType
        kind = enum and enum.Bleed == kind and "Bleed" or DISPELS[kind]
    elseif kind == "Bleeding" then
        kind = "Bleed"
    end
    if kind then snapshot.effects[kind] = math.max(snapshot.effects[kind] or 0, expires) end
end

local function Debuffs()
    local snapshot = { now = GetTime(), effects = {} }
    if not C_UnitAuras or InCombatLockdown() then return snapshot end
    local byIndex = C_UnitAuras.GetAuraDataByIndex
    if byIndex then
        for index = 1, 255 do
            local ok, aura = pcall(byIndex, "player", index, "HARMFUL")
            if not ok or (Public(aura) and aura == nil) then break end
            pcall(Collect, snapshot, aura, index)
        end
    elseif C_UnitAuras.GetUnitAuras then
        local ok, list = pcall(C_UnitAuras.GetUnitAuras, "player", "HARMFUL")
        if ok and Public(list) and type(list) == "table" then
            for _, aura in ipairs(list) do pcall(Collect, snapshot, aura) end
        end
    end
    return snapshot
end

-- Read untyped tooltips only when a potential bleed would affect this swap.
local function CheckBleeds(snapshot, ready)
    if not snapshot.untyped or (snapshot.effects.Bleed or 0) > ready then return end
    for _, entry in ipairs(snapshot.untyped) do
        if not entry.checked and entry.expires > ready then
            entry.checked = true
            local ok, bleed = pcall(Bleeding, entry.aura, entry.index)
            if ok and bleed then
                snapshot.effects.Bleed = entry.expires
                return
            end
        end
    end
end

local function ReadyAt(id, now)
    local slot = GetInventoryItemID("player", 13) == id and 13
        or GetInventoryItemID("player", 14) == id and 14
    local ready = now + (slot and 0 or EQUIP_DELAY)
    local start, duration, enabled
    if slot and GetInventoryItemCooldown then
        start, duration, enabled = GetInventoryItemCooldown("player", slot)
    elseif C_Item and C_Item.GetItemCooldown then
        start, duration, enabled = C_Item.GetItemCooldown(id)
    else
        return ready
    end
    if not Public(start) or not Public(duration) or not Public(enabled)
        or type(start) ~= "number" or type(duration) ~= "number"
        or enabled == false or enabled == 0 then return nil end
    return math.max(ready, start + duration)
end

-- Build one snapshot per live plan, only if a carried Cleanse rule can win.
-- Two trinkets that cover the same poison shouldn't displace both DPS slots.
function Trink:SelectCleanse(id, state)
    local types = self:CleanseTypes(id)
    if not types then return false end
    state.debuffs = state.debuffs or Debuffs()
    local debuffs = state.debuffs
    if not next(debuffs.effects) and not (types.Bleed and debuffs.untyped) then return false end
    local ready = ReadyAt(id, debuffs.now)
    if not ready then return false end
    local matching = false
    for kind in pairs(types) do
        if not state[kind] and (debuffs.effects[kind] or 0) > ready then matching = true; break end
    end
    if not matching and types.Bleed and not state.Bleed then
        CheckBleeds(debuffs, ready)
        matching = (debuffs.effects.Bleed or 0) > ready
    end
    if not matching then return false end
    if ready > debuffs.now + EQUIP_DELAY then
        -- Wait in the bags until the equip delay can overlap the remaining cooldown.
        local due = ready - EQUIP_DELAY
        if not self.cleanseDue or due < self.cleanseDue then
            self.cleanseDue = due
            C_Timer.After(due - debuffs.now + .05, function()
                if self.cleanseDue ~= due then return end
                self.cleanseDue = nil
                self:Schedule(0)
            end)
        end
        return false
    end
    for kind in pairs(types) do
        if (debuffs.effects[kind] or 0) > ready then state[kind] = true end
    end
    return true
end
