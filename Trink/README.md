# Trink v0.2.63

Trink is a standalone WoW Forever addon that swaps trinkets based on target, location, activity and removable debuffs. It works independently of Buff Rag.

## Set up

Copy the `Trink` folder into `Interface/AddOns` in your WoW Forever installation, then restart the game or reload the UI. Type `/trink` to open its list.

You can scroll inside Trink's windows without triggering spells bound to the mouse wheel. Your usual wheel bindings work again as soon as you move the pointer outside.

The first time you open Trink on a new character, it saves the trinkets you are wearing as the defaults for their respective slots. Empty slots stay empty. Trink leaves existing profiles alone and remembers slots you clear later.

Trink automatically adds soulbound trinkets from your bags to **Active Trinkets**. It keeps your defaults, custom rules, disabled items and priority order. New trinkets start with a suggested rule or **Manual**. Drag an item back onto its tab if you previously removed it.

Open your character bank to find more soulbound trinkets and supported travel gear. New finds appear under **Disabled** as **In bank**. They stay in the bank until you enable them. Trink skips unbound BoEs, spare copies and items you removed.

To use a bind-on-equip item, drag it from your bags to a default slot, **Active Trinkets** or **Active Travel Gear**. Click **Equip once to bind** and confirm in WoW. Trink equips it briefly, then restores your original equipment. Cancelling the prompt leaves the item unbound. Binding is permanent, even if you later discard your rule changes.

If **Load equipped trinket** finds that the equipped trinket is already in your list, it leaves the row in place. Drag the row from **Active Trinkets** to move it to a default slot.

On a flight path or while player status values are restricted, left-clicking a filled default toggles only your bags. You can still use your character key to open or close the character sheet yourself.

1. Drop a trinket from your bags or **Active Trinkets** onto a default slot. The previous default moves to the bottom of **Active Trinkets** with its saved rule, suggested rule or **Manual**. Drag a default onto the list to empty its slot, or onto the other default to swap them. Click **Load equipped trinket** to fill an empty slot. Left-click a filled slot to toggle your character sheet and bags. Right-click for trinket options, including **Clear slot** to clear the default without adding it to the list.
2. Use **Auto-equip trinkets** to control automatic trinket swaps. Use **Active Trinkets** to manage trinket rules and **Active Travel Gear** for movement gear. **Disabled** groups trinkets above travel gear and hides empty groups. If a trinket was saved as both a default and a rule, v0.2.48 keeps the rule and clears the duplicate default. Dropping a default trinket into the list moves it out of the default slot. Golden Banana, Cleansed Vilebranch Icon and Cleansed Vilebranch Medallion start with **Forest & Grassland**. The Desert Rose starts with **Mounted in a desert** and Carrot on a Stick with **Mounted**. Luffa and Heart of Noxxion start with **Cleanse**. Argent Dawn Commission, Seal of the Dawn, and Rune of the Dawn start with the Argent Dawn condition. Hyjal Postal Clasp starts with **Movement**. Nifty Stopwatch and other trinkets without a suggested rule start as **Manual**. They stay in the list with a TR badge and have no automatic slot or priority. For an on-use trinket in your bags, right-click either Trink bar button and select it to equip it until used.
3. Click the text under **Equip when** to edit a rule. Choose **Manual** to keep the trinket in the list without an auto-equip rule. Choose **In a dungeon** or **In a raid** for a specific instance. Choose **Combat → PvP** for battlegrounds, open-world enemy players or both. **Reset to recommended** restores the suggested condition. For trinkets that start in Manual, **Reset to Manual** clears the custom rule and its locations. Both resets keep your slot, cooldown and bank preferences until you change them. Click **Done** and **Save** to apply your changes.
4. Use **Where** to choose locations. **No extra locations** follows the equip rule as shown. **Also in selected locations** can add a place such as Dire Maul to an Argent Dawn rule. **Only in selected locations** narrows a rule that still needs its condition to match. For example, The Desert Rose still needs a mount and a desert. **Except in selected locations** blocks the places you add.
5. Select **Zone**, **Dungeon**, **Raid** or **Battleground**. Type a name, use the dropdown or click **Here**, then click **Add**. After adding a place, **Include and exclude locations** lets you tick **Exclude** for individual entries. Exclusions win. Click the **X** to remove a place. Choosing **No extra locations** clears the draft list.
   Trink hides tabs with no locations in a required biome. Older raid selections remain editable in the list.
6. Check **Additional options** for settings like movement delay or cooldown swaps. Read the live summary at the bottom and hover over it for details. Click **Done**, then **Save** in the main window.

Battleground loadouts take priority. Otherwise Trink checks targets first, then dungeons and raids, outdoor zones and Argent Dawn areas, mounted, water, Movement and Cleanse conditions, and finally biomes. When several conditions on one row match, Trink uses the most specific match. Row order breaks ties between available trinkets. Use the **Priority** arrows to swap two active rules while leaving Manual and disabled rows in place. To move any row, drag its icon, name or rule summary. Later rows in a condition remain dimmed backups and can win when an earlier item is missing.

