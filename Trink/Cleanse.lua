-- Optional, read-only item metadata shared with Buff Rag. This file never uses
-- an item; a consumer must still prepare its own secure action before combat.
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
