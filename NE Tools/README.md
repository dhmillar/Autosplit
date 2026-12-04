# NE Tools (Night Eternal Tools) 1.2.24

Hold **Ctrl** and **left-click or right-click** a stack in your bags. NE Tools opens a quantity window filled with the number of items currently in that stack. Change the number if desired, then click **Split** (or press Enter).

The quantity is the number of individual items to separate, not the size of each new stack:

| Original stack | Quantity entered | Result | Empty slots needed |
| --- | --- | --- | --- |
| 20 | 20 | Twenty stacks of one | 19 |
| 20 | 2 | Two stacks of one, with 18 left in the original | 2 |
| 20 | 1 | One stack of one, with 19 left in the original | 1 |

For a full split, the final item stays in the original slot. The default quantity is the selected stack's current count, even when the item's maximum allowed stack size is higher.

## Install

Target: **WoW Retail 12.1.7**, interface **120107**. Supports Blizzard's combined and individual bags and Baganator's live inventory buttons. Classic and other inventory replacements are not qualified.

Extract `dist/NE-Tools-1.2.24.zip` into your WoW Retail `Interface/AddOns` folder. The result must be:

```text
World of Warcraft/_retail_/Interface/AddOns/Autosplit/Autosplit.toc
World of Warcraft/_retail_/Interface/AddOns/Autosplit/Autosplit.lua
World of Warcraft/_retail_/Interface/AddOns/Autosplit/Engine.lua
World of Warcraft/_retail_/Interface/AddOns/Autosplit/RaidEngine.lua
World of Warcraft/_retail_/Interface/AddOns/Autosplit/RaidGiveaway.lua
World of Warcraft/_retail_/Interface/AddOns/Autosplit/RaidWindow.lua
World of Warcraft/_retail_/Interface/AddOns/Autosplit/Icon.tga
```

Start WoW and enable **NE Tools** in the AddOns list. If WoW was already running when you added the new folder, restart the game to discover the addon.

## Minimap button and raid giveaway

Click the circular **NE** minimap button to open **General**. The bag and giveaway tools are under **Autosplit**. Drag the minimap button to reposition it. Under General, you can hide the button or reset its position. The Autosplit tab contains bag splitting, giveaway controls, Remaining players and Unconfirmed. Use /netools to reopen the menu if the button is hidden.

The menu shows your backpack and equipped bags, including empty slots and stack counts. Click an item in this view, or drag an item from your bags into the giveaway selection slot. Dropping selects a template and returns the actual item to your bags. Selection enables the giveaway. Use **Pause giveaway** or **Clear item** to stop it; these controls retain recipient history. Ctrl-clicking a stack in the bag view opens the original quantity dialog.

The **Quantity** field beside the selected item defaults to **1**. Change it to a positive whole number to give that many per eligible raid member. Valid edits are saved automatically and survive reloads; choosing a different item resets the quantity to 1. Invalid or blank input pauses automatic offers until corrected. Quantity cannot be changed during a trade.

When a member of your **current raid** opens trade, NE Tools either prepares **exactly the number in the Quantity box** or stops. It never picks up an entire pre-existing multi-item source stack for a giveaway, even if its size matches the box. It leaves at least one item in every multi-item source. A verified singleton can be used directly. For example, with Quantity 3 and a stack of 20, it verifies the isolated three items in a free general bag slot and leaves 17. Staged amounts can span up to six trade slots; if too few items can safely be separated, nothing is offered. Check your cursor and bags if preparation stops.

It never initiates trades, gives money, offers more than the requested quantity, or adds items to a trade that already contains outgoing items or gold. Other players do not need the addon. Every outgoing trade slot must acknowledge its exact count before the next source is touched. Missing acknowledgement times out without a retry; an incorrect outgoing quantity cancels that same trade. If preparation is interrupted, check the trade, cursor, and any isolated stack before continuing. Foreign cursors are never cleared automatically.

