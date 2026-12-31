-- Exercise the real rule planner, equip calls, bar notifications and timer callbacks.
local BANANA, ICON, SPARE, USE, SHARED, SAME = 270226, 270276, 808001, 808002, 808003, 808004
local effects = { [BANANA] = 310, [USE] = 311, [SHARED] = 312, [SAME] = 310 }
local clocks, helpful, calls, reads, original, secret = {}, {}, 0, 0, C_Item.EquipItemByName, {}
local function equipped(slot) return inventory[slot] end
function issecretvalue(v) return v == secret end
function C_Item.GetItemSpell(id)
    if effects[id] then return "Use " .. effects[id], effects[id] end
end
function C_Item.GetItemCooldown(id)
    reads = reads + 1
    if clocks[id] then return table.unpack(clocks[id]) end
    return 0, 0, 1
end
function GetInventoryItemCooldown(_, slot) return C_Item.GetItemCooldown(equipped(slot)) end
C_UnitAuras = { GetAuraDataByIndex = function(unit, index, filter)
    assert(unit == "player" and filter == "HELPFUL")
    return helpful[index]
end }
C_Item.EquipItemByName = function(id, slot)
    calls = calls + 1
    original(id, slot)
end
local function setup()
    reset()
    Trink.cooldownDue, Trink.cooldownSwaps, Trink.cooldownWatch = nil, nil, nil
    Trink.looting, Trink.bankTransfer = nil, nil
    now, clocks, helpful, calls, reads = 100, {}, {}, 0, 0
    local first = row(BANANA, "forest")
    first.swapOnCooldown = true
    Trink.db.items = { first, row(ICON, "forest"), row(SPARE, "forest") }
    Trink.db.defaults = { [13] = 900, [14] = 901 }
    inventory, bag = { [13] = BANANA, [14] = ICON }, { 900, 901, SPARE, USE, SHARED, SAME }
    TrinkDB = Trink.db
    return first
end
local function event(name, ...)
    frames[1].OnEvent(frames[1], name, ...)
end
local function settle()
    Trink:Evaluate()
    advance(2)
end
local function use(id, duration, ago)
    clocks[id] = { now - (ago or 0), duration, true }
end
local function pair(first, second, label)
    check(inventory[13], first, label .. " (slot 1)")
    check(inventory[14], second, label .. " (slot 2)")
end

local first = setup()
first.swapOnCooldown = nil
use(BANANA, 300, 45)
settle()
Trink:CheckOnUseCooldowns()
check(reads, 0, "opt-out does not read clocks")
check(Trink.cooldownDue, nil, "opt-out does not start timers")
pair(BANANA, ICON, "opt-out")

-- A cooldown update by itself must work, without a bag change or zone transition.
setup()
settle()
use(BANANA, 30)
Trink:CheckOnUseCooldowns()
check(Trink.scheduled, nil, "equip lock ignored")
use(BANANA, 300)
local start = now
Trink:CheckOnUseCooldowns()
advance(29.99)
pair(BANANA, ICON, "doubled Banana effect")
advance(2)
pair(SPARE, ICON, "next eligible backup in original slot")
check(Trink.cooldownDue, start + 270, "restore timer overlaps last 30 seconds")
advance(start + 270 - now)
pair(SPARE, ICON, "don't restore too early")
advance(2)
pair(BANANA, ICON, "automatic return")
advance(40)
check(calls, 2, "exactly one swap each way")

-- A use in combat may leave an active effect, a worthwhile cooldown or
-- almost no cooldown by the time the player can swap again.
for _, elapsed in ipairs({ 8, 50, 280 }) do
    setup()
    settle()
    combat = true
    use(BANANA, 300)
    Trink:CheckOnUseCooldowns()
    advance(elapsed)
    pair(BANANA, ICON, "never swap in combat")
    check(calls, 0, "no protected equip attempts in combat")
    combat = false
    event("PLAYER_REGEN_ENABLED")
    advance(2)
    if elapsed == 8 then
        pair(BANANA, ICON, "early combat exit must not cut short the buff")
        advance(22)
        pair(SPARE, ICON, "swap once both combat and effect have ended")
    elseif elapsed == 50 then
        pair(SPARE, ICON, "swap at combat exit with substantial cooldown left")
    else
        pair(BANANA, ICON, "skip a swap after a long fight")
        check(calls, 0, "no cooldown churn with 20 seconds left")
    end
end

