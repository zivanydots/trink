-- Stand in for the scroll handler WoW installs on its standard list template.
local createFrame = CreateFrame
local function nativeWheel(self, delta) self.nativeDelta = delta end
function CreateFrame(kind, name, parent, template)
    local widget = createFrame(kind, name, parent, template)
    if template == "UIPanelScrollFrameTemplate" then
        widget:EnableMouseWheel(true)
        widget:SetScript("OnMouseWheel", nativeWheel)
    end
    return widget
end

local boots, carrot = 5001, 11122
bag = {boots, carrot}
function C_Container.GetContainerItemLink(b, s)
    if b == 0 and bag[s] == boots then return "item:5001:911" end
end
function C_Container.GetContainerItemInfo() return {isBound = true} end
function C_Item.GetItemInfoInstant(id)
    return id, nil, nil, id == boots and "INVTYPE_FEET" or "INVTYPE_TRINKET"
end
bindings.MOUSEWHEELDOWN = "SPELL Spell Lock"
TrinkDB = {items = {{id = carrot, enabled = true, environment = "mounted"}}, travelRun = true}
frame.script(frame, "ADDON_LOADED", "Trink")
for _, widget in ipairs(widgets) do
    if widget ~= frame and widget.events and widget.events.ADDON_LOADED then
        widget.scripts.OnEvent(widget, "ADDON_LOADED", "Trink")
    end
end
SlashCmdList.TRINK("")
local p = TrinkOptions
local function click(button) button.scripts.OnClick(button) end
local function check(window, label)
    assert(window and window.mouseWheelEnabled, label .. " must accept wheel input")
    local wheel = assert(window:GetScript("OnMouseWheel"), label .. " must consume both directions")
    wheel(window, -1)
    wheel(window, 1)
end

check(p, "Blank space in Trink")
assert(p.trinketsTitle.parent.parent:GetScript("OnMouseWheel") == nativeWheel)
check(Trink.addonOptionsPage, "WoW options page")
check(Trink.addonKeybindingsPage, "WoW keybindings page")
Trink:OpenBarSettings()
check(TrinkBarSettings, "Trink settings")
TrinkBarSettings:Hide()
Trink:ToggleFishingPicker(p)
check(Trink.fishingPicker, "Fishing picker")
Trink.fishingPicker:Hide()

click(p.rows[1].rule)
check(p.ruleEditor, "Trinket editor")
check(p.ruleEditor.zoneSuggestions, "Zone suggestions")
assert(p.ruleEditor.tableScroll:GetScript("OnMouseWheel") == nativeWheel)
p.ruleEditor:Hide()
click(p.rows[1].remove)
check(Trink.removePrompt, "Confirmation dialog")
local shield
for _, widget in ipairs(widgets) do
    if widget.parent == p and widget:GetFrameStrata() == "FULLSCREEN_DIALOG"
        and widget:IsShown() and widget ~= Trink.removePrompt then shield = widget end
end
check(shield, "Confirmation backdrop")
Trink.removePrompt:Hide()

click(p.overrideTabs.gear)
click(p.travel.guide)
local guide = p.travel.guidePanel
check(guide, "Gear guide")
local scroll = guide.scroll
scroll.scripts.OnMouseWheel(scroll, -1)
assert(scroll:GetVerticalScroll() > 0, "Gear guide must still scroll")
click(guide.close)
click(p.gearRows[1].rule)
check(p.gearRows.editor, "Travel gear editor")

assert(GetBindingAction("MOUSEWHEELDOWN") == "SPELL Spell Lock")
assert(TrinkSlot1Button and TrinkSlot2Button)
for _, outside in ipairs({UIParent, TrinkSlot1Button, TrinkSlot2Button}) do
    assert(not outside.mouseWheelEnabled and not outside:GetScript("OnMouseWheel"))
end
