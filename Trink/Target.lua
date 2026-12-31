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
    { key = "naga", label = "Naga", summary = "Targeting Naga" },
    { key = "satyr", label = "Satyr", summary = "Targeting a Satyr" },
    { key = "nagaOrSatyr", label = "Naga or Satyr", summary = "Targeting Naga or Satyrs" },
    { key = "furbolg", label = "Furbolg", summary = "Targeting a Furbolg" },
}
local typeKeys = {}
Trink.TARGET_LABELS, Trink.TARGET_SUMMARIES = {}, {}
for _, option in ipairs(Trink.TARGET_TYPES) do
    Trink.TARGET_LABELS[option.key] = option.label
    Trink.TARGET_SUMMARIES[option.key] = option.summary
    if option.id then typeKeys[option.id] = option.key end
    typeKeys[option.label] = option.key
end

-- Keep players out of the creature picker and creature type lookup.
Trink.PLAYER_TARGET_TYPES = {
    { key = "enemyPlayer", label = "Any class", summary = "Targeting an enemy player" },
}
local classKeys = {}
for _, class in ipairs({
    { "Druid", 11 }, { "Hunter", 3 }, { "Mage", 8 }, { "Paladin", 2 }, { "Priest", 5 },
    { "Rogue", 4 }, { "Shaman", 7 }, { "Warlock", 9 }, { "Warrior", 1 },
}) do
    local label, id = class[1], class[2]
    local token = label:upper()
    local key = "enemyPlayer" .. token
    classKeys[token], classKeys[id] = key, key
    table.insert(Trink.PLAYER_TARGET_TYPES, {
        key = key, label = label, summary = "Targeting an enemy " .. label,
    })
end
Trink.PLAYER_TARGET_LABELS = {}
for _, option in ipairs(Trink.PLAYER_TARGET_TYPES) do
    Trink.PLAYER_TARGET_LABELS[option.key] = option.label
    Trink.TARGET_LABELS[option.key] = option.key == "enemyPlayer" and "Enemy player" or option.label
    Trink.TARGET_SUMMARIES[option.key] = option.summary
end

function Trink:PlayerClassSelected(entry, key)
    if not self.PLAYER_TARGET_LABELS[key] then return false end
    if entry.environment == key then return true end
    if entry.extraClasses then
        for _, other in ipairs(entry.extraClasses) do
            if other == key then return true end
        end
    end
    return false
end