-- A rule that inherits the global preference uses the default of its
-- actual Auto slot, even when another rule would otherwise match.
for _, slot in ipairs({ 13, 14 }) do
    local active = setup()
    active.swapOnCooldown = nil
    Trink.db.defaults[14], bag[2] = 808012, 808012
    Trink.db.restoreDefaultsAfterUse = true
    inventory[slot], inventory[27 - slot] = BANANA, ICON
    settle()
    use(BANANA, 30)
    Trink:CheckOnUseCooldowns()
    check(Trink.scheduled, nil, "global setting ignores a fresh equip lock")
    local usedAt = now
    use(BANANA, 300)
    Trink:CheckOnUseCooldowns()
    advance(29.99)
    check(inventory[slot], BANANA, "global restore waits for the full Banana effect")
    advance(2)
    check(inventory[slot], Trink.db.defaults[slot], "restore the actual Auto slot's default")
    check(inventory[27 - slot], ICON, "keep the other rule in place")
    advance(usedAt + 269.99 - now)
    check(inventory[slot], Trink.db.defaults[slot], "hold the default until the return window")
    advance(2)
    check(inventory[slot], BANANA, "restore the matching rule before the cooldown ends")
    check(calls, 2, "one swap each way for an inherited default")
end

first = setup()
Trink.db.restoreDefaultsAfterUse = false
first.swapOnCooldown, first.restoreDefault = nil, true
use(BANANA, 300, 60)
settle()
pair(900, ICON, "explicit slot default overrides global off")
Trink.db.restoreDefaultsAfterUse = true
first.restoreDefault = false
settle()
pair(BANANA, ICON, "explicit keep overrides global on")
first.restoreDefault, first.swapOnCooldown = nil, true
settle()
pair(SPARE, ICON, "let Trink choose overrides global on")
Trink.db.cooldownReplacements = { [BANANA] = USE }
settle()
pair(USE, ICON, "specific replacement overrides global on")

-- No configured or safe default means keep the cooling trinket. A matching
-- spare and the old baseline are both available but neither was requested.
for _, unavailable in ipairs({ false, 808099, ICON, SAME, SHARED, USE }) do
    first = setup()
    first.swapOnCooldown, first.restoreDefault = nil, true
    Trink.db.defaults[13], Trink.db.baseline[13] = unavailable or nil, 900
    use(BANANA, 300, 60)
    use(SHARED, 300, 60)
    clocks[USE] = { secret, secret, secret }
    settle()
    pair(BANANA, ICON, "no substitution for an absent, occupied or unsafe slot default " .. tostring(unavailable))
    check(calls, 0, "no attempt to equip an unsafe default")
end

first = setup()
first.swapOnCooldown, first.restoreDefault = nil, true
Trink.db.defaults[13] = USE
use(BANANA, 300, 60)
settle()
pair(USE, ICON, "on-use slot default can cover a long cooldown")
advance(205)
use(USE, 120)
helpful[1] = { spellId = effects[USE], expirationTime = now + 15 }
advance(14)
pair(USE, ICON, "do not cut short the slot default's active effect")
helpful = {}
advance(2)
pair(BANANA, ICON, "restore the original rule after the default's effect ends")

-- A shared clock, the identical use spell, disabled rows and conflicting pins
-- must not prevent reaching a later usable candidate.
first = setup()
use(BANANA, 300, 45)
use(SHARED, 300, 45)
local blocked = row(808005, "forest")
blocked.enabled = false
table.insert(bag, 808005)
Trink.db.items = { first, row(ICON, "forest"), blocked, row(SAME, "forest"), row(SHARED, "forest"),
    row(USE, "forest", "fixed", 14), row(808006, "forest"), row(SPARE, "forest") }
local plan = Trink:PreviewRulePair(first)
check(plan[13].id, SPARE, "preview skips invalid backups")
check(Trink.cooldownDue, nil, "preview has no restore timer")
check(Trink.cooldownSwaps, nil, "preview has no slot history")
settle()
pair(SPARE, ICON, "skip locked, missing, pinned and shared-CD items")

first = setup()
first.slotMode, first.slot = "fixed", 13
Trink.db.items[3] = row(USE, "forest")
clocks[USE] = { secret, secret, secret }
use(BANANA, 300, 60)
settle()
pair(900, ICON, "hidden backup clock falls back to same slot default")
Trink.db.items[1].swapOnCooldown = nil
settle()
pair(BANANA, ICON, "unchecking restores the preferred item")
check(Trink.cooldownDue, nil, "unchecking cancels wakeup")

