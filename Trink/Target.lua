local _, Trink = ...

-- Each choice is a normal rule environment, so slots, previews, place
-- limits and backups work the same way as they do for other rules.
Trink.TARGET_TYPES = {
    { key = "murloc", label = "Murloc", summary = "Targeting a Murloc" },
    { key = "undead", label = "Undead", summary = "Targeting Undead", id = 6 },
    { key = "troll", label = "Troll", summary = "Targeting a Troll" },
    { key = "beast", label = "Beast", summary = "Targeting a Beast", id = 1 },
    { key = "demon", label = "Demon", summary = "Targeting a Demon", id = 3 },
    { key = "demonOrUndead", label = "Demon or Undead", summary = "Targeting Demons or Undead" },
    { key = "dragonkin", label = "Dragonkin", summary = "Targeting Dragonkin", id = 2 },
    { key = "elemental", label = "Elemental", summary = "Targeting an Elemental", id = 4 },
    { key = "giant", label = "Giant", summary = "Targeting a Giant", id = 5 },
    { key = "humanoid", label = "Humanoid", summary = "Targeting a Humanoid", id = 7 },
    { key = "mechanical", label = "Mechanical", summary = "Targeting a Mechanical unit", id = 9 },
}
local typeKeys = {}
Trink.TARGET_LABELS, Trink.TARGET_SUMMARIES = {}, {}
for _, option in ipairs(Trink.TARGET_TYPES) do
    Trink.TARGET_LABELS[option.key] = option.label
    Trink.TARGET_SUMMARIES[option.key] = option.summary
    if option.id then typeKeys[option.id] = option.key end
    typeKeys[option.label] = option.key
end

Trink.TARGET_TRINKETS = {
    [273840] = "murloc", -- Cursed Murloc Eye
    [275347] = "undead", -- Lichbane
    [10455] = "troll", -- Chained Essence of Eranikus
    [278487] = "beast", [291869] = "beast", -- Wild God's Favor / Blessing
    [278990] = "demon", [280573] = "demon", -- Left / Right Tusk of Umbrinoth
    [23206] = "demonOrUndead", [23207] = "demonOrUndead", -- Mark of the Champion
    [282778] = "dragonkin", [22268] = "dragonkin", -- Mark of the Red Flight / Draconic Infused Emblem
    [278419] = "elemental", -- Old Gloomlurker Eye
    [284231] = "humanoid", [18465] = "humanoid", -- Sayaad Charm / Rogue Royal Seal of Eldre'Thalas
    [7506] = "mechanical", [18537] = "mechanical", -- Gnomish Universal Remote / Counterattack Lodestone
}

-- The two variants in each of these Forever unique-equipped groups share a limit.
Trink.EXCLUSIVE_PARTNER = {
    [278487] = 291869, [291869] = 278487,
    [278990] = 280573, [280573] = 278990,
}

-- Murlocs and Trolls usually report "Humanoid". Include named enemies
-- and common tribes so an English name is not required for known NPCs.
local species = {}
for _, id in ipairs({
    46, 126, 127, 171, 285, 391, 422, 456, 458, 513, 515, 517, 519, 520, 544, 545, 548, 578,
    645, 732, 735, 747, 750, 751, 752, 871, 873, 875, 877, 879, 1024, 1025, 1026, 1027, 1028,
    1029, 1083, 1259, 1418, 1541, 1543, 1544, 1545, 1767, 1768, 1908, 1909, 1957, 1958,
    2201, 2202, 2203, 2204, 2205, 2206, 2207, 2208, 2374, 2375, 2376, 2377, 3654,
    3737, 3739, 3740, 3742, 4358, 4359, 4360, 4361, 4362, 4363, 4457, 4458, 4459, 4460,
    4461, 4818, 4819, 4820, 6243, 7015, 10323, 14276, 14487, 204921, 205767, 209214,
    211338, 236818, 250282, 250283, 255898, 255899, 255900, 255903, 255904, 256801,
    258849, 258856, 270911,
}) do species[id] = "murloc" end
for _, id in ipairs({
    587, 588, 595, 597, 660, 667, 669, 670, 671, 672, 694, 696, 697, 699, 701, 702, 706,
    780, 781, 782, 783, 784, 946, 1120, 1121, 1122, 1123, 1124, 1397, 2552, 2553, 2554,
    2555, 2556, 2557, 2558, 2605, 2639, 2640, 2641, 2642, 2643, 2644, 2645, 2646, 2647,
    2648, 2649, 2650, 2651, 2652, 2653, 2654, 4465, 4466, 4467, 5256, 5259, 5269, 5271,
    5273, 5645, 5646, 5647, 5648, 5649, 5650, 5710, 5711, 5712, 5713, 5714, 5715, 5716,
    5717, 7246, 7247, 7267, 7268, 7271, 7274, 7275, 7787, 7788, 7789, 7795, 7797, 7809,
    8127, 8560, 8561, 8562, 8876, 8877, 9239, 9240, 9241, 9265, 9266, 9267, 9268, 9269,
    10919, 10983, 11196, 11292, 11338, 11339, 11340, 11346, 11350, 11351, 11352, 11353,
    11356, 11380, 11382, 11387, 11388, 11389, 11390, 11391, 11830, 11831, 14507, 14509,
    14510, 14515, 14517, 14748, 14750, 217783, 218029, 218032, 218721, 220076, 221426,
}) do species[id] = "troll" end

