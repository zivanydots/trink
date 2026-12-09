local addonName, Trink = ...

local SUGGESTED = { [19141] = "water", [274648] = "desert", [270226] = "forest",
    [12846] = "argentdawn", [13209] = "argentdawn", [19812] = "argentdawn",
    [11122] = "mounted" }
local VALID_ENVIRONMENTS = { off = true, water = true, mounted = true, instance = true,
    zone = true, argentdawn = true, places = true }
for _, biome in ipairs(Trink.BIOMES) do VALID_ENVIRONMENTS[biome.key] = true end
local SLOTS = { 13, 14 }
local REPORT_SLOTS = { 13, 14, 8, 10 }
local WATER_EXIT_GRACE = 1.2
local EXTRA_CATEGORIES = { raid = "raid", dungeon = "party",
    battleground = "pvp", zone = "none" }

local function InstanceKey(name)
    local key = string.lower(name or ""):gsub("^the%s+", "")
    if key == "sunken temple" then return "temple of atal'hakkar" end
    if key == "temple of ahn'qiraj" or key == "ahn'qiraj temple" then
        return "ahn'qiraj"
    end
    if key == "stormwind stockade" then return "stockade" end
    return key
end

local function ZoneKey(name)
    if type(name) ~= "string" then return "" end
    local key = string.lower(name):gsub("^%s+", ""):gsub("%s+$", "")
    if key == "wpl" then return "western plaguelands" end
    if key == "epl" then return "eastern plaguelands" end
    return key
end

local function InstanceMatches(entry, instance, instanceID)
    return (entry.instanceID and entry.instanceID == instanceID)
        or (entry.instanceName and entry.instanceName ~= ""
            and InstanceKey(entry.instanceName) == InstanceKey(instance))
end

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. message)
end

local function Equipped(slot)
    return GetInventoryItemID("player", slot)
end

local function OnTaxi()
    local flying = UnitOnTaxi and UnitOnTaxi("player")
    if issecretvalue and issecretvalue(flying) then return true end
    return flying == true
end

local function InBags(itemID)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then return false end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if C_Container.GetContainerItemID(bag, slot) == itemID then return true end
        end
    end
    return false
end

local function ItemName(id)
    return C_Item.GetItemNameByID(id) or ("item " .. id)
end

local function ChatItemLink(slot, id, savedLink)
    local link = savedLink
    if type(link) ~= "string" then
        local currentID = GetInventoryItemID("player", slot)
        if not (issecretvalue and issecretvalue(currentID)) and currentID == id then
            link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
            if issecretvalue and issecretvalue(link) then link = nil end
        end
    end
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
    local key = type(link) == "string" and link:match("^(item:[^|]+)")
    return "|cffffffff|H" .. (key or "item:" .. id) .. "|h[" .. ItemName(id) .. "]|h|r"
end