setup()
Trink.db.defaults = {}
bag = { ICON }
use(BANANA, 300, 60)
settle()
pair(BANANA, ICON, "keep original without a safe replacement")
check(calls, 0, "no empty slot")

setup()
Trink.db.defaults, Trink.db.items[3] = {}, nil
Trink.db.baseline[13], Trink.db.managed[13] = 900, BANANA
use(BANANA, 300, 60)
settle()
advance(10)
check(calls, 0, "no loop when the only option is an unconfigured baseline")

setup()
local bagClock, equippedClock = C_Item.GetItemCooldown, GetInventoryItemCooldown
GetInventoryItemCooldown = function(_, slot) return bagClock(equipped(slot)) end
C_Item.GetItemCooldown = function() return 0, 0, 1 end
use(BANANA, 300, 60)
settle()
advance(10)
check(calls, 1, "a transient zero in bags must not cause repeated swaps")
advance(200)
pair(BANANA, ICON, "use the verified original deadline")
check(calls, 2, "one restore after a stale bag clock")
C_Item.GetItemCooldown, GetInventoryItemCooldown = bagClock, equippedClock

setup()
Trink.db.items[3] = row(USE, "forest")
Trink.db.items[3].swapOnCooldown = true
Trink.db.items[4] = row(SPARE, "forest")
use(BANANA, 300, 60)
settle()
pair(USE, ICON, "higher matching on-use backup")
use(USE, 120)
Trink:CheckOnUseCooldowns()
advance(8)
pair(SPARE, ICON, "backup can opt in too")
advance(117)
pair(USE, ICON, "higher backup ready again")
advance(90)
pair(BANANA, ICON, "return after two successive backups")

setup()
Trink.db.items[3] = row(USE, "forest")
Trink.db.items[4] = row(SPARE, "forest")
use(BANANA, 300, 60)
settle()
use(USE, 120)
settle()
pair(USE, ICON, "backup without opt-in stays until original returns")
clocks[USE] = { secret, secret, secret }
advance(230)
pair(USE, ICON, "wait for backup information before returning")
clocks[USE] = { 0, 0, 1 }
Trink:CheckOnUseCooldowns()
advance(2)
pair(BANANA, ICON, "return when backup's clock becomes readable")

setup()
Trink.db.items[2] = row(USE, "forest")
Trink.db.items[2].swapOnCooldown = true
Trink.db.items[4] = row(808007, "forest")
inventory[14] = USE
bag = { 900, 901, SPARE, 808007 }
use(BANANA, 300, 60)
use(USE, 180, 60)
settle()
advance(4)
pair(SPARE, 808007, "two cooling slots choose distinct stable backups")
advance(90)
pair(SPARE, USE, "second slot returns independently")
advance(120)
pair(BANANA, USE, "both restored")
check(calls, 4, "no extra swaps when both opted in")

setup()
use(BANANA, 300, 60)
helpful = { { spellId = secret, name = secret } }
settle()
pair(BANANA, ICON, "skip unreadable aura")
helpful = {}
event("UNIT_AURA", "player")
advance(2)
pair(SPARE, ICON, "recheck on aura change")