**Finish the trade using Blizzard's Trade button and any confirmation Blizzard displays.** Current Retail uses a restricted trade acceptance API and secure confirmation UI; NE Tools automates item placement and recipient tracking, and does not call or bypass the protected acceptance step. See the [secure transfer API](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecureTransferDocumentation.lua) and [Blizzard confirmation UI](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SecureTransferUI/Blizzard_SecureTransferUI.lua).

Each recipient's character GUID is tracked **once per local raid night**, shared across all giveaway item selections, quantities, and raid roster changes for your distributing character. A night resets at **6 a.m. local computer time**, so crossing midnight does not permit repeats. Joining another raid the same night also preserves the no-repeat record. The selected item, quantity, enabled state, minimap position, and recipient ledger are retained through normal reloads and relogs through `AutosplitCharDB` (per character), at WoW's normal save boundaries. This is not crash-proof disk persistence. Seven recent nights are retained.

The menu defaults to **Remaining players**, a live list of eligible members in your current raid who have not received a giveaway tonight. Players disappear after confirmed delivery or when they leave the raid. The saved ledger still prevents a repeat giveaway, even after a reload or an item change. Pending or uncertain trades are kept out of the remaining list; see **Unconfirmed**.

The **Unconfirmed** tab separately shows pending or uncertain attempts, including the captured recipient and requested amount, without claiming delivery. Completed history requires a server trade-complete message and closure of the same trade session. It uses the accepted outgoing-item snapshot when available; otherwise an unchanged verified offer and an exact bag decrease must both corroborate the server message. An uncertain attempt still blocks another giveaway that night. Acceptance or a bag decrease alone never establishes success. A reported cancellation can release its reservation after settlement when no item was lost (up to five seconds); otherwise missing or conflicting evidence remains unconfirmed and blocks repeats that night. No old uncertain record is retroactively marked delivered. Bound items, including temporarily tradable bound raid loot, are excluded from this giveaway feature.

Trading and stack splitting share a cursor guard so they cannot run simultaneously. Automation is paused during combat. Closing the bag menu does not pause an enabled giveaway.

## Behavior

- Loads automatically; there is no always-visible window or setup requirement.
- Uses only carried inventory, including compatible reagent/specialty bags. It does not split bank, warbank, guild bank, mail, or cached inventories of other characters.
- Checks all needed empty slots before starting. It never deliberately fills existing stacks, swaps items, or makes room by moving unrelated items.
- Waits for each move to be confirmed before separating the next item. Avoid sorting or moving inventory until it finishes.
- Splitting is unavailable during combat and stops if combat starts, the original stack changes, or a destination changes. Closing the popup or pressing Escape stops the queue. Items already separated remain where they are.
- If WoW refuses a move, an item can remain on your cursor. Place it safely into your bags before trying again.
- `/as` or `/autosplit` opens the bag/giveaway menu. `/autosplit stop` cancels an active split queue.
- Ctrl-clicking a stack takes priority over the usual Ctrl-click action for supported inventory buttons. Other clicks retain their original handlers.

There are no external runtime dependencies or continuously running update loops. Timers run only during stack splitting, verified giveaway preparation, brief trade settlement, or minimap dragging. The bag grid is refreshed only while visible; a hidden, idle menu performs no inventory scans.

## Validation

The Lua 5.1 regression suites cover bag splitting, the raid engine, UI behavior, and asynchronous giveaway events. The new regressions cover delayed/missing split and trade acknowledgements, incorrect amounts, full bags, staging locks and races, metadata/GUID changes, cancellation after acceptance, event ordering, simultaneous same-item inventory, actual-quantity discrepancies, identity/night persistence, duplicate events and interrupted reloads.

These are simulated tests; actual WoW interaction and taint behavior still need an in-game check. Suggested check: try 2 of 20, then a full split; repeat with both mouse buttons and confirm ordinary clicks. For any owner-performed giveaway check, first leave a free general-bag slot, select a cheap tradable stack of 20 and verify Quantity 1 offers one and leaves 19. Cancel and retry with Quantity 3 to verify three are offered and 17 remain. Complete a trade, verify the recipient disappears from Remaining players and is not listed as Unconfirmed, and reopen trade to check no repeat is added. Also check a cancelled trade becomes eligible again after settlement.