local tribes = {
    Bluegill = "murloc", Greymist = "murloc", Saltscale = "murloc", Saltspittle = "murloc",
    Mirefin = "murloc", Murkgill = "murloc", Blindlight = "murloc",
    Bloodscalp = "troll", Skullsplitter = "troll", Frostmane = "troll", Sandfury = "troll",
    Witherbark = "troll", Vilebranch = "troll", Mossflayer = "troll", Gurubashi = "troll",
    Smolderthorn = "troll", Shatterspear = "troll", Winterax = "troll", ["Atal'ai"] = "troll",
    Hakkari = "troll",
}

local function Secret(value)
    return issecretvalue and issecretvalue(value)
end

local function CreatureID()
    if UnitCreatureID then
        local ok, id = pcall(UnitCreatureID, "target")
        if ok and not Secret(id) then return id end
    elseif UnitGUID then
        local guid = UnitGUID("target")
        if not Secret(guid) and type(guid) == "string" then
            local id = guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
            return tonumber(id)
        end
    end
end

local function HumanoidSpecies(id)
    if species[id] then return species[id] end
    if UnitCreatureFamily then
        local family = UnitCreatureFamily("target")
        if not Secret(family) and (family == "Murloc" or family == "Troll") then return typeKeys[family] end
    end
    if UnitRace then
        local _, race = UnitRace("target")
        if not Secret(race) and (race == "Troll" or race == "Murloc") then return typeKeys[race] end
    end
    local name = UnitName and UnitName("target")
    if Secret(name) or type(name) ~= "string" then return end
    if name:find("%f[%a]Murloc%f[%A]") or name:find("^Vile Fin ") or name:find("^Torn Fin ") then
        return "murloc"
    end
    if name == "Troll" or name:find(" Troll$") or name:find("^Troll ") then return "troll" end
    return tribes[name:match("^%S+")]
end

function Trink:TargetInfo()
    if InCombatLockdown() then return nil, nil, nil, "swaps paused in combat" end
    if not UnitExists or not UnitCreatureType or not UnitCanAttack
        or not UnitIsPlayer or not UnitIsDeadOrGhost then return nil, nil, nil, "information unavailable" end
    local exists = UnitExists("target")
    if Secret(exists) then return nil, nil, nil, "information restricted by WoW" end
    if not exists then return end
    local player, dead = UnitIsPlayer("target"), UnitIsDeadOrGhost("target")
    local attackable = UnitCanAttack("player", "target")
    if Secret(player) or Secret(dead) or Secret(attackable) then
        return nil, nil, nil, "information restricted by WoW"
    end
    if player then return nil, nil, nil, "player" end
    if dead then return nil, nil, nil, "dead" end
    if not attackable then return nil, nil, nil, "cannot be attacked" end
    local name, id = UnitCreatureType("target")
    local kind = not Secret(id) and typeKeys[id] or not Secret(name) and typeKeys[name]
    if not kind then
        if Secret(name) or Secret(id) then return nil, nil, nil, "creature type restricted by WoW" end
        return nil, nil, nil, "no supported creature type"
    end
    if kind == "humanoid" then
        local creatureID = CreatureID()
        return kind, HumanoidSpecies(creatureID), creatureID
    end
    if kind == "murloc" or kind == "troll" then return "humanoid", kind end
    if kind == "demon" or kind == "undead" then return kind, "demonOrUndead" end
    return kind
end

-- Only changes relevant to enabled rules should wake the equipment planner
-- or end a manual pause. Never run a bag scan on a target change by itself.
function Trink:ReadTarget(environment)
    if not self.db or not self.db.enabled or InCombatLockdown() then return end
    local kind, related, match
    for _, row in ipairs(self.db.items) do
        local key = row.environment
        if row.enabled and self.TARGET_LABELS[key] then
            if not kind then
                kind, related = self:TargetInfo()
                if not kind then return end
            end
            if key == kind or key == related then
                if environment then environment[key] = true end
                if not match or key == "murloc" or key == "troll" or match == "demonOrUndead" then
                    match = key
                end
            end
        end
    end
    return match
end
