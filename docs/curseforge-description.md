# Trink

**The right trinkets for where you are.** Trink is a standalone addon for World of Warcraft: Forever that equips your chosen trinkets as your location, activity and target change. Keep your usual pair as defaults, then add rules for the places and situations where another trinket is more useful.

![Trink main window showing default trinkets and conditional rules](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/main-window.png)

*An example loadout with defaults, Argent Dawn, biome and mounted rules, and a trinket set to **While swimming**.*

## Set up the loadout you want

- **First setup.** Trink uses your equipped trinkets as defaults and finds soulbound trinkets and supported travel gear in your bags. Open your character bank to discover more. New bank finds appear under **Disabled**.
- **Choose your defaults.** Drag a trinket between the two default slots and **Active Trinkets**. When you replace a default, Trink moves the old one to the bottom of the list with its saved rule.
- **Check your loadout.** Hover over **Equip when** for a preview or click to edit the rule. **Active Trinkets** and **Active Travel Gear** have separate auto-equip switches. Right-click the minimap icon to pause or resume both.
- **Add a bind-on-equip item.** Drag it from your bags to its tab, click **Equip once to bind** and confirm in WoW. Binding is permanent. Trink then restores your previous gear.
- **Choose a rule.** Recognised trinkets start with a suggested rule. Others start in **Manual** so you can keep them handy without assigning a slot or priority. **Reset to recommended** restores the suggested condition. **Reset to Manual** clears a custom rule and its locations for items that started in Manual.
- **Choose locations.** Pick a zone, dungeon or raid under **Equip when**. Choose **Combat → PvP** for battlegrounds and open-world targeting. Use **Where** to add or exclude locations. Click **Here** to fill in your current location, then **Add**. Review the summary and click **Done**, then **Save**.
- **Control priority.** Battleground loadouts come first, followed by matching targets and places. Drag rows or use the **Priority** arrows to break ties. The arrows skip Manual and disabled trinkets. Click **Save** to apply the new order.
- **Choose a slot.** Pin a rule to Slot 1 or Slot 2, or choose **Auto**. When swapping one trinket, Auto prefers to replace a passive item so your on-use trinket stays ready. If both have a Use ability or neither does, Auto replaces Slot 2.
- **Keep manual choices.** Trink respects a trinket you change yourself until the relevant environment changes again. Missing items are skipped until they return to your bags or equipped slots.
- **Manage spare items.** Click **X** beside an active item. Choose **Disable** to keep its settings and **TR** badge or **Remove** to forget it. Click **Save**. The item stays yours. Drag a removed item back to its tab to add it again.
- **Free up bag space.** Trink stores eligible disabled trinkets and gear when you open your character bank. Clear **Auto-bank** before saving to keep an item in your bags. To retrieve one, tick **Enable** on **Disabled**. If the bank is closed, click **Save** to collect it on your next visit.

![Rune of the Dawn rule editor showing the dungeon picker and a Dire Maul condition](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/rule-editor-dungeon-picker.png)

*For Rune of the Dawn, choose **Where → Also in selected locations** to add Dire Maul to the usual Argent Dawn areas.*

## Rules to try

| Situation | What Trink can do |
| --- | --- |
| Exploring | Equip Golden Banana, Cleansed Vilebranch Icon or Cleansed Vilebranch Medallion in **Forest & Grassland**. Click **Where am I?** to check your area and matches. |
| Running or swimming | Hyjal Postal Clasp equips after 2 seconds unless faster gear covers the same activity. Adjust its **Movement delay** from 1 to 10 seconds. Nifty Stopwatch and Inverted Stopwatch start in **Manual**. Choose **While running** to automate either on land. |
| Targeting a creature | Select a target before combat. Trink can equip Lichbane for Undead, Cursed Murloc Eye for Murlocs, Chained Essence of Eranikus for Trolls, Highborne Research Tablet for Naga or Satyrs, and Scented Runewood Brooch for Furbolgs. WoW sometimes hides the target type. |
| Open-world PvP | Under **Combat → PvP**, tick **Open-world PvP**. Pick **Any class** or select several **Enemy classes**. For example, equip Mark of Resolution before combat when targeting an enemy Paladin, Rogue or Warrior. Use **Where** to limit the rule to specific zones. |
| Removing a debuff | Equip Luffa for bleeds anywhere or for poison and disease while swimming. Heart of Noxxion covers poison anywhere. Trink checks that the debuff will last long enough for you to use the trinket. |
| Battlegrounds | Under **Combat → PvP**, tick **Battlegrounds**. Choose **All battlegrounds** or a specific map. Named maps take priority. |

