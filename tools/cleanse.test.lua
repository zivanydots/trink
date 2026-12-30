-- Uses the Auto slot suite's clock, bag, inventory and real equipment planner.
local LUFFA, HEART = 19141, 17744
local auras, scans, cooldowns, tooltipReads, dead
local function byIndex(unit, index, filter)
    assert(unit == "player" and filter == "HARMFUL")
    if index == 1 then scans = scans + 1 end
    return auras[index]
end
C_UnitAuras = { GetAuraDataByIndex = byIndex }
C_TooltipInfo = {
    GetUnitDebuff = function(_, index)
        tooltipReads = tooltipReads + 1
        return { lines = { { leftText = auras[index].description } } }
    end
}
function C_Item.GetItemCooldown(id)
    local cd = cooldowns[id]
    if cd then return cd.start, cd.duration, cd.enabled end
    return 0, 0, true
end
function GetInventoryItemCooldown(_, slot)
    return C_Item.GetItemCooldown(inventory[slot])
end
function UnitIsDeadOrGhost() return dead end
function issecretvalue(value) return value == "secret" end
local function setup()
    reset()
    auras, scans, cooldowns, tooltipReads, dead = {}, 0, {}, 0, false
    Trink.cleanseDue = nil
    bag = { LUFFA }
    Trink.db.items = { row(LUFFA, "cleanse", "fixed", 14) }
    return Trink.db.items[1]
end
local function event(name, arg)
    frames[1].OnEvent(frames[1], name, arg)
    advance(2)
end
local function update(kind, seconds)
    auras = kind and { { dispelName = kind, expirationTime = seconds and now + seconds or 0 } } or {}
    event("UNIT_AURA", "player")
end

