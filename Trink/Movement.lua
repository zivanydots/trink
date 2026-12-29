local _, Trink = ...

local CLASP, WATCH = 260308, 2820
local STOP_GRACE, WATCH_BUFF = 1.5, 10
Trink.MOVEMENT_TRINKETS = { [CLASP] = "Running and swimming", [WATCH] = "Running" }

function Trink:MovementDelay(value)
    return math.max(1, math.min(30, math.floor((tonumber(value) or 5) + .5)))
end

local function Public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function Blocked(value)
    return (issecretvalue and issecretvalue(value)) or value == true
end

local function Percent(value)
    value = Public(value)
    if type(value) == "number" and value >= 0 then return math.floor(value / 7 * 100 + .5) end
end

-- Both the badge and the rule ignore speed reported by a vehicle or transport.
function Trink:TravelSpeed()
    if not GetUnitSpeed or Blocked(UnitOnTaxi and UnitOnTaxi("player"))
        or Blocked(UnitInVehicle and UnitInVehicle("player")) then return end
    local zone, subzone = Public(GetZoneText()), Public(GetSubZoneText())
    local instance = GetInstanceInfo and Public(GetInstanceInfo())
    if zone == "Deeprun Tram" or subzone == "Deeprun Tram" or instance == "Deeprun Tram" then return end
    local current, run, _, swim = GetUnitSpeed("player")
    current, run, swim = Percent(current), Percent(run), Percent(swim)
    if not current or not run or run == 0 or current > math.max(run, swim or 0) + 20 then return end
    return current, run, zone, subzone, instance
end

function Trink:IsFeigning()
    return UnitIsFeignDeath and Public(UnitIsFeignDeath("player")) == true
end

local function StopwatchReady(now)
    local slot = Public(GetInventoryItemID("player", 13)) == WATCH and 13
        or Public(GetInventoryItemID("player", 14)) == WATCH and 14
    local start, duration, enabled
    if slot and GetInventoryItemCooldown then
        start, duration, enabled = GetInventoryItemCooldown("player", slot)
    elseif C_Item and C_Item.GetItemCooldown then
        start, duration, enabled = C_Item.GetItemCooldown(WATCH)
    else
        return false
    end
    start, duration, enabled = Public(start), Public(duration), Public(enabled)
    if not start or not duration or enabled == false or enabled == 0 then return false end
    if duration == 0 or start + duration <= now then return true end
    -- Keep it through the initial equip lock and the actual speed boost.
    -- Once the boost ends, return the slot to the normal loadout.
    return slot and (duration <= 30 or now < start + WATCH_BUFF) or false
end

local function Activity(stopped)
    if InCombatLockdown() or Trink:IsFeigning() or Blocked(IsMounted and IsMounted())
        or Blocked(UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
    local current = Trink:TravelSpeed()
    if not current then return end
    if stopped or current == 0 or (IsPlayerMoving and Public(IsPlayerMoving()) ~= true) then
        return "stopped", current
    end
    if Public(IsSwimming and IsSwimming("player")) or Public(IsSubmerged and IsSubmerged("player")) then
        return "swim", current
    end
    -- The walk toggle normally reports about 36% of base running speed.
    if current > 45 then return "run", current end
    return nil, current
end

-- No bag searches or equipment work on the speed ticker. Only a change in
-- which rules qualify needs the regular equipment planner.
function Trink:SampleMovement(stopped)
    local state = self.movementState
    if not state then return end
    local activity, speed = Activity(stopped)
    local now = GetTime()
    local active = state.active
    local clasp, watch = false, false
    if activity == "run" or activity == "swim" then
        local delay = self:MovementDelay(self.db.movementDelay)
        if state.stop and now - state.stop >= STOP_GRACE then
            state.since, state.runSince = nil, nil
        end
        state.stop = nil
        state.since = state.since or now
        state.runSince = activity == "run" and (state.runSince or now) or nil
        clasp = state.clasp and now - state.since >= delay
        watch = state.watch and state.runSince ~= nil and now - state.runSince >= delay and StopwatchReady(now)
    elseif activity == "stopped" and (active[CLASP] or active[WATCH]) then
        state.stop = state.stop or now
        if now - state.stop < STOP_GRACE then
            if not active[WATCH] then state.runSince = nil end
            return speed
        end
    end
    if not activity or activity == "stopped" then
        state.stop, state.since, state.runSince = nil, nil, nil
    end
    if active[CLASP] ~= clasp or active[WATCH] ~= watch then
        active[CLASP], active[WATCH] = clasp, watch
        state.changed = true
    end
    return speed
end

function Trink:ReadMovement()
    local clasp, watch = false, false
    if self.db and self.db.enabled and not InCombatLockdown() then
        for _, row in ipairs(self.db.items) do
            if row.enabled and row.environment == "movement" then
                if row.id == CLASP then clasp = true end
                if row.id == WATCH then watch = true end
            end
        end
    end
    if not clasp and not watch then self.movementState = nil; return end
    local state = self.movementState or { active = { [CLASP] = false, [WATCH] = false } }
    self.movementState = state
    state.clasp, state.watch = clasp, watch
    self:SampleMovement()
    if state.active[CLASP] or state.active[WATCH] then return state.active end
end

function Trink:PollMovement(stopped)
    if not self.movementState then return end
    local speed = self:SampleMovement(stopped)
    if self.movementState.changed then
        self.movementState.changed = nil
        self:Schedule(0)
    end
    return speed
end