New auto-equip rules use **Auto** for slot assignment. Trink keeps a matching trinket in its current slot when possible. If you reverse two matching Auto rules of equal priority and click **Save**, Trink puts the higher row in Slot 1 and the other in Slot 2. If a temporary rule is active, Trink applies the new order when both trinkets qualify together again.

For a single swap, Auto prefers to replace a passive trinket so your on-use trinket stays ready. This works with defaults and with two equally eligible Auto rules. For example, when you run in a forest, **Hyjal Postal Clasp** replaces **Cleansed Vilebranch Icon** and **Golden Banana** stays equipped. The Icon returns when you stop.

If both trinkets have a Use ability or neither does, a single Auto swap replaces **Slot 2** and keeps **Slot 1** equipped. Two new Auto trinkets fill Slot 1 then Slot 2. When only one rule remains, Trink can move a passive trinket to restore the preferred default. For example, with two on-use defaults, **Argent Dawn Commission** moves to Slot 2 when the forest rule ends in Stratholme. Trink keeps an on-use trinket in its current slot to avoid a fresh cooldown.

Use **Slot** to pin a rule to Slot 1 or 2. Existing pins are preserved. Two pinned rows for the same condition are balanced across the slots.

**Settings → Button Bar → General → Restore defaults after use** returns an auto-equipped trinket to its slot's default during long cooldowns. New characters start with it on. Existing characters keep their previous behaviour until you enable it. Individual trinket choices take priority.

Trink waits until combat and the active effect have ended. If little cooldown remains, it skips the swap. Find **When on cooldown** by right-clicking a default trinket or opening **Additional options** in a rule. Click **Done** if editing a rule, then **Save**. Cleanse and Nifty Stopwatch's Movement rule already manage cooldowns.

Hover over **Equip when** to see the rule in plain language. For example, “Equip Chained Essence of Eranikus when targeting a Troll in Zul'Farrak or Zul'Gurub.” Longer lists are summarised. Click the rule to see every location.

If a cooldown swap is planned, the tooltip also shows the replacement. You can see the same preview by hovering over a default slot or a trinket icon in **Active Trinkets**.

- **Keep equipped** skips cooldown swaps for this trinket.
- **Re-equip** uses the current default for the slot the rule actually occupied. Hover to see the default names and icons. If that default is unavailable, the trinket stays equipped.
- **Let Trink choose** checks other eligible rules, then the slot's default. Hover to see the replacement under **Currently eligible**, or **None.** if no replacement qualifies. A default stays equipped if no rule qualifies.
- **Swap to...** gives your chosen replacement priority over ordinary rules for that slot during a cooldown. For example, after you use Zarla's Snack Pouch, Trink can equip Six Demon Bag even in a forest where Cleansed Vilebranch Icon would normally equip. If your choice is missing, shares the cooldown or is needed in the other slot, Trink tries **Let Trink choose**. Specific battleground loadouts still take priority.

Trink keeps a usable on-use backup equipped when an equal-priority trinket becomes available. For example, while Zarla's Snack Pouch covers Golden Banana's cooldown, running swaps Cleansed Vilebranch Icon for Hyjal Postal Clasp in the other slot. Stopping brings the Icon back without restarting the Pouch's equip cooldown.

To change your pick on the fly, right-click the Trink bar icon and choose **When on cooldown**. This edits the original trinket's choice even while its replacement is equipped. The choice saves immediately unless the main Trink window is open, in which case click **Save** there.

Trink allows 30 seconds for each on-use equip delay and looks for at least five useful seconds with the backup. If the original rule still applies, it can return up to 30 seconds before the cooldown ends. Trink waits for the effect duration shown on the **Use** line of either trinket and for any longer matching buff it can read. You still activate the trinkets yourself.

Drag a trinket by its name or the empty space in its row to reorder it. You can also drag an active trinket into a default slot. A gold line shows the insertion point when reordering. A gold outline marks the destination when dragging between the default slots and the list.

For a Zone rule, type the main outdoor zone name, choose an autocomplete suggestion, or click **Here** while standing in it. **Western Plaguelands** matches only that zone; **WPL** also works as a short name. An existing Commission row using the old suggested Western Plaguelands Zone rule changes to Argent Dawn on its first load of v0.2.35 or later. Existing saved rows retain their rules and added locations when upgraded.

Trink opens on **Active Trinkets**. The tabs above the list stay in place, and only **Active Trinkets** shows the two default slots. Drop a new trinket from your bags into the list and Trink shows its row on **Active Trinkets**, scrolling if needed. Re-enabling a trinket keeps **Disabled** open so you can enable several in a row. If combat temporarily hides the window, Trink keeps your tab and scroll position.

On **Disabled**, you can still click **Equip when** to edit a rule. Under **Location**, green means **Equipped** or **In bags**, blue means **In bank**, and red means **Missing**. Only missing items appear dimmed on this tab. **In bank** shows the item's location. Tick **Enable** beside the row number to retrieve it.