-- A single Auto swap should avoid putting an on-use default on equip cooldown.
do
    local oldSpell, oldTooltip = C_Item.GetItemSpell, C_TooltipInfo.GetItemByID
    local useA, useB, passiveA, passiveB, tooltipOnly = 7101, 7102, 7103, 7104, 7105
    C_Item.GetItemSpell = function(id)
        if id == LUFFA then return "Cleanse", 8000 end
        if id == useA then return "Use A", 8001 end
        if id == useB then return "Use B" end
    end
    C_TooltipInfo.GetItemByID = function(id)
        return { lines = { { leftText = "Item " .. id },
            { leftText = id == tooltipOnly and "Use: Heal." or "Equip: More stamina." } } }
    end
    local function single(first, second, slot, pin)
        local rule = setup()
        rule.slotMode, rule.slot = pin and "fixed" or "auto", pin or 13
        inventory[13], inventory[14] = first, second
        Trink.db.defaults = { [13] = first, [14] = second }
        local preview = Trink:PreviewRulePair(rule)
        check(preview[slot], rule, "Luffa preview with " .. first .. "/" .. second)
        update("Bleed", 90)
        check(inventory[slot], LUFFA, "Luffa slot with " .. first .. "/" .. second)
        local other = 27 - slot
        check(inventory[other], Trink.db.defaults[other], "keep the other trinket equipped")
        check(Trink:CurrentRulePlan()[slot], rule, "keep the slot once equipped")
        update(nil)
        check(inventory[13], first, "restore first default")
        check(inventory[14], second, "restore second default")
    end
    single(useA, passiveB, 14)
    single(passiveA, useB, 13)
    single(useA, useB, 14)
    single(passiveA, passiveB, 14)
    single(tooltipOnly, passiveB, 14)
    single(useA, passiveB, 13, 13)
    single(useA, useB, 13, 13)
    single(passiveA, useB, 14, 14)

    -- The two worn items can be matching rules themselves, in either slot.
    -- Luffa has a Use too, so compare the original pair on later evaluations.
    local function conditional(first, second, swapSlot, pin, reverse)
        local incoming = setup()
        incoming.slotMode = pin and "fixed" or "auto"
        Trink.db.items = { row(first, "forest"), row(second, "forest"), incoming }
        if reverse then Trink.db.items[1], Trink.db.items[2] = Trink.db.items[2], Trink.db.items[1] end
        inventory[13], inventory[14] = first, second
        update("Bleed", 90)
        check(inventory[swapSlot], LUFFA, "Cleanse replaces the correct conditional item")
        local other = 27 - swapSlot
        check(inventory[other], other == 13 and first or second, "retain the other conditional item")
        check(Trink:CurrentRulePlan()[swapSlot], incoming, "Cleanse slot stays stable")
        update(nil)
        check(inventory[13], first, "restore the original first conditional item")
        check(inventory[14], second, "restore the original second conditional item")
    end
    conditional(passiveA, useB, 13)
    conditional(useA, passiveB, 14)
    conditional(useA, useB, 14)
    conditional(passiveA, passiveB, 14)
    conditional(useA, useB, 14, false, true)
    conditional(passiveA, passiveB, 14, false, true)
    conditional(passiveA, useB, 13, false, true)
    conditional(passiveA, useB, 14, true)

    local rule = setup()
    rule.slotMode = "auto"
    inventory[13], inventory[14] = useA, passiveB
    local env = { cleanse = true }
    local function plan() return Trink:PlanRules(env, "", nil, false) end
    inventory[13] = nil
    check(plan()[13], rule, "an empty Slot 1 is free even with a passive in Slot 2")
    inventory[13], inventory[14] = passiveA, nil
    check(plan()[14], rule, "use an empty Slot 2 before replacing a passive")
    inventory[13], inventory[14] = useA, passiveB
    Trink.db.suspend[13] = "manual"
    check(plan()[14], nil, "do not move a paused Auto rule to the other slot")
    Trink.db.suspend[13] = nil
    Trink.db.onUseSlots = { [13] = { id = useA, previous = useB } }
    check(plan()[14], nil, "a temporary pick cannot push a rule into the other slot")
    Trink.db.onUseSlots = {}
    Trink.db.defaults[13], bag[2] = passiveA, passiveA
    check(plan()[13], rule, "replace an outgoing override if the default would remove it anyway")
    Trink.db.defaults[13] = useA
    Trink.db.items[2] = row(passiveA, "forest")
    env.forest = true
    check(plan()[13], rule, "two incoming Auto rules retain priority order")
    inventory[13], inventory[14], bag[2] = passiveA, useB, nil
    Trink.db.items[3] = row(useB, "forest")
    check(plan()[13], rule, "prefer a passive rule")
    Trink.db.items[3].enabled = false
    check(plan()[14], rule, "a disabled Use rule cannot stay eligible")
    Trink.db.items[3] = row(useB, "desert")
    check(plan()[14], rule, "a nonmatching Use rule cannot stay eligible")
    Trink.db.items[3], Trink.db.items[4], bag[2] = row(passiveB, "forest"), row(useB, "forest"), passiveB
    check(plan()[14], rule, "a third backup cannot skip over two eligible rows")
    Trink.db.items[3], Trink.db.items[4], bag[2] = nil, nil, nil
    inventory[13] = useA
    Trink.db.items[2] = nil
    inventory[14] = 7106
    local tooltip, reads = C_TooltipInfo.GetItemByID, 0
    C_TooltipInfo.GetItemByID = function(id)
        reads = reads + 1
        if reads == 1 then return nil end
        if reads == 2 then return { lines = { { leftText = "Item" }, { leftText = "secret" } } } end
        return tooltip(id)
    end
    check(plan()[13], rule, "unknown item data keeps ordinary order")
    check(plan()[13], rule, "hidden item data is not evidence of a passive effect")
    check(plan()[14], rule, "retry uncached item data")
    check(plan()[14], rule, "reuse a known passive result")
    check(reads, 3, "no repeated tooltip scans for known trinkets")
    C_TooltipInfo.GetItemByID = nil
    inventory[14] = 7107
    check(plan()[14], rule, "item spell API alone can identify a loaded passive trinket")
    C_Item.GetItemSpell, C_TooltipInfo.GetItemByID = oldSpell, oldTooltip
end

setup()
Trink.db.items = {}
check(Trink:AddItem(LUFFA), true, "add Luffa")
check(Trink:AddItem(HEART), true, "add Heart")
local saved = Trink:NormalizeItems(Trink.db.items)
check(saved[1].environment, "cleanse", "Luffa suggested rule persists")
check(saved[2].environment, "cleanse", "Heart suggested rule persists")