-- Without a matching aura, the Use line is the only evidence of a timed
-- effect. The cooldown in parentheses must not extend that effect.
do
    local previousTooltip = C_TooltipInfo
    local function tooltip(description)
        C_TooltipInfo = { GetItemByID = function(id)
            if id == USE then
                return { lines = { { leftText = "Use: " .. description .. " (5 Min Cooldown)" } } }
            end
        end }
    end
    for _, spec in ipairs({
        { "Restores mana over 20 sec.", 20 },
        { "Increases dodge for the next 12 seconds.", 12 },
        { "Increases armor for 1 min 5 sec.", 65 },
        { "Increases resilience for 1 minute and 25 seconds.", 85 },
        { "Increases agility for 15s.", 15 },
        { "Restores 10 health every 2 sec for 8.5 sec.", 8.5 },
        { "Grants a 10-second shield and increases haste for 15 sec.", 15 },
        { "Instantly restores 500 mana.", 0 },
    }) do
        local description, seconds = spec[1], spec[2]
        local active = setup()
        active.id, inventory[13], bag = USE, USE, { 900, 901, SPARE }
        tooltip(description)
        local usedAt = now
        use(USE, 300)
        Trink:Evaluate()
        if seconds > 0 then
            advance(seconds - .01)
            pair(USE, ICON, "protect the entire effect: " .. description)
        end
        advance(2)
        pair(SPARE, ICON, "ignore cooldown text after effect: " .. description)
        advance(usedAt + 269.99 - now)
        pair(SPARE, ICON, "do not restore early: " .. description)
        advance(2)
        pair(USE, ICON, "restore on original timer: " .. description)
        check(calls, 2, "one swap each way: " .. description)
    end

    -- The same protection applies when a backup is used just before the
    -- original trinket is due back, even with no aura notification.
    setup()
    Trink.db.cooldownReplacements = { [BANANA] = USE }
    tooltip("Increases dodge for the next 12 seconds.")
    use(BANANA, 300, 60)
    settle()
    advance(205) -- Banana is due back in three seconds
    pair(USE, ICON, "on-use replacement equipped")
    use(USE, 300)
    advance(11.99)
    pair(USE, ICON, "do not cut the replacement effect short")
    advance(2)
    pair(BANANA, ICON, "restore when the replacement effect expires")
    check(calls, 2, "one return after the replacement effect")

    -- A confirmed use of the backup can look exactly like a short equip lock.
    for _, viaClick in ipairs({ false, true }) do
        setup()
        Trink.db.cooldownReplacements = { [BANANA] = USE }
        use(BANANA, 300, 60)
        settle()
        advance(205)
        if viaClick then Trink:OnUsePressed(13) end
        use(USE, 20)
        if viaClick then Trink:CheckOnUseCooldowns()
        else event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", effects[USE]) end
        advance(11.99)
        pair(USE, ICON, "short cooldown must not hide a confirmed use")
        advance(2)
        pair(BANANA, ICON, "restore after the short cooldown's effect")
    end

    -- A rule change should not bypass a cast already confirmed for the cooling original.
    local active = setup()
    active.id, inventory[13] = USE, USE
    settle()
    use(USE, 300)
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", effects[USE])
    zone = "Tanaris"
    event("ZONE_CHANGED_NEW_AREA")
    advance(11.99)
    pair(USE, 901, "only the slot with a live effect waits through a rule change")
    advance(2)
    pair(900, 901, "re-evaluate current rules once the effect ends")
    C_TooltipInfo = previousTooltip
end

first = setup()
instanceName, instanceType, instanceID = "Warsong Gulch", "pvp", 489
first.environment, first.instanceName = "instance", instanceName
first.slotMode, first.slot = "fixed", 13
Trink.db.items = { first, row(SPARE, "forest") }
use(BANANA, 300, 60)
settle()
pair(900, 901, "exact battleground profile excludes generic backup")

setup()
clocks[BANANA] = { secret, 300, 1 }
settle()
clocks[BANANA] = { now - 40, 300, 0 }
settle()
pair(BANANA, ICON, "unreadable or disabled original clock")

setup()
Trink.db.items[3] = row(USE, "forest")
use(BANANA, 300, 249)
settle()
pair(900, ICON, "no useful window to equip a fresh on-use backup")
advance(22)
pair(BANANA, ICON, "short remaining window still restores once")

-- The ordinary planner would prefer the opposite default slot if it saw
-- the temporary on-use replacement as the original trinket.
first = setup()
inventory[13], inventory[14] = 900, BANANA
bag = { USE }
Trink.db.defaults[14] = USE
Trink.db.items = { first }
use(BANANA, 300, 70)
settle()
pair(900, USE, "one-slot override uses correct slot")
use(USE, 30)
settle()
pair(900, USE, "new backup's equip lock is stable")
advance(180)
use(USE, 120)
helpful[1] = { spellId = 311, expirationTime = now + 30 }
advance(20)
pair(900, USE, "do not cancel backup buff to put original on early")
helpful = {}
advance(12)
pair(900, BANANA, "restore after backup effect expires")
check(calls, 2, "no slot churn")

setup()
Trink.db.items[3] = row(USE, "forest")
use(BANANA, 300, 60)
settle()
advance(200)
use(USE, 30)
helpful[1] = { spellId = 311, expirationTime = now + 15 }
advance(10)
pair(USE, ICON, "a real buff on a short cooldown survives restoration")
helpful = {}
advance(6)
pair(BANANA, ICON, "restore after short buff")

setup()
use(BANANA, 300, 60)
helpful[1] = { spellId = 310, expirationTime = now + 3 }
settle()
pair(BANANA, ICON, "readable aura extends hold")
helpful = {}
advance(3)
pair(SPARE, ICON, "aura expiry wakes planner")
combat = true
advance(240)
pair(SPARE, ICON, "no combat restoration")
combat = false
event("PLAYER_REGEN_ENABLED")
advance(2)
pair(BANANA, ICON, "re-evaluate when combat ends")

