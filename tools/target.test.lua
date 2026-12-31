-- Exercise target changes through the same equipment events as the movement tests.
local EYE, LICHBANE, TROLL, TABLET, BROOCH = 273840, 275347, 10455, 260205, 269741
local target
function UnitExists(unit) return unit == "target" and target ~= nil end
function UnitIsFriend(_, unit) return unit == "target" and target and target.friend == true end
function UnitCanAttack(_, unit)
    return unit == "target" and target and not target.friend and not target.protected
end
function UnitIsPlayer(unit) return unit == "player" or (target and target.player == true) end
function UnitIsDeadOrGhost(unit) return unit == "target" and target and target.dead == true end
function UnitCreatureType() if target then return target.kind, target.typeID end end
function UnitCreatureFamily() return target and target.family end
function UnitRace() if target then return target.race, target.race, target.raceID end end
function UnitCreatureID() return target and target.id end
function UnitName() return target and target.name end
function issecretvalue(value) return value == "secret" or value == "Murloc Guard" end

local function fire(event, arg)
    frames[1].OnEvent(frames[1], event, arg)
    advance(0)
end
local function selectTarget(unit)
    target = unit
    fire("PLAYER_TARGET_CHANGED")
end
local function setup(items, targetDefaultsApplied, tabletMedallionDefaultsApplied)
    reset()
    target, tickers, bag = nil, {}, { EYE, LICHBANE, TROLL, TABLET, BROOCH }
    TrinkDB = { targetDefaultsApplied = targetDefaultsApplied,
        tabletMedallionDefaultsApplied = tabletMedallionDefaultsApplied,
        items = items or { row(EYE, "murloc"), row(LICHBANE, "undead"), row(TROLL, "troll") } }
    fire("ADDON_LOADED", "Trink")
    advance(1)
end
local raider = { kind = "Humanoid", name = "Murloc Raider" }
local ghoul = { kind = "Undead", typeID = 6, name = "Ghoul" }
local naga = { kind = "Humanoid", id = 6190 } -- Spitelash Warrior, name unavailable
local satyr = { kind = "Demon", id = 280426 } -- Legashi Slayer, name unavailable