**One trinket can do both.** For Nifty Stopwatch, tick both PvP options and select **All battlegrounds** and **Rogue**. Trink equips it on battleground entry or when you target an enemy Rogue in the open world. Class and zone filters apply only to open-world targeting. If WoW hides the class, only **Any class** can match.

## Swap trinkets during long cooldowns

After Golden Banana's buff ends, Trink can equip Zarla's Snack Pouch in the same slot. If you use the Pouch, Trink also waits for its effect to finish. If the Banana's rule still applies, Trink can re-equip it up to 30 seconds before its cooldown ends to allow for the equip delay.

**Settings → Button Bar → General → Restore defaults after use** brings back the slot's default while an auto-equipped trinket cools down. This is on by default for new characters. Existing characters keep their previous behaviour. Trink waits for combat and active effects to end.

Individual choices take priority. For a supported trinket, open **Additional options → When on cooldown** in its rule, or right-click a default slot and choose **When on cooldown**.

- **Keep equipped** leaves the trinket in place.
- **Re-equip** restores the default for the slot the rule used, if available.
- **Let Trink choose** tries another matching rule, then the slot's default. A default stays equipped if nothing qualifies.
- **Swap to...** gives your chosen trinket priority over normal rules, even if it has no matching rule. If it's unavailable or shares the cooldown, Trink falls back to **Let Trink choose**. Specific battleground loadouts still take priority.

Click **Done** if editing a rule, then **Save**. Hover over a default slot, item icon or **Equip when** text to preview the swap. To change an enabled swap on the fly, right-click the slot on the Trink bar.

## A bar for the trinkets you are wearing

The movable two-slot bar shows your **equipped** trinkets and their cooldowns. Click an icon to use its slot. Hover over a trinket's icon or name in **Active Trinkets** to preview its auto-equip rule without changing what the buttons do.

In **Settings → Keybindings**, click the key or **Unbound** beside a slot, press a key combination and click **Save**. Use **X** to clear a binding. Keys stay with their slots. **Currently equipped** shows which trinket each key will use.

**Equip until used.** Outside combat, right-click either button to pick an on-use trinket from your bags. It stays in that slot across zone changes and battlegrounds. Activate it with a left-click or keybinding. Trink waits for timed effects to finish before restoring your usual trinkets. For example, Mirage Mirror stays equipped for at least 10 seconds after use. To cancel, right-click and select **Return to normal**.

For example, Smotts' Compass stays equipped after a failed search. Trink swaps back when the search succeeds or its three-minute cooldown starts.

**Favourites.** Click the star beside an on-use trinket to move it straight to the top of the menu and give it a **TR** badge without creating a rule. Both slot menus share your character’s favourites.

Trinket tooltips show just the hovered item. Mount trinkets also show a breakdown of your speed bonuses.

Toggle **Show movement speed** for Hyjal Postal Clasp, either Stopwatch, Carrot on a Stick or The Desert Rose by opening its rule or right-clicking its default slot. The percentage on the icon follows your speed, fades after you stop and stays hidden on flight paths.