local luffa = setup()
local preview = Trink:PreviewRulePair(luffa)
check(preview[14], luffa, "hypothetical hover preview")
luffa.enabled = false
Trink:Evaluate()
luffa.enabled, bag = true, {}
Trink:Evaluate()
bag, luffa.environment = { LUFFA }, "water"
Trink:Evaluate()
check(scans, 0, "no aura scan for preview, disabled, missing or Water rules")
luffa.environment = "cleanse"
event("UNIT_AURA", "target")
check(scans, 0, "ignore another unit's debuffs")
swimming = true
update(nil)
check(inventory[14], 901, "swimming alone leaves DPS trinket equipped")
update("Magic", 100)
check(inventory[14], 901, "unrelated dispel in water")
update("Poison", 30)
check(inventory[14], 901, "poison expiring at equip delay")
update("Poison", 70)
check(inventory[14], LUFFA, "swimming with long poison")
cooldowns[LUFFA] = { start = now - 23, duration = 30, enabled = 1 }
update("Poison", 10)
check(inventory[14], LUFFA, "worn item uses actual remaining cooldown")
cooldowns[LUFFA] = nil
update(nil)
check(inventory[14], 901, "clearing poison restores displaced trinket even in water")
swimming, submerged = false, true
auras = { { dispelType = 3, expirationTime = 0 } }
event("UNIT_AURA", "player")
check(inventory[14], LUFFA, "indefinite Disease when submerged")
submerged = false
check(Trink:ReadEnvironment().water, true, "Water grace active")
check(Trink:CurrentRulePlan()[14], nil, "land immediately invalidates Disease despite Water grace")
event("UNIT_AURA", "player")
check(inventory[14], 901, "land restores previous item")
update("Poison", 90)
check(inventory[14], 901, "Luffa cannot cleanse a poison on land")
update("Bleed", 90)
check(inventory[14], LUFFA, "bleed on land")
update(nil)
check(inventory[14], 901, "restore after bleed removal")

setup()
bag[2] = 270226
Trink.db.items[2] = row(270226, "forest", "fixed", 14)
swimming = true
update(nil)
check(inventory[14], 270226, "DPS biome rule stays active while swimming")
update("Disease", 90)
check(inventory[14], LUFFA, "active Cleanse outranks the biome")
update(nil)
check(inventory[14], 270226, "resume the DPS biome rule as soon as clear")
zone = "Tanaris"
event("ZONE_CHANGED")
check(inventory[14], 901, "nested swaps preserve original baseline")

setup()
auras = {
    { expirationTime = now + 10, description = "Bleeding for 2 damage." },
    { dispelName = "Bleed", expirationTime = "secret" },
    { dispelName = "secret", expirationTime = 0 },
    { expirationTime = now + 70, description = "10 Physical damage every 3 seconds." },
}
Trink:Evaluate()
check(tooltipReads, 1, "only inspect untyped debuffs that can outlast equip delay")
check(inventory[14], 901, "unknown physical damage and restricted debuffs are skipped")
auras[4].description = "Bleeding for 10 damage every 3 seconds."
event("UNIT_AURA", "player")
check(inventory[14], LUFFA, "untyped bleed with explicit tooltip")
update(nil)
C_UnitAuras = { GetUnitAuras = function() return auras end }
Enum = { DispelType = { Bleed = 12 } }
auras = { { dispelType = 12, expirationTime = now + 80 } }
event("UNIT_AURA", "player")
check(inventory[14], LUFFA, "numeric Bleed via list API")
C_UnitAuras = { GetAuraDataByIndex = byIndex }

setup()
cooldowns[LUFFA] = { start = now, duration = 90, enabled = true }
update("Bleed", 80)
check(inventory[14], 901, "cooldown outlasts debuff")
check(Trink.cleanseDue, nil, "no wakeup for impossible cleanse")
update("Bleed", 120)
check(inventory[14], 901, "keep DPS item until long cooldown is nearly ready")
advance(55)
check(inventory[14], 901, "wait until last 30 seconds")
advance(3)
check(inventory[14], LUFFA, "single wakeup when equip delay overlaps cooldown")
update(nil)
check(inventory[14], 901, "restore after cooldown scenario")

setup()
cooldowns[LUFFA] = { start = now, duration = 50, enabled = true }
update("Bleed", 100)
update(nil)
advance(30)
check(inventory[14], 901, "cooldown wakeup rechecks whether the debuff is still active")
cooldowns[LUFFA] = { start = now, duration = 0, enabled = false }
update("Bleed", 100)
check(inventory[14], 901, "do not equip an unavailable item")

setup()
combat = true
update("Bleed", 31)
check(scans, 0, "no combat scans")
combat = false
event("PLAYER_REGEN_ENABLED")
check(inventory[14], 901, "recheck duration at end of combat")
combat = true
update("Bleed", 90)
check(inventory[14], 901, "never swap in combat")
combat = false
event("PLAYER_REGEN_ENABLED")
check(inventory[14], LUFFA, "long bleed still active after combat")
event("LOOT_READY")
update(nil)
check(inventory[14], LUFFA, "hold restoration for loot")
event("LOOT_CLOSED")
check(inventory[14], 901, "restore after loot")
dead = true
update("Bleed", 100)
dead, taxi = false, true
update("Bleed", 100)
check(inventory[14], 901, "death and flight block Cleanse")