-- Enemy players can match a class and Any class simultaneously, never a
-- creature rule, even if the client also reports a race or creature type.
do
    local oldClass, oldEnemy, oldFriend, oldType = UnitClass, UnitIsEnemy, UnitIsFriend, UnitCreatureType
    local any, mage, rogue = "enemyPlayer", "enemyPlayerMAGE", "enemyPlayerROGUE"
    local generic, caster, melee = 601, 602, 603
    local player = { player = true, kind = "Humanoid", race = "Troll", class = "MAGE" }
    local reads = 0
    function UnitClass(unit)
        reads = reads + 1
        assert(unit == "target" and target.player)
        return "Localized class", target.class, target.classID
    end
    function UnitIsEnemy(_, unit) return unit == "target" and target and not target.neutral end
    check(Trink.PLAYER_TARGET_LABELS[any], "Any class", "generic player picker")
    check(Trink.TARGET_LABELS[any], "Enemy player", "generic player status")
    check(Trink.TARGET_SUMMARIES[mage], "Targeting an enemy Mage", "class rule summary")
    check(#Trink.PLAYER_TARGET_TYPES, 10, "Any class and nine Forever classes")
    for _, choice in ipairs(Trink.TARGET_TYPES) do
        check(Trink.PLAYER_TARGET_LABELS[choice.key], nil, "player options stay out of creature types")
    end
    setup({ row(generic, any), row(caster, mage), row(melee, rogue), row(TROLL, "troll"), row(604, "humanoid") })
    bag = { generic, caster, melee, TROLL, 604 }
    target = player
    UnitCreatureType = function() error("never inspect a player's creature type") end
    for i, label in ipairs({ "Any class", "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue",
        "Shaman", "Warlock", "Warrior" }) do
        local option = Trink.PLAYER_TARGET_TYPES[i]
        check(option.label, label, "class order")
        if i > 1 then
            player.class = label:upper()
            local kind, key, npc = Trink:TargetInfo()
            check(kind, any, "enemy player type")
            check(key, option.key, "recognise class " .. label)
            check(npc, nil, "no NPC ID for a player")
        end
    end
    player.class, player.classID = "secret", 8
    local env = Trink:ReadEnvironment()
    check(env.target, mage, "public class ID suffices")
    assert(env[mage] and env[any] and not env.troll and not env.humanoid)
    local plan = Trink:CurrentRulePlan()
    check(plan[13].id, caster, "a class outranks Any class")
    check(plan[14].id, generic, "the generic player rule can fill the other slot")
    local previousZone = zone
    Trink.db.items[1].extraPlaces = { { category = "zone", name = "Westfall", negative = true } }
    Trink.db.items[2].extraPlaces = { { category = "zone", name = "Westfall" } }
    zone = "Westfall"
    plan = Trink:CurrentRulePlan()
    check((plan[13] or plan[14]).id, caster, "a Mage in the selected zone qualifies")
    assert(not (plan[13] and plan[14]), "the excluded zone blocks Any class")
    zone = "Redridge Mountains"
    plan = Trink:CurrentRulePlan()
    check((plan[13] or plan[14]).id, generic, "Any class qualifies outside the excluded zone")
    assert(not (plan[13] and plan[14]), "the Mage rule stays in its selected zone")
    Trink.db.items[1].extraPlaces, Trink.db.items[2].extraPlaces = {}, {}
    zone = previousZone
    player.class, player.classID = "MAGE", "secret"
    selectTarget(player)
    advance(2)
    check(inventory[13], caster, "public class token suffices")
    player.class = "ROGUE"
    selectTarget(player)
    advance(2)
    check(inventory[13], melee, "changing class refreshes the specific slot")
    check(inventory[14], generic, "keep the other player rule")
    player.class = "secret"
    selectTarget(player)
    advance(2)
    local kind, key, _, reason = Trink:TargetInfo()
    assert(kind == any and key == nil and reason:find("restricted", 1, true))
    check(inventory[13], 900, "a hidden class releases the previous class trinket")
    check(inventory[14], generic, "Any class works without identity details")
    local readClass = UnitClass
    UnitClass = function() error("class restricted") end
    check(Trink:ReadTarget(), any, "unavailable class API still allows Any class")
    UnitClass = function() return "Mage", nil, nil end
    check(Trink:ReadTarget(), any, "never infer a class from the localized name")
    UnitClass = readClass
    UnitCreatureType = oldType
    selectTarget(nil)
    advance(2)
    check(inventory[14], 901, "clearing a player target restores the other slot")

    reads = 0
    for _, unit in ipairs({
        { player = true, class = "MAGE", friend = true },
        { player = true, class = "MAGE", dead = true },
        { player = true, class = "MAGE", protected = true },
        { player = true, class = "MAGE", neutral = true },
    }) do
        target = unit
        check(Trink:ReadTarget(), nil, "reject ineligible players")
    end
    target = player
    UnitIsFriend = function() return true end
    check(Trink:ReadTarget(), nil, "an attackable friendly player is ineligible")
    UnitIsFriend = function() return "secret" end
    check(Trink:ReadTarget(), nil, "unknown friendship is not hostility")
    UnitIsFriend = oldFriend
    UnitIsEnemy = function() return "secret" end
    check(Trink:ReadTarget(), nil, "restricted hostility is not enough")
    UnitIsEnemy = nil
    combat = true
    check(Trink:ReadTarget(), nil, "skip player targeting in combat")
    combat = false
    check(reads, 0, "ineligible targets never require a class lookup")
    player.class = "MAGE"
    check(Trink:ReadTarget(), mage, "attackable non-friend when UnitIsEnemy is absent")
    Trink.db.items[2].enabled = false
    check(Trink:ReadTarget(), any, "disabled class does not change the target key")
    Trink.db.items[1].enabled = false
    check(Trink:ReadTarget(), nil, "unmatched class cannot trigger a creature rule")

    -- These rules share a first class. Their other classes must match independently.
    do
        local paladin, warrior = "enemyPlayerPALADIN", "enemyPlayerWARRIOR"
        local mark = row(melee, warrior, "fixed", 13)
        local sibling = row(606, paladin, "fixed", 14)
        local single = row(607, paladin, "fixed", 14)
        mark.extraClasses = { rogue, paladin, warrior, rogue, "troll", "unknown" }
        sibling.extraClasses = { warrior }
        setup({ row(generic, any), mark, single, sibling })
        bag = { generic, melee, single.id, sibling.id }
        local saved = Trink.db.items[2]
        check(saved.environment, paladin, "normalise selections in picker order")
        check(table.concat(saved.extraClasses, ","), rogue .. "," .. warrior, "keep distinct classes only")
        assert(Trink:PlayerClassSelected(saved, warrior) and not Trink:PlayerClassSelected(saved, any))
        assert(not Trink.db.items[3].extraClasses, "legacy single-class rules stay intact")
        local stale = row(609, "troll")
        stale.extraClasses = { warrior }
        check(Trink:NormalizeItems({ stale })[1].extraClasses, nil, "creature rules must discard stale player classes")

        local selection = row(608, any)
        for _, choice in ipairs({ rogue, warrior, paladin }) do Trink:TogglePlayerClass(selection, choice) end
        local group = Trink:RuleGroupKey(saved)
        check(Trink:RuleGroupKey(selection), group, "selection order does not affect grouping")
        assert(group ~= Trink:RuleGroupKey(single) and group ~= Trink:RuleGroupKey(sibling))
        local preview = Trink:PreviewRulePair(saved)
        assert(preview[13] == saved and not preview[14], "preview excludes rules with different class sets")
        Trink:TogglePlayerClass(selection, paladin)
        assert(selection.environment == rogue and selection.extraClasses[1] == warrior)
        Trink:TogglePlayerClass(selection, any)
        assert(selection.environment == any and not selection.extraClasses)
        Trink:TogglePlayerClass(selection, mage)
        Trink:TogglePlayerClass(selection, mage)
        assert(selection.environment == any and not selection.extraClasses, "unticking the final class selects Any")
        for i = 2, #Trink.PLAYER_TARGET_TYPES do
            Trink:TogglePlayerClass(selection, Trink.PLAYER_TARGET_TYPES[i].key)
        end
        assert(selection.environment == any and not selection.extraClasses, "choosing every class selects Any")

        local function face(class, second)
            selectTarget({ player = true, class = class })
            advance(2)
            check(inventory[13], melee, "keep the shared trinket against " .. class)
            check(inventory[14], second, "use row order for matching class rules before Any against " .. class)
        end
        face("PALADIN", single.id)
        face("ROGUE", generic)
        local matched = Trink:ReadEnvironment()
        assert(matched.target == rogue and matched[rogue] and not matched[paladin],
            "the target key must describe the actual class, not the first selected class")
        face("WARRIOR", sibling.id)
        face("ROGUE", generic)
        saved.extraPlaces = { { category = "zone", name = "Westfall" } }
        check(Trink:CurrentRulePlan()[13], nil, "a secondary class still needs its selected zone")
        zone = "Westfall"
        check(Trink:CurrentRulePlan()[13], saved, "a secondary class matches inside its selected zone")
        saved.extraPlaces[1].negative = true
        check(Trink:CurrentRulePlan()[13], nil, "an excluded zone blocks a secondary class")
        saved.extraPlaces = {}
        selectTarget({ player = true, class = "secret", classID = "secret" })
        advance(2)
        check(inventory[13], 900, "a hidden class restores the default after a multi-class match")
        check(inventory[14], generic, "only Any class can match an unknown class")
        instanceType = "pvp"
        selectTarget({ player = true, class = "WARRIOR" })
        check(next(Trink:CurrentRulePlan()), nil, "extra classes cannot activate a rule in a battleground")
    end

    -- Player conditions are for the open world only, even with no
    -- battleground loadout and even if a saved place names this map.
    setup({ row(generic, any), row(caster, mage) })
    target, bag = player, { generic, caster }
    for _, kind in ipairs({ "party", "raid", "arena", "scenario", "pvp" }) do
        instanceType, instanceName, instanceID = kind, "Test instance", 123
        check(Trink:ReadTarget(), nil, "ignore live enemy player changes in " .. kind)
        check(next(Trink:CurrentRulePlan()), nil, "no player swaps in " .. kind)
        local synthetic = { instanceType = kind, target = mage, [any] = true, [mage] = true }
        local filtered = Trink:PlanRules(synthetic, instanceName, instanceID, false)
        check(next(filtered), nil, "the planner rejects player rules in " .. kind)
    end
    instanceType, instanceName, instanceID = "pvp", "Warsong Gulch", 489
    local preview = Trink:PreviewRulePair(Trink.db.items[2])
    check((preview[13] or preview[14]).id, caster, "open-world class preview still works inside a battleground")
    Trink.db.items[1].extraPlaces = { { category = "battleground", name = "All battlegrounds" } }
    Trink.db.items[2].extraPlaces = { { category = "battleground", name = instanceName } }
    check(next(Trink:CurrentRulePlan()), nil, "saved battleground places cannot enable a player rule")
    local bg = { instanceType = "pvp", target = mage, [any] = true, [mage] = true }
    check(Trink:HasBattlegroundRule(bg, instanceName, instanceID), false, "player rules cannot lock a profile")
    local map = row(605, "instance", "fixed", 13)
    map.instanceName = instanceName
    table.insert(Trink.db.items, map)
    table.insert(bag, map.id)
    plan = Trink:CurrentRulePlan()
    check(plan[13], map, "a normal map rule keeps its slot against enemy players")
    check(plan[14], nil, "player rules cannot fill an open battleground slot")
    Trink.db.items[1].extraPlaces, Trink.db.items[2].extraPlaces = nil, nil
    instanceType, instanceName, instanceID = "none", "", nil
    check(Trink:ReadTarget(), mage, "class targeting resumes in the open world")

    -- A PvP row has two independent ways to qualify. The open-world zone
    -- picker limits the class match, never the battleground loadout.
    do
        local watch = row(2820, mage, "fixed", 13)
        watch.extraClasses = { rogue }
        watch.extraPlaces = { { category = "zone", name = "Westfall" } }
        watch.pvpBattleground = { instanceName = "Warsong Gulch", instanceID = 489 }
        local all = row(generic, "instance", "fixed", 13)
        all.instanceCategory, all.instanceName = "battleground", Trink.ALL_BATTLEGROUNDS
        local world = row(caster, mage, "fixed", 14)
        world.instanceName, world.instanceCategory = "Warsong Gulch", "battleground"
        setup({ all, world, watch })
        bag = { generic, caster, watch.id }
        local saved = Trink.db.items[3]
        check(saved.pvpBattleground.instanceID, 489, "retain the captured map ID on reload")
        check(saved.pvpBattleground.instanceName, "Warsong Gulch", "retain the selected map")
        check(Trink.db.items[2].pvpBattleground, nil, "stale instance fields cannot opt into battlegrounds")
        check(Trink.db.items[1].environment, "instance", "legacy battleground rule stays map-only")
        local copy = Trink:NormalizeItems({ saved })[1]
        local group = Trink:RuleGroupKey(saved)
        check(Trink:RuleGroupKey(copy), group, "identical PvP choices share a group")
        copy.pvpBattleground.instanceName, copy.pvpBattleground.instanceID = Trink.ALL_BATTLEGROUNDS, nil
        assert(Trink:RuleGroupKey(copy) ~= group, "different maps must not mark each other as backups")
        copy.pvpBattleground = nil
        assert(Trink:RuleGroupKey(copy) ~= group, "world-only and combined rules are distinct")
        copy.pvpBattleground = { instanceName = "  ", instanceID = -1 }
        check(Trink:NormalizeItems({ copy })[1].pvpBattleground, nil, "ignore a malformed map setting")
        copy.environment, copy.pvpBattleground = "troll", saved.pvpBattleground
        check(Trink:NormalizeItems({ copy })[1].pvpBattleground, nil, "discard stale PvP data on other rules")
        check(Trink:PreviewRulePair(saved)[13], saved, "preview the combined rule")

        target = { player = true, class = "ROGUE" }
        check(next(Trink:CurrentRulePlan()), nil, "outside the selected world zone")
        zone = "Westfall"
        check(Trink:CurrentRulePlan()[13], saved, "the second class qualifies in the selected zone")
        target.class = "WARRIOR"
        check(next(Trink:CurrentRulePlan()), nil, "the zone cannot bypass the class filter")
        target.class = "secret"
        check(next(Trink:CurrentRulePlan()), nil, "hidden class cannot activate the world branch")
        local previousReads = reads
        zone, instanceType, instanceName, instanceID = "Warsong Gulch", "pvp", "Warsong Gulch", 489
        check(Trink:CurrentRulePlan()[13], saved, "named map beats an earlier all-BG rule with a hidden target")
        check(reads, previousReads, "map selection does not require enemy class data")
        target, instanceName = nil, "Localized map"
        check(Trink:CurrentRulePlan()[13], saved, "map ID alone works without a target")
        instanceName, instanceID = "Arathi Basin", 529
        check(Trink:CurrentRulePlan()[13].id, generic, "other maps fall back to the general BG rule")
        Trink.db.items[1].enabled = false
        target = player
        check(next(Trink:CurrentRulePlan()), nil, "a matching class cannot bypass a different map")
        saved.pvpBattleground = { instanceName = Trink.ALL_BATTLEGROUNDS, extraPlaces = {
            { category = "battleground", name = "Warsong Gulch", negative = true },
        } }
        Trink.db.items[3] = Trink:NormalizeItems({ saved })[1]
        saved = Trink.db.items[3]
        local mount = row(melee, "mounted", "fixed", 14)
        table.insert(Trink.db.items, mount)
        table.insert(bag, melee)
        mounted, target = true, nil
        check(select(8, Trink:ReadEnvironment()), true, "combined all-BG pick locks the loadout")
        plan = Trink:CurrentRulePlan()
        check(plan[13], saved, "all battlegrounds ignores world zone filters")
        check(plan[14], nil, "an unrelated mounted rule cannot fill the other slot")
        fire("PLAYER_ENTERING_WORLD")
        advance(3)
        check(inventory[13], watch.id, "equip the Stopwatch on entering a BG without a target")
        saved.enabled = false
        check(select(8, Trink:ReadEnvironment()), false, "disabled PvP rows release the BG profile")
        saved.enabled = true
        instanceName, instanceID = "Warsong Gulch", 489
        check(Trink:CurrentRulePlan()[14], mount, "a saved map exclusion releases the BG loadout")
        mounted, target = false, player
        for _, kind in ipairs({ "party", "raid", "arena" }) do
            instanceType, instanceName, instanceID = kind, "Test instance", 123
            check(next(Trink:CurrentRulePlan()), nil, "neither branch matches in " .. kind)
        end
        instanceType, instanceName, instanceID, zone, target = "none", "", nil, "Westfall", nil
        fire("PLAYER_ENTERING_WORLD")
        advance(3)
        check(inventory[13], 900, "leave the BG and restore the previous trinket")
        selectTarget({ player = true, class = "ROGUE" })
        advance(2)
        check(inventory[13], watch.id, "open-world targeting resumes after leaving the BG")
        selectTarget(nil)
        advance(2)
        check(inventory[13], 900, "clear the target and restore the original trinket")
        Trink:ResetRecommendedRule(saved)
        assert(saved.environment == "off" and not saved.pvpBattleground and not saved.extraClasses
            and #saved.extraPlaces == 0, "reset Nifty Stopwatch to Manual and clear both branches")
    end
    UnitClass, UnitIsEnemy = oldClass, oldEnemy
end

-- A public name or type ID is sufficient even when the other value is hidden.
do
    local oldPrint = DEFAULT_CHAT_FRAME.AddMessage
    local function scholo()
        setup({ row(12846, "argentdawn"), row(LICHBANE, "undead", "fixed", 14),
            row(260308, "movement", "fixed", 14) })
        zone, subzone, instanceName, instanceType, instanceID = "Scholomance", "Scholomance", "Scholomance", "party", 289
        inventory, bag = { [13] = 12846, [14] = 20534 }, { 276744, LICHBANE, 260308 }
        Trink.db.defaults = { [13] = 276744, [14] = 20534 }
        Trink.db.managed = { [13] = 12846 }
        Trink:Evaluate()
    end
    local function status()
        local output = {}
        DEFAULT_CHAT_FRAME.AddMessage = function(_, text) output[#output + 1] = text end
        Trink:Status()
        DEFAULT_CHAT_FRAME.AddMessage = oldPrint
        return table.concat(output, "\n")
    end
    local function slotLine(output, slot, ...)
        local line = assert(output:match("Slot " .. slot .. "[^\n]*"), "missing slot status")
        local _, count = line:gsub("|Hitem:", "")
        check(count, select("#", ...), "one link per distinct item in slot " .. slot)
        for _, id in ipairs({ ... }) do
            assert(line:find("|Hitem:" .. id .. "[^|]*|h%[[^%]]+%]|h|r %(" .. id .. "%)"),
                "expected an item link followed by its ID outside the link: " .. line)
        end
        return line
    end
    scholo()
    local oldLink, oldInfo = GetInventoryItemLink, C_Item.GetItemInfo
    local commission = "|cff0070dd|Hitem:12846::::::42:12345:60:::::::::|h[Argent Dawn Commission]|h|r"
    local pouch = "|cff0070dd|Hitem:276744|h[Zarla's Snack Pouch]|h|r"
    GetInventoryItemLink = function(unit, slot)
        if unit == "player" and slot == 13 then return commission end
    end
    C_Item.GetItemInfo = function(id)
        if id == 276744 then return "Zarla's Snack Pouch", pouch end
    end
    Trink.db.managed[14] = nil
    local report = status()
    GetInventoryItemLink, C_Item.GetItemInfo = oldLink, oldInfo
    assert(slotLine(report, 1, 12846, 276744):find(commission .. " (12846)", 1, true),
        "preserve the equipped item's colour and link fields when it also matches managed")
    assert(report:find(pouch .. " (276744)", 1, true), "show the cached link for a different default")
    slotLine(report, 2, 20534) -- equipped and default match, unmanaged
    Trink.db.managed[14] = 20534
    assert(slotLine(status(), 2, 20534):find("default, managed", 1, true))
    inventory[14], Trink.db.defaults[14], Trink.db.managed[14] = nil, nil, nil
    assert(slotLine(status(), 2):find("empty", 1, true))
    local oldName = C_Item.GetItemNameByID
    C_Item.GetItemNameByID = function() return "secret" end
    inventory[14], Trink.db.defaults[14], Trink.db.managed[14] = "secret", 20534, 20534
    local restricted = slotLine(status(), 2, 20534)
    assert(restricted:find("restricted", 1, true) and restricted:find("[Unknown trinket]", 1, true)
        and not restricted:find("secret", 1, true), "retain a clickable fallback without revealing hidden values")
    C_Item.GetItemNameByID = oldName
    for _, unit in ipairs({ { kind = "Undead", typeID = "secret" }, { kind = "secret", typeID = 6 } }) do
        scholo()
        selectTarget(unit)
        check(inventory[14], LICHBANE, "use the remaining public creature type")
        check(inventory[13], 12846, "keep Argent Dawn Commission in the other slot")
        advance(2)
        selectTarget(nil)
        advance(2)
        check(inventory[14], 20534, "restore the default after clearing the target")
    end
    scholo()
    local hidden = { kind = "secret", typeID = "secret" }
    selectTarget(hidden)
    check(inventory[14], 20534, "never assume a Scholomance mob is Undead")
    assert(status():find("Target: creature type restricted", 1, true))
    local _, key = Trink:ReadEnvironment()
    Trink.db.suspend[14] = key
    assert(slotLine(status(), 2, 20534):find("paused", 1, true))
    Trink.db.suspend[14] = nil
    Trink.db.onUseSlots[14] = { id = 20534 }
    assert(slotLine(status(), 2, 20534):find("equipped until used", 1, true))
    setup({ row(EYE, "murloc", "fixed", 14) })
    assert(status():find("Target: none.", 1, true))
    selectTarget(hidden)
    check(inventory[14], 901, "an unknown target cannot trigger the Eye outdoors")
    selectTarget({ kind = "Humanoid", name = "secret", id = "secret" })
    assert(status():find("no species match", 1, true))
    check(inventory[14], 901, "a general Humanoid cannot trigger the Eye")
    selectTarget(raider)
    assert(status():find("Target: Humanoid (Murloc)", 1, true))
    check(inventory[14], EYE, "recognise a Murloc outdoors")
    advance(2)

    setup({ row(TABLET, "nagaOrSatyr", "fixed", 14) })
    selectTarget(naga)
    assert(status():find("Target: Humanoid (Naga) (NPC 6190)", 1, true))
    advance(2)
    check(inventory[14], TABLET, "equip Highborne Research Tablet against a Naga")
    selectTarget({ kind = "Humanoid", name = "Bandit" })
    advance(2)
    check(inventory[14], 901, "restore after targeting a different Humanoid")
    selectTarget(satyr)
    assert(status():find("Target: Demon (Satyr) (NPC 280426)", 1, true))
    advance(2)
    check(inventory[14], TABLET, "equip the same Tablet against a Satyr")
    selectTarget({ kind = "Demon", name = "Wildspawn Imp", id = 13276 })
    advance(2)
    check(inventory[14], 901, "a Wildspawn Imp is not a Satyr")
    selectTarget(hidden)
    check(inventory[14], 901, "a hidden creature type cannot trigger the Tablet")

    setup({ row(501, "humanoid", "fixed", 13), row(BROOCH, "furbolg", "fixed", 13) })
    bag = { 501, BROOCH }
    selectTarget({ kind = "Humanoid", id = 7153 }) -- Deadwood Warrior, name unavailable
    advance(2)
    assert(status():find("Target: Humanoid (Furbolg) (NPC 7153)", 1, true))
    check(inventory[13], BROOCH, "a Furbolg takes precedence over a general Humanoid rule")
    selectTarget({ kind = "Humanoid", name = "Bandit" })
    advance(2)
    check(inventory[13], 501, "switch back to the general rule for another Humanoid")
    selectTarget(nil)
    advance(2)
    check(inventory[13], 900, "clearing the target restores the original trinket")
end

setup({})
local readType = UnitCreatureType
UnitCreatureType = function() error("No active Target rule should mean no NPC inspection") end
selectTarget(raider)
selectTarget(nil)
UnitCreatureType = readType
for _, suggestion in ipairs({ { EYE, "murloc" }, { LICHBANE, "undead" }, { TROLL, "troll" },
    { TABLET, "nagaOrSatyr" }, { BROOCH, "furbolg" } }) do
    check(Trink:AddItem(suggestion[1]), true, "add target trinket")
    local entry = Trink.db.items[#Trink.db.items]
    check(entry.environment, suggestion[2], "suggested target type")
    check(Trink:UsesRecommendedRule(entry), true, "target recommendation is active")
end

check(Trink.TARGET_LABELS.furbolg, "Furbolg", "Brooch creature choice")
check(Trink.TARGET_SUMMARIES.furbolg, "Targeting a Furbolg", "Brooch rule summary")
setup({ row(BROOCH, "furbolg") })
for _, unit in ipairs({
    { kind = "Humanoid", family = "Furbolg" },
    { kind = "Humanoid", race = "Furbolg" },
    { kind = "Humanoid", name = "Deadwood Warrior" },
    { kind = "Humanoid", name = "Furbolg Shaman" },
    { kind = "Humanoid", name = "Winterfall Shaman" },
    { kind = "Beast", id = 247209 }, -- Elder Shaman Bloodmane
}) do
    target = unit
    check(Trink:ReadEnvironment().furbolg, true, "recognise a Furbolg by public ID, family, race or name")
end
for _, unit in ipairs({
    raider, { kind = "Beast", name = "Deadwood Wolf" },
    { kind = "Humanoid", id = 7153, friend = true },
    { kind = "Humanoid", id = 7153, dead = true },
    { kind = "Humanoid", id = 7153, player = true },
    { kind = "Humanoid", id = 7153, protected = true },
    { kind = "secret", typeID = "secret", name = "Deadwood Warrior" },
    { kind = "Humanoid", id = "secret", race = "secret", family = "secret", name = "secret" },
}) do
    target = unit
    check(next(Trink:CurrentRulePlan()), nil, "the Brooch requires an identifiable, attackable Furbolg")
end

-- The Brooch can stay equipped while the other slot's creature type changes.
setup({ row(501, "humanoid"), row(502, "beast"), row(BROOCH, "furbolg") })
bag = { 501, 502, BROOCH }
selectTarget({ kind = "Humanoid", id = 259874 }) -- Deadwood Warden
advance(2)
check(inventory[13], BROOCH, "equip the Brooch for a Humanoid Furbolg")
check(inventory[14], 501, "pair the Brooch with the Humanoid trinket")
selectTarget({ kind = "Beast", id = 247207 }) -- Blackmaw Behemoth
advance(2)
check(inventory[13], BROOCH, "keep the Brooch for a Beast Furbolg")
check(inventory[14], 502, "refresh the second slot for the Beast rule")
selectTarget({ kind = "Beast", name = "Wolf" })
advance(2)
assert(inventory[13] ~= BROOCH and inventory[14] ~= BROOCH, "a normal Beast releases the Brooch")

-- The generic Humanoid type alone cannot identify Murlocs or Trolls.
setup()
for _, sample in ipairs({
    { raider, "murloc" },
    { { kind = "Humanoid", id = 391 }, "murloc" }, -- Old Murk-Eye, name unavailable
    { { kind = "Humanoid", id = 204921 }, "murloc" }, -- Forever Gelihast
    { { kind = "Humanoid", family = "Murloc" }, "murloc" },
    { { kind = "Humanoid", race = "Troll" }, "troll" },
    { { kind = "Humanoid", name = "Sandfury Shadowcaster" }, "troll" },
    { { kind = "Untoter", typeID = 6 }, "undead" },
}) do
    target = sample[1]
    check(Trink:ReadEnvironment()[sample[2]], true, "recognise " .. (target.name or sample[2]))
end
for _, unit in ipairs({
    { kind = "Humanoid", name = "Bandit" },
    { kind = "Humanoid", name = "Patroller" },
    { kind = "Humanoid", name = "Stromgarde Troll Hunter" },
    { kind = "Beast", name = "Vilebranch Wolf" },
    { kind = "Dragonkin", name = "Hakkari Frostwing" },
    { kind = "Undead", player = true },
    { kind = "Undead", friend = true },
    { kind = "Undead", protected = true },
    { kind = "Undead", dead = true },
    { kind = "Humanoid", name = "Murloc Guard" }, -- secret name
    { kind = "secret", typeID = "secret", name = "Murloc Guard", id = "secret" },
}) do
    target = unit
    check(next(Trink:CurrentRulePlan()), nil, "ignore ineligible or unreadable target")
end
local readID, readGUID = UnitCreatureID, UnitGUID
UnitCreatureID = nil
UnitGUID = function() return "Creature-0-1-2-3-391-00000000" end
target = { kind = "Humanoid" }
check(Trink:ReadEnvironment().murloc, true, "recognise a known NPC when only a public GUID is available")
UnitCreatureID, UnitGUID = readID, readGUID
setup({ row(501, "beast") })
bag = { 501 }
target = { kind = "Beast", typeID = 1 }
check(Trink:CurrentRulePlan()[13].id, 501, "custom target type survives reload")

-- A shared creature type can also satisfy a more specific species rule.
setup({ row(501, "humanoid"), row(EYE, "murloc"), row(23206, "demonOrUndead") })
bag = { 501, EYE, 23206 }
target = raider
local environment = Trink:ReadEnvironment()
check(environment.humanoid and environment.murloc, true, "Murlocs also qualify as Humanoids")
check(Trink:CurrentRulePlan()[13].id, EYE, "species takes precedence over a general Humanoid rule")
for _, kind in ipairs({ "Demon", "Undead" }) do
    target = { kind = kind }
    check(Trink:CurrentRulePlan()[13].id, 23206, "Mark of the Champion against " .. kind)
end

-- Species and the combined Tablet rule must coexist with broader target rules.
setup({ row(501, "humanoid"), row(502, "demon"), row(TABLET, "nagaOrSatyr") })
bag = { 501, 502, TABLET }
for _, unit in ipairs({ naga, satyr, { kind = "Humanoid", family = "Naga" },
    { kind = "Humanoid", race = "Naga_" }, { kind = "Humanoid", race = "secret", raceID = 13 },
    { kind = "Demon", family = "Satyr" }, { kind = "Humanoid", name = "Spitelash Warrior" },
    { kind = "Demon", name = "Legashi Slayer" }, { kind = "Demon", id = 247234 },
    { kind = "Demon", id = 258668 } }) do
    target = unit
    local plan = Trink:CurrentRulePlan()
    check(plan[13].id, TABLET, "the Tablet takes precedence over a general " .. unit.kind .. " rule")
    check(plan[14].id, unit.kind == "Humanoid" and 501 or 502, "the broad target rule still matches")
end
for _, kind in ipairs({ "Humanoid", "Demon" }) do
    target = { kind = kind, name = "secret", id = "secret", race = "secret", raceID = "secret", family = "secret" }
    local plan = Trink:CurrentRulePlan()
    check(plan[13].id, kind == "Humanoid" and 501 or 502, "only the public type is usable")
    check(plan[14], nil, "never infer species from the general type")
end
selectTarget(naga)
advance(2)
check(inventory[14], 501, "pair the Tablet with the Humanoid item")
selectTarget(satyr)
advance(2)
check(inventory[13], TABLET, "the Tablet remains equipped across a Naga to Satyr switch")
check(inventory[14], 502, "retargeting must also refresh the companion trinket")

setup({ row(23206, "demonOrUndead"), row(501, "naga"), row(502, "satyr") })
bag = { 23206, 501, 502 }
target = naga
local speciesPlan = Trink:CurrentRulePlan()
check(speciesPlan[13].id, 501, "a separate Naga rule matches the Warrior")
check(speciesPlan[14], nil, "a Satyr rule does not match a Naga")
target = satyr
speciesPlan = Trink:CurrentRulePlan()
check(speciesPlan[13].id, 502, "a separate Satyr rule matches the Slayer")
check(speciesPlan[14].id, 23206, "a Satyr is still a Demon for Mark of the Champion")
target = ghoul
speciesPlan = Trink:CurrentRulePlan()
check(speciesPlan[13].id, 23206, "Mark of the Champion still matches Undead")
check(speciesPlan[14], nil, "an Undead target does not qualify as a Satyr")

for _, pair in ipairs({ { 278487, 291869, "Beast" }, { 278990, 280573, "Demon" } }) do
    setup({})
    bag = { pair[1], pair[2], 501 }
    for _, id in ipairs(bag) do Trink:AddItem(id) end
    Trink.db.items[3].environment = pair[3]:lower()
    target = { kind = pair[3] }
    local plan = Trink:CurrentRulePlan()
    check(plan[13].id, pair[1], "first eligible unique " .. pair[3] .. " trinket wins")
    check(plan[14].id, 501, "skip incompatible variant and keep the next eligible trinket")
end

setup({ row(278487, "beast") })
inventory[14], bag = 291869, { 278487 }
Trink.db.defaults[14] = 291869
selectTarget({ kind = "Beast" })
advance(2)
check(inventory[13], 900, "avoid the slot opposite an incompatible default")
check(inventory[14], 278487, "replace the alternate Wild God's variant in place")
selectTarget(nil)
advance(2)
check(inventory[14], 291869, "restore the default variant")
Trink.db.items[1].slotMode, Trink.db.items[1].slot = "fixed", 13
selectTarget({ kind = "Beast" })
advance(2)
check(inventory[13], 900, "never equip a pinned variant opposite its partner")
check(Trink.pending, nil, "no pending retry for an incompatible partner")

local disabled = row(LICHBANE, "off", "fixed", 13)
disabled.enabled, disabled.autoStoreInBank = false, false
local custom = row(EYE, "zone")
custom.zoneName = "Westfall"
setup({ disabled, custom })
check(Trink.db.items[1].environment, "undead", "suggest Target for an unconfigured existing row")
check(Trink.db.items[1].autoStoreInBank, false, "preserve the disabled trinket's bank setting")
selectTarget(ghoul)
advance(2)
check(inventory[13], 900, "a disabled Lichbane stays inactive")
selectTarget(raider)
advance(2)
check(inventory[13], 900, "do not replace a custom Eye rule with the recommendation")
Trink.db.items[1].environment = "off"
fire("ADDON_LOADED", "Trink")
check(Trink.db.items[1].environment, "off", "never reapply a removed recommendation on login")

-- Older characters have already received the original target suggestions.
setup({ row(TABLET, "off"), row(EYE, "off") }, true)
check(Trink.db.items[1].environment, "nagaOrSatyr", "upgrade an unconfigured Tablet once")
check(Trink.db.items[2].environment, "off", "do not reapply other target suggestions")
Trink.db.items[1].environment = "off"
fire("ADDON_LOADED", "Trink")
check(Trink.db.items[1].environment, "off", "respect a later Tablet opt-out")
local customTablet = row(TABLET, "zone")
customTablet.zoneName = "Azshara"
setup({ customTablet }, true)
check(Trink.db.items[1].environment, "zone", "preserve a player's existing Tablet rule")
check(Trink.db.items[1].zoneName, "Azshara", "preserve the Tablet's custom location")

setup({ row(BROOCH, "off"), row(TABLET, "off") }, true, true)
check(Trink.db.items[1].environment, "furbolg", "upgrade a Brooch after both earlier migrations")
check(Trink.db.items[2].environment, "off", "leave an opted-out Tablet alone")
Trink.db.items[1].environment = "off"
fire("ADDON_LOADED", "Trink")
check(Trink.db.items[1].environment, "off", "respect a later Brooch opt-out")
setup({ row(BROOCH, "humanoid") }, true, true)
check(Trink.db.items[1].environment, "humanoid", "preserve a custom Brooch rule")

-- No movement or mounted rules are needed. A second target can be selected
-- while the first equip is still awaiting PLAYER_EQUIPMENT_CHANGED.
setup()
selectTarget(raider)
check(inventory[13], EYE, "equip immediately before the pull")
local pending = Trink.pending
selectTarget(ghoul)
check(Trink.pending, pending, "never overlap pending swaps")
fire("PLAYER_EQUIPMENT_CHANGED", 13)
advance(2)
check(inventory[13], LICHBANE, "recheck the latest enemy after confirmation")
check(inventory[14], 901, "do not retain the former target trinket")
selectTarget(nil)
advance(2)
check(inventory[13], 900, "clear target to restore the displaced item")

setup({ row(EYE, "murloc", "fixed", 13), row(LICHBANE, "undead", "fixed", 14) })
selectTarget(raider)
advance(2)
selectTarget(ghoul)
check(inventory[14], LICHBANE, "equip the pinned target item before restoring the previous slot")
advance(2)
check(inventory[13], 900, "restore the previous slot after the new target item")

setup()
combat = true
fire("PLAYER_REGEN_DISABLED")
selectTarget(ghoul)
advance(2)
check(inventory[13], 900, "target swaps respect combat lockdown")
combat = false
fire("PLAYER_REGEN_ENABLED")
advance(2)
check(inventory[13], LICHBANE, "evaluate the current target when combat ends")
fire("LOOT_READY")
selectTarget(raider)
advance(2)
check(inventory[13], LICHBANE, "do not interrupt loot")
fire("LOOT_CLOSED")
advance(2)
check(inventory[13], EYE, "resume the current target rule after loot closes")
target = { kind = "Humanoid", name = "Murloc Raider", dead = true }
for _, tick in ipairs(tickers) do tick() end
advance(2)
check(inventory[13], 900, "a selected corpse no longer qualifies even without retargeting")

setup()
local eye = Trink.db.items[1]
eye.extraPlaces = { { category = "zone", name = "Westfall" } }
target = raider
check(Trink:CurrentRulePlan()[13], nil, "target outside the configured zone")
zone = "Westfall"
check(Trink:CurrentRulePlan()[13], eye, "target and zone match")
target = nil
check(Trink:CurrentRulePlan()[13], nil, "zone alone cannot trigger Target")
check(Trink:PreviewRulePair(eye)[13], eye, "preview a restricted target rule without a target")
target = raider
eye.extraPlaces[1].negative = true
check(Trink:CurrentRulePlan()[13], nil, "excluded zone blocks Target")
eye.extraPlaces = nil
local area = row(502, "zone")
area.zoneName = zone
bag = { 502, 503, EYE }
Trink.db.items = { area, row(503, "forest"), eye }
check(Trink:CurrentRulePlan()[13], eye, "Target outranks a matching zone")
instanceType, instanceName = "pvp", "Warsong Gulch"
area.environment, area.instanceName = "instance", instanceName
local plan = Trink:CurrentRulePlan()
check(plan[13], area, "exact battleground choice wins")
check(plan[14], nil, "no generic target rule in an exact battleground loadout")
eye.extraPlaces = { { category = "battleground", name = instanceName } }
check(Trink:CurrentRulePlan()[14], eye, "explicit battleground target rule joins the profile")
target = ghoul
check(Trink:CurrentRulePlan()[14], nil, "explicit battleground target rule still requires a match")
eye.extraPlaces[1].name = "All battlegrounds"
check(Trink:CurrentRulePlan()[14], nil, "all battlegrounds cannot bypass the target requirement")
target = raider
check(Trink:CurrentRulePlan()[14], eye, "all battlegrounds allows a matching target alongside a map rule")

setup({ row(EYE, "murloc", "fixed", 13) })
Trink.db.onUseSlots[13] = { id = 900, spellID = 777 }
selectTarget(raider)
advance(2)
check(inventory[13], 900, "manual on-use choice is protected")
Trink:OnUseSucceeded(777)
advance(2)
check(inventory[13], EYE, "active target takes over after use")
