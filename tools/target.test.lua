-- Exercise target changes through the same equipment events as the movement tests.
local EYE, LICHBANE, TROLL = 273840, 275347, 10455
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
function UnitRace() if target then return target.race, target.race end end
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
local function setup(items)
    reset()
    target, tickers, bag = nil, {}, { EYE, LICHBANE, TROLL }
    TrinkDB = { items = items or { row(EYE, "murloc"), row(LICHBANE, "undead"), row(TROLL, "troll") } }
    fire("ADDON_LOADED", "Trink")
    advance(1)
end
local raider = { kind = "Humanoid", name = "Murloc Raider" }
local ghoul = { kind = "Undead", typeID = 6, name = "Ghoul" }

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
    assert(status():find("paused", 1, true))
    Trink.db.suspend[14] = nil
    Trink.db.onUseSlots[14] = { id = 20534 }
    assert(status():find("equipped until used", 1, true))
    setup({ row(EYE, "murloc", "fixed", 14) })
    assert(status():find("Target: none.", 1, true))
    selectTarget(hidden)
    check(inventory[14], 901, "an unknown target cannot trigger the Eye outdoors")
    selectTarget({ kind = "Humanoid", name = "secret", id = "secret" })
    assert(status():find("no Murloc or Troll match", 1, true))
    check(inventory[14], 901, "a general Humanoid cannot trigger the Eye")
    selectTarget(raider)
    assert(status():find("Target: Humanoid (Murloc)", 1, true))
    check(inventory[14], EYE, "recognise a Murloc outdoors")
    advance(2)
end

setup({})
local readType = UnitCreatureType
UnitCreatureType = function() error("No active Target rule should mean no NPC inspection") end
selectTarget(raider)
selectTarget(nil)
UnitCreatureType = readType
for _, suggestion in ipairs({ { EYE, "murloc" }, { LICHBANE, "undead" }, { TROLL, "troll" } }) do
    check(Trink:AddItem(suggestion[1]), true, "add target trinket")
    local entry = Trink.db.items[#Trink.db.items]
    check(entry.environment, suggestion[2], "suggested target type")
    check(Trink:UsesRecommendedRule(entry), true, "target recommendation is active")
end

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

setup({ row(EYE, "murloc", "fixed", 13) })
Trink.db.onUseSlots[13] = { id = 900, spellID = 777 }
selectTarget(raider)
advance(2)
check(inventory[13], 900, "manual on-use choice is protected")
Trink:OnUseSucceeded(777)
advance(2)
check(inventory[13], EYE, "active target takes over after use")