function Trink:FlushSwapReport(serial)
    if serial ~= self.swapReportSerial or not self.swapReport then return end
    if self.db and self.db.showSwapReports == false then self.swapReport = nil; return end
    if self.EvaluateRidingGear then self:EvaluateRidingGear() end
    if self.pending or self.ridingGearPending or self.scheduled then
        C_Timer.After(.2, function() self:FlushSwapReport(serial) end)
        return
    end
    local equipped, restored = {}, {}
    for _, slot in ipairs(REPORT_SLOTS) do
        local change = self.swapReport[slot]
        if change then
            local list = change.action == "restore" and restored or equipped
            list[#list + 1] = ChatItemLink(slot, change.id, change.link)
        end
    end
    self.swapReport = nil
    local parts = {}
    if #equipped > 0 then parts[#parts + 1] = "Equipped " .. table.concat(equipped, ", ") end
    if #restored > 0 then
        parts[#parts + 1] = (#equipped > 0 and "restored " or "Restored ")
            .. table.concat(restored, ", ")
    end
    if #parts > 0 then Print(table.concat(parts, "; ") .. ".") end
end

function Trink:QueueSwapReport(action, slot, id, link)
    if not id or (self.db and self.db.showSwapReports == false) then return end
    self.swapReport = self.swapReport or {}
    self.swapReport[slot] = { action = action, id = id, link = link }
    self.swapReportSerial = (self.swapReportSerial or 0) + 1
    local serial = self.swapReportSerial
    C_Timer.After(.2, function() self:FlushSwapReport(serial) end)
end

function Trink:PendingSwapComplete()
    local pending = self.pending
    if not pending then return false end
    if pending.move then
        return Equipped(pending.to) == pending.item and not Equipped(pending.from)
    end
    if pending.swap then
        return Equipped(13) == pending.items[13] and Equipped(14) == pending.items[14]
    end
    return Equipped(pending.slot) == pending.item
end

function Trink:ItemAvailable(id)
    return type(id) == "number" and
        (Equipped(13) == id or Equipped(14) == id or InBags(id)) or false
end

function Trink:IsTrinket(id)
    id = tonumber(id)
    if not id or id <= 0 or id > 2147483647 or id ~= math.floor(id) then return false end
    local _, _, _, equipLocation = C_Item.GetItemInfoInstant(id)
    return equipLocation == "INVTYPE_TRINKET"
end

function Trink:NormalizeItems(items, migrateCommission)
    local result = {}
    for _, entry in ipairs(type(items) == "table" and items or {}) do
        local id = type(entry) == "table" and tonumber(entry.id)
        if id and id > 0 and id <= 2147483647 and id == math.floor(id) and #result < 30 then
            local environment = entry.environment
            -- Convert the old suggested WPL row once. Later user-selected
            -- WPL-only Zone rows must remain possible after this migration.
            if migrateCommission and id == 12846 and environment == "zone"
                and ZoneKey(entry.zoneName) == "western plaguelands" then
                environment = "argentdawn"
            end
            local extraPlaces = {}
            for _, place in ipairs(type(entry.extraPlaces) == "table" and entry.extraPlaces or {}) do
                if #extraPlaces >= 12 then break end
                if type(place) == "table" and EXTRA_CATEGORIES[place.category]
                    and type(place.name) == "string" and place.name ~= "" then
                    extraPlaces[#extraPlaces + 1] = {
                        category = place.category, name = place.name:sub(1, 80),
                        instanceID = type(place.instanceID) == "number" and place.instanceID or nil,
                        negative = place.negative == true,
                    }
                end
            end
            result[#result + 1] = {
                id = id,
                slot = entry.slot == 13 and 13 or 14,
                -- Rows saved before Auto existed retain their chosen slot.
                slotMode = entry.slotMode == "auto" and "auto" or "fixed",
                environment = VALID_ENVIRONMENTS[environment] and environment or "off",
                enabled = entry.enabled ~= false,
                mountedOnly = entry.mountedOnly == true or
                    (entry.mountedOnly == nil and id == 274648 and entry.environment == "desert"),
                instanceName = type(entry.instanceName) == "string" and entry.instanceName:sub(1, 80) or nil,
                instanceID = type(entry.instanceID) == "number" and entry.instanceID or nil,
                instanceCategory = EXTRA_CATEGORIES[entry.instanceCategory]
                    and entry.instanceCategory or nil,
                zoneName = type(entry.zoneName) == "string" and entry.zoneName:sub(1, 80) or nil,
                extraPlaces = extraPlaces,
            }
        end
    end
    return result
end

function Trink:RuleGroupKey(entry)
    if not entry or entry.environment == "off" or not VALID_ENVIRONMENTS[entry.environment] then return nil end
    local area = entry.environment
    if area == "places" then
        local keys = {}
        for _, place in ipairs(entry.extraPlaces or {}) do
            if not place.negative then
                keys[#keys + 1] = place.category .. ":" .. string.lower(place.name)
            end
        end
        if #keys == 0 then
            local hasExclusion = false
            for _, place in ipairs(entry.extraPlaces or {}) do
                if place.negative then hasExclusion = true; break end
            end
            if not hasExclusion then return nil end
            keys[1] = "all"
        end
        table.sort(keys)
        area = area .. ":" .. table.concat(keys, ",")
    elseif area == "instance" then
        local name = InstanceKey(entry.instanceName)
        if name ~= "" then area = area .. ":" .. name
        elseif entry.instanceID then area = area .. ":#" .. entry.instanceID
        else return nil end
    elseif area == "zone" then
        local name = ZoneKey(entry.zoneName)
        if name == "" then return nil end
        area = area .. ":" .. name
    end
    local exclusions = {}
    for _, place in ipairs(entry.extraPlaces or {}) do
        if place.negative then
            exclusions[#exclusions + 1] = place.category .. ":" .. string.lower(place.name)
        end
    end
    if #exclusions > 0 then
        table.sort(exclusions)
        area = area .. ":except:" .. table.concat(exclusions, ",")
    end
    local mounted = entry.environment == "mounted" or entry.mountedOnly
    return area .. (mounted and ":mounted" or ":any")
end

function Trink:BalanceRuleSlots(preserveEntry)
    local groups = {}
    for _, entry in ipairs(self.db.items) do
        local key = self:RuleGroupKey(entry)
        if key and entry.enabled and entry.slotMode ~= "auto" then
            local pair = groups[key] or {}
            groups[key] = pair
            if #pair < 2 then pair[#pair + 1] = entry end
        end
    end
    local edges = {}
    local function link(left, right)
        edges[left] = edges[left] or {}
        edges[right] = edges[right] or {}
        edges[left][#edges[left] + 1] = right
        edges[right][#edges[right] + 1] = left
    end
    for _, pair in pairs(groups) do
        if #pair == 2 then link(pair[1], pair[2]) end
    end
    -- Mounted-only rules overlap every area rule with Mount ticked. For each
    -- area, pair the first two applicable mounted rows in table order. Areas
    -- themselves remain independent (for example, Desert and Forest).
    for key in pairs(groups) do
        if key ~= "mounted:mounted" and key:sub(-8) == ":mounted" then
            local pair = {}
            for _, entry in ipairs(self.db.items) do
                if entry.enabled and entry.slotMode ~= "auto" and (entry.environment == "mounted"
                    or self:RuleGroupKey(entry) == key) then
                    pair[#pair + 1] = entry
                    if #pair == 2 then break end
                end
            end
            if #pair == 2 then link(pair[1], pair[2]) end
        end
    end

    -- Keep the slot the user clicked while satisfying any overlapping pairs.
    -- Following rows in a condition remain ordered backups.
    local visited = {}
    for _, first in ipairs(self.db.items) do
        if edges[first] and not visited[first] then
            local component, queue = {}, { first }
            visited[first] = true
            local head = 1
            while queue[head] do
                local entry = queue[head]
                head = head + 1
                component[#component + 1] = entry
                for _, neighbor in ipairs(edges[entry]) do
                    if not visited[neighbor] then
                        visited[neighbor] = true
                        queue[#queue + 1] = neighbor
                    end
                end
            end
            local anchor = first
            for _, entry in ipairs(component) do
                if entry == preserveEntry then anchor = entry; break end
            end
            local slots, pending = { [anchor] = anchor.slot }, { anchor }
            head = 1
            while pending[head] do
                local entry = pending[head]
                head = head + 1
                local opposite = slots[entry] == 13 and 14 or 13
                for _, neighbor in ipairs(edges[entry]) do
                    if not slots[neighbor] then
                        slots[neighbor] = opposite
                        pending[#pending + 1] = neighbor
                    end
                end
            end
            for _, entry in ipairs(component) do entry.slot = slots[entry] end
        end
    end
end

function Trink:SetRuleSlot(index, slot)
    if InCombatLockdown() or (slot ~= "auto" and slot ~= 13 and slot ~= 14) then return false end
    local entry = self.db.items[index]
    if not entry then return false end
    if slot == "auto" then
        entry.slotMode = "auto"
        self:BalanceRuleSlots()
    else
        entry.slotMode = "fixed"
        entry.slot = slot
        self:BalanceRuleSlots(entry)
    end
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true
end

function Trink:AddItem(id)
    if InCombatLockdown() then return false, "Edit the list outside combat." end
    if not self:IsTrinket(id) then return false, "Drop a trinket from your bags." end
    if #self.db.items >= 30 then return false, "The list is full (30 rules)." end
    self.db.items[#self.db.items + 1] = {
        id = tonumber(id), slot = 14, slotMode = "auto",
        environment = SUGGESTED[tonumber(id)] or "off", enabled = true,
        mountedOnly = tonumber(id) == 274648,
    }
    self:BalanceRuleSlots()
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true
end

function Trink:MoveRule(from, to)
    if InCombatLockdown() then return false end
    local items = self.db.items
    if type(from) ~= "number" or type(to) ~= "number"
        or from < 1 or from > #items or to < 1 or to > #items
        or from ~= math.floor(from) or to ~= math.floor(to) then return false end
    if from ~= to then
        table.insert(items, to, table.remove(items, from))
        self:BalanceRuleSlots()
        if self.RefreshPanel then self:RefreshPanel() end
        self:Schedule(0)
    end
    return true
end

function Trink:SetDefault(slot, id)
    if InCombatLockdown() then return false, "Edit defaults outside combat." end
    if slot ~= 13 and slot ~= 14 then return false, "Choose trinket slot 1 or 2." end
    if id ~= nil and not self:IsTrinket(id) then return false, "Drop a trinket here." end
    self.db.defaults[slot] = id and tonumber(id) or nil
    if self.RefreshPanel then self:RefreshPanel() end
    self:Schedule(0)
    return true
end

function Trink:HoldWaterExit(water)
    if water then
        self.waterHeld = true
        self.waterExitUntil, self.waterExitToken = nil, nil
    elseif self.waterHeld then
        if not self.waterExitUntil then
            self.waterExitUntil = GetTime() + WATER_EXIT_GRACE
            local token = {}
            self.waterExitToken = token
            C_Timer.After(WATER_EXIT_GRACE, function()
                if self.waterExitToken ~= token then return end
                local environment = self:ReadEnvironment()
                if not environment.rawWater then self:Schedule(0) end
            end)
        elseif GetTime() >= self.waterExitUntil then
            self.waterHeld = false
            self.waterExitUntil, self.waterExitToken = nil, nil
        end
    end
    return self.waterHeld == true
end

function Trink:ReadEnvironment()
    local zone = GetZoneText() or ""
    local subzone = GetSubZoneText() or ""
    local instance, instanceID, instanceType = "", nil, "none"
    if GetInstanceInfo then
        local name, kind, _, _, _, _, _, id = GetInstanceInfo()
        if kind and kind ~= "none" then instance, instanceID, instanceType = name or "", id, kind end
    end
    local swimming = IsSwimming and IsSwimming("player")
    local submerged = IsSubmerged and IsSubmerged("player")
    local mounted = IsMounted and IsMounted()
    if issecretvalue then
        if issecretvalue(swimming) then swimming = nil end
        if issecretvalue(submerged) then submerged = nil end
        if issecretvalue(mounted) then mounted = nil end
    end
    local environment = self:Environment(zone, subzone, instance, swimming, submerged)
    environment.rawWater = environment.water
    -- Hold equipment rules briefly after leaving water; Luffa's cleanse
    -- metadata still reads the actual swimming state in Cleanse.lua.
    environment.water = self:HoldWaterExit(environment.rawWater)
    environment.mounted = mounted == true
    environment.zoneName, environment.instanceType = zone, instanceType
    local area = ZoneKey(zone)
    local dungeon = InstanceKey(instance)
    environment.argentdawn = (instanceType == "none"
        and (area == "western plaguelands" or area == "eastern plaguelands"))
        or (instanceType == "party" and (dungeon == "scholomance" or dungeon == "stratholme"))
    local battlegroundProfile = self.db and self.db.enabled and instanceType == "pvp"
        and self:HasBattlegroundRule(environment, instance, instanceID)
    local key
    if battlegroundProfile then
        -- Mount, water and subzone changes do not end a manual pause inside
        -- an exact battleground loadout. Leaving the BG changes this key.
        key = "battleground\031" .. tostring(instanceID or "") .. "\031" .. InstanceKey(instance)
    else
        key = zone .. "\031" .. subzone .. "\031" .. instance .. "\031"
            .. tostring(instanceID or "") .. "\031" .. (environment.water and "water" or "dry")
            .. "\031" .. (environment.mounted and "mounted" or "unmounted")
    end
    return environment, key, zone, subzone, instance, instanceID, instanceType, battlegroundProfile
end

function Trink:HasBattlegroundRule(environment, instance, instanceID)
    for _, entry in ipairs(self.db.items) do
        if entry.enabled and self:ItemAvailable(entry.id)
            and (not entry.mountedOnly or environment.mounted) then
            local excluded = false
            for _, place in ipairs(entry.extraPlaces or {}) do
                if place.negative and EXTRA_CATEGORIES[place.category] == environment.instanceType then
                    excluded = place.category == "zone"
                        and ZoneKey(place.name) == ZoneKey(environment.zoneName)
                        or place.category ~= "zone"
                        and InstanceMatches({ instanceName = place.name,
                            instanceID = place.instanceID }, instance, instanceID)
                    if excluded then break end
                end
            end
            if not excluded then
            if entry.environment == "instance" and InstanceMatches(entry, instance, instanceID) then
                return true
            end
            if entry.environment ~= "off" then
                for _, place in ipairs(entry.extraPlaces or {}) do
                    if place.category == "battleground" and not place.negative
                        and InstanceMatches({ instanceName = place.name,
                            instanceID = place.instanceID }, instance, instanceID) then return true end
                end
            end
            end
        end
    end
    return false
end

local function MatchingPriority(entry, environment, instance, instanceID)
    if entry.mountedOnly and not environment.mounted then return nil end
    for _, place in ipairs(entry.extraPlaces or {}) do
        if place.negative and EXTRA_CATEGORIES[place.category] == environment.instanceType then
            local excluded = place.category == "zone"
                and ZoneKey(place.name) == ZoneKey(environment.zoneName)
                or place.category ~= "zone"
                and InstanceMatches({ instanceName = place.name,
                    instanceID = place.instanceID }, instance, instanceID)
            if excluded then return nil end
        end
    end
    local matches = environment[entry.environment]
    if entry.environment == "instance" then
        matches = InstanceMatches(entry, instance, instanceID)
    elseif entry.environment == "zone" then
        local wanted = ZoneKey(entry.zoneName)
        matches = environment.instanceType == "none" and wanted ~= ""
            and wanted == ZoneKey(environment.zoneName)
    end
    local priority
    if matches == true then
        if entry.environment == "instance" then priority = 1
        elseif entry.environment == "zone" or entry.environment == "argentdawn" then priority = 2
        elseif entry.environment == "water" or entry.environment == "mounted"
            or entry.mountedOnly then priority = 3
        else priority = 4 end
    end
    if entry.environment == "places" then
        local hasPositive, hasExclusion = false, false
        for _, place in ipairs(entry.extraPlaces or {}) do
            if place.negative then hasExclusion = true else hasPositive = true end
        end
        if hasExclusion and not hasPositive then priority = 4 end
    end
    if entry.environment ~= "off" and entry.environment ~= "mounted" then
        for _, place in ipairs(entry.extraPlaces or {}) do
            if not place.negative and EXTRA_CATEGORIES[place.category] == environment.instanceType then
                local found
                if place.category == "zone" then
                    found = ZoneKey(place.name) == ZoneKey(environment.zoneName)
                else
                    found = InstanceMatches({ instanceName = place.name,
                        instanceID = place.instanceID }, instance, instanceID)
                end
                if found then
                    local candidate = place.category == "zone" and 2 or 1
                    if not priority or candidate < priority then priority = candidate end
                end
            end
        end
    end
    return priority
end

function Trink:PlanRules(environment, instance, instanceID, exactOnly, allowed)
    local plan, selected, selectedIDs, fixedSlots = {}, {}, {}, {}

    -- Rank by condition specificity, then by the visible row order. A missing
    -- row or another copy of an already selected item cannot consume a slot.
    for pass = 1, exactOnly and 1 or 4 do
        for _, entry in ipairs(self.db.items) do
            local fixed = entry.slotMode ~= "auto"
            local wanted = fixed and entry.slot or nil
            if entry.enabled and (not allowed or allowed(entry))
                and self:ItemAvailable(entry.id) and not selectedIDs[entry.id]
                and MatchingPriority(entry, environment, instance, instanceID) == pass
                and (not fixed or not fixedSlots[wanted]) then
                selected[#selected + 1] = entry
                selectedIDs[entry.id] = true
                if fixed then fixedSlots[wanted] = true end
                if #selected == 2 then break end
            end
        end
        if #selected == 2 then break end
    end

    -- Pinned rows claim their slots. Auto rows stay in their current slot
    -- whenever that does not displace a pinned row; the remainder use order.
    for _, entry in ipairs(selected) do
        if entry.slotMode ~= "auto" then plan[entry.slot] = entry end
    end
    local remaining = {}
    for _, entry in ipairs(selected) do
        if entry.slotMode == "auto" then
            if not plan[13] and Equipped(13) == entry.id then
                plan[13] = entry
            elseif not plan[14] and Equipped(14) == entry.id then
                plan[14] = entry
            else
                remaining[#remaining + 1] = entry
            end
        end
    end
    for _, entry in ipairs(remaining) do
        for _, slot in ipairs(SLOTS) do
            if not plan[slot] then
                plan[slot] = entry
                break
            end
        end
    end
    return plan
end

function Trink:CurrentRulePlan()
    if not self.db or not self.db.enabled then return {} end
    local environment, _, _, _, instance, instanceID, _, battlegroundProfile = self:ReadEnvironment()
    return self:PlanRules(environment, instance, instanceID, battlegroundProfile)
end

function Trink:PreviewRulePair(hovered)
    local plan, items = {}, {}
    if not self.db then return plan, items end
    local key = self:RuleGroupKey(hovered)
    if key then
        local environment = { instanceType = "none", zoneName = "", mounted = false }
        local instance, instanceID = "", nil
        environment[hovered.environment] = true
        if hovered.environment == "places" and hovered.extraPlaces and hovered.extraPlaces[1] then
            local place
            for _, candidate in ipairs(hovered.extraPlaces) do
                if not candidate.negative then place = candidate; break end
            end
            if place then
            if place.category == "zone" then
                environment.zoneName = place.name
            else
                instance, instanceID = place.name, place.instanceID
            end
            environment.instanceType = EXTRA_CATEGORIES[place.category]
            end
        end
        if hovered.environment == "instance" then
            instance, instanceID = hovered.instanceName or "", hovered.instanceID
            environment.instanceType = "party"
        elseif hovered.environment == "zone" then
            environment.zoneName = hovered.zoneName or ""
        end
        if hovered.environment == "mounted" or hovered.mountedOnly then
            environment.mounted = true
        end
        local function allowed(entry)
            if self:RuleGroupKey(entry) == key then return true end
            -- A generic Mounted rule can accompany a place-specific mounted
            -- row. A generic Mounted hover has no particular place to imply.
            return hovered.mountedOnly and hovered.environment ~= "instance"
                and entry.environment == "mounted"
        end
        plan = self:PlanRules(environment, instance, instanceID,
            hovered.environment == "instance", allowed)
    end
    for _, slot in ipairs(SLOTS) do
        local id = plan[slot] and plan[slot].id
            or (self:ItemAvailable(self.db.defaults[slot]) and self.db.defaults[slot])
            or Equipped(slot)
        local other = slot == 13 and 14 or 13
        if id and plan[other] and plan[other].id == id then id = nil end
        items[slot] = id
    end
    if items[13] and items[13] == items[14] then
        if plan[14] then items[13] = nil
        elseif plan[13] or Equipped(13) == items[13] then items[14] = nil
        else items[13] = nil end
    end
    return plan, items
end

function Trink:RuleGroupPrimary()
    local simulated, primary = {}, {}
    if not self.db then return primary end
    for _, entry in ipairs(self.db.items) do
        local key = self:RuleGroupKey(entry)
        if key and entry.enabled and not simulated[key] then
            simulated[key] = true
            -- Use the same planner as the hover preview. A mounted row can
            -- consume one of the two slots beside a place-specific rule, so
            -- counting each group independently would mislabel its backup.
            local plan = self:PreviewRulePair(entry)
            for _, slot in ipairs(SLOTS) do
                if plan[slot] then primary[plan[slot]] = true end
            end
        end
    end
    return primary
end

function Trink:Choose(slot, environment, instance, instanceID, exactOnly)
    return self:PlanRules(environment, instance, instanceID, exactOnly)[slot]
end

local function SupportedSignature(db)
    if type(db) ~= "table" or db.enabled == false then return "" end
    local parts, seen = {}, {}
    local function add(itemID)
        if type(itemID) ~= "number" or seen[itemID] then return end
        seen[itemID] = true
        local metadata = TrinkCleanse and TrinkCleanse.Get and TrinkCleanse.Get(itemID)
        if not metadata then return end
        local effects = {}
        for _, name in ipairs({ "Bleed", "Poison", "Disease", "Curse", "Magic" }) do
            if metadata.cleanse and metadata.cleanse[name] then effects[#effects + 1] = name end
        end
        parts[#parts + 1] = itemID .. ":" .. table.concat(effects, ",")
            .. (metadata.control and ":control" or "")
    end
    for _, entry in ipairs(db.items or {}) do
        if entry.enabled then add(entry.id) end
    end
    for _, slot in ipairs(SLOTS) do add(db.defaults and db.defaults[slot]) end
    table.sort(parts)
    return table.concat(parts, ";")
end

function Trink:Schedule(delay)
    if not InCombatLockdown() then
        local signature = SupportedSignature(self.db)
        if signature ~= self.lastSupportedSignature then
            local previous = self.lastSupportedSignature
            self.lastSupportedSignature = signature
            if (signature ~= "" or (previous and previous ~= ""))
                and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink supported items")
            end
        end
    end
    if OnTaxi() then self.lastTaxi = true; return end
    if self.scheduled then return end
    self.scheduled = true
    C_Timer.After(delay or 0.2, function()
        self.scheduled = nil
        self:Evaluate()
    end)
end

function Trink:VerifySwap()
    local pending = self.pending
    if not pending then return end
    self.pending = nil
    if pending.move then
        if Equipped(pending.to) == pending.item and not Equipped(pending.from) then
            self.db.baseline[pending.from], self.db.managed[pending.from] = nil, nil
            if pending.rule then
                if not self.db.managed[pending.to] then self.db.baseline[pending.to] = nil end
                self.db.managed[pending.to] = pending.item
                self:QueueSwapReport("equip", pending.to, pending.item)
            elseif pending.item == self.db.defaults[pending.to] then
                self.db.baseline[pending.to], self.db.managed[pending.to] = pending.item, pending.item
                self:QueueSwapReport("restore", pending.to, pending.item)
            end
            if not InCombatLockdown() and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink equipment changed")
            end
            self:Schedule()
        else
            Print("Slot move did not complete; retrying shortly.")
            self.retryAt = GetTime() + 4
            self:Schedule(4)
        end
        return
    end
    if pending.swap then
        if Equipped(13) == pending.items[13] and Equipped(14) == pending.items[14] then
            for _, slot in ipairs(SLOTS) do
                local rule = pending.rules[slot]
                local item = pending.items[slot]
                if rule then
                    if not self.db.managed[slot] then self.db.baseline[slot] = pending.before[slot] end
                    self.db.managed[slot] = item
                    self:QueueSwapReport("equip", slot, item)
                elseif item == self.db.defaults[slot] then
                    self.db.baseline[slot], self.db.managed[slot] = item, item
                    self:QueueSwapReport("restore", slot, item)
                else
                    self.db.baseline[slot], self.db.managed[slot] = nil, nil
                    self:QueueSwapReport("restore", slot, item)
                end
            end
            if not InCombatLockdown() and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
                and type(BuffRag.RequestRefresh) == "function" then
                BuffRag:RequestRefresh("Trink equipment changed")
            end
            self:Schedule()
        else
            Print("Slot swap did not complete; retrying shortly.")
            self.retryAt = GetTime() + 4
            self:Schedule(4)
        end
        return
    end
    if Equipped(pending.slot) == pending.item then
        if pending.rule then
            if not self.db.managed[pending.slot] then self.db.baseline[pending.slot] = pending.base end
            self.db.managed[pending.slot] = pending.item
            self:QueueSwapReport("equip", pending.slot, pending.item)
        else
            local normal = self.db.defaults[pending.slot]
            self.db.baseline[pending.slot] = normal
            self.db.managed[pending.slot] = normal
            self:QueueSwapReport("restore", pending.slot, pending.item)
        end
        if not InCombatLockdown() and BuffRag and BuffRag.db
            and BuffRag.db.enabled ~= false and type(BuffRag.RequestRefresh) == "function"
            and TrinkCleanse and TrinkCleanse.Get
            and (TrinkCleanse.Get(pending.item) or TrinkCleanse.Get(pending.base)) then
            BuffRag:RequestRefresh("Trink supported item equipment")
        end
        self:Schedule()
    else
        Print("Swap did not complete; retrying shortly.")
        self.retryAt = GetTime() + 4
        self:Schedule(4)
    end
end

local function VerifySwapLater(pending)
    C_Timer.After(.8, function()
        if Trink.pending == pending then Trink:VerifySwap() end
    end)
end

function Trink:TryMoveBetweenSlots(from, to, rule)
    if self.pending or InCombatLockdown() or OnTaxi() then return false end
    if not PickupInventoryItem then
        if not self.warnedNoSlotMove then
            self.warnedNoSlotMove = true
            Print("This client cannot move an equipped trinket between slots automatically.")
        end
        return false
    end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return false
    end
    local item = Equipped(from)
    if not item or Equipped(to) then return false end
    self.pending = { move = true, from = from, to = to, item = item, rule = rule }
    PickupInventoryItem(from)
    PickupInventoryItem(to)
    if GetCursorInfo and GetCursorInfo() then PickupInventoryItem(from) end
    VerifySwapLater(self.pending)
    return true
end

function Trink:TrySwapSlots(rules, desired)
    if self.pending or InCombatLockdown() or OnTaxi() then return false end
    if not PickupInventoryItem then
        if not self.warnedNoSlotMove then
            self.warnedNoSlotMove = true
            Print("This client cannot move equipped trinkets between slots automatically.")
        end
        return false
    end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return false end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return false
    end
    local before = { [13] = Equipped(13), [14] = Equipped(14) }
    if not before[13] or not before[14] then return false end
    -- One or both desired items must be in the opposite slot. Never replace
    -- an unrelated desired trinket merely because its source is unavailable.
    if not (desired[13] == before[14] or desired[14] == before[13])
        or (desired[13] and desired[13] ~= before[14])
        or (desired[14] and desired[14] ~= before[13]) then
        return false
    end
    self.pending = {
        swap = true,
        items = { [13] = before[14], [14] = before[13] },
        before = before,
        rules = rules,
    }
    PickupInventoryItem(13)
    PickupInventoryItem(14)
    if GetCursorInfo and GetCursorInfo() then PickupInventoryItem(13) end
    if GetCursorInfo and GetCursorInfo() then
        if PutItemInBackpack then PutItemInBackpack() end
        if GetCursorInfo() then Print("A trinket is still on the cursor; put it back before Trink retries.") end
    end
    VerifySwapLater(self.pending)
    return true
end

function Trink:TryEquip(slot, itemID, rule)
    if self.pending or not InBags(itemID) or InCombatLockdown() or OnTaxi() then return end
    if GetCursorInfo and GetCursorInfo() then self:Schedule(1); return end
    if (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        self:Schedule(1)
        return
    end
    self.pending = { slot = slot, item = itemID, rule = rule, base = Equipped(slot) }
    C_Item.EquipItemByName(itemID, slot)
    VerifySwapLater(self.pending)
end

function Trink:Evaluate()
    if not self.db or self.pending or InCombatLockdown() then return end
    local taxi = OnTaxi()
    self.lastTaxi = taxi
    if taxi then return end
    if self.retryAt and GetTime() < self.retryAt then return end
    local environment, key, _, _, instance, instanceID, _, battlegroundProfile = self:ReadEnvironment()
    self.lastWater, self.lastMounted = environment.rawWater, environment.mounted
    local blocked = {}
    for _, slot in ipairs(SLOTS) do
        local current = Equipped(slot)
        if self.db.suspend[slot] and self.db.suspend[slot] ~= key then self.db.suspend[slot] = nil end
        if self.db.managed[slot] and current ~= self.db.managed[slot] then
            -- A manual change wins until the environment changes.
            self.db.baseline[slot], self.db.managed[slot], self.db.suspend[slot] = nil, nil, key
            Print("Manual change in slot " .. (slot - 12) .. "; paused here until the environment changes.")
        end
        blocked[slot] = self.db.suspend[slot] == key
    end

    local rules = self.db.enabled
        and self:PlanRules(environment, instance, instanceID, battlegroundProfile) or {}
    local desired = {}
    for _, slot in ipairs(SLOTS) do
        if not blocked[slot] then
            if rules[slot] then
                desired[slot] = rules[slot].id
            elseif self.db.managed[slot] then
                desired[slot] = self.db.defaults[slot] or self.db.baseline[slot]
            elseif self.db.enabled then
                desired[slot] = self.db.defaults[slot]
            end
            if desired[slot] and not self:ItemAvailable(desired[slot]) then desired[slot] = nil end
        end
    end
    -- A single physical item cannot satisfy both an override and a default.
    if desired[13] and desired[13] == desired[14] then
        if rules[13] or (not rules[14] and Equipped(13) == desired[13]) then
            desired[14] = nil
        else
            desired[13] = nil
        end
    end

    for _, slot in ipairs(SLOTS) do
        if not blocked[slot] then
            local current = Equipped(slot)
            local item = desired[slot]
            local rule = rules[slot]
            local other = slot == 13 and 14 or 13
            if item == current then
                if not rule and self.db.defaults[slot] and self.db.enabled then
                    self.db.baseline[slot], self.db.managed[slot] = current, current
                elseif not rule and self.db.managed[slot] and not self.db.defaults[slot] then
                    self.db.baseline[slot], self.db.managed[slot] = nil, nil
                end
            elseif item and (current or self.db.defaults[slot] or rule) then
                if Equipped(other) == item then
                    -- Free the item from its old slot first when the planned
                    -- replacement is in a bag. Otherwise swap the two slots.
                    if not blocked[other] and desired[other]
                        and desired[other] ~= Equipped(other) and InBags(desired[other]) then
                        self:TryEquip(other, desired[other], rules[other] and rules[other].environment or nil)
                        return
                    end
                    if not blocked[other] and not desired[other] and not current
                        and self:TryMoveBetweenSlots(other, slot, rule) then return end
                    if not blocked[other] and (desired[other] == current or not desired[other])
                        and self:TrySwapSlots(rules, desired) then return end
                elseif InBags(item) then
                    self:TryEquip(slot, item, rule and rule.environment or nil)
                    return -- one equipment change at a time
                end
            end
        end
    end
end

function Trink:Status()
    local env, _, zone, subzone, instance, instanceID = self:ReadEnvironment()
    local matches = {}
    for _, biome in ipairs(self.BIOMES) do
        if env[biome.key] then matches[#matches + 1] = biome.label end
    end
    if env.water then matches[#matches + 1] = "Water" end
    if env.mounted then matches[#matches + 1] = "Mounted" end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    Print("Area: " .. (zone ~= "" and zone or "unknown") ..
        (subzone ~= "" and " / " .. subzone or "") .. " (map " .. tostring(mapID or "?") .. ").")
    if instance ~= "" then Print("Instance: " .. instance .. " (" .. tostring(instanceID or "?") .. ").") end
    Print("Matches: " .. (#matches > 0 and table.concat(matches, ", ") or "none") ..
        "; auto " .. (self.db.enabled and "on" or "off") .. ".")
    if OnTaxi() then Print("Automatic swaps paused until the flight path ends.") end
    for _, slot in ipairs(SLOTS) do
        Print("Slot " .. (slot - 12) .. ": " .. tostring(Equipped(slot) or "empty") ..
            "; default " .. tostring(self.db.defaults[slot] or "unset") ..
            "; managed " .. tostring(self.db.managed[slot] or "no") .. ".")
    end
end

SLASH_TRINK1 = "/trink"
SlashCmdList.TRINK = function(input)
    if not Trink.db then return end
    local command = string.match(string.lower(input or ""), "^(%S*)")
    if command == "" then
        Trink:TogglePanel()
    elseif command == "status" or command == "where" then
        Trink:Status()
    elseif command == "on" or command == "off" then
        Trink.db.enabled = command == "on"
        if command == "on" then
            for slot in pairs(Trink.db.suspend) do Trink.db.suspend[slot] = nil end
        end
        Trink:Schedule(0)
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Print("Automatic swaps " .. (Trink.db.enabled and "enabled" or "disabled") .. ".")
    elseif command == "forget" then
        if Trink.pending then
            Print("Wait for the current swap to finish, then use /trink forget.")
        else
            local _, key = Trink:ReadEnvironment()
            for _, slot in ipairs(SLOTS) do
                Trink.db.baseline[slot], Trink.db.managed[slot], Trink.db.suspend[slot] = nil, nil, key
            end
            Print("Left current trinkets in place; auto paused here until the environment changes.")
        end
    else
        Print("Commands: /trink (list), /trink status, /trink on, /trink off, /trink forget")
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        TrinkDB = type(TrinkDB) == "table" and TrinkDB or {}
        if TrinkDB.enabled == nil then TrinkDB.enabled = true end
        TrinkDB.items = Trink:NormalizeItems(TrinkDB.items,
            TrinkDB.argentDawnAreasMigrated ~= true)
        TrinkDB.argentDawnAreasMigrated = true
        TrinkDB.defaults = type(TrinkDB.defaults) == "table" and TrinkDB.defaults or {}
        TrinkDB.baseline = type(TrinkDB.baseline) == "table" and TrinkDB.baseline or {}
        TrinkDB.managed = type(TrinkDB.managed) == "table" and TrinkDB.managed or {}
        TrinkDB.suspend = type(TrinkDB.suspend) == "table" and TrinkDB.suspend or {}
        Trink.db = TrinkDB
        Trink:BalanceRuleSlots()
        frame:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED",
            "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
            "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED",
            "UNIT_AURA" }) do
            frame:RegisterEvent(name)
        end
        C_Timer.NewTicker(.25, function()
            if Trink.UpdateBarSpeed then Trink:UpdateBarSpeed() end
        end)
        C_Timer.NewTicker(1, function()
            if Trink.db and not InCombatLockdown() then
                local buffRagState
                if not BuffRag then buffRagState = "missing"
                elseif type(BuffRag.TrinkLuffaSlot) ~= "function" then buffRagState = "incompatible"
                elseif not BuffRag.db or not BuffRag.db.enabled then buffRagState = "disabled"
                else buffRagState = "active" end
                if Trink.lastBuffRagState ~= buffRagState then
                    Trink.lastBuffRagState = buffRagState
                    if Trink.RefreshPanel then Trink:RefreshPanel() end
                end
                local taxi = OnTaxi()
                if Trink.lastTaxi ~= taxi then
                    Trink.lastTaxi = taxi
                    if not taxi then Trink:Schedule(0) end
                end
                if taxi then return end
                local environment = Trink:ReadEnvironment()
                if Trink.lastWater ~= environment.rawWater or Trink.lastMounted ~= environment.mounted then
                    Trink.lastWater = environment.rawWater
                    Trink.lastMounted = environment.mounted
                    if Trink.RefreshPanel then Trink:RefreshPanel() end
                    Trink:Schedule(0)
                end
            end
        end)
        Trink:Schedule(1)
    elseif event == "PLAYER_ENTERING_WORLD" then
        Trink:Schedule(1)
    elseif event == "PLAYER_REGEN_DISABLED" then
        if Trink.HidePanelForCombat then Trink:HidePanelForCombat() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if Trink.RestorePanelAfterCombat then Trink:RestorePanelAfterCombat() end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule()
    elseif event == "UNIT_AURA" then
        if ... == "player" then Trink:Schedule(0) end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        local slot = ...
        local confirmed = false
        if not (issecretvalue and issecretvalue(slot)) and (slot == 13 or slot == 14)
            and Trink:PendingSwapComplete() then
            Trink:VerifySwap()
            confirmed = true
        end
        if not confirmed and not Trink.pending and not InCombatLockdown()
            and not (issecretvalue and issecretvalue(slot))
            and (slot == 13 or slot == 14)
            and BuffRag and BuffRag.db and BuffRag.db.enabled ~= false
            and type(BuffRag.RequestRefresh) == "function" then
            BuffRag:RequestRefresh("Trink equipment changed")
        end
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule()
    else
        if Trink.RefreshPanel then Trink:RefreshPanel() end
        Trink:Schedule()
    end
end)
