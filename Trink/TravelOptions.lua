local _, Trink = ...

-- Keep discovery, guide entries and the two planners on the same catalogue.
local extra = {
    { key = "arathi", id = 20159, name = "Arathi Basin boots", slot = 8, bonus = 8 },
    { key = "runeblade", id = 13505, name = "Runeblade of Baron Rivendare", slot = 16, bonus = 8, level = 58 },
    { key = "postmaster", id = 13388, name = "The Postmaster", bonus = 8, level = 56,
        pieces = { 13388, 13389, 13390, 13391, 13392 }, slots = { 5, 7, 1, 8, 12 },
        names = { [13388] = "The Postmaster's Tunic", [13389] = "The Postmaster's Trousers",
            [13390] = "The Postmaster's Band", [13391] = "The Postmaster's Treads",
            [13392] = "The Postmaster's Seal" } },
    { key = "grovewalker", id = 278211, name = "Grovewalker Treads", slot = 8, bonus = 5,
        biome = "forest", area = "Forest & Grassland", level = 60, armor = 2 },
    { key = "froststride", id = 278316, name = "Froststride Sabatons", slot = 8, bonus = 3,
        biome = "snowy", area = "Snowy areas", level = 60, armor = 4 },
    { key = "ursoc", id = 279891, name = "Guidance of Ursoc", slot = 15, bonus = 2,
        biome = "forest", area = "Forest & Grassland" },
    { key = "collar", id = 281598, name = "Rusthowl's Worn Collar", slot = 2, bonus = 4,
        zones = { "Mount Hyjal" }, level = 52 },
    { key = "westfall", id = 2042, name = "Staff of Westfall", slot = 16, bonus = 2,
        zones = { "Elwynn Forest", "Westfall", "Redridge Mountains", "The Deadmines" } },
    { key = "greataxe", id = 251533, name = "Forsaken Greataxe", slot = 16, bonus = 2,
        zones = { "Silverpine Forest", "Hillsbrad Foothills" } },
    { key = "gnarled", id = 251534, name = "Gnarled Necromancer's Staff", slot = 16, bonus = 2,
        zones = { "Silverpine Forest", "Hillsbrad Foothills" } },
    { key = "kalimdor", id = 285329, name = "Blessing of Kalimdor", bonus = 5,
        zones = { "The Barrens", "Stonetalon Mountains" },
        pieces = { 285329, 285331, 285330 }, slots = { 15, 2, 12 }, levels = { 16, 20, 18 },
        names = { [285329] = "Raptor Hide Cloak", [285330] = "Signet of the Zhevra", [285331] = "Mark of the Pack Leader" } },
    { key = "footwraps", id = 282631, name = "Xorothian Footwraps", slot = 8, level = 44, bonus = 5, mode = "mounted" },
    { key = "wintersaber", id = 284266, name = "Wintersaber Hide Lined Gloves", slot = 10,
        mode = "mounted", zones = { "Winterspring" }, bonus = 6, level = 54 },
    { key = "rider", id = 284100, name = "Rider of the Plaguelands", mode = "mounted", bonus = 5, level = 57,
        zones = { "Eastern Plaguelands", "Western Plaguelands" },
        pieces = { 284100, 284102, 284101 }, slots = { 15, 12, 16 },
        names = { [284100] = "Horseman's Unyielding Shroud", [284101] = "Blade of Senseless Slaughter",
            [284102] = "Signet of the Soulless Rider" } },
}
local items, definitions = {}, {}
Trink.TRAVEL_EXTRA, Trink.TRAVEL_ITEMS = extra, items
for _, entry in ipairs(extra) do
    entry.mode = entry.mode or "run"
    entry.area = entry.area or (entry.zones and table.concat(entry.zones, ", "))
    entry.tip = entry.area and ("Works in " .. entry.area .. ".") or nil
    if entry.pieces then entry.tip = "Wear any two pieces." .. (entry.tip and (" " .. entry.tip) or "") end
    definitions[entry.key] = entry
    if entry.pieces then
        for i, id in ipairs(entry.pieces) do
            items[id] = { key = entry.key, mode = entry.mode, slot = entry.slots[i], set = true,
                level = entry.level or entry.levels[i] }
        end
    else
        items[entry.id] = entry
    end