Click **X** beside an active trinket and choose **Disable** to keep its settings, favourite and **TR** badge, or **Remove** to forget it. Click **Save** to apply the change. Removing a trinket leaves the item in your bags or bank. Any trinket that used it as a cooldown backup returns to **Let Trink choose**.

- **Auto-bank** is on by default for each disabled trinket. Clear it and click **Save** to keep a trinket in your bags. Trink deposits eligible items when you open your character bank or save with it open. For a one-time deposit, click **Store** beside a trinket in your bags while your character bank is open.
- **Enable** a banked trinket and click **Save** to collect it on your next visit. Its **Active Trinkets** row reads **In bank - pickup queued**. With your character bank open, enabling retrieves it immediately. The row moves to **Active Trinkets** once the transfer succeeds.
- Transfers run one at a time. Trink checks for a free destination slot and skips deposits of items assigned to an enabled rule or default slot. If the bank or your bags are full, the item stays put. Queued pickups wait for another visit.

On the **Active Trinkets** tab and in the default slots, trinkets you aren't carrying appear dimmed. Trink skips them until you equip them or return them to your bags. You can still disable their rules. When a preferred item is unavailable, its carried backup appears at full brightness.

Trink marks the copy it uses with a gold **TR** badge in your bags, bank and character sheet. This includes defaults, Manual and disabled rows, cooldown replacements, favourites and travel gear. Spare copies stay unmarked. Removing an item from Trink clears its badge.

**EllesmereUI Bags** shows the badge in the bottom-right corner of bag and bank icons, leaving the item level visible at the top left. This works in grid and list views when EllesmereUI supports item overlays. Badges follow items as you move them or change bank pages. Clear **Show TR item badges** under **Button Bar → General** to hide them everywhere. Badges leave item clicks alone and cannot prevent selling or disenchanting an item.

The default panels sit next to each other and show each item's tooltip information. Hovering a panel previews the default pair and shows its click controls. Hover a rule's trinket icon to see just that item's stats, effects and status, without equipped-item comparisons. Hovering an override's icon or name highlights its configured pair, including a default trinket that fills the other slot. The matching icons pulse at their actual size, while the Trink bar shows solid preview pictures with a pulsing gold border. The bar preview is labelled **PREVIEW** and disappears when you move away; its buttons and cooldowns continue to use the gear actually equipped.

Trink uses Buff Rag's dark header, gold title, author credit, section dividers, circular portrait and gold reorder arrows. The portrait shows the configured default Slot 1 trinket; when Slot 1 is empty it shows a generic trinket icon. Each default panel also shows a larger, fixed item icon in the top-right corner. Both panels use the height needed by the longer item description, up to the panel's maximum height. A panel's text scroll bar appears only when that description exceeds the maximum height, and starts below the icon. The override list uses the space at its right edge when its scroll bar is hidden, and keeps its drag-and-drop prompt centered in the unused table area.

Trink checks on-use trinkets for self-cleansing and control-breaking effects. It includes verified data for Luffa, Heart of Noxxion and the Greater Insignias, and can recognize other trinkets when their in-game Use text clearly names a self-targeted effect. A **BR** badge marks a supported conditional row or default. It is gold when the saved trinket is linked to Buff Rag v0.2.58.3 or later, and grey when the link needs Buff Rag, an enabled rule, or a Save. Hover for the reason. Once linked and equipped, Buff Rag prepares a secure self-frame icon even when Combat Mode is off. A typed cleanse appears out of combat for a matching debuff; a control breaker stays available as a manual icon. Luffa cleanses Bleed anywhere, plus Poison and Disease while swimming. Trink asks Buff Rag to refresh after a confirmed supported trinket swap. Neither addon activates the trinket automatically, and a trinket equipped after combat may have an equip cooldown. Ambiguous or unavailable Use text is left unlinked until its effects can be verified.

Hover over the small boot in the **+** column on **Active Trinkets** to see the gear Trink will equip with that trinket. On **Active Travel Gear**, hover over the trinket icon to see the matching trinkets. Both tooltips show each active item's speed bonus in green. Grey means no pairing is ready or swaps are off. **Alternative** means the speed preview uses one bonus in place of the other.

