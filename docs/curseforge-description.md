# Trink

**The right trinkets for where you are.** Trink is a standalone addon for World of Warcraft: Forever that equips your chosen trinkets as your location and activity change. Keep your usual pair as defaults, then add rules for the places and situations where another trinket is more useful.

![Trink main window showing default trinkets and conditional rules](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/main-window.png)

*An example loadout with default trinkets, an Argent Dawn rule, biome rules, a mounted rule, and a water rule.*

## Set up the loadout you want

- **Choose your defaults.** Drop a trinket into either default slot. When no rule applies, Trink returns to your defaults or restores the trinkets it displaced.
- **Add conditional rules.** Choose a biome, outdoor zone, dungeon, raid, battleground, Argent Dawn area, water, or a supported mounted trinket. Add more places to the same rule, or exclude specific places.
- **Movement.** Equip Hyjal Postal Clasp after 5 seconds of running or swimming, or Nifty Stopwatch while running on land. Adjust the delay under **Settings → Button Bar**. Trink restores your usual loadout when you stop.
- **Cleanse.** Equip Luffa for bleeds anywhere, or for poison and disease while swimming. Heart of Noxxion covers poison anywhere. Trink checks that the debuff will last long enough for you to use the trinket.
- **Control priority.** Exact battleground selections take precedence in that battleground. For other matches, more specific places take priority and row order resolves ties. Use **Auto** for slot placement or pin a rule to Slot 1 or Slot 2. Dimmed rows remain available as backups.
- **Keep manual choices.** Trink respects a trinket you change yourself until the relevant environment changes again. Missing items are skipped until they return to your bags or equipped slots.
- **Manage spare trinkets.** Drag a rule onto a default slot to move the previous default to **Disabled**. The **Location** column shows where each disabled trinket is.
- **Free up bag space.** Opening your character bank deposits disabled trinkets from your bags by default. Clear **Auto-store** and click **Save** for any you want to carry. Enable a banked trinket and save to pick it up on your next bank visit.

![Rune of the Dawn rule editor showing the dungeon picker and a Dire Maul condition](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/rule-editor-dungeon-picker.png)

*Example rule configuration: Argent Dawn areas plus Dire Maul. The editor also supports raids, battlegrounds, zones, current-place selection, autocomplete, and exclusions.*

## A bar for the trinkets you are wearing

The movable two-slot bar shows your **equipped** trinkets and their cooldowns. Click an icon to use its slot, or assign keys in WoW's **Key Bindings → Trink** category. Hovering a rule previews the pair Trink would choose without changing the bar's actual button actions.

**Equip until used.** Outside combat, right-click either button to pick an on-use trinket from your bags. It stays in that slot across zone changes and battlegrounds. Activate it with a left-click or keybinding. Trink returns to your current rules or defaults when safe. To cancel, right-click and select **Return to normal**.

Bar icons have concise item tooltips without equipped-item comparisons. With Carrot on a Stick or The Desert Rose equipped, the tooltip explains active speed bonuses and an optional percentage on the icon shows your measured speed. It animates as speed changes, fades after you stop, and stays hidden on flight paths and abnormal transport readings.

![Trink's two-slot button bar beside the player frame](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/two-slot-button-bar.png)

Arrange the buttons horizontally, vertically, or separately. Button Bar settings put the layout dropdown beside the icon size slider and include options for dragging, the frame, minimap icon, item badges, and chat updates.

![Trink Button Bar settings with layout and icon options](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/button-bar-settings.png)

## Fishing pole reminder

Equipping a pole adds a temporary button. Left-click it to restore your weapons or right-click to choose weapons from your bags. **Settings → Fishing** lets you set the button position, choose your last or preferred weapons, and customise warnings when you target an enemy or enter combat.

## Riding gear and optional Buff Rag support

With Carrot on a Stick or The Desert Rose equipped while mounted, Trink can equip carried boots with **Mithril Spurs** and gloves with **Enchant Gloves - Riding Skill**, then restore the displaced gear afterward. Its **RG** badge shows which riding pieces are available. Trink also marks configured items with a **TR** badge in bags and on the character sheet.

Trink reports confirmed trinket and riding gear changes together in one chat line with clickable item links. You can turn those updates off in Button Bar settings.

Trink works on its own. If a compatible [Buff Rag](https://www.curseforge.com/wow/addons/buffrag) installation is present, supported self-cleanse trinkets can also appear on Buff Rag's self frame; the **BR** badge shows the link's status.

## Install and start

1. Install Trink through CurseForge, or extract the [v0.2.49 release ZIP](https://github.com/zivanydots/trink/releases/download/v0.2.49/Trink-0.2.49-Forever.zip) into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Restart the game or type `/reload`.
3. Type `/trink`, set your defaults, drag trinkets into the conditional list, configure their rules, and click **Save**.

Trink pauses equipment swaps during combat, while looting and while you are dead or a ghost. Keep active trinkets and riding gear in your bags or equipped. You control when to activate on-use effects.

## Commands

| Command | Action |
| --- | --- |
| `/trink` | Open or close Trink's settings. |
| `/trink status` or `/trink where` | Show the detected location, biome, and trinket state. |
| `/trink on` or `/trink off` | Turn conditional swaps on or off. |
| `/trink forget` | Leave the current gear equipped and stop managing it until conditions change. |

## Compatibility

Trink v0.2.49 targets **World of Warcraft: Forever 1.60.1**. Place and biome names currently use English client names. Other WoW editions are unsupported. Trink includes all required libraries.

See the [detailed addon guide](https://github.com/zivanydots/trink/blob/main/Trink/README.md) for matching, recovery, and settings.

## License

Trink is available under the [MIT license](https://github.com/zivanydots/trink/blob/main/LICENSE). Bundled libraries retain their own notices in `Trink/Libs/`.