-- Keep single-class saves unchanged. In a group the first class in menu
-- order is the environment, so picking the same set always gives the same rule.
function Trink:NormalizePlayerClasses(primary, extras, toggle)
    if not self.PLAYER_TARGET_LABELS[primary] then return primary end
    if toggle == "enemyPlayer" then return "enemyPlayer" end
    if not toggle and (primary == "enemyPlayer" or type(extras) ~= "table") then return primary end
    local selected = { [primary] = true }
    if primary ~= "enemyPlayer" and type(extras) == "table" then
        for index, key in pairs(extras) do
            if type(index) == "number" and self.PLAYER_TARGET_LABELS[key] then selected[key] = true end
        end
    end
    if toggle then selected[toggle] = not selected[toggle] end
    local ordered = {}
    for i = 2, #self.PLAYER_TARGET_TYPES do
        local key = self.PLAYER_TARGET_TYPES[i].key
        if selected[key] then ordered[#ordered + 1] = key end
    end
    if #ordered == 0 or #ordered == #self.PLAYER_TARGET_TYPES - 1 then return "enemyPlayer" end
    local first = table.remove(ordered, 1)
    return first, #ordered > 0 and ordered or nil
end

function Trink:TogglePlayerClass(entry, key)
    if not self.PLAYER_TARGET_LABELS[entry.environment] or not self.PLAYER_TARGET_LABELS[key]
        or (key == "enemyPlayer" and entry.environment == key) then return false end
    entry.environment, entry.extraClasses = self:NormalizePlayerClasses(entry.environment, entry.extraClasses, key)
    return true
end

Trink.TARGET_TRINKETS = {
    [273840] = "murloc", -- Cursed Murloc Eye
    [275347] = "undead", -- Lichbane
    [10455] = "troll", -- Chained Essence of Eranikus
    [260205] = "nagaOrSatyr", -- Highborne Research Tablet
    [269741] = "furbolg", -- Scented Runewood Brooch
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

-- Species share a broader creature type. Keep both matches available.
local parents = { murloc = "humanoid", troll = "humanoid", naga = "humanoid", satyr = "demon",
    furbolg = "humanoid" }
local beastFurbolgTarget = "beast:furbolg"

function Trink:IsSpeciesRule(key)
    return parents[key] ~= nil or key == "nagaOrSatyr" or key == beastFurbolgTarget
        or (key ~= "enemyPlayer" and self.PLAYER_TARGET_LABELS[key] ~= nil)
end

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
for _, id in ipairs({
    2183, 2369, 2596, 2775, 3711, 3712, 3944, 4364, 4371, 4711, 4831,
    5331, 5332, 5333, 5334, 5335, 5336, 5337, 5343, 6190, 6196, 7016, 7886, 14229, 204068, 275662,
}) do species[id] = "naga" end
for _, id in ipairs({
    3752, 3754, 3755, 3757, 3758, 3763, 3765, 4670, 7105, 7106,
    11451, 11452, 11453, 11456, 11457, 11490, 11492, 12236, 236874, 244129, 247234, 247248, 255347, 258668,
    280426, 280427,
}) do species[id] = "satyr" end
for _, id in ipairs({
    2010, 2012, 2039, 2324, 3743, 3748, 3922, 3924, 6188, 7153, 7154, 7157, 7439, 7440, 7441,
    9462, 10738, 11516, 11690, 11713, 237732, 237736, 237738, 247237, 247996, 249216, 249217,
    250027, 252063, 252096, 252116, 255394, 258508, 258516, 259874, 259876, 267532, 267533,
    267799, 280424, 280425,
}) do species[id] = "furbolg" end

-- Blackmaw Behemoth and Elder Shaman Bloodmane are classified as Beasts.
local beastFurbolgs = { [247207] = true, [247209] = true }

local tribes = {
    Bluegill = "murloc", Greymist = "murloc", Saltscale = "murloc", Saltspittle = "murloc",
    Mirefin = "murloc", Murkgill = "murloc", Blindlight = "murloc",
    Bloodscalp = "troll", Skullsplitter = "troll", Frostmane = "troll", Sandfury = "troll",
    Witherbark = "troll", Vilebranch = "troll", Mossflayer = "troll", Gurubashi = "troll",
    Smolderthorn = "troll", Shatterspear = "troll", Winterax = "troll", ["Atal'ai"] = "troll",
    Hakkari = "troll",
    Spitelash = "naga", Hatecrest = "naga", Wrathtail = "naga", Daggerspine = "naga",
    Slitherblade = "naga", Strashaz = "naga", Stormscale = "naga",
    Legashi = "satyr", Xavian = "satyr", Felmusk = "satyr", Bleakheart = "satyr",
    Hatefury = "satyr", Jadefire = "satyr",
    Deadwood = "furbolg", Winterfall = "furbolg", Timbermaw = "furbolg", Blackmaw = "furbolg",
    Barkskin = "furbolg", Gnarlpine = "furbolg", Blackwood = "furbolg", Thistlefur = "furbolg",
    Foulweald = "furbolg",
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

local function TargetSpecies(kind, id)
    if parents[species[id]] == kind then return species[id] end
    if UnitCreatureFamily then
        local family = UnitCreatureFamily("target")
        if not Secret(family) and parents[typeKeys[family]] == kind then return typeKeys[family] end
    end
    if UnitRace then
        local _, race, raceID = UnitRace("target")
        if kind == "humanoid" and not Secret(raceID) and raceID == 13 then return "naga" end
        if not Secret(race) then
            if kind == "humanoid" and race == "Naga_" then return "naga" end
            if parents[typeKeys[race]] == kind then return typeKeys[race] end
        end
    end
    local name = UnitName and UnitName("target")
    if Secret(name) or type(name) ~= "string" then return end
    local tribe = tribes[name:match("^%S+")]
    if parents[tribe] == kind then return tribe end
    if kind == "demon" then
        -- Wildspawn also includes imps. Use the specific IDs above for that group.
        if name == "Satyr" or name:find("^Satyr ") or name:find(" Satyr$") then return "satyr" end
        return
    end
    if name == "Naga" or name:find("^Naga ") or name:find(" Naga$") then return "naga" end
    if name == "Furbolg" or name:find("^Furbolg ") or name:find(" Furbolg$") then return "furbolg" end
    if name:find("%f[%a]Murloc%f[%A]") or name:find("^Vile Fin ") or name:find("^Torn Fin ") then
        return "murloc"
    end
    if name == "Troll" or name:find(" Troll$") or name:find("^Troll ") then return "troll" end
end

local function EnemyPlayerInfo()
    -- An attackable player can still be friendly. Require a public hostile
    -- relationship, independently of whether the player's class is visible.
    if not UnitIsFriend and not UnitIsEnemy then return nil, nil, nil, "information unavailable" end
    if UnitIsFriend then
        local friend = UnitIsFriend("player", "target")
        if Secret(friend) or friend == nil then return nil, nil, nil, "information restricted by WoW" end
        if friend then return nil, nil, nil, "friendly player" end
    end
    if UnitIsEnemy then
        local enemy = UnitIsEnemy("player", "target")
        if Secret(enemy) then return nil, nil, nil, "information restricted by WoW" end
        if not enemy then return nil, nil, nil, "not an enemy player" end
    end
    if UnitClass then
        local ok, _, token, id = pcall(UnitClass, "target")
        if ok then
            local key = not Secret(token) and classKeys[token] or not Secret(id) and classKeys[id]
            if key then return "enemyPlayer", key end
            if Secret(token) or Secret(id) then return "enemyPlayer", nil, nil, "class restricted by WoW" end
        end
    end
    return "enemyPlayer", nil, nil, "class unavailable"
end

function Trink:TargetInfo(instanceType)
    if InCombatLockdown() then return nil, nil, nil, "swaps paused in combat" end
    if not UnitExists or not UnitCanAttack
        or not UnitIsPlayer or not UnitIsDeadOrGhost then return nil, nil, nil, "information unavailable" end
    local exists = UnitExists("target")
    if Secret(exists) then return nil, nil, nil, "information restricted by WoW" end
    if not exists then return end
    local player, dead = UnitIsPlayer("target"), UnitIsDeadOrGhost("target")
    local attackable = UnitCanAttack("player", "target")
    if Secret(player) or Secret(dead) or Secret(attackable) then
        return nil, nil, nil, "information restricted by WoW"
    end
    if dead then return nil, nil, nil, "dead" end
    if not attackable then return nil, nil, nil, "cannot be attacked" end
    if player then
        if dead ~= false then return nil, nil, nil, "information unavailable" end
        if not instanceType and GetInstanceInfo then instanceType = select(2, GetInstanceInfo()) end
        if Secret(instanceType) or instanceType ~= "none" then
            return nil, nil, nil, "enemy player rules apply in open-world PvP only"
        end
        return EnemyPlayerInfo()
    end
    if not UnitCreatureType then return nil, nil, nil, "creature type unavailable" end
    local name, id = UnitCreatureType("target")
    local kind = not Secret(id) and typeKeys[id] or not Secret(name) and typeKeys[name]
    if not kind then
        if Secret(name) or Secret(id) then return nil, nil, nil, "creature type restricted by WoW" end
        return nil, nil, nil, "no supported creature type"
    end
    if kind == "humanoid" or kind == "demon" then
        local creatureID = CreatureID()
        return kind, TargetSpecies(kind, creatureID), creatureID
    end
    if kind == "beast" then
        local creatureID = CreatureID()
        if beastFurbolgs[creatureID] then return kind, "furbolg", creatureID end
    end
    if parents[kind] then return parents[kind], kind, CreatureID() end
    return kind
end

-- Only changes relevant to enabled rules should wake the equipment planner
-- or end a manual pause. Never run a bag scan on a target change by itself.
function Trink:ReadTarget(environment)
    if not self.db or not self.db.enabled or InCombatLockdown() then return end
    local kind, related, match, watchFurbolgType
    for _, row in ipairs(self.db.items) do
        local key = row.environment
        if row.enabled and self.TARGET_LABELS[key] then
            if not kind then
                kind, related = self:TargetInfo(environment and environment.instanceType)
                if not kind then return end
            end
            -- Switching between Furbolgs can change the other slot's broader rule.
            if related == "furbolg" and (key == "beast" or key == "humanoid") then
                watchFurbolgType = true
            end
            -- Mark the actual class, never the first class of a matching group.
            -- Overlapping groups may share that first class but not this target.
            if kind == "enemyPlayer" and related and row.extraClasses and self:PlayerClassSelected(row, related) then
                key = related
            end
            if key == kind or key == related
                or (key == "demonOrUndead" and (kind == "demon" or kind == "undead"))
                or (key == "nagaOrSatyr" and (related == "naga" or related == "satyr")) then
                if environment then environment[key] = true end
                if not match or self:IsSpeciesRule(key) or match == "demonOrUndead" then
                    -- Retargeting from a Naga to a Satyr can change the other slot.
                    match = key == "nagaOrSatyr" and related or key
                end
            end
        end
    end
    if watchFurbolgType and match == "furbolg" and kind == "beast" then return beastFurbolgTarget end
    return match
end
