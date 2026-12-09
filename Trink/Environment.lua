local _, Trink = ...

-- English area names from Wowhead's Forever biome guide (updated 2026-12-03).
-- Keep this table separate from the swap logic so client-data area IDs can
-- replace it later. A zone may belong to more than one biome.
local areas = {
    forest = {
        "Arathi Highlands", "Booty Bay", "Dun Morogh", "Duskwood",
        "Eastern Plaguelands", "Elwynn Forest", "Hillsbrad Foothills",
        "The Hinterlands", "Loch Modan", "Redridge Mountains",
        "Riverglades", "Silverpine Forest", "Stormwind City",
        "Stranglethorn Vale", "Swamp of Sorrows", "Tirisfal Glades",
        "Western Plaguelands", "Westfall", "Wetlands", "Ashenvale",
        "Azshara", "Darkshore", "Darnassus", "Dustwallow Marsh",
        "Felwood", "Feralas", "Moonglade", "Mount Hyjal", "Mulgore",
        "Shen'dralas", "Stonetalon Mountains", "Teldrassil", "Thalanaar",
        "Un'Goro Crater", "Winterspring", "Alterac Valley", "Arathi Basin",
        "Blackmaw Hold", "Darkspear Islands", "Dire Maul",
        "Excavation Site: Wetlands", "Krol'dok Stronghold",
        "Shadowfang Keep", "The Shaper's Terrace", "Valanaar",
        "Warsong Gulch", "Zephras Isle", "Zul'Gurub",
    },
    desert = {
        "Badlands", "Blasted Lands", "The Barrens", "Desolace",
        "Durotar", "Gates of Ahn'Qiraj", "Orgrimmar", "Silithus",
        "Tanaris", "Thousand Needles", "Ahn'Qiraj",
        "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Uldaman",
        "Zul'Farrak",
    },
    marsh = {
        "Riverglades", "Swamp of Sorrows", "Wetlands", "Darkshore",
        "Dustwallow Marsh", "Feralas", "Un'Goro Crater",
        "The Drowned City", "Excavation Site: Wetlands", "Maraudon",
        "The Shaper's Terrace", "The Temple of Atal'Hakkar",
        "Wailing Caverns",
    },
    wasteland = {
        "Badlands", "Blasted Lands", "Burning Steppes", "Deadwind Pass",
        "Eastern Plaguelands", "Searing Gorge", "Silverpine Forest",
        "Tirisfal Glades", "Undercity", "Western Plaguelands",
        "Westfall", "The Barrens", "Desolace", "Durotar", "Felwood",
        "Orgrimmar", "Shen'dralas", "Silithus", "Tanaris",
        "Razorfen Downs", "Razorfen Kraul", "Ruins of Lordaeron",
        "Stratholme", "Zul'Farrak",
    },
    snowy = { "Alterac Mountains", "Dun Morogh", "Winterspring", "Alterac Valley" },
    mountainous = {
        "Alterac Mountains", "Arathi Highlands", "Badlands",
        "Blackrock Mountain", "Burning Steppes", "Deadwind Pass",
        "Dun Morogh", "Hillsbrad Foothills", "The Hinterlands",
        "Loch Modan", "Redridge Mountains", "Searing Gorge",
        "Stranglethorn Vale", "Azshara", "The Barrens", "Mount Hyjal",
        "Mulgore", "Stonetalon Mountains", "Thousand Needles",
        "Thunder Bluff", "Winterspring", "Alterac Valley",
        "Arathi Basin", "Blackmaw Hold", "Krol'dok Stronghold",
        "Zephras Isle",
    },
    haunted = {
        "Deadwind Pass", "Duskwood", "Eastern Plaguelands",
        "Silverpine Forest", "Swamp of Sorrows", "Tirisfal Glades",
        "Undercity", "Western Plaguelands", "Felwood",
        "Shen'dralas", "Dire Maul", "The Drowned City",
        "The Hall of Thanes", "Maraudon", "Naxxramas",
        "Razorfen Downs", "Ruins of Lordaeron", "Scarlet Monastery",
        "Scholomance", "Shadowfang Keep", "Stratholme",
        "The Temple of Atal'Hakkar", "Zul'Farrak", "Zul'Gurub",
    },
    cavernous = {
        "Ironforge", "Undercity", "Alcaz Prison", "Blackmaw Hold",
        "Blackrock Depths", "Blackrock Spire", "Blackwing Lair",
        "The Deadmines", "Gnomeregan", "The Hall of Thanes",
        "Maraudon", "Molten Core", "Onyxia's Lair",
        "Ragefire Chasm", "The Stockade", "Uldaman", "Wailing Caverns",
    },
    stronghold = {
        "Blackrock Mountain", "Booty Bay", "Ironforge", "Stormwind City",
        "Undercity", "Darnassus", "Everlook", "Gadgetzan",
        "Gates of Ahn'Qiraj", "Orgrimmar", "Thunder Bluff",
        "Ahn'Qiraj", "Alcaz Prison", "Blackfathom Deeps",
        "Blackmaw Hold", "Blackrock Depths", "Blackrock Spire",
        "Blackwing Lair", "City of Dalaran", "Dalaran",
        "The Deadmines", "Dire Maul", "The Drowned City",
        "Gnomeregan", "The Hall of Thanes", "Krol'dok Stronghold",
        "Naxxramas", "Razorfen Downs", "Razorfen Kraul",
        "Ruins of Ahn'Qiraj", "Ruins of Lordaeron",
        "Scarlet Monastery", "Scholomance", "Shadowfang Keep",
        "The Stockade", "Stratholme", "Temple of Ahn'Qiraj",
        "The Temple of Atal'Hakkar", "Uldaman", "Valanaar",
        "Warsong Gulch", "Zul'Farrak", "Zul'Gurub",
    },
}

Trink.BIOMES = {
    { key = "forest", label = "Forest & Grassland" },
    { key = "marsh", label = "Marsh & Swamp" },
    { key = "wasteland", label = "Wasteland" },
    { key = "desert", label = "Desert" },
    { key = "snowy", label = "Snowy" },
    { key = "mountainous", label = "Mountainous" },
    { key = "haunted", label = "Haunted" },
    { key = "cavernous", label = "Cavernous & Underground" },
    { key = "stronghold", label = "Stronghold & City" },
}

local lookup = {}
for biome, names in pairs(areas) do
    lookup[biome] = {}
    for _, name in ipairs(names) do lookup[biome][string.lower(name)] = true end
end

function Trink:Environment(zone, subzone, instance, swimming, submerged)
    zone = string.lower(zone or "")
    subzone = string.lower(subzone or "")
    instance = string.lower(instance or "")
    local result = { water = swimming == true or submerged == true }
    for biome, names in pairs(lookup) do
        result[biome] = names[zone] == true or names[subzone] == true or names[instance] == true
    end
    return result
end