![Trink's two-slot button bar beside the player frame](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/two-slot-button-bar.png)

Arrange the buttons horizontally, vertically or separately. For grouped buttons, click a picture under **Bar frame** to preview your icons with or without the frame. **Button Bar → General** includes the minimap icon, item badges and chat updates.

![Trink Button Bar settings with layout and icon options](https://raw.githubusercontent.com/zivanydots/trink/main/docs/screenshots/button-bar-settings.png)

## Fishing pole reminder

Equipping a pole adds a temporary button. Left-click it to restore your weapons or right-click to choose weapons from your bags. **Settings → Fishing** lets you set the button position, choose your last or preferred weapons, and customise warnings when you target an enemy or enter combat.

## Active Travel Gear

Open **Active Travel Gear** in the main window and turn on **Auto-equip travel gear**. Click **Equip when** beside a piece to choose when and where to use it, then click **Save**. For example, you can use Spry Boots for swimming and leave them off for running. If you previously enabled only some activities, click **Use all** to include the rest.

Trink finds gear you wear or carry. Hover over **Gear guide** or click to pin it. Hover over an item to see its source and compare your current speed bonus with what you could get. If adding an enchant or Spurs to the new gear would make you faster, the guide shows that total separately. Green bonuses count toward your total. Hover over a grey bonus to see why Trink skipped it. The [speed gear checklist](https://github.com/zivanydots/trink/blob/main/docs/travel-speed-gear.md) covers all 30 options.

- **Running** can pair speed boots with Nightskulker Ring in Duskwood. Trink also checks weapons and two-piece sets, then restores the items it replaced when you leave the area or stop running.
- **Swimming** picks the fastest available bonus. If Trink equips Cloak of Hermitic Bliss, it swaps back on shore as soon as combat allows.
- **Riding** compares boots, gloves and local bonuses. Carrot on a Stick, Mithril Spurs and Riding Skill give +9% together. The Desert Rose brings that to +16% in deserts. The riding tooltip also counts an active Gift of Galloping.

Running and swimming gear share a delay of 1–10 seconds, initially 2 seconds. Set it below the gear list. Set trinket delays separately in **Active Trinkets**. Water Walking uses running rules on the surface. By default, Trink restores your usual gear when you target an enemy.

## Item badges and optional Buff Rag support

The gold **TR** badge marks your configured trinkets and travel gear, including disabled items, defaults, favourites and chosen cooldown backups. Trink skips spare copies. Look for the badge in Blizzard's bags, bank and character sheet. **EllesmereUI Bags** shows it at the bottom right of bag and bank icons to keep item levels visible.

Hover over the boot in the **+** column on **Active Trinkets** to see which gear Trink will equip alongside that trinket. On **Active Travel Gear**, hover over the trinket icon to see the matching trinkets. Green percentages show the speed each adds. Trink reports confirmed swaps together in one chat line with clickable item links. Turn off these messages in **Button Bar → General**.

Trink works on its own. If a compatible [Buff Rag](https://www.curseforge.com/wow/addons/buffrag) installation is present, supported self-cleanse trinkets can also appear on Buff Rag's self frame. The **BR** badge shows the link's status.

## Install and start

1. Install Trink through CurseForge, or download the [v0.2.63 release ZIP](https://github.com/zivanydots/trink/releases/download/v0.2.63/Trink-0.2.63-Forever.zip) and extract its `Trink` folder into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Restart the game or type `/reload`.
3. Type `/trink`, check your defaults and the items on both active tabs, then click **Save**.

Trink pauses equipment swaps during combat, while looting and while you are dead or a ghost. Keep active trinkets and travel gear in your bags or equipped. You control when to activate on-use effects.

## Commands

| Command | Action |
| --- | --- |
| `/trink` | Open or close the main window. |
| `/trink where` | Show your area and matching biomes and activities, just like **Where am I?** |
| `/trink status` | Show the full report, including map and instance IDs, target type, auto-equip status and clickable trinket names with item IDs for both slots. |
| `/trink timing` | Check when the last Movement swap was requested, confirmed and shown on the bar. |
| `/trink on` or `/trink off` | Resume or pause all automatic swaps. |
| `/trink forget` | Leave the current gear equipped and stop managing it until conditions change. |

## Compatibility

Trink v0.2.63 targets **World of Warcraft: Forever 1.60.1**. Place and biome names currently use English client names. Other WoW editions are unsupported. Trink includes all required libraries.

The detailed [addon guide](https://github.com/zivanydots/trink/blob/main/Trink/README.md) explains matching, recovery, and settings.

## License

Trink is available under the [MIT license](https://github.com/zivanydots/trink/blob/main/LICENSE). Bundled libraries retain their own notices in `Trink/Libs/`.
