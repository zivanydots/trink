# Trink v0.2.54

Trink is a standalone WoW Forever addon that swaps trinkets based on target, location, activity and removable debuffs. It works independently of Buff Rag.

## Set up

Copy the `Trink` folder into `Interface/AddOns` in your WoW Forever installation, then restart the game or reload the UI. Type `/trink` to open its list.

The first time you open Trink on a new character, it saves the trinkets you are wearing as the defaults for their respective slots. Empty slots stay empty. Trink leaves existing profiles alone and remembers slots you clear later.

On your first visit, the empty **Enabled** list offers two choices. Click **Load all trinkets from bags** or drag and drop a single trinket into the list. Both methods use the same suggested rules. Bulk loading skips duplicates and defaults and reports any items that did not fit within the 30-rule limit. Review the rules and click **Save**. Once you add a rule or close setup, the bulk loader disappears. The drag-and-drop reminder stays at the bottom of the **Enabled** list as you scroll.

If **Load equipped trinket** finds that the equipped trinket already has a rule, it leaves that rule in place. To move it to a default slot, drag its row there.

On a flight path or while player status values are restricted, left-clicking a filled default toggles only your bags. You can still use your character key to open or close the character sheet yourself.

1. Drop a trinket onto either default panel or click **Load equipped trinket** in an empty slot. Scroll inside the panel to read a long tooltip. Left-click a filled panel to toggle your character sheet and bags. Right-click for trinket options, including **Clear slot**. Dragging a rule onto a default panel moves the former default to the **Disabled** tab. If a default slot is empty, Trink remembers and restores the trinket it displaced.
2. Drag a trinket from your bags into **Auto-equip rules**. The switch beside the heading turns auto-equip on or off. The **Enabled** and **Disabled** tabs on the right change which rows you see. If a trinket was saved as both a default and a rule, v0.2.48 keeps the rule and clears the duplicate default. Dropping a default trinket into the list moves it out of the default slot. Golden Banana and Cleansed Vilebranch Icon start with **Forest & Grassland**. The Desert Rose starts with **Mounted in a desert** and Carrot on a Stick with **Mounted**. Luffa and Heart of Noxxion start with **Cleanse**. Argent Dawn Commission, Seal of the Dawn, and Rune of the Dawn start with the Argent Dawn condition. Hyjal Postal Clasp and Nifty Stopwatch start with **Movement**. Unconfigured rows show **Configure rule...**.
3. Click a rule summary or **Configure rule...** to open the editor. Under **Equip when**, click the white text or gold arrow once. The menu groups available choices under **Location**, **Activity**, **Combat** and **Other**. For example, to change Golden Banana’s biome, choose **In a specific biome**, then pick a value under **Selection**. Closing the menu without choosing leaves your rule unchanged. **Reset to recommended** restores the original recommendation.
4. For a rule based on places alone, choose locations under **Use in**. **Also use in** adds places to an existing rule. For example, Rune of the Dawn covers Western and Eastern Plaguelands, Scholomance and Stratholme. Add Dire Maul under **Dungeon** to include it too. Use **Location restrictions (optional)** to narrow a rule to selected places. Target, riding, Movement and Cleanse still require the matching enemy, activity or debuff. Leave restrictions empty to use the rule everywhere it applies.
5. The location picker starts on **Zone**, followed by **Dungeon**, **Raid** and **Battleground**. Trink hides tabs with no places in a required biome. Type a name, use the dropdown or click **Here** to select the matching tab and fill in your current location. Tick **Exclude** to block the trinket there. Click **Add** to put the place on the list.
   The raid picker lists [WoW Forever's open raids](https://worldofwarcraft.blizzard.com/en-us/forever) — Barrow Deeps, Hyjal Summit and Onyxia's Lair. Older raid selections stay in **Active rules** until you remove them.
6. Check **Active rules**. **Equip** shows when the trinket can equip, **Limit to** narrows where the rule applies and **Exclude** blocks a place. Exclusions take priority. The **X** beside a place removes it even when the recommended rule is locked. Click **Done** and **Save** to keep your changes.

Exact battleground loadouts take priority. Otherwise Trink checks targets first, then dungeons and raids, outdoor zones and Argent Dawn areas, mounted, water, Movement and Cleanse conditions, and finally biomes. When several conditions on one row match, Trink uses the most specific match. Row order breaks ties between available trinkets. Drag the icon, name or rule summary, or use the **Priority** arrows to change that order. Later rows in a condition remain dimmed backups and can win when an earlier item is missing.

New rows use **Auto**. Trink keeps a matching trinket in its current slot when possible. If you reverse two matching Auto rules of equal priority and click **Save**, Trink puts the higher row in Slot 1 and the other in Slot 2. If a temporary rule is active, Trink applies the new order when both trinkets qualify together again.

For a single swap, Auto prefers to replace a passive trinket so your on-use trinket stays ready. This works with defaults and with two equally eligible Auto rules. For example, when you run in a forest, **Hyjal Postal Clasp** replaces **Cleansed Vilebranch Icon** and **Golden Banana** stays equipped. The Icon returns when you stop.

If both trinkets have a Use ability or neither does, a single Auto swap replaces **Slot 2** and keeps **Slot 1** equipped. Two new Auto trinkets fill Slot 1 then Slot 2. Use **Slot** to pin a rule to Slot 1 or 2. Existing pins are preserved. Two pinned rows for the same condition are balanced across the slots.

Cooldown swapping is off by default. Right-click a default trinket and hover over **Swap to on cooldown**. Choose **Off**, **Automatic** or a bag trinket in the side menu. Picking a trinket enables swapping in the same step.

For a rule, click **Equip when**, then click the value under **When on cooldown** to choose **Off**, **Automatic** or a trinket. Both menus show icons and remaining cooldowns. Hover over an item to read its effects. Click **Done** if editing a rule, then **Save**. Cleanse rules and Nifty Stopwatch's Movement rule already manage cooldowns.

- **Choose a trinket** to use it in the same slot even without a matching rule. For example, Trink can equip Zarla's Snack Pouch after Golden Banana's buff ends. If the Pouch is missing, shares the cooldown or is needed in the other slot, Trink falls back to Automatic. Specific battleground loadouts still take priority.
- **Automatic** uses the next matching rule, then the slot's default. If a default is cooling down, Trink prefers that slot for a new Auto rule and keeps the default if nothing matches. Fixed slots still take priority.

Automatic keeps a usable on-use backup equipped when an equal-priority trinket becomes available. For example, while Zarla's Snack Pouch covers Golden Banana's cooldown, running swaps Cleansed Vilebranch Icon for Hyjal Postal Clasp in the other slot. Stopping brings the Icon back without restarting the Pouch's equip cooldown.

To change your pick on the fly, right-click the Trink bar icon and choose **Swap to on cooldown**. This edits the original trinket's choice even while its replacement is equipped. The choice saves immediately unless the main Trink window is open, in which case click **Save** there.

Trink allows 30 seconds for each on-use equip delay and looks for at least five useful seconds with the backup. If the original rule still applies, it can return up to 30 seconds before the cooldown ends. Combat or an active effect can delay the swap. You still activate the trinkets yourself.

Drag from any unused part of a row to reorder it or move it into a default slot. A gold line shows the insertion point in the list; a gold outline marks the default slot under the cursor.

For a Zone rule, type the main outdoor zone name, choose an autocomplete suggestion, or click **Here** while standing in it. **Western Plaguelands** matches only that zone; **WPL** also works as a short name. An existing Commission row using the old suggested Western Plaguelands Zone rule changes to Argent Dawn on its first load of v0.2.35 or later. Existing saved rows retain their rules and added locations when upgraded.

Use the **Enabled** and **Disabled** tabs under **Auto-equip rules** to manage trinkets. Disabled rows keep their clickable **Equip when** summary. Under **Location**, green means **Equipped** or **In bags**, blue means **In bank**, and red means **Missing**. Only missing items appear dimmed on this tab. The **X** removes the row and leaves the item alone.

- **Auto-bank** is on by default for each disabled trinket. Clear it and click **Save** to keep a trinket in your bags. Trink deposits eligible items when you open your character bank or save with it open. For a one-time deposit, click **Store** beside a trinket in your bags while your character bank is open.
- **Enable** a banked trinket and click **Save** to collect it on your next visit. Its Enabled row reads **In bank - pickup queued**. With your character bank open, enabling retrieves it immediately. The row moves to Enabled once the transfer succeeds.
- Transfers run one at a time. Trink checks for a free destination slot and skips deposits of items assigned to an enabled rule or default slot. If the bank or your bags are full, the item stays put. Queued pickups wait for another visit.

On the **Enabled** tab and in the default slots, trinkets you aren't carrying appear dimmed. Trink skips them until you equip them or return them to your bags. You can still disable their rules. When a preferred item is unavailable, its carried backup appears at full brightness.

A small gold **TR** badge with a soft dark edge appears at the top left of each configured trinket in Blizzard's bags, bank and character sheet, including defaults, disabled rows, backups and favourites. The bank updates as you change pages, deposit items or retrieve them. When a mount-speed trinket is configured or equipped, boots with Mithril Spurs and gloves with the Riding Skill enchant receive the same badge. Trink checks the actual enchant: an unenhanced copy of those boots or gloves remains unmarked. The badge updates as items move or Trink settings change and does not block normal item clicks. Clear **Show TR item badges** under **Button Bar → General** to hide all badges. The badge is a reminder. It cannot prevent selling or disenchanting an item.

Inside a battleground with at least one matching, enabled Battleground selection, Trink treats those battleground rows as the active loadout for both slots. A slot without an available battleground trinket uses its default or displaced trinket, or keeps its current item if neither is set. Mounting, swimming and biome changes cannot replace this loadout. A manual trinket change stays paused until you leave that battleground. Battlegrounds without an exact rule continue to use the usual conditions.

The default panels sit next to each other and show each item's tooltip information. Hovering a panel previews the default pair and shows its click controls. Hover a rule's trinket icon to see just that item's stats, effects and status, without equipped-item comparisons. Hovering an override's icon or name highlights its configured pair, including a default trinket that fills the other slot. The matching icons pulse at their actual size, while the Trink bar shows solid preview pictures with a pulsing gold border. The bar preview is labelled **PREVIEW** and disappears when you move away; its buttons and cooldowns continue to use the gear actually equipped.

Trink uses Buff Rag's dark header, gold title, author credit, section dividers, circular portrait and gold reorder arrows. The portrait shows the configured default Slot 1 trinket; when Slot 1 is empty it shows a generic trinket icon. Each default panel also shows a larger, fixed item icon in the top-right corner. Both panels use the height needed by the longer item description, up to the panel's maximum height. A panel's text scroll bar appears only when that description exceeds the maximum height, and starts below the icon. The override list uses the space at its right edge when its scroll bar is hidden, and keeps its drag-and-drop prompt centered in the unused table area.

Trink checks on-use trinkets for self-cleansing and control-breaking effects. It includes verified data for Luffa, Heart of Noxxion and the Greater Insignias, and can recognize other trinkets when their in-game Use text clearly names a self-targeted effect. A **BR** badge marks a supported conditional row or default. It is gold when the saved trinket is linked to Buff Rag v0.2.58.3 or later, and grey when the link needs Buff Rag, an enabled rule, or a Save. Hover for the reason. Once linked and equipped, Buff Rag prepares a secure self-frame icon even when Combat Mode is off. A typed cleanse appears out of combat for a matching debuff; a control breaker stays available as a manual icon. Luffa cleanses Bleed anywhere, plus Poison and Disease while swimming or submerged. Trink asks Buff Rag to refresh after a confirmed supported trinket swap. Neither addon activates the trinket automatically, and a trinket equipped after combat may have an equip cooldown. Ambiguous or unavailable Use text is left unlinked until its effects can be verified.

An **RG** badge on Carrot on a Stick and The Desert Rose reports riding gear found in your bags or equipped: grey means neither piece, amber means one, and gold means both. Hover it to see the Riding Skill enchant and Mithril Spurs icons, each with its name above the exact glove or boot name, or **Not found**. Plain copies of the same boots or gloves do not count. [Mithril Spurs](https://www.wowhead.com/forever/item=7969/mithril-spurs) require Blacksmithing to apply; Trink looks for the finished attachment on any equippable boots and does not use the spurs item. There is no separate gear window or manual selection. While Auto is on, a supported speed trinket is equipped, and you are mounted, Trink equips the detected riding gear one piece at a time. When that trigger ends or Auto turns off, it restores the gear it displaced if the original pieces remain in your bags and you have not changed gear manually. Gear swaps pause during combat, casting, a flight path, or while the cursor holds an item. A manual gear change wins until the mounted state or equipped speed trinket changes. Only these two riding enhancements are supported; items that say they do not stack with similar speed effects are excluded.

Use the bottom-right grip to resize the Trink window. The new default and minimum width is 766px, with 240px for **Equip when**. Widening the window gives about two thirds of the extra space to trinket names and the rest to rule summaries. The controls on the right stay aligned. Characters using the previous 820px default switch to the new width once. Other saved widths, heights and positions are preserved. Water rules read **Swimming and submerged** in that column. The Enabled checkbox comes first, followed by any RG and BR badges. Window size and position are saved for the character. The title bar displays the installed addon version. Hover the **Default trinkets** and **Auto-equip rules** headings for their help text. The red switch beside **Auto-equip rules** turns automatic swaps on or off. With swaps off, you can still edit defaults and manage items on the **Disabled** tab. **Where am I?** is at the bottom left. The cog at the lower right of the title banner opens Trink Settings.

The separate Trink bar shows the two trinkets currently equipped in slots 1 and 2. Click an icon to use that slot's trinket, or assign **Use Trink slot 1** and **Use Trink slot 2** in WoW's **Key Bindings → Trink** category or Trink's button settings. The first assigned key appears at the top right of its icon. Each icon shows its own cooldown, including during combat. Hovering an icon opens Trink's concise item tooltip without WoW's equipped-item comparison. When a mount-speed trinket is equipped, the tooltip shows a breakdown of base movement speed, mount and active riding bonuses, other effects, and the full-speed total. The on-button percentage reads the client's current movement speed four times a second. Both mount and Movement trinkets display the measured percentage. Walking shows its measured lower speed. Large changes count up or down over 0.4 seconds. After stopping, 0% remains for five seconds, fades, and reappears on movement. Trink hides speed on flight paths, in vehicles and during unusually fast transport. Inside the Deeprun Tram, mount bonuses stay hidden. Movement trinkets can show your speed on foot. The equipped item pictures update outside combat; the buttons remain usable and visible when the settings window hides for combat. A temporary hover preview draws above the actual icons without changing the button action. The bar works without Buff Rag.

The cog opens **Trink Settings**. The window adjusts its height to the selected tab. **Save** keeps your changes. **Cancel** or closing the window discards pending changes. The minimap shortcut updates immediately.

**Button Bar** previews layout and icon size changes as you make them. Choose Horizontal, Vertical or Separate and set the icon size from 24 to 64 pixels. Under **Bar frame**, click either picture to preview your equipped icons with or without the shared frame and Trink title. Separate icons keep their individual borders and remember your frame preference for grouped layouts.

Right-click a default trinket or click **Equip when** on a rule to toggle **Show movement speed**. Hyjal Postal Clasp, Nifty Stopwatch, Carrot on a Stick and The Desert Rose each remember their own setting, even when moved between defaults and rules. The mount tooltip still shows the full breakdown. Click **Done** if editing a rule, then **Save**.

Outside combat, hold **Ctrl** and drag an icon to move the bar. In Separate mode each icon moves independently. Choose **Ctrl**, **Shift** or **Alt** under **Drag modifier**. The narrow space above each icon is also draggable.

The gold **TR** minimap icon matches Buff Rag's monogram style. Left-click it to open Trink's main options, middle-click to hide the minimap icon, or right-click to turn conditional trinket swapping off. The **Show minimap icon** checkbox in Trink's Button Bar settings can restore an icon hidden by middle-click.

**Keybindings** assigns keys to slots. **Currently equipped** shows which trinket each key will use. Click the key or **Unbound** beside a slot, then press a key combination. Press **Esc** to cancel or click **X** to clear that slot’s bindings. If another action uses the key, press it again to confirm reassignment. Click **Save** to apply the change.

Changes made in the window take effect while you edit. Click **Save** at the bottom right to keep them; the button is disabled when there is nothing new to save. Closing with unsaved changes offers Save, Don't save, or Cancel. Closing without saving discards rule, default, and Auto changes while keeping the window's size and position. The window hides when combat starts and reopens afterward with your unsaved changes intact.

Trink starts with automatic swapping on, but an empty rule list. It checks the environment when entering an area, dungeon or battleground and equips matching trinkets before combat. Water and mount state are checked once a second; player aura changes also prompt a check. Entering swimming water equips a matching trinket promptly. Leaving water holds Water rules for 1.2 seconds, so a brief jump does not swap your trinkets back and forth. Luffa's Poison and Disease cleanse availability still follows the actual swimming state. Automatic swaps pause throughout a flight path, ignoring the zones crossed, and resume at the destination within the next one-second check. It restores your configured defaults or the displaced items when the rule stops matching. A trinket must be in your bags, or already equipped, to be selected. Trink never activates an on-use effect. If combat prevents a swap, it reevaluates as soon as combat ends.

Trink leaves trinkets and riding gear in place while you are dead or a ghost, then checks the loadout again after resurrection.

If gathering or using a quest object dismounts you, Trink waits until you finish looting before restoring your trinkets and riding gear. You can leave the loot window open as long as you need.

## Equip until used

Outside combat, **right-click either Trink bar button** and choose an on-use trinket from your bags. The menu shows any remaining cooldown when you open it. Each slot can hold a separate choice through zone changes, battlegrounds and reloads.

**Left-click or use your usual keybinding** to activate the trinket when ready. After a confirmed use, Trink restores the current rule or default as soon as combat, casting and looting allow. If neither applies, it can restore the item you replaced. Your saved rules stay the same.

To cancel early, right-click the slot and choose **Return to normal**. Manually replacing the item also clears your choice.

### Favourites

With Guardian Talisman or another on-use trinket in your bags, right-click either bar button and click the star beside its name. This saves the favourite for your character immediately. Click the item's name or icon when you want to equip it.

Starred items appear first the next time you open either slot's menu. Each group is alphabetical. Only available bag items appear in the picker, so a banked favourite returns to the menu when you collect it.

Favourites get the **TR** badge in your bags, bank and character sheet. Starring an item leaves your auto-equip rules and bank settings alone. Click the star again to remove it from Favourites. The badge stays if the item is also a default or has an enabled or disabled row.

## Mounted

Carrot on a Stick starts with **Mounted**. The Desert Rose starts with **Mounted in a desert**. The Rose automatically covers desert areas wherever you can ride, including Zul'Farrak. Under **Location restrictions (optional)** you can choose a smaller set of desert locations. The Rose hides **Raid** and **Battleground** because none of the listed raids or battlegrounds are desert areas. Older custom Rose rules with additional places keep their original behaviour. Choosing **Reset to recommended** removes non-desert places from the draft. Discard your changes to undo the reset.

**Unequip when targeting enemy** is on by default for Carrot on a Stick and The Desert Rose. On each character's first login after upgrading, Trink checks this box for both trinkets, including disabled rules. Disabled rules stay disabled. To opt out for either trinket, untick the box under **Equip when**, then click **Done** and **Save**. Trink remembers your choice.

Targeting a living hostile or neutral unit pauses that rule while you stay mounted. Trink uses the next matching rule, default or previous trinket. Trink also restores your usual boots and gloves if the checked trinket would otherwise be equipped. If you tick only the Rose, targeting an enemy outside a desert leaves Carrot and its riding gear alone.

Clear the target, select a friendly unit or let the target die to re-equip the trinket and riding gear while still mounted. Give the swaps time to finish before attacking. If combat starts, Trink checks the current mount and target again after combat.

## Target

Select a living NPC you can attack before you pull. Trink equips matching trinkets out of combat. When you switch targets, clear your target or the enemy dies, Trink returns to the applicable rules or defaults as soon as swapping is safe. Players and friendly NPCs are ignored. Allow for the equip cooldown and activate on-use trinkets yourself.

WoW can hide an enemy's creature type, even before combat. Trink uses the type name or ID when either is readable. Type `/trink status` to see when the type is restricted or a slot is paused. For a single encounter, right-click a slot on the bar and choose an on-use trinket from your bags.

Open the trinket's rule, select **Targeting a creature type** under **Combat**, then pick a **Creature type**. Choose **Demon or Undead** to use one trinket against either type. You can limit a Target rule to certain places or exclude places. A Murloc or Troll rule takes priority over a general Humanoid rule.

These items get a suggested target when you add them. Existing location rules are preserved. For example, on Chained Essence of Eranikus, **Reset to recommended** changes **Specific places** to **Targeting a Troll** and keeps the listed raids and dungeons as limits. Remove the limits to use it anywhere.

| Target | Recommended trinkets |
| --- | --- |
| Murloc | [Cursed Murloc Eye](https://www.wowhead.com/forever/item=273840/cursed-murloc-eye) |
| Undead | [Lichbane](https://www.wowhead.com/forever/item=275347/lichbane) |
| Troll | [Chained Essence of Eranikus](https://www.wowhead.com/forever/item=10455/chained-essence-of-eranikus) |
| Beast | [Wild God's Favor](https://www.wowhead.com/forever/item=278487/wild-gods-favor), [Wild God's Blessing](https://www.wowhead.com/forever/item=291869/wild-gods-blessing) |
| Demon | [Left Tusk of Umbrinoth](https://www.wowhead.com/forever/item=278990/left-tusk-of-umbrinoth), [Right Tusk of Umbrinoth](https://www.wowhead.com/forever/item=280573/right-tusk-of-umbrinoth) |
| Dragonkin | [Mark of the Red Flight](https://www.wowhead.com/forever/item=282778/mark-of-the-red-flight), [Draconic Infused Emblem](https://www.wowhead.com/forever/item=22268/draconic-infused-emblem) |
| Elemental | [Old Gloomlurker Eye](https://www.wowhead.com/forever/item=278419/old-gloomlurker-eye) |
| Humanoid | [Sayaad Charm](https://www.wowhead.com/forever/item=284231/sayaad-charm), [Royal Seal of Eldre'Thalas (Rogue)](https://www.wowhead.com/forever/item=18465/royal-seal-of-eldrethalas) |
| Mechanical | [Gnomish Universal Remote](https://www.wowhead.com/forever/item=7506/gnomish-universal-remote), [Counterattack Lodestone](https://www.wowhead.com/forever/item=18537/counterattack-lodestone) |

WoW often identifies Murlocs and Trolls as Humanoids. Trink checks known NPC IDs, creature family, race and English names to recognise them. Some named enemies may be missing. Select one out of combat and type `/trink where` to check its classification and NPC ID when available.

## Movement

Drag **Hyjal Postal Clasp** or **Nifty Stopwatch** into the rule list. Both start with **Movement**. To set it on an existing row, open **Equip when**. Under **Activity**, choose **While running or swimming** for the Clasp or **While running** for the Stopwatch. Add places under **Location restrictions (optional)** to limit where the rule applies. Exact battleground loadouts keep priority.

- The delay starts when you begin moving. After **2 seconds** by default, Trink checks that you’re still running or swimming and requests the swap if it’s safe. To change one trinket, adjust **Movement delay** (1–10 seconds) under **Equip when**, then click **Done** and **Save**. The other trinket keeps its own delay.
- The Clasp counts continuous running and swimming.
- The bar updates as soon as Trink confirms the equipped item. If a swap seems slow, type `/trink timing` to see when the timer started, when Trink requested the swap, when WoW showed the item equipped and when the bar updated. Times are relative to the start of movement. Only the latest Movement swap is kept until you log out or reload.
- The Stopwatch counts running on land only. Trink skips it while it is on cooldown in your bags. Click it yourself after the equip cooldown. Trink frees the slot when the 10-second boost ends, even if you keep running.
- Keep running into or out of the Deeprun Tram and your Movement trinkets stay equipped. Loading screens pause the delay. Walking, flight paths, vehicles and detected transport speeds do not count.
- A stop before the delay expires resets the timer. Once equipped, the trinkets stay on through brief pauses. After **1 second** at rest, Trink restores the usual rules or defaults. Mounting ends Movement immediately.
- Selecting a **living hostile or neutral target** ends Movement immediately and starts restoring your usual rules or defaults. Target before you attack so both swaps can finish before combat. Clearing the target, switching to a friendly unit or leaving a dead enemy selected lets the movement timer start again. Friendly and dead targets do not interrupt an active run or swim.
- Combat resets the timer. Trink waits for combat to end before swapping. If a hunter successfully drops combat with Feign Death, Trink can restore the normal loadout while the hunter is feigning. Actual death and ghost state still block swaps.

## Cleanse

New Luffa rows start on **Cleanse**. To select this rule yourself, choose **When a debuff can be removed** under **Combat**.

If you want Luffa ready whenever you swim, click **Removable debuff** under **Equip when**, select **While swimming or submerged**, then click **Done** and **Save**. Trink remembers that choice on future logins.

- **Luffa** matches Bleed on land and in water. It also matches Poison and Disease while swimming or submerged.
- **Heart of Noxxion** matches Poison anywhere. Other trinkets can use Cleanse if their tooltip clearly identifies the debuff types they remove from you.
- Use **Location restrictions (optional)** to limit Cleanse to selected places. A matching debuff is always required. Leave the list empty for all locations.

Trink checks your debuffs out of combat and checks again when combat ends. It skips effects due to expire before the trinket is ready, allowing 30 seconds for a new equip and accounting for any remaining cooldown. If two trinkets cover the same poison, only one takes a slot. **Click the trinket to use it.** Once the effect clears, Trink resumes your usual rules and restores the default or displaced item when safe.

Some bleeds have no dispel type. Trink looks for explicit bleeding text in the English debuff tooltip and skips effects it cannot identify.

## Fishing pole reminder

Equipping a fishing pole adds a temporary button to the bar. Hover over it to see your pole and the weapons Trink plans to restore. Left-click to restore them out of combat. Right-click to choose weapons from your bags, then click **Equip**. Each menu entry shows its bag and slot number. You can hover over a choice to check its enchant.

The switch under **Settings → Fishing** controls the pole button and alerts. Use **Button position** to put the pole before Slot 1 or after Slot 2. A vertical bar places it above or below the trinkets. In any layout, hold your drag modifier (Ctrl by default) and drag the pole button to set a **Custom position** without moving the trinkets. Drags save immediately outside Settings. While Settings is open, **Save** keeps the new position and **Cancel** restores the previous one.

**Last equipped weapons** remembers the last pair worn by this character, including a shield or held item. You can switch poles or log out while fishing without losing the pair. Choose **Specified weapons** to reveal both weapon slots. Drag your preferred items into them and click **Save**. Right-click a slot to clear it. A two-handed weapon uses both hands.

Trink checks both hands before starting a restore. If an item is missing or several copies match, use the right-click menu to choose explicitly. If combat or looting interrupts a change between hands, check the off-hand slot and equip the remaining item manually. Trink never removes the pole on its own.

The red border pulses when you target an enemy. Entering combat with the pole equipped shows **Fishing pole equipped!** once per encounter. The sound is off by default. The Fishing tab controls the reminder, flash, warning and sound independently of automatic trinket swaps.

## Chat and commands

Confirmed trinket and riding gear swaps appear together in one chat line with clickable item links. Clear **Report swaps in chat** under **Button Bar → General** to hide these reports.

- `/trink`: open or close the list, asking about unsaved changes when closing.
- **Where am I?**, `/trink status` and `/trink where` report your location, biome matches, target type and clickable trinket names with item IDs. Each slot lists the equipped item first and shows a separate link if its default differs.
- `/trink on` or `/trink off`: enable or disable environment rules. Off restores defaults or displaced trinkets.
- `/trink forget`: leave the current gear equipped and stop managing it until the environment changes.

## First-version limits

The nine mapped biomes are based on [Wowhead's Forever biome guide, updated December 3, 2026](https://www.wowhead.com/forever/guide/biomes-overview-guide). They include listed battlegrounds and dungeons but currently match **English zone, subzone, and instance names**. Zone rules match the main outdoor zone name only, not subzones or instances. Older exact dungeon, raid and battleground rules captured with **Use current place** retain their instance ID. If a place is wrong, use `/trink where` and note the zone, subzone and map/instance IDs for a data correction. Water walking on the surface may not register as swimming or submersion.

A manual trinket change pauses automatic changes for that slot until the environment changes again. Some trinkets have a delay before you can use them after equipping.

## License

Trink is available under the MIT license in `LICENSE`. Bundled libraries keep their separate notices in `Libs/`.