setup()
use(BANANA, 300, 60)
event("LOOT_OPENED")
settle()
pair(BANANA, ICON, "loot frame blocks rotation")
event("LOOT_CLOSED")
advance(2)
pair(SPARE, ICON, "loot closed")
zone = "Tanaris"
settle()
advance(300)
pair(900, 901, "late timer never restores a rule that stopped matching")

setup()
use(BANANA, 300, 60)
Trink.db.onUseSlots[13] = { id = BANANA }
settle()
pair(BANANA, ICON, "manual pick wins")
Trink.db.onUseSlots[13] = nil
settle()
inventory[13] = 808099
settle()
advance(300)
pair(808099, ICON, "manual replacement wins even after expiry")

-- Automatic default slots never get a substitute from an arbitrary bag item. A
-- newly matching Auto rule can take a cooling default's slot instead of
-- displacing a useful passive or ready on-use default.
local function defaults(second, other)
    setup()
    local slot = second and 14 or 13
    other = other or USE
    Trink.db.defaults = { [slot] = BANANA, [27 - slot] = other }
    Trink.db.defaultCooldowns = { [BANANA] = true }
    inventory = { [slot] = BANANA, [27 - slot] = other }
    bag = { SPARE, SHARED, SAME, 900, 901 }
    Trink.db.items = { row(SPARE, "desert"), row(SHARED, "off") }
    use(BANANA, 300, 60)
    settle()
    return Trink.db.items[1]
end

local nextRule = defaults(false)
pair(BANANA, USE, "no matching rule leaves both defaults in place")
check(calls, 0, "no arbitrary backup from bags")
nextRule.environment = "forest"
local preview, ids = Trink:PreviewRulePair(nextRule)
check(preview[13].id, SPARE, "preview prefers cooling default")
check(ids[14], USE, "preview keeps ready default")
check(Trink.cooldownSwaps, nil, "preview alone never rotates gear")
settle()
pair(SPARE, USE, "cooling default yields to next matching Auto")
check(calls, 1, "one swap to cover cooling default")
advance(209)
pair(BANANA, SPARE, "ready default returns, active rule resumes regular Auto placement")
check(calls, 3, "single return without churn")

nextRule = defaults(true, ICON)
nextRule.environment = "forest"
settle()
pair(ICON, SPARE, "slot two cooling default takes precedence over passive replacement")
nextRule.enabled = false
settle()
pair(ICON, BANANA, "no longer matching restores default even if still cooling")
advance(240)
check(calls, 2, "obsolete deadline causes no gear change")

nextRule = defaults(false)
nextRule.environment, nextRule.slotMode, nextRule.slot = "forest", "fixed", 14
settle()
pair(BANANA, SPARE, "pin beats default cooldown preference")

nextRule = defaults(false)
Trink.db.defaultCooldowns[BANANA] = nil
nextRule.environment = "forest"
settle()
pair(BANANA, SPARE, "unchecked defaults retain existing placement")
Trink.db.defaultCooldowns[BANANA] = true
settle()
pair(BANANA, SPARE, "don't steal a matching rule already in the other slot")

nextRule = defaults(false)
nextRule.environment, nextRule.id = "forest", SHARED
use(SHARED, 300, 62)
settle()
pair(BANANA, SHARED, "a shared cooldown cannot redirect the ordinary rule to the cooling slot")

nextRule = defaults(false)
nextRule.environment = "forest"
Trink.db.onUseSlots[13] = { id = BANANA }
settle()
pair(BANANA, USE, "a manual slot is not a cooldown swap opportunity")

nextRule = defaults(false)
nextRule.environment = "forest"
use(USE, 180, 40)
Trink.db.defaultCooldowns[USE] = true
settle()
pair(BANANA, SPARE, "two cooling defaults keep normal Auto placement")

-- An explicit replacement can be a bag item without its own rule. It should
-- still beat an eligible third row, in preview and during the actual swap.
first = setup()
Trink.db.cooldownReplacements = { [BANANA] = USE }
use(BANANA, 300, 60)
local _, preferredPreview = Trink:PreviewRulePair(first)
check(preferredPreview[13], USE, "preview shows the chosen bag item")
check(Trink.cooldownDue, nil, "preferred preview does not arm a timer")
settle()
pair(USE, ICON, "chosen backup beats matching rule")
use(USE, 30)
settle()
pair(USE, ICON, "preferred backup's own equip delay is stable")
advance(207)
pair(BANANA, ICON, "chosen backup returns to the original pair")
check(calls, 2, "one replacement and one restore")