- **Gloves** count as one slot. Trink compares the 5% bonus from [Outrider's Gloves](https://www.wowhead.com/forever/item=287010/outriders-gloves) with your combined bonus from riding trinkets, Spurs and the 2% [Riding Skill](https://www.wowhead.com/forever/spell=13927/minor-mount-speed) enchant. The 5% bonus doesn't stack. With Carrot alone, both pairs give 5% and Trink keeps whichever you're wearing. With Carrot and Spurs, Riding Skill brings the total to 9%. Trink checks again when your gear changes or The Desert Rose becomes active or inactive. The travel gear tooltip only shows Outrider's Gloves to characters who can wear leather at level 39 or above. Equip them manually once to bind them. The speed total comes from WoW.
- **Boots** need [Mithril Spurs](https://www.wowhead.com/forever/item=7969/mithril-spurs) already attached. A loose set of spurs in your bags doesn't count.

You can use riding gear with or without a riding trinket. Turn on **Auto-equip travel gear** under **Active Travel Gear**.

Use the bottom-right grip to resize the Trink window. The new default and minimum width is 766px, with 240px for **Equip when**. Widening the window gives about two thirds of the extra space to trinket names and the rest to rule summaries. The controls on the right stay aligned. Characters using the previous 820px default switch to the new width once. Other saved widths, heights and positions are preserved. Water rules read **While swimming** in that column. The **Active** checkbox sits beside the row number. The **+** column shows linked gear, trinkets and **BR** (Buff Rag). It hides when there are no badges. Hover over an icon for details. Window size and position are saved for the character. The title bar displays the installed addon version. Hover the **Default trinkets** and **Auto-equip trinkets** headings for help. Each active tab has its own switch. Pausing swaps from the minimap preserves both tab settings. With swaps off, you can still edit defaults and manage items on the **Disabled** tab. **Where am I?** is at the bottom left. The cog at the lower right of the title banner opens Trink Settings.

The separate Trink bar shows the two trinkets currently equipped in slots 1 and 2. Click an icon to use that slot's trinket, or assign **Use Trink slot 1** and **Use Trink slot 2** in WoW's **Key Bindings → Trink** category or Trink's button settings. The first assigned key appears at the top right of its icon. Each icon shows its own cooldown, including during combat. Hovering an icon opens Trink's concise item tooltip without WoW's equipped-item comparison. When a mount-speed trinket is equipped, the tooltip shows a breakdown of base movement speed, mount and active riding bonuses, other effects, and the full-speed total. The on-button percentage reads the client's current movement speed four times a second. Both mount and Movement trinkets display the measured percentage. Walking shows its measured lower speed. Large changes count up or down over 0.4 seconds. After stopping, 0% remains for five seconds, fades, and reappears on movement. Trink hides speed on flight paths, in vehicles and during unusually fast transport. Inside the Deeprun Tram, mount bonuses stay hidden. Movement trinkets can show your speed on foot. The equipped item pictures update outside combat; the buttons remain usable and visible when the settings window hides for combat. A temporary hover preview draws above the actual icons without changing the button action. The bar works without Buff Rag.

The cog opens **Trink Settings**. The window adjusts its height to the selected tab. **Save** keeps your changes. **Cancel** or closing the window discards pending changes. The minimap shortcut updates immediately.

**Button Bar** previews layout and icon size changes as you make them. Choose Horizontal, Vertical or Separate and set the icon size from 24 to 64 pixels. Under **Bar frame**, click either picture to preview your equipped icons with or without the shared frame and Trink title. Separate icons keep their individual borders and remember your frame preference for grouped layouts.

Right-click a default trinket or click **Equip when** on a rule to toggle **Show movement speed**. Hyjal Postal Clasp, Nifty Stopwatch, Inverted Stopwatch, Carrot on a Stick and The Desert Rose each remember their own setting, even when moved between defaults and rules. The mount tooltip still shows the full breakdown. Click **Done** if editing a rule, then **Save**.

Outside combat, hold **Ctrl** and drag an icon to move the bar. In Separate mode each icon moves independently. Choose **Ctrl**, **Shift** or **Alt** under **Drag modifier**. The narrow space above each icon is also draggable.

The gold **TR** minimap icon matches Buff Rag's monogram style. Left-click it to open Trink's main options, middle-click to hide the minimap icon, or right-click to pause or resume both trinket and travel gear swaps. The **Show minimap icon** checkbox in Trink's Button Bar settings can restore an icon hidden by middle-click.

**Keybindings** assigns keys to slots. **Currently equipped** shows which trinket each key will use. Click the key or **Unbound** beside a slot, then press a key combination. Press **Esc** to cancel or click **X** to clear that slot’s bindings. If another action uses the key, press it again to confirm reassignment. Click **Save** to apply the change.

Changes made in the window take effect while you edit. Click **Save** at the bottom right to keep them; the button is disabled when there is nothing new to save. Closing with unsaved changes offers Save, Don't save, or Cancel. Closing without saving discards rule, default, and Auto changes while keeping the window's size and position. The window hides when combat starts and reopens afterward with your unsaved changes intact.

Trink starts with automatic swapping on, but an empty rule list. It checks the environment when entering an area, dungeon or battleground and equips matching trinkets before combat. Water and mount state are checked once a second; player aura changes also prompt a check. Entering swimming water equips a matching trinket promptly. Leaving water holds Water rules for 1.2 seconds, so a brief jump does not swap your trinkets back and forth. Luffa's Poison and Disease cleanse availability still follows the actual swimming state. Automatic swaps pause throughout a flight path, ignoring the zones crossed, and resume at the destination within the next one-second check. It restores your configured defaults or the displaced items when the rule stops matching. A trinket must be in your bags, or already equipped, to be selected. Trink never activates an on-use effect. If combat prevents a swap, it reevaluates as soon as combat ends.

Trink leaves trinkets and travel gear in place while you are dead or a ghost, then checks the loadout again after resurrection.

If gathering or using a quest object dismounts you, Trink waits until you finish looting before restoring your trinkets and riding gear. You can leave the loot window open as long as you need.

## PvP

Choose **Combat → PvP** and tick **Battlegrounds**, **Open-world PvP** or both. Existing rules keep their selections. Untick both to return to **Manual**.

For example, set Nifty Stopwatch to **All battlegrounds**, tick **Open-world PvP** and select **Rogue** and **Warrior**. The Stopwatch equips as you enter a battleground, even without a target. Outside battlegrounds it equips before combat when you target an enemy Rogue or Warrior. Both settings share one row, slot and cooldown choice.

**Battlegrounds** starts with **All battlegrounds**. Pick a map to limit the rule to that battleground. On other location rules, you can still select **All battlegrounds** under **Where → Battleground** and click **Add** to include or exclude every map. **Here** selects just the current map.

Named maps take priority. For example, set a pair for **All battlegrounds** and choose a different Slot 1 trinket for **Warsong Gulch**. Slot 2 keeps the general battleground choice.

With at least one available, enabled battleground rule, Trink reserves both slots for that loadout. An unfilled slot uses its default or displaced trinket, or keeps its current item if neither is set. Mounting, swimming and biome changes cannot replace this loadout. A manual trinket change stays paused until you leave that battleground. Without a matching battleground rule, the usual conditions apply.

**Open-world PvP** lets you choose one or more **Enemy classes**. For example, tick **Paladin**, **Rogue** and **Warrior** for Mark of Resolution. Click outside the menu to close it. Hover over **Equip when** in **Active Trinkets** to see the full rule.

Select **Any class** to clear individual picks. Clearing the last tick or ticking all nine classes also selects **Any class**. Class-specific rules take priority over **Any class**. If WoW hides the class, only **Any class** can match.

**Where** defaults to **No extra locations**, so all open-world zones qualify. To narrow it down, choose **Only in selected zones** or **Except in selected zones**, then pick each zone and click **Add**. These zones and classes apply only to open-world targeting. Click **Done** and **Save**.

## Equip until used

Outside combat, **right-click either Trink bar button** and choose an on-use trinket from your bags. The menu shows any remaining cooldown when you open it. Each slot can hold a separate choice through zone changes, battlegrounds and reloads.

**Left-click or use your usual keybinding** to activate the trinket when ready. Trink keeps a timed trinket equipped for its effect. For example, Mirage Mirror stays in place for 10 seconds. Trink then restores the current rule or default as soon as combat, casting and looting allow. If neither applies, it can restore the item you replaced. Your saved rules stay the same.

Trink reads English **Use** text and checks for a matching player buff. If WoW hides both and Trink has no known duration for the item, it may restore your usual trinket early.

For example, use **Smotts' Compass** outdoors. Trink restores your usual trinket when the search succeeds or its three-minute cooldown starts. A failed attempt leaves the Compass equipped.

To cancel early, right-click the slot and choose **Return to normal**. Manually replacing the item also clears your choice.

### Favourites

With Guardian Talisman or another on-use trinket in your bags, right-click either bar button and click the star beside its name. This saves the favourite for your character immediately. Click the item's name or icon when you want to equip it.

Clicking a star moves that trinket straight to the top of **Favourites** in the open menu. Click again to move it back. When you reopen either slot's menu, favourites appear first and each group is alphabetical. A banked favourite returns to the menu when you collect it.

Favourites get the **TR** badge in your bags, bank and character sheet. Starring an item leaves your auto-equip rules and bank settings alone. Click the star again to remove it from Favourites. The badge stays if the item is also a default or has an active or disabled entry.

## Mounted

Carrot on a Stick starts with **Mounted**. The Desert Rose starts with **Mounted in a desert**. The Rose automatically covers desert areas wherever you can ride, including Zul'Farrak. Under **Where → Only in selected locations** you can choose a smaller set of desert locations. The Rose hides **Raid** and **Battleground** because none of the listed raids or battlegrounds are desert areas. Older custom Rose rules with additional places keep their original behaviour. Choosing **Reset to recommended** removes non-desert places from the draft. Discard your changes to undo the reset.

**Unequip when targeting enemy** is on by default for Carrot on a Stick and The Desert Rose. On each character's first login after upgrading, Trink checks this box for both trinkets, including disabled rules. Disabled rules stay disabled. To opt out for either trinket, untick the box under **Equip when**, then click **Done** and **Save**. Trink remembers your choice.

Targeting a living hostile or neutral unit pauses that rule while you stay mounted. Trink uses the next matching rule, default or previous trinket. Trink also restores your usual boots and gloves if the checked trinket would otherwise be equipped. If you tick only the Rose, targeting an enemy outside a desert leaves Carrot and its riding gear alone.

Clear the target, select a friendly unit or let the target die to re-equip the trinket and riding gear while still mounted. Give the swaps time to finish before attacking. If combat starts, Trink checks the current mount and target again after combat.

## Target

Select a living enemy you can attack before combat. When you switch targets, clear your target or the enemy dies, Trink returns to the applicable rules or defaults as soon as swapping is safe. Allow for the equip cooldown and activate on-use trinkets yourself. Hover over **Equip when** in **Active Trinkets** to see the same summary as the rule editor. Use `/trink status` to check your target.

**Targeting a creature type** applies only to NPCs.

WoW can hide an enemy's creature type, even before combat. Trink uses the type name or ID when either is readable. Type `/trink status` to see when the type is restricted or a slot is paused. For a single encounter, right-click a slot on the bar and choose an on-use trinket from your bags.

Open the trinket's rule, select **Targeting a creature type** under **Combat**, then pick a **Creature type**. Combined choices include **Demon or Undead** and **Naga or Satyr**. You can limit a Target rule to certain places or exclude places. Species rules take priority over broad Humanoid, Beast or Demon rules.

These items get a suggested target when you add them. Existing location rules are preserved. For example, on Chained Essence of Eranikus, **Reset to recommended** changes **Specific places** to **Targeting a Troll** and keeps the listed raids and dungeons as limits. Remove the limits to use it anywhere.

| Target | Recommended trinkets |
| --- | --- |
| Murloc | [Cursed Murloc Eye](https://www.wowhead.com/forever/item=273840/cursed-murloc-eye) |
| Undead | [Lichbane](https://www.wowhead.com/forever/item=275347/lichbane) |
| Troll | [Chained Essence of Eranikus](https://www.wowhead.com/forever/item=10455/chained-essence-of-eranikus) |
| Naga or Satyr | [Highborne Research Tablet](https://www.wowhead.com/forever/item=260205/highborne-research-tablet) |
| Furbolg | [Scented Runewood Brooch](https://www.wowhead.com/forever/item=269741/scented-runewood-brooch) |
| Beast | [Wild God's Favor](https://www.wowhead.com/forever/item=278487/wild-gods-favor), [Wild God's Blessing](https://www.wowhead.com/forever/item=291869/wild-gods-blessing) |
| Demon | [Left Tusk of Umbrinoth](https://www.wowhead.com/forever/item=278990/left-tusk-of-umbrinoth), [Right Tusk of Umbrinoth](https://www.wowhead.com/forever/item=280573/right-tusk-of-umbrinoth) |
| Dragonkin | [Mark of the Red Flight](https://www.wowhead.com/forever/item=282778/mark-of-the-red-flight), [Draconic Infused Emblem](https://www.wowhead.com/forever/item=22268/draconic-infused-emblem) |
| Elemental | [Old Gloomlurker Eye](https://www.wowhead.com/forever/item=278419/old-gloomlurker-eye) |
| Humanoid | [Sayaad Charm](https://www.wowhead.com/forever/item=284231/sayaad-charm), [Royal Seal of Eldre'Thalas (Rogue)](https://www.wowhead.com/forever/item=18465/royal-seal-of-eldrethalas) |
| Mechanical | [Gnomish Universal Remote](https://www.wowhead.com/forever/item=7506/gnomish-universal-remote), [Counterattack Lodestone](https://www.wowhead.com/forever/item=18537/counterattack-lodestone) |

WoW often identifies Murlocs, Trolls, Naga and Furbolgs as Humanoids and Satyrs as Demons. Trink checks known NPC IDs, creature family, race and English names to recognise them. It skips the species rule if it can't identify an enemy. Select one out of combat and type `/trink status` to check its classification and NPC ID when available.

The Brooch also works as a targeting rule for [Blackmaw Behemoth](https://warcraft.wiki.gg/wiki/Blackmaw_Behemoth) and [Elder Shaman Bloodmane](https://warcraft.wiki.gg/wiki/Elder_Shaman_Bloodmane), two Furbolgs classified as Beasts. The Brooch's passive damage can help against a Furbolg already fighting. To charm an eligible Furbolg, activate the Brooch yourself before the target enters combat.

## Active Travel Gear

Open **Active Travel Gear**. Trink automatically finds supported gear in your bags and on your character. Hover over **Gear guide** to browse upgrades, or click to keep it open. Hover over an item to see where to get it, where it works and how it compares with your gear. A tick marks gear you own. See the [speed gear checklist](../docs/travel-speed-gear.md) for all 30 options.

Turn on **Auto-equip travel gear** to use running, swimming and riding gear. If you previously enabled only some activities, Trink keeps that choice and shows it beside the switch. Click **Use all** to include the rest. Click a piece's **Equip when** text to choose which of its bonuses Trink can use and where. Each piece has one row, even if an enchant gives it another use. Click **Save** to apply your changes.

Clear **Active** on an item to move it to **Disabled**. **Auto-bank** starts on for each disabled piece. Clear it before saving to keep that item in your bags. Turning off the travel gear switch keeps each piece in the list and out of the bank. Trink skips equipped items, gear needed to restore your usual outfit and copies it can't tell apart. Enable a banked item to retrieve it, or enable it away from the bank and save to queue pickup.

Choose **Remove** to forget the rule and hide the item. To add it again, drag it onto **Active Travel Gear** or select it under **Add gear...**.

**Speed bonuses** stays below the list and previews Running, Swimming, Mounted and Mounted (deserts). Click a configured trinket icon there to edit its rule. Green bonuses count toward the total. Hover over a grey bonus to see why it was skipped. Change a switch to preview the effect before saving. The preview includes worn trinkets, defaults and enabled rules for trinkets you carry. Location, priority and other conditions still determine what equips.

Hover over a **Gear guide** item to compare the bonuses you can get now with the bonuses you could get with that item. Each row shows only the items that contribute. Enchants and Spurs stay on the original gear. When applying the same upgrade to a new pair would help, the guide shows that result separately.

Carrot on a Stick (3%), Mithril Spurs (4%) and Riding Skill (2%) give 9% together. The Desert Rose adds 7% in a desert for 16% total. An active [Gift of Galloping](https://www.wowhead.com/forever/spell=1289654/gift-of-galloping) adds another 10%. The riding tooltip lists it separately and uses WoW’s measured total.

Trink can also use enchanted boots that never bind. Closing the main window closes Settings and cancels unsaved previews.

- **Running** compares speed enchants, Spry Boots, Arathi Basin boots, Runeblade and The Postmaster. Trink adds eligible local gear such as Grovewalker Treads or Rusthowl's Worn Collar and checks whether two pieces of Blessing of Kalimdor would be faster.
- **Swimming** automatically chooses the fastest available option among [Cloak of Hermitic Bliss](https://www.wowhead.com/forever/item=273084/cloak-of-hermitic-bliss) (+33%), [Azure Silk Belt](https://www.wowhead.com/forever/item=7052/azure-silk-belt) (+15%) and Spry Boots (+8%). The cloak slows running by 25%, so Trink restores your usual cloak first when you leave the water. Combat can delay the swap.
- **Riding** compares boots and gloves, including Xorothian Footwraps and the Wintersaber gloves in Winterspring. In the Plaguelands, Trink also checks for two pieces of Rider of the Plaguelands.

Trink changes back when a bonus stops applying. It borrows occupied slots with identifiable originals, respects manual changes and leaves fishing poles alone. Weapon swaps require proficiency and enough bag space to stow the off hand. Trink remembers both hands across reloads.

**Running rings** stack with boots or the Clasp. Trink chooses up to two eligible rings for your current area and restores each original to its own finger. It leaves empty fingers alone and respects manual changes. In Duskwood, for example, Nightskulker Ring and Predaceous Band can give you an extra 4%. Trink picks one copy of each ring automatically. To use a second Predaceous Band or Swamp Roamer’s Band, drag that copy onto **Active Travel Gear**.

| Ring | Bonus | Where it works |
| --- | ---: | --- |
| Nightskulker Ring | +2% | Duskwood |
| Silverlaine's Family Seal | +2% | Tirisfal Glades, Silverpine Forest, Shadowfang Keep |
| Agamaggan's Clutch | +3% | The Barrens, Thousand Needles, Razorfen Kraul, Razorfen Downs |
| Swamp Roamer's Band | +3% each | Dustwallow Marsh, Swamp of Sorrows |
| Predaceous Band | +2% each | Forest & Grassland |

A shared delay of 1–10 seconds appears below the list when you have usable running or swimming gear. It starts at 2 seconds. Set Hyjal Postal Clasp's delay separately in **Active Trinkets → Movement**. The Clasp beats Minor Speed, while Arathi Basin boots let you keep both combat trinkets equipped.

Trink uses running rules when you run across the surface with Water Walking. Swimming rules apply when WoW reports swimming or submersion. By default, targeting a living hostile or neutral unit restores your usual gear before combat. You can change this for individual running and swimming items. Riding follows your riding trinket target preferences. Running and swimming gear also comes off after 1 second at rest. Trink respects manual changes and waits for combat, casting, looting and flight paths to finish before swapping. Keep your usual gear in your bags so Trink can restore it.

## Movement

**Hyjal Postal Clasp** starts with **While running or swimming**. **Nifty Stopwatch** and **Inverted Stopwatch** start in **Manual** so short runs won't repeatedly trigger their equip cooldowns. Right-click a Trink bar button to equip either when you need it. Existing rules are preserved. To change a Stopwatch rule, click its **Equip when** text and choose **Reset to Manual** or select **While running** under **Activity** to opt in. Click **Done**, then **Save**.

- The delay starts when you begin moving. After **2 seconds** by default, Trink checks that you’re still running or swimming and requests the swap if it’s safe. To change one trinket, adjust **Movement delay** (1–10 seconds) under **Equip when**, then click **Done** and **Save**. The other trinket keeps its own delay.
- The Clasp counts continuous running and swimming.
- The bar updates as soon as Trink confirms the equipped item. If a swap seems slow, type `/trink timing` to see when the timer started, when Trink requested the swap, when WoW showed the item equipped and when the bar updated. Times are relative to the start of movement. Only the latest Movement swap is kept until you log out or reload.
- With **While running** selected, each Stopwatch counts running on land only. Trink skips a Stopwatch on cooldown in your bags. Click it yourself after the equip cooldown. Nifty boosts running for 10 seconds and [Inverted](https://www.wowhead.com/forever/item=278975/inverted-stopwatch) boosts backpedalling for 12 seconds. If you keep running, Trink frees the slot when the boost ends.
- Keep running into or out of the Deeprun Tram and your Movement trinkets stay equipped. Loading screens pause the delay. Walking, flight paths, vehicles and detected transport speeds do not count.
- A stop before the delay expires resets the timer. Once equipped, the trinkets stay on through brief pauses. After **1 second** at rest, Trink restores the usual rules or defaults. Mounting ends Movement immediately.
- Selecting a **living hostile or neutral target** ends Movement immediately and starts restoring your usual rules or defaults. Target before you attack so both swaps can finish before combat. Clearing the target, switching to a friendly unit or leaving a dead enemy selected lets the movement timer start again. Friendly and dead targets do not interrupt an active run or swim.
- Combat resets the timer. Trink waits for combat to end before swapping. If a hunter successfully drops combat with Feign Death, Trink can restore the normal loadout while the hunter is feigning. Actual death and ghost state still block swaps.

## Cleanse

New Luffa rows start on **Cleanse**. To select this rule yourself, choose **When a debuff can be removed** under **Combat**.

If you want Luffa ready whenever you swim, click **Removable debuff** under **Equip when**, select **While swimming**, then click **Done** and **Save**. Trink remembers that choice on future logins.

- **Luffa** matches Bleed on land and in water. It also matches Poison and Disease while swimming.
- **Heart of Noxxion** matches Poison anywhere. Other trinkets can use Cleanse if their tooltip clearly identifies the debuff types they remove from you.
- Use **Where → Only in selected locations** to limit Cleanse to selected places. A matching debuff is always required. Leave the list empty for all locations.

Trink checks your debuffs out of combat and checks again when combat ends. It skips effects due to expire before the trinket is ready, allowing 30 seconds for a new equip and accounting for any remaining cooldown. If two trinkets cover the same poison, only one takes a slot. **Click the trinket to use it.** Once the effect clears, Trink resumes your usual rules and restores the default or displaced item when safe.

Some bleeds have no dispel type. Trink looks for explicit bleeding text in the English debuff tooltip and skips effects it cannot identify.

## Fishing pole reminder

Equipping a fishing pole adds a temporary button to the bar. Hover over it to see your pole and the weapons Trink plans to restore. Left-click to restore them out of combat. Right-click to choose weapons from your bags, then click **Equip**. Each menu entry shows its bag and slot number. You can hover over a choice to check its enchant.

The switch under **Settings → Fishing** controls the pole button and alerts. Use **Button position** to put the pole before Slot 1 or after Slot 2. A vertical bar places it above or below the trinkets. In any layout, hold your drag modifier (Ctrl by default) and drag the pole button to set a **Custom position** without moving the trinkets. Drags save immediately outside Settings. While Settings is open, **Save** keeps the new position and **Cancel** restores the previous one.

**Last equipped weapons** remembers the last pair worn by this character, including a shield or held item. You can switch poles or log out while fishing without losing the pair. Choose **Specified weapons** to reveal both weapon slots. Drag your preferred items into them and click **Save**. Right-click a slot to clear it. A two-handed weapon uses both hands.

Trink checks both hands before starting a restore. If an item is missing or several copies match, use the right-click menu to choose explicitly. If combat or looting interrupts a change between hands, check the off-hand slot and equip the remaining item manually. Trink never removes the pole on its own.

The red border pulses when you target an enemy. Entering combat with the pole equipped shows **Fishing pole equipped!** once per encounter. The sound is off by default. The Fishing tab controls the reminder, flash, warning and sound independently of automatic trinket swaps.

## Chat and commands

Confirmed trinket and travel gear swaps appear together in one chat line with clickable item links. Clear **Report swaps in chat** under **Button Bar → General** to hide these reports.

- `/trink`: open or close the list, asking about unsaved changes when closing.
- **Where am I?** and `/trink where` show your current area and matching biomes and activities.
- `/trink status` adds the map ID, instance details, target type, auto-equip status and both trinket slots. Each slot shows clickable item names with IDs and a separate link if its default differs.
- `/trink off` pauses automatic trinket and gear swaps. `/trink on` resumes them using your choices on both tabs.
- `/trink forget`: leave the current gear equipped and stop managing it until the environment changes.

## First-version limits

The nine mapped biomes are based on [Wowhead's Forever biome guide, updated December 3, 2026](https://www.wowhead.com/forever/guide/biomes-overview-guide). They include listed battlegrounds and dungeons but currently match **English zone, subzone, and instance names**. Zone rules match the main outdoor zone name only, not subzones or instances. Older exact dungeon, raid and battleground rules captured with **Use current place** retain their instance ID. If a place is wrong, use `/trink status` and note the zone, subzone and map/instance IDs for a data correction. Water walking on the surface may not register as swimming or submersion.

A manual trinket change pauses automatic changes for that slot until the environment changes again. Some trinkets have a delay before you can use them after equipping.

## License

Trink is available under the MIT license in `LICENSE`. Bundled libraries keep their separate notices in `Libs/`.
