local _, Trink = ...

local CLASP, WATCH = 260308, 2820
local STOP_GRACE, WATCH_BUFF = 1, 10
Trink.MAX_MOVEMENT_DELAY = 10
Trink.MOVEMENT_TRINKETS = { [CLASP] = "Running and swimming", [WATCH] = "Running" }

function Trink:MovementDelay(value)
    return math.max(1, math.min(self.MAX_MOVEMENT_DELAY, math.floor((tonumber(value) or 2) + .5)))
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

-- The player can run inside a transport zone, including the tram platforms.
-- Reject vehicles and abnormal speeds here without excluding the whole area.
function Trink:TravelSpeed()
    if not GetUnitSpeed or Blocked(UnitOnTaxi and UnitOnTaxi("player"))
        or Blocked(UnitInVehicle and UnitInVehicle("player")) then return end
    local current, run, _, swim = GetUnitSpeed("player")
    current, run, swim = Percent(current), Percent(run), Percent(swim)
    if not current or not run or run == 0 then return nil, nil, "unavailable" end
    if current > math.max(run, swim or 0) + 20 then return end
    return current, run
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

local function TargetBlocksTravel()
    if not UnitExists then return false end
    local exists = UnitExists("target")
    if issecretvalue and issecretvalue(exists) then return true end
    if not exists or Public(UnitIsFriend("player", "target")) then return false end
    return not Public(UnitIsDeadOrGhost("target"))
end

-- Pause earned time during a loading screen. A login or reload never resumes a run.
function Trink:ResumeMovement(login, reload)
    local left, state = self.worldExitAt, self.movementState
    self.worldExitAt = nil
    if login == true or reload == true or InCombatLockdown() then
        self.movementState = nil
        return
    end
    if not state then return end
    local now = GetTime()
    local elapsed = left and now - left or 0
    if state.since then state.since = state.since + elapsed end
    if state.runSince then state.runSince = state.runSince + elapsed end
    if state.stop then state.stop = state.stop + elapsed end
    state.resumeRunAt = state.running and now or nil
end