end
for _, id in ipairs({
    20050, 20091, 20092, 20093, 20154, 20155, 20156, 20157,
    20054, 20094, 20095, 20096, 20159, 20160, 20161, 20162,
    20049, 20109, 20110, 20111, 20181, 20182, 20183, 20185,
    20052, 20112, 20113, 20114, 20186, 20187, 20188, 20189,
    20053, 20100, 20101, 20102, 20167, 20168, 20169, 20170,
    20051, 20121, 20122, 20123, 20199, 20200, 20201, 20202,
    20048, 20127, 20128, 20129, 20208, 20209, 20210, 20211,
}) do items[id] = definitions.arathi end

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

function Trink:TravelGuideVisible(key, gear)
    if key == "outrider" then return gear.showOutrider end
    if key == "spry" or key == "grovewalker" then return gear.showLeather end
    if key == "froststride" and UnitClass then
        local _, class = UnitClass("player")
        return Public(class) == "WARRIOR" or Public(class) == "PALADIN"
    end
    local entry = definitions[key]
    if entry and entry.slot == 16 and self.CanWearTravelWeapon then return self:CanWearTravelWeapon(entry.id) end
    return true
end

local function InArea(entry, zone, subzone, instance)
    if entry.biome then
        return Trink.Environment and Trink:Environment(zone, subzone, instance)[entry.biome]
    end
    if not entry.zones then return true end
    for _, name in ipairs(entry.zones) do
        if zone == name or instance == name then return true end
    end
    return false
end

function Trink.TravelArea(gear)
    if gear.previewZone then return gear.previewZone end
    return GetZoneText and Public(GetZoneText()), GetSubZoneText and Public(GetSubZoneText()),
        GetInstanceInfo and Public(GetInstanceInfo())
end

local function Available(gear, enabled, state, mode, inactive)
    local zone, sub, instance = Trink.TravelArea(gear)
    local valid = {}
    for _, entry in ipairs(extra) do
        local key = entry.key
        if entry.mode == mode and gear[key] then
            if not InArea(entry, zone, sub, instance) then inactive[key] = "location"
            elseif entry.pieces and gear[key].count < 2 then inactive[key] = "set"
            else valid[key] = true end
        end
    end
    local function Ready(item, slot)
        if not item or item.unbound or item.pending or item.unusable then return false end
        if item.equipped then return true end
        if not enabled then return false end
        if not state then return true end
        if state.suspended[slot] == state.activeKey and state.activeKey then return false end
        if slot == 16 then return Trink.CanUseTravelWeapon and Trink:CanUseTravelWeapon(item) end
        return gear.slots[slot] ~= nil
    end
    return valid, Ready
end

