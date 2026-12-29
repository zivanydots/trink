local addonName, Trink = ...

local ICON = "Interface\\AddOns\\Trink\\Media\\Icon.tga"

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffedc867Trink:|r " .. message)
end

local function IconLibrary()
    return LibStub and LibStub("LibDBIcon-1.0", true)
end

local function OpenOptions()
    if InCombatLockdown() then
        Print("Settings are available out of combat.")
        return
    end
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() and HideUIPanel then
        HideUIPanel(InterfaceOptionsFrame)
    end
    Trink:CreatePanel()
    if TrinkOptions:IsShown() then TrinkOptions:Raise() else TrinkOptions:Show() end
end

function Trink:SyncMinimapVisibility()
    if not self.minimapButton then return end
    local icons = IconLibrary()
    if not icons then return end
    local visible = type(TrinkDB) ~= "table" or TrinkDB.minimapEnabled ~= false
    TrinkMinimapDB = type(TrinkMinimapDB) == "table" and TrinkMinimapDB or {}
    TrinkMinimapDB.hide = not visible
    if self.minimapButton:IsShown() ~= visible then
        if visible then icons:Show("Trink") else icons:Hide("Trink") end
    end
end

function Trink:SetMinimapIconVisible(visible)
    if type(TrinkDB) ~= "table" then return end
    visible = visible ~= false
    TrinkDB.minimapEnabled = visible
    if self.db and self.db ~= TrinkDB then self.db.minimapEnabled = visible end
    self:SyncMinimapVisibility()
    if self.RefreshMinimapSetting then self:RefreshMinimapSetting() end
    if not visible then
        local icons = IconLibrary()
        if icons and icons.tooltip then icons.tooltip:Hide() end
    end
end

function Trink:DisableConditionalTrinkets()
    if type(TrinkDB) ~= "table" or not self.db then return end
    if TrinkDB.enabled == false and self.db.enabled == false then return end
    TrinkDB.enabled = false
    self.db.enabled = false
    if self.Schedule then self:Schedule(0) end
    if self.RefreshPanel then self:RefreshPanel() end
    Print("Auto-equip rules off. Use the switch in Trink to turn them back on.")
end

function Trink:CreateMinimapLauncher()
    if self.minimapButton then return end
    local icons = IconLibrary()
    local brokerLib = LibStub and LibStub("LibDataBroker-1.1", true)
    if not icons or not brokerLib then
        Print("Minimap icon library is unavailable.")
        return
    end
    TrinkMinimapDB = type(TrinkMinimapDB) == "table" and TrinkMinimapDB or { minimapPos = 225 }
    local broker = brokerLib:NewDataObject("Trink", {
        type = "launcher",
        label = "Trink",
        icon = ICON,
        OnClick = function(_, button)
            if button == "LeftButton" then
                OpenOptions()
            elseif button == "MiddleButton" then
                Trink:SetMinimapIconVisible(false)
            elseif button == "RightButton" then
                Trink:DisableConditionalTrinkets()
            end
        end,
        OnTooltipShow = function(tooltip)
            local enabled = Trink.db and Trink.db.enabled
            tooltip:SetText("Trink", 1, .82, 0)
            tooltip:AddLine("Auto-equip rules: " .. (enabled and "On" or "Off"), 1, 1, 1)
            if InCombatLockdown() then
                tooltip:AddLine("Open Trink after combat.", 1, 1, 1)
            else
                tooltip:AddLine("Left-click to open Trink.", 1, 1, 1)
            end
            tooltip:AddLine("Middle-click to hide this icon.", 1, 1, 1)
            if enabled then
                tooltip:AddLine("Right-click to turn off auto-equip.", 1, 1, 1)
            else
                tooltip:AddLine("Turn auto-equip back on in Trink.", 1, 1, 1)
            end
        end,
    })
    icons:Register("Trink", broker, TrinkMinimapDB)
    self.minimapButton = icons:GetMinimapButton("Trink")
    self.launcherBroker = broker
    self:SyncMinimapVisibility()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, ...)
    if event ~= "ADDON_LOADED" or ... ~= addonName then return end
    Trink:CreateMinimapLauncher()
    events:UnregisterEvent("ADDON_LOADED")
end)