local function Activity(state, stopped)
    if InCombatLockdown() or Trink:IsFeigning() or Blocked(IsMounted and IsMounted())
        or Blocked(UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return end
    local current, run, reason = Trink:TravelSpeed()
    if stopped then state.resumeRunAt = nil end
    if state.resumeRunAt and reason == "unavailable" then return "stopped" end
    if not current then return end
    if stopped or current == 0 then return "stopped", current end
    if IsPlayerMoving then
        local moving = Public(IsPlayerMoving())
        -- A held key can leave the movement flag false after zoning. Only
        -- continue a previously confirmed run at normal ground speed.
        if moving then state.resumeRunAt = nil
        elseif not (moving == false and state.resumeRunAt and current >= run) then
            return "stopped", current
        end
    end
    if Public(IsSwimming and IsSwimming("player")) or Public(IsSubmerged and IsSubmerged("player")) then
        return "swim", current
    end
    -- The walk toggle normally reports about 36% of base running speed.
    if current > 45 then return "run", current end
    return nil, current
end

-- Wake once at the next threshold instead of rounding up to a speed tick.
-- A stop, restart or settings change invalidates the old callback.
local function CheckAt(state, due, now)
    if state.due == due then return end
    state.due = due
    if not due then return end
    C_Timer.After(due - now, function()
        if Trink.movementState ~= state then return end
        -- A simultaneous environment read can notice the transition first.
        if state.due == due then state.due = nil
        elseif not state.changed then return end
        Trink:PollMovement()
    end)
end

function Trink:SampleMovement(stopped, started)
    local state = self.movementState
    if not state or self.worldExitAt then return end
    local activity, speed
    if state.claspDelay or state.watchDelay then activity, speed = Activity(state, stopped) end
    -- Keep track of physical motion even while an enemy pauses the rule.
    local now = GetTime()
    state.running = activity == "run"
    if state.resumeRunAt then
        if state.running then state.resumeRunAt = now
        elseif activity ~= "stopped" or now - state.resumeRunAt >= STOP_GRACE then
            state.resumeRunAt = nil
        end
    end
    -- A selected unit can die or revive without a target-change event.
    -- Treat a living non-friend as a hard stop, even during the stop grace.
    state.targetBlocked = not InCombatLockdown() and TargetBlocksTravel()
    if state.watchMounted and state.mountedBlocked ~= state.targetBlocked then
        state.changed = true
    end
    state.mountedBlocked = state.watchMounted and state.targetBlocked
    if state.targetBlocked then activity = nil end
    -- PLAYER_STARTED_MOVING can arrive one frame before the first nonzero
    -- speed. Credit that event only if a run or swim is confirmed promptly.
    if started then state.startedAt, state.motionEvent = now, now
    elseif stopped then state.motionEvent = nil end
    if stopped or not activity or (state.startedAt and now - state.startedAt > .5) then
        state.startedAt = nil
    end
    local active = state.active
    -- One speed sample can read zero during a continuous run. Wait for the
    -- next sample before throwing away progress, but never equip on a zero.
    if activity == "stopped" and not stopped and not active[CLASP] and not active[WATCH]
        and (state.since or state.runSince) then
        state.gapAt = state.gapAt or now
        if now - state.gapAt < .35 then return speed end
    end
    if state.gapAt then
        if started or now - state.gapAt >= .35 then state.since, state.runSince = nil, nil end
        state.gapAt = nil
    end
    local clasp, watch = false, false
    local due
    if activity == "run" or activity == "swim" then
        if state.stop and now - state.stop >= STOP_GRACE then
            state.since, state.runSince = nil, nil
        end
        state.stop = nil
        local start = state.startedAt or now
        state.startedAt = nil
        state.since = state.claspDelay and (state.since or start) or nil
        state.runSince = state.watchDelay and activity == "run" and (state.runSince or start) or nil
        local claspAt = state.since and state.since + state.claspDelay
        local watchAt = state.runSince and state.runSince + state.watchDelay
        clasp = claspAt ~= nil and now >= claspAt
        watch = watchAt ~= nil and now >= watchAt and StopwatchReady(now)
        if claspAt and now < claspAt then due = claspAt end
        if watchAt and now < watchAt and (not due or watchAt < due) then due = watchAt end
    elseif activity == "stopped" and (active[CLASP] or active[WATCH]) then
        state.stop = state.stop or now
        if now < state.stop + STOP_GRACE then
            if not active[CLASP] then state.since = nil end
            if not active[WATCH] then state.runSince = nil end
            CheckAt(state, state.stop + STOP_GRACE, now)
            return speed
        end
    end
    CheckAt(state, due, now)
    if not activity or activity == "stopped" then
        state.stop, state.since, state.runSince = nil, nil, nil
    end
    if active[CLASP] ~= clasp or active[WATCH] ~= watch then
        active[CLASP], active[WATCH] = clasp, watch
        state.changed = true
    end
    return speed
end

-- Retain one sample for /trink timing, never in saved variables.
function Trink:RecordMovementRequest(id, slot)
    local state = self.movementState
    local timer = state and (id == CLASP and state.since or state.runSince)
    if not timer then return end
    self.movementTiming = {
        id = id, slot = slot, start = math.min(state.motionEvent or timer, timer),
        timer = timer, requested = GetTime(),
    }
end

function Trink:ReadMovement(mounted)
    local claspDelay, watchDelay
    local watchMounted = false
    if self.db and self.db.enabled and not InCombatLockdown() then
        for _, row in ipairs(self.db.items) do
            if row.enabled and row.environment == "movement" then
                if row.id == CLASP and not claspDelay then claspDelay = self:MovementDelay(row.movementDelay) end
                if row.id == WATCH and not watchDelay then watchDelay = self:MovementDelay(row.movementDelay) end
            elseif mounted and row.enabled and row.unequipOnTarget and self:IsRidingRule(row) then
                watchMounted = true
            end
        end
    end
    if not claspDelay and not watchDelay and not watchMounted then self.movementState = nil; return end
    local state = self.movementState or { active = { [CLASP] = false, [WATCH] = false }, mountedBlocked = false }
    self.movementState = state
    state.claspDelay, state.watchDelay = claspDelay, watchDelay
    state.watchMounted = watchMounted
    self:SampleMovement()
    local moving = state.active[CLASP] or state.active[WATCH]
    return moving and state.active or nil, state.mountedBlocked
end

function Trink:PollMovement(stopped, started)
    if self.worldExitAt or InCombatLockdown() then return end
    if started and not self.movementState then self:ReadMovement() end
    if not self.movementState then return end
    local speed = self:SampleMovement(stopped, started)
    if self.movementState.changed then
        self.movementState.changed = nil
        -- A slower queued equipment check must not delay this transition.
        self:Evaluate()
    end
    return speed
end