-- Produce only complete pairs. A set ring can occupy either free finger.
local function PairsFor(key, gear, valid, ready, state, inactive)
    local result = { false }
    if not valid[key] then return result end
    local set, choices = gear[key], {}
    for i, id in ipairs(definitions[key].pieces) do
        local item = set.pieces[id]
        if item then
            local slot = definitions[key].slots[i]
            if slot == 12 then
                for _, finger in ipairs({12, 11}) do
                    local other = state and state.managed[23 - finger]
                    if (not item.equipped or finger == item.slot) and (not other or other.baselineKey ~= item.key)
                        and (not gear.ringSlots or gear.ringSlots[finger]) and ready(item, finger) then
                        choices[#choices + 1] = { item, finger }
                    end
                end
            elseif ready(item, slot) then choices[#choices + 1] = { item, slot } end
        end
    end
    for i, a in ipairs(choices) do
        for j = i + 1, #choices do
            local b = choices[j]
            if a[1] ~= b[1] then result[#result + 1] = { [a[2]] = a[1], [b[2]] = b[1] } end
        end
    end
    if #result == 1 then inactive[key] = "set" end
    return result
end

local function Cost(slots)
    local cost = 0
    for slot, item in pairs(slots) do
        if not item.equipped then cost = cost + (slot == 16 and 3 or 1) end
    end
    return cost
end

local function Copy(src)
    local out = {}
    if src then for k, v in pairs(src) do out[k] = v end end
    return out
end

-- Try complete sets first as alternatives, not as a series of separate
-- upgrades. A set may cost a ring slot, boots, a cloak or a necklace.
function Trink:PlanRunning(gear, enabled, clasp, state, inactive)
    inactive = inactive or {}
    local valid, ready = Available(gear, enabled, state, "run", inactive)
    local post = PairsFor("postmaster", gear, valid, ready, state, inactive)
    local kali = PairsFor("kalimdor", gear, valid, ready, state, inactive)
    local boots, weapons = { false }, { false }
    local bonus = self.TRAVEL_BONUSES
    local function AddBoot(item, key)
        if not ready(item, 8) then return end
        local base, extraKey
        if key == "spry" or key == "arathi" then base = key
        elseif key == "speed" or item.enchant == 8737 then base = "speed"
        elseif key == "minor" or item.enchant == 911 then base = "minor" end
        if (key == "grovewalker" or key == "froststride") and valid[key] then extraKey = key end
        if base or extraKey then boots[#boots + 1] = { item = item, base = base, extra = extraKey } end
    end
    if gear.runBoots then
        for _, item in ipairs(gear.runBoots) do AddBoot(item, item.travelKey) end
    else
        for _, key in ipairs({ "speed", "spry", "arathi", "minor", "grovewalker", "froststride" }) do
            AddBoot(gear[key], gear[key] and gear[key].travelKey or key)
        end
    end
    for _, key in ipairs({ "runeblade", "westfall", "greataxe", "gnarled" }) do
        if valid[key] and ready(gear[key], 16) then weapons[#weapons + 1] = key end
    end
    local best, ringCache = nil, {}
    for _, set in ipairs(post) do
        for _, pair in ipairs(kali) do
            local fixed, validPair = Copy(set), true
            if pair then
                for slot, item in pairs(pair) do
                    if fixed[slot] then validPair = false end
                    fixed[slot] = item
                end
            end
            if validPair then
                local add, flat = {}, 0
                if pair then add.kalimdor, flat = bonus.kalimdor, bonus.kalimdor end
                for _, key in ipairs({ "ursoc", "collar" }) do
                    local slot = definitions[key].slot
                    if valid[key] and not fixed[slot] and ready(gear[key], slot) then
                        fixed[slot], add[key] = gear[key], bonus[key]
                        flat = flat + bonus[key]
                    end
                end
                local mask = (fixed[11] and 1 or 0) + (fixed[12] and 2 or 0)
                if not ringCache[mask] then
                    local slots = gear.ringSlots
                    if mask > 0 then
                        slots = Copy(slots or { [11] = true, [12] = true })
                        if fixed[11] then slots[11] = nil end
                        if fixed[12] then slots[12] = nil end
                    end
                    ringCache[mask] = self.PlanTravelRings(gear, slots, enabled, state, inactive)
                end
                local rings = {}
                for slot, entry in pairs(ringCache[mask]) do
                    fixed[slot] = entry.item
                    rings[entry.key] = (rings[entry.key] or 0) + bonus[entry.key]
                    flat = flat + bonus[entry.key]
                end
                local cost = Cost(fixed)
                for _, boot in ipairs(boots) do
                    if not boot or not fixed[8] or fixed[8] == boot.item then
                        for _, weapon in ipairs(weapons) do
                            local base = clasp and "clasp" or nil
                            if boot and boot.base and (bonus[boot.base] >= (bonus[base] or 0)) then base = boot.base end
                            if weapon == "runeblade" then base = weapon end
                            if set then base = "postmaster" end
                            local extraBoot = boot and boot.extra
                            local extraWeapon = weapon and weapon ~= "runeblade" and weapon
                            local total = flat + (bonus[base] or 0) + (bonus[extraBoot] or 0) + (bonus[extraWeapon] or 0)
                            local changes = cost + (boot and not boot.item.equipped and 1 or 0)
                                + (weapon and not gear[weapon].equipped and 3 or 0)
                            if not best or total > best.total or (total == best.total and changes < best.cost) then
                                local slots, more = Copy(fixed), Copy(add)
                                if boot then slots[8] = boot.item end
                                if extraBoot then more[extraBoot] = bonus[extraBoot] end
                                if weapon then slots[16] = gear[weapon] end
                                if extraWeapon then more[extraWeapon] = bonus[extraWeapon] end
                                best = { slots = slots, total = total, cost = changes, best = base, extra = more, rings = rings,
                                    bonus = base ~= "clasp" and bonus[base] or 0 }
                            end
                        end
                    end
                end
            end
        end
    end
    for key in pairs(valid) do
        if not best.extra[key] and key ~= best.best and not inactive[key] then inactive[key] = "slot" end
    end
    return best
end

-- Compare each pair of boots and gloves, including enchants on the same
-- piece. The built-in 5% competes with the whole normal riding combination.
function Trink:PlanRiding(gear, enabled, carrot, rose, state, inactive)
    inactive = inactive or {}
    local valid, ready = Available(gear, enabled, state, "mounted", inactive)
    local sets = PairsFor("rider", gear, valid, ready, state, inactive)
    local boots, hands = { false }, { false }
    local bonus = self.TRAVEL_BONUSES
    local function Add(list, key, slot)
        local item = gear[key]
        if ready(item, slot) then list[#list + 1] = { item = item, key = key } end
    end
    Add(boots, "boots", 8)
    Add(boots, "footwraps", 8)
    Add(hands, "ridingSkill", 10)
    Add(hands, "outrider", 10)
    if valid.wintersaber then Add(hands, "wintersaber", 10) end
    local gift = gear.gift and bonus.gift or 0
    local best
    for _, pair in ipairs(sets) do
        for _, boot in ipairs(boots) do
            for _, glove in ipairs(hands) do
                local foot = boot and boot.item
                local hand = glove and glove.item
                local spurs = foot and (boot.key == "boots" or foot.enchant == 464) and bonus.boots or 0
                local skill = hand and (glove.key == "ridingSkill" or hand.enchant == 930) and bonus.ridingSkill or 0
                local winter = hand and valid.wintersaber and (glove.key == "wintersaber" or hand.id == 284266)
                    and bonus.wintersaber or 0
                local rider = pair and bonus.rider or 0
                local total = carrot + rose + spurs + skill + winter + rider
                local lone
                if total < 5 then
                    if glove and (glove.key == "outrider" or hand.id == 287010) then lone = "outrider"
                    elseif boot and (boot.key == "footwraps" or foot.id == 282631) then lone = "footwraps" end
                    if lone then total = bonus[lone] end
                end
                local slots = Copy(pair)
                if foot then slots[8] = foot end
                if hand then slots[10] = hand end
                local cost = Cost(slots)
                if not best or total > best.total or (total == best.total and cost < best.cost) then
                    best = { total = total, slots = slots, cost = cost, gift = gift }
                    if lone then best[lone] = total
                    else
                        best.carrot, best.rose, best.boots, best.ridingSkill = carrot, rose, spurs, skill
                        best.wintersaber, best.rider = winter, rider
                    end
                end
            end
        end
    end
    best.total = best.total + gift
    return best
end

-- Share the same contributions between the tab and the guide. A pair of
-- eligible rings has a single icon with their combined bonus.
function Trink:TravelBonusTotal(preview, mode)
    if mode == "run" then return preview.runTotal end
    if mode == "swim" then return self.TRAVEL_BONUSES[preview.swim] or 0 end
    return (preview[mode] or preview.mounted).total
end

function Trink:TravelBonusPart(preview, mode, key)
    if mode == "run" then
        if preview.run == key then return self.TRAVEL_BONUSES[key] end
        return preview.rings[key] or preview.extra[key] or 0
    end
    if mode == "swim" then return preview.swim == key and self.TRAVEL_BONUSES[key] or 0 end
    return (preview[mode] or preview.mounted)[key] or 0
end

local upgrades = {
    speed = { name = "Speed", enchant = 8737 },
    minor = { name = "Minor Speed", enchant = 911 },
    boots = { name = "Mithril Spurs", enchant = 464 },
    ridingSkill = { name = "Riding Skill", enchant = 930 },
}
local upgradesFor = {
    arathi = "speed", spry = "speed", grovewalker = "speed", froststride = "speed",
    footwraps = "boots", wintersaber = "ridingSkill", outrider = "ridingSkill",
}

local function GuideZone(key, entry)
    if not entry then
        for _, ring in ipairs(Trink.TRAVEL_RINGS) do
            if ring.key == key then entry = ring; break end
        end
    end
    if not entry or InArea(entry, Trink.TravelArea({})) then return end
    if entry.zones then return entry.zones[1] end
    if entry.biome == "forest" then return "Elwynn Forest" end
    if entry.biome == "snowy" then return "Dun Morogh" end
end

local function AddGuideBoot(gear, boot)
    if not gear.runBoots then return end
    gear.runBoots = Copy(gear.runBoots)
    table.insert(gear.runBoots, boot)
end

-- When the enchant itself is hovered, preview applying it to a compatible
-- pair the player owns. Never grant the bonus of a second pair of boots.
local function PreviewEnchantment(key, possible, before)
    local candidates
    if key == "speed" or key == "minor" then candidates = { "grovewalker", "froststride" }
    elseif key == "ridingSkill" then candidates = { "wintersaber", "outrider" }
    elseif key == "boots" then candidates = { "footwraps" } end
    for _, host in ipairs(candidates) do
        local item = possible[host]
        if item and not (item.pending or item.unbound or item.unusable) and before.inactive[host] ~= "location" then
            local pair = Copy(item)
            pair.travelKey, pair.enchant = host, upgrades[key].enchant
            possible[key] = pair
            return host
        end
    end
end

-- The new pair starts bare. Only an explicit second preview attaches an
-- existing kind of enhancement to it, never the old physical item.
local function PreviewUpgrade(key, mode, possible, settings, after, details)
    local upgrade = upgradesFor[key]
    if not upgrade or mode == "swim" then return end
    local source = possible[upgrade]
    if upgrade == "speed" and (not source or source.unbound or source.pending) then
        upgrade, source = "minor", possible.minor
    end
    if not source or source.unbound or source.pending or source.unusable then return end
    local info = upgrades[upgrade]
    if possible[key].enchant == info.enchant or possible[key] == source then return end
    local current = source.name or (upgrade == "ridingSkill" and "your current gloves" or "your current boots")
    details.hint = info.name .. (upgrade == "boots" and " stay on " or " stays on ") .. current .. "."
    if key == "arathi" or key == "spry" then
        local boots = key == "arathi" and "Arathi Basin boots" or "Spry Boots"
        details.hint = details.hint .. " It doesn't stack with the +8% on " .. boots .. "."
        return
    end
    local upgraded = Copy(possible)
    local pair = Copy(possible[key])
    pair.enchant = info.enchant
    upgraded[key], upgraded[upgrade] = pair, pair
    if mode == "run" then AddGuideBoot(upgraded, pair) end
    local preview = Trink:TravelBonusPreview(upgraded, settings)
    if Trink:TravelBonusTotal(preview, mode) > Trink:TravelBonusTotal(after, mode)
        or (mode == "mounted" and Trink:TravelBonusTotal(preview, "desert") > Trink:TravelBonusTotal(after, "desert")) then
        details.reapplied, details.upgrade = preview, upgrade
        details.hint = details.hint .. " Apply " .. info.name .. " to this pair for the extra speed."
    end
end

-- Run the comparison only while hovering a guide entry. Neither the bag
-- snapshot nor the movement planner is changed by these hypothetical items.
function Trink:TravelGuidePreview(key, mode, gear, draft)
    local item, entry = gear[key], definitions[key]
    local settings = Copy(draft)
    local toggle = mode == "run" and "travelRun" or mode == "swim" and "travelSwim" or "travelMount"
    local details = { zone = GuideZone(key, entry), enabled = settings[toggle] }
    settings[toggle] = true
    local original = Copy(gear)
    original.previewZone = details.zone
    local before = self:TravelBonusPreview(original, settings)
    if item and (not entry or not entry.pieces or item.count >= 2) then
        if item.unusable then details.hint = item.unusable
        elseif item.unbound then details.hint = "Equip this item once to bind it."
        elseif item.pending then details.hint = "Waiting for item information."
        elseif upgrades[key] and item.name then
            details.hint = upgrades[key].name .. (key == "boots" and " are on " or " is on ") .. item.name .. "."
        else
            PreviewUpgrade(key, mode, original, settings, before, details)
        end
        return before, before, details
    end

    local possible = Copy(original)
    possible[key] = { equipped = key == "clasp" or key == "carrot" or key == "rose",
        travelKey = key, id = entry and entry.id, slot = entry and entry.slot }
    local host = upgrades[key] and PreviewEnchantment(key, possible, before)
    if entry and entry.pieces then
        local set = { pieces = {}, count = #entry.pieces }
        for i, id in ipairs(entry.pieces) do
            set.pieces[id] = item and item.pieces[id] or { id = id, slot = entry.slots[i] }
        end
        possible[key] = set
    elseif mode == "run" and (key == "speed" or key == "minor" or key == "spry" or (entry and entry.slot == 8)) then
        AddGuideBoot(possible, possible[key])
    end
    local after = self:TravelBonusPreview(possible, settings)
    PreviewUpgrade(key, mode, possible, settings, after, details)
    if host and self:TravelBonusPart(after, mode, key) > 0 and self:TravelBonusTotal(after, mode) > self:TravelBonusTotal(before, mode) then
        details.hint = "Apply " .. upgrades[key].name .. " to " .. (gear[host].name or definitions[host].name) .. "."
    elseif key == "footwraps" and not details.hint then
        details.hint = "The built-in bonus doesn't stack with other riding bonuses."
    elseif (key == "arathi" or key == "spry") and mode == "run" and not details.hint then
        details.hint = "These boots don't stack with speed enchants or the Clasp."
    end
    return before, after, details
end