For developers, run `tests/run_tests.py` with Python and the `lupa` package (its Lua 5.1 runtime), or execute each `tests/*_spec.lua` from the addon root using Lua 5.1. `python build.py` recreates the installable ZIP.

API and bag-button behavior were checked against the [WoW UI source](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua), [container API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua), and [trade UI](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/TradeFrame.lua). Baganator integration was checked against its locally installed API and button templates.

## Sszorak Map

Open **NE Tools → Raid Tools → Sszorak Map** (off by default), or reopen it with **/netools sszorak**. When enabled, the map opens on login and reload unless you closed it with X. Reopen with /ne sszorak or Open Map. This is an assignment map, not a live player locator. Press /ne to open NE Tools, or /ne sszorak for the map. The raid leader and assistants can edit the roster, which fills the 20 numbered Mythic spots, with empty spots visible. Drag a player name onto one of the fixed circles. Dropping on an occupied circle swaps the assignments. A filled circle uses its assigned player's class color. Raids with more than 20 must reduce their roster before assigning or sharing spots. Map labels shorten to 4–7 characters as the map shrinks. The roster and hover tooltip keep full names. Use **Save Layout** and enter a name in the separate dialog to keep the layout and send a copy to current raid members running 1.2.15 or later. **Load Layout** opens your own and shared saves. Use the **X** beside a layout to delete just your copy after confirming; the map and the raid's copies stay intact. Saved layouts restore every assigned spot and its saved player name and class color, even outside a raid. Older layouts may show Unknown player when no character information is available. **Verify** checks a complete current raid roster and clears only players who are no longer in it, without touching named saves. **Sync Roster** explicitly fills empty or vacated spots without moving returning raiders.

Use **Share / Update** before the pull to save and send the complete layout to the current raid. Updated NE Tools clients get a local notice the first time and can view the shared layout with **/netools sszorak** without turning on editing. In view mode your own spot is fully visible with a gold outline; other circles and names are 30% transparent by default. Use **Other player transparency** in the map gear to adjust it from 0% to 100%. The raid leader or an assistant can send another update after adjusting spots or after members join; raid members without assist privileges are view-only. A named save sends the saved copy without changing anyone else's live view. **Share / Update** sends the live assignments separately.

The borderless map opens at 60% with 13 pt names by default. At smaller sizes the map uses abbreviated labels. Raid leaders and assistants use **Edit** in the right panel; **Done Editing** returns to view mode. Use the gear in the top-right of the map for personal sizing controls. Only raid leaders and assistants see the roster and assignment controls. **Map size** ranges from 35% to 130% and applies after releasing the slider and **Name size** adjusts the names independently. Use **Unlock** to drag the title bar and **Lock** to keep it in place. Mode, size and placement are saved per character. Everyone needs 1.2.7 or later to receive assistant-published updates.

Arena and boss artwork: World of Warcraft (Blizzard Entertainment). The arena image is aligned to the raid leader's reference. Clean arena source: [Sidestreet Sloots](https://www.sidestreetsloots.com/raid-guides/venomous-abyss/sszorak), which credits Blizzard game assets via Raidstrats.

## Twin Fangs Map

Open **Raid Tools → Twin Fangs Map** or type /ne twinfangs. Leaders and assistants can drag raid members onto five numbered circles under Edit. Use Edit Circles or hold Shift while dragging a circle to move the spot itself. Saved layouts and raid sharing include the circle positions. Share / Update works outside Edit mode for raid leaders and assistants. Circle Scale adjusts only the local preview; assignments are placed manually and are never cleared by roster changes. Twin Fangs layouts and sharing are separate from Sszorak. The optional **AoE fear or stun** checkbox filters the sidebar. Confirmed players sort first; a question mark means the class or race can bring an eligible ability but their current talents are unverified. NE Tools 1.2.36 reports both fears and stuns; 1.2.35 reports stuns only. It never hides or changes assigned spots on the map.

### Twin Fangs spell audit (Retail Midnight 12.1.5)