local POUCH = 276744
effects[POUCH] = 314

-- The Pouch's chosen backup should win even when both forest rules match.
do
    local function forest()
        setup()
        Trink.db.defaults = { [13] = POUCH, [14] = 901 }
        Trink.db.defaultCooldowns = { [POUCH] = true }
        Trink.db.cooldownReplacements = { [POUCH] = USE }
        Trink.db.items = { row(ICON, "forest"), row(BANANA, "forest") }
        inventory, bag = { [13] = POUCH, [14] = BANANA }, { ICON, USE, SPARE, 901 }
    end

    forest()
    check(Trink:PreviewCooldownChoice(POUCH, nil, USE), USE, "default preview prefers the chosen bag item")
    check(Trink:PreviewCooldownChoice(POUCH), ICON, "Let Trink choose still previews the ordinary rule")
    use(POUCH, 30)
    check(Trink:PreviewCooldownChoice(POUCH, nil, USE), USE, "an equip lock does not hide the next-use preview")
    check(Trink.cooldownDue, nil, "hover does not arm a cooldown timer")
    settle()
    pair(ICON, BANANA, "an equip lock does not activate the chosen backup")

    forest()
    inventory[13], bag[1] = ICON, POUCH
    use(POUCH, 300, 60)
    settle()
    pair(ICON, BANANA, "a cooling default in bags cannot start a swap over a worn rule")
    check(calls, 0, "an unrelated cooldown leaves both equipped items alone")

    forest()
    use(POUCH, 300, 3)
    helpful[1] = { spellId = effects[POUCH], expirationTime = now + 10 }
    settle()
    pair(POUCH, BANANA, "a matching rule waits for a buff even without a spell event")
    helpful = {}
    advance(10)
    pair(USE, BANANA, "the cooldown timer resumes the chosen swap after the buff")

    forest()
    inventory[14], bag[4] = 901, BANANA
    zone = "Tanaris"
    settle()
    local usedAt = now
    use(POUCH, 300)
    helpful[1] = { spellId = effects[POUCH], expirationTime = now + 12 }
    event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", effects[POUCH])
    zone = "Elwynn Forest"
    event("ZONE_CHANGED_NEW_AREA")
    advance(11.99)
    pair(POUCH, BANANA, "the confirmed effect survives entering the forest")
    helpful = {}
    advance(2)
    pair(USE, BANANA, "the chosen backup replaces the Pouch before the matching Icon")
    advance(usedAt + 269.99 - now)
    pair(USE, BANANA, "the chosen backup holds its slot during cooldown")
    advance(2)
    pair(ICON, BANANA, "the forest rule resumes when the cooldown swap ends")
    check(calls, 3, "one swap to Banana, one to the chosen backup, one to Icon")

    for _, reason in ipairs({ "missing", "occupied", "shared", "too late", "battleground" }) do
        forest()
        use(POUCH, 300, reason == "too late" and 245 or 60)
        if reason == "missing" then table.remove(bag, 2)
        elseif reason == "occupied" then Trink.db.cooldownReplacements[POUCH] = BANANA
        elseif reason == "shared" then use(USE, 300, 60)
        elseif reason == "battleground" then
            instanceName, instanceType, instanceID = "Warsong Gulch", "pvp", 489
            local bg = row(SPARE, "instance", "fixed", 13)
            bg.instanceName = instanceName
            Trink.db.items[3] = bg
        end
        local winner = reason == "battleground" and SPARE or ICON
        check(Trink:PreviewCooldownChoice(POUCH, nil, Trink.db.cooldownReplacements[POUCH]), winner,
            "default preview respects " .. reason)
        settle()
        pair(winner, reason == "battleground" and 901 or BANANA, "default fallback for " .. reason)
    end
end