luffa = setup()
luffa.extraPlaces = { { category = "zone", name = "Elwynn Forest" } }
Trink:Evaluate()
check(inventory[14], 901, "a listed place never bypasses the debuff requirement")
zone = "Tanaris"
update("Bleed", 100)
check(inventory[14], 901, "respect positive location limit")
zone = "Elwynn Forest"
check(Trink:CurrentRulePlan()[14], luffa, "matching location and bleed")
luffa.extraPlaces[1].negative = true
check(Trink:CurrentRulePlan()[14], nil, "respect exclusion")
luffa.extraPlaces = nil
bag[2] = 300
instanceType, instanceName = "pvp", "Warsong Gulch"
local bg = row(300, "instance")
bg.instanceName = instanceName
Trink.db.items[2] = bg
local plan = Trink:CurrentRulePlan()
check(plan[13], bg, "exact battleground takes priority")
check(plan[14], nil, "Cleanse cannot bypass BG loadout")

luffa = setup()
local heart = row(HEART, "cleanse", "fixed", 13)
Trink.db.items[2], bag[2], swimming = heart, HEART, true
auras = { { dispelName = "Poison", expirationTime = now + 60 } }
plan = Trink:CurrentRulePlan()
check(scans, 1, "one aura scan for two cleansers")
check(plan[14], luffa, "first matching cleanser wins")
check(plan[13], nil, "one poison does not displace two trinkets")
swimming = false
plan = Trink:CurrentRulePlan()
check(plan[14], nil, "land poison leaves Luffa in bags")
check(plan[13], heart, "Heart handles land poison")
auras[2] = { dispelName = "Bleed", expirationTime = now + 60 }
plan = Trink:CurrentRulePlan()
check(plan[14], luffa, "Luffa covers bleed")
check(plan[13], heart, "Heart covers different effect")

-- Simulate upgrading while swimming with Luffa already equipped by Water.
setup()
swimming, inventory[14], bag = true, LUFFA, { 901 }
TrinkDB = {
    argentDawnAreasMigrated = true,
    baseline = { [14] = 901 }, managed = { [14] = LUFFA },
    items = {
        { id = "19141", environment = "water", slotMode = "fixed", slot = 14,
          extraPlaces = { { category = "zone", name = "Tanaris", negative = true } } },
        row(HEART, "water"),
    },
}
event("ADDON_LOADED", "Trink")
local upgraded = TrinkDB.items[1]
check(upgraded.environment, "cleanse", "upgrade a saved Luffa Water rule")
check(upgraded.enabled, true, "enabled rule stays enabled")
check(upgraded.slotMode, "fixed", "retain slot mode")
check(upgraded.slot, 14, "retain pinned slot")
check(upgraded.extraPlaces[1].name, "Tanaris", "keep place")
check(upgraded.extraPlaces[1].negative, true, "keep exclusion")
check(TrinkDB.items[2].environment, "water", "leave other trinkets alone")
check(inventory[14], 901, "restore the displaced trinket after upgrade without a debuff")
upgraded.environment = "water"
event("ADDON_LOADED", "Trink")
check(TrinkDB.items[1].environment, "water", "honour a later manual Water choice")
check(inventory[14], LUFFA, "manual Water choice still pre-equips Luffa")

setup()
TrinkDB = { items = {
    { id = LUFFA, environment = "water", slotMode = "auto", enabled = false, autoStoreInBank = false },
    { id = LUFFA, environment = "zone", zoneName = "Tanaris" },
    { id = LUFFA, environment = "off" },
} }
event("ADDON_LOADED", "Trink")
local disabled = TrinkDB.items[1]
check(disabled.environment, "cleanse", "upgrade disabled rows independently per character")
check(disabled.enabled, false, "keep disabled state")
check(disabled.slotMode, "auto", "keep Auto slot")
check(disabled.autoStoreInBank, false, "retain bank preference")
check(TrinkDB.items[2].environment, "zone", "preserve custom Luffa rules")
check(TrinkDB.items[3].environment, "off", "preserve No rule")

setup()
TrinkDB = nil
event("ADDON_LOADED", "Trink")
check(Trink:AddItem(LUFFA), true, "add Luffa to a new character")
check(TrinkDB.items[1].environment, "cleanse", "new Luffa automatically selects Cleanse")
TrinkDB.items[1].environment = "water"
event("ADDON_LOADED", "Trink")
check(TrinkDB.items[1].environment, "water", "fresh characters also keep explicit Water choices")

setup()
TrinkDB = { defaults = { [13] = LUFFA }, items = { row(HEART, "cleanse") } }
event("ADDON_LOADED", "Trink")
check(TrinkDB.defaults[13], LUFFA, "preserve Luffa as a default")
check(Trink:SetDefault(13, HEART), true, "swap a rule with a Luffa default")
check(TrinkDB.items[1].environment, "cleanse", "Luffa entering the list via a swap gets Cleanse")
check(TrinkDB.items[1].enabled, false, "displaced default stays disabled")