The filter checks the current build for a learned PvE multi-target stun or fear. It does not check cooldowns, range, boss immunity, or whether a player has actually used the spell.

| Class | Qualifying abilities |
| --- | --- |
| Warrior | Shockwave; Intimidating Shout; Storm Bolt with Storm Bolts (Mountain Thane) |
| Warlock | Shadowfury; Howl of Terror; Summon Infernal's landing impact (Destruction) |
| Monk | Leg Sweep |
| Shaman | Capacitor Totem, including Enhancement when learned |
| Demon Hunter | Chaos Nova; Sigil of Misery (fear aura); Void Nova (Devourer); the active Metamorphosis landing (Havoc) |
| Death Knight | Frostwyrm's Fury (Frost) |
| Hunter | Binding Shot (tether must trigger) |
| Evoker | Deep Breath or Breath of Eons with Terror of the Skies |
| Priest | Psychic Scream |
| Any eligible class | Tauren War Stomp; Highmountain Tauren Bull Rush |

Rogue Blind, Druid Roar and roots, Mage disorients/roots, and Paladin Blinding Light are not eligible. Retribution Wake of Ashes stuns demons and undead only and is not a general Twin Fangs stun. A racially granted stun can still qualify a character on any eligible class. Single-target stuns or fears and PvP-only variants do not count.

Game references: [Blizzard Midnight class notes](https://worldofwarcraft.blizzard.com/en-us/news/24244455/), [Blizzard Mountain Thane talent overview](https://worldofwarcraft.blizzard.com/en-us/news/24038519), [Blizzard racial overview](https://worldofwarcraft.blizzard.com/en-gb/news/21498532/pre-purchase-battle-for-azeroth-now). Client spell records: [Frostwyrm's Fury 279302](https://www.wowhead.com/ptr-2/spell=279302/frostwyrms-fury), [Infernal 1122](https://www.wowhead.com/spell=1122/summon-infernal), [Void Nova 1234195](https://www.wowhead.com/spell=1234195/void-nova), [Metamorphosis 191427](https://www.wowhead.com/ptr-2/spell=191427/metamorphosis), [Terror of the Skies 371032](https://www.wowhead.com/ptr-2/spell=371032/terror-of-the-skies), [Bull Rush stun effect 255723](https://www.wowhead.com/spell=255723/bull-rush). The [Sigil of Misery client record](https://www.wowhead.com/ptr-2/spell=207685/sigil-of-misery) shows its Fear aura.

## Raid Roster

Open NE Tools > Raid Roster and enable the list. Click the gear to search current guild members, add a character, or remove the selected row. The minimize button folds the window into the RR icon. Click RR to restore. Your selections are saved per guild on this computer. The public addon does not include any roster or connect to ATTBOT.
Set Raid Hours in the Raid Roster tab (PC local time). Defaults: Monday, Tuesday and Thursday 8:15-10:30 p.m. An offline member's Last Seen time is the last in-game presence the addon observed during those hours, including while minimized; it is not an attendance mark or a guessed logout time.
Drag the roster's lower-right corner to resize it. The expanded roster and minimized RR icon keep independent positions. Retail guild presence is read through the client's Communities roster, with a fallback to the older guild roster.
Use the mouse wheel or scrollbar for the single continuous raid roster. Guild members with known presence show Online or Offline; a disconnected or ambiguous feed never invents an offline result. Verified names carry their realm automatically.

Raid Roster settings: **Send** shares only the selected WoW character names with your guild through addon messages. Guildmates with Raid Roster enabled see a Yes/No popup naming the sender. Yes adds missing entries without replacing their roster. No or Escape closes the offer without saving anything. If a popup cannot open, recipients can review the offer in roster settings.

Raid Roster settings: **History** shows who was seen online or only observed offline in the last 31 local calendar days, including today. It tracks while Raid Roster is enabled, even if minimized. It cannot recover earlier days or logins while the game or addon was off, and does not record Discord attendance or total session duration.

The calendar opens on the most recent completed scheduled raid. Raid duration counts bounded intervals between consecutive verified online observations, not playtime while the addon was off. Previous observations remain, but older durations cannot be reconstructed.