-- The Pouch may also be the default under the Banana. Its cooldown must
-- still be checked, and a normal backup must yield when the Pouch is ready.
setup()
bag[#bag + 1] = POUCH
Trink.db.defaults[13] = POUCH
Trink.db.cooldownReplacements = { [BANANA] = POUCH }
use(BANANA, 300, 60)
use(POUCH, 120, 100)
settle()
pair(SPARE, ICON, "use matching rule while chosen Pouch is cooling")
advance(20)
pair(POUCH, ICON, "choose the Pouch in the Banana slot once usable")
advance(190)
pair(BANANA, ICON, "return to Banana before its cooldown ends")
check(calls, 3, "no swapping back and forth between backups")

-- In Un'Goro, running temporarily displaces the passive Icon. The newly
-- displaced Icon must not also evict the Pouch covering the Banana.
do
    local CLASP, SHARD = 260308, 20534
    local oldSpeed, running = GetUnitSpeed, false
    effects[SHARD] = 315
    function GetUnitSpeed() return running and 7 or 0, 7 end
    for _, slot in ipairs({ 13, 14 }) do
        local banana = setup()
        local other = 27 - slot
        zone = "Un'Goro Crater"
        Trink.db.items = { banana, row(ICON, "forest"), row(CLASP, "movement") }
        Trink.db.defaults = { [slot] = POUCH, [other] = SHARD }
        inventory, bag = { [slot] = BANANA, [other] = ICON }, { POUCH, SHARD, CLASP, USE }
        local function expect(cover, travel, label)
            check(inventory[slot], cover, label .. " (Banana slot)")
            check(inventory[other], travel, label .. " (Icon slot)")
        end
        use(BANANA, 300, 60)
        local restore = now + 210
        settle()
        expect(POUCH, ICON, "Automatic uses the same-slot default")
        use(POUCH, 30)
        for cycle = 1, 3 do
            if cycle == 3 then advance(30) end -- also exercise a ready Pouch
            running = true
            event("PLAYER_STARTED_MOVING")
            advance(3)
            expect(POUCH, CLASP, "running keeps the default covering the cooldown")
            running = false
            event("PLAYER_STOPPED_MOVING")
            advance(2)
            expect(POUCH, ICON, "stopping restores only the Icon")
            check(calls, 1 + cycle * 2, "one equip per movement transition")
        end
        if slot == 14 then
            Trink.db.cooldownReplacements = { [BANANA] = USE }
            settle()
            expect(USE, ICON, "explicit replacement overrides Automatic retention")
        end
        advance(restore - now + 1)
        expect(BANANA, ICON, "movement does not reset the original restore timer")
        check(calls, slot == 14 and 9 or 8, "no unnecessary swaps during repeated runs")
    end
    GetUnitSpeed, Trink.movementState, Trink.movementTiming = oldSpeed, nil, nil
end

-- Retention applies to a matching on-use backup as well as a default.
-- It cannot override a pin, a failed condition or a real cooldown.
for _, change in ipairs({ "pin", "no match", "cooldown" }) do
    setup()
    local spare, active = row(SPARE, "desert"), row(USE, "forest")
    Trink.db.items[3], Trink.db.items[4] = spare, active
    use(BANANA, 300, 60)
    settle()
    pair(USE, ICON, "matching on-use backup")
    spare.environment = "forest"
    settle()
    pair(USE, ICON, "keep ready on-use backup over a newly matching peer")
    if change == "pin" then spare.slotMode, spare.slot = "fixed", 13
    elseif change == "no match" then active.environment = "desert"
    else use(USE, 120, 5) end
    settle()
    pair(SPARE, ICON, "release backup for " .. change)
end

-- A stored choice does not opt in, and making the choice explicit does
-- not require enabling the replacement's unrelated auto-equip rule.
first = setup()
first.swapOnCooldown = nil
Trink.db.cooldownReplacements = { [BANANA] = USE }
Trink.db.items[4] = row(USE, "desert")
Trink.db.items[4].enabled = false
Trink.db.items[4].swapOnCooldown = true
use(BANANA, 300, 60)
settle()
pair(BANANA, ICON, "rule choice ignored when swap is off")
first.swapOnCooldown = true
settle()
pair(USE, ICON, "explicit backup need not have an active rule")
use(USE, 120, 10)
settle()
pair(USE, ICON, "disabled rule does not make its own replacement")
Trink.db.cooldownReplacements[BANANA] = nil
settle()
pair(SPARE, ICON, "Automatic goes back to the matching backup")

for _, invalid in ipairs({ 808099, BANANA, ICON, SAME, SHARED, USE }) do
    setup()
    Trink.db.cooldownReplacements = { [BANANA] = invalid }
    use(BANANA, 300, 60)
    use(SHARED, 300, 60)
    clocks[USE] = { secret, secret, secret }
    settle()
    pair(SPARE, ICON, "normal backup for missing, self, occupied or blocked choice " .. invalid)
end

first = setup()
instanceName, instanceType, instanceID = "Warsong Gulch", "pvp", 489
first.environment, first.instanceName = "instance", instanceName
first.slotMode, first.slot = "fixed", 13
Trink.db.items = { first, row(SPARE, "forest") }
Trink.db.cooldownReplacements = { [BANANA] = SPARE }
use(BANANA, 300, 60)
settle()
pair(900, 901, "explicit generic backup cannot bypass exact BG rules")
local bgSpare = Trink.db.items[2]
bgSpare.environment, bgSpare.instanceName, bgSpare.slotMode, bgSpare.slot = "instance", "All battlegrounds", "fixed", 13
settle()
pair(SPARE, 901, "explicit all BG backup can cover a named map trinket")
Trink.db.cooldownReplacements = {}
settle()
pair(SPARE, 901, "automatic backup can also use the all BG rule")
first.instanceName = "All battlegrounds"
bgSpare.environment, bgSpare.instanceName = "forest", nil
settle()
pair(900, 901, "all BG profile excludes generic backups too")

-- A default with a chosen replacement must notice a use even when the
-- inventory and the set of matching rules never change.
defaults(true, ICON)
Trink.db.items = {}
Trink.db.cooldownReplacements = { [BANANA] = 900 }
clocks[BANANA] = nil
settle()
pair(ICON, BANANA, "ready default stays equipped")
local started = now
use(BANANA, 300)
Trink:CheckOnUseCooldowns()
advance(29.99)
pair(ICON, BANANA, "chosen backup waits for the full Banana effect")
advance(2)
pair(ICON, 900, "cooldown notification alone swaps a standalone default")
check(Trink.cooldownDue, started + 270, "default returns in time for the equip delay")
advance(started + 270 - now)
pair(ICON, 900, "standalone default does not return early")
advance(2)
pair(ICON, BANANA, "standalone default returns to slot two")
check(calls, 2, "standalone default does not churn")

-- Editing a running rotation takes effect without having to re-use the
-- original item. Do not cut a buff short to apply the new choice.
for _, choice in ipairs({false, 900}) do
    defaults(false, ICON)
    Trink.db.items = {}
    Trink.db.cooldownReplacements = { [BANANA] = SHARED }
    settle()
    pair(SHARED, ICON, "explicit replacement active")
    use(SHARED, 120)
    helpful = { { spellId = effects[SHARED], expirationTime = now + 22 } }
    Trink.db.cooldownReplacements[BANANA] = choice or nil
    settle()
    pair(SHARED, ICON, "hold a backup buff while editing its replacement")
    advance(18)
    helpful = {}
    advance(4)
    pair(choice or BANANA, ICON, "apply the new choice as soon as safe")
    advance(200)
    pair(BANANA, ICON, "editing the backup retains the original return time")
end

nextRule = defaults(false)
Trink.db.cooldownReplacements = { [BANANA] = SHARED }
use(SHARED, 300, 62)
settle()
pair(BANANA, USE, "unavailable choice and no matching rule keep the default")
nextRule.environment = "forest"
settle()
pair(SPARE, USE, "unavailable choice preserves automatic default placement")

defaults(false)
Trink.db.cooldownReplacements = { [BANANA] = 900 }
Trink.db.defaultCooldowns[BANANA] = nil
settle()
pair(BANANA, USE, "default choice ignored when swap is off")
Trink.db.defaultCooldowns[BANANA] = true
local _, pauseKey = Trink:ReadEnvironment()
Trink.db.suspend[13] = pauseKey
settle()
pair(BANANA, USE, "an explicit replacement respects a manual pause")
Trink.db.suspend[13] = nil
Trink.db.onUseSlots[13] = { id = BANANA }
settle()
pair(BANANA, USE, "a manual on-use pick takes priority over a chosen replacement")

setup()
Trink.db.items[2] = row(USE, "forest")
Trink.db.items[2].swapOnCooldown = true
inventory[14] = USE
bag = { 900, 901, SPARE, 808007 }
Trink.db.cooldownReplacements = { [BANANA] = 808007, [USE] = 808007 }
use(BANANA, 300, 60)
use(USE, 180, 60)
settle()
pair(808007, SPARE, "only one cooling slot can claim the chosen backup")
advance(90)
pair(808007, USE, "second slot restores without stealing the shared choice")
advance(120)
pair(BANANA, USE, "both originals return independently after a collision")
check(calls, 4, "collision does not cause extra swaps")

-- Restore the shared suite's mocks.
reset()
Trink.cooldownDue, Trink.cooldownSwaps, Trink.cooldownWatch = nil, nil, nil
now, C_Item.EquipItemByName = 0, original
C_Item.GetItemSpell, C_Item.GetItemCooldown, C_UnitAuras = nil, nil, nil
GetInventoryItemCooldown, issecretvalue = nil, nil
