# NE Tools for WoW Retail

<img src="assets/ne-tools-icon.png" alt="NE Tools moon icon" width="96">

NE Tools (Night Eternal Tools, formerly Autosplit) breaks a stack into individual items with Ctrl-click and helps hand out a chosen quantity to each eligible raid member once per raid night. You still review and accept each trade through Blizzard's UI.

## Install

- **WowUp:** Select your World of Warcraft Retail client. Under **Get Addons > Install from URL**, paste https://github.com/dhmillar/NE-Tools.
- **Manual:** Download the installable ZIP from [Releases](https://github.com/dhmillar/NE-Tools/releases/latest) and extract it into your Retail Interface/AddOns folder. Keep the Autosplit folder intact. Do not use GitHub's automatically generated source ZIP.

For WoW Retail 12.1.5 (interface 120105). Supports Blizzard's bags and optional Baganator integration, not Classic or Forever. The source folder is named **NE Tools**. The release ZIP keeps the internal WoW addon ID **Autosplit** so WowUp upgrades the existing install and character settings stay in place.

Click the NE minimap button to open General, or use /ne, /netools, or /as to toggle the window. The General tab controls the minimap button; bags and raid giveaway are under Autosplit. Existing installs keep their settings and trade history. See the [user guide](NE%20Tools/README.md) for controls, safety checks and trade limitations.

## Build and test

Run tools/New-Release.ps1 in PowerShell to create the installable archive in dist. From the NE Tools source folder, the Lua 5.1 regression specs in ../tests exercise the splitting, raid, and UI logic with simulated inventory and trade events.

## Sszorak Map

Open **NE Tools → Raid Tools → Sszorak Map** (off by default), or reopen it with **/netools sszorak**. When enabled, the map opens on login and reload unless you closed it with X. Reopen with /ne sszorak or Open Map. This is an assignment map, not a live player locator. Press /ne to open NE Tools, or /ne sszorak for the map. The raid leader and assistants can edit the roster, which fills the 20 numbered Mythic spots, with empty spots visible. Drag a player name onto one of the fixed circles. Dropping on an occupied circle swaps the assignments. A filled circle uses its assigned player's class color. Raids with more than 20 must reduce their roster before assigning or sharing spots. Map labels shorten to 4–7 characters as the map shrinks. The roster and hover tooltip keep full names. Use **Save Layout** and enter a name in the separate dialog to keep the layout and send a copy to current raid members running 1.2.15 or later. **Load Layout** opens your own and shared saves. Use the **X** beside a layout to delete just your copy after confirming; the map and the raid's copies stay intact. Saved layouts restore every assigned spot and its saved player name and class color, even outside a raid. Older layouts may show Unknown player when no character information is available. **Verify** checks a complete current raid roster and clears only players who are no longer in it, without touching named saves. **Sync Roster** explicitly fills empty or vacated spots without moving returning raiders.

Use **Share / Update** before the pull to save and send the complete layout to the current raid. Updated NE Tools clients get a local notice the first time and can view the shared layout with **/netools sszorak** without turning on editing. In view mode your own spot is fully visible with a gold outline; other circles and names are 30% transparent by default. Use **Other player transparency** in the map gear to adjust it from 0% to 100%. The raid leader or an assistant can send another update after adjusting spots or after members join; raid members without assist privileges are view-only. A named save sends the saved copy without changing anyone else's live view. **Share / Update** sends the live assignments separately.

The borderless map opens at 60% with 13 pt names by default. At smaller sizes the map uses abbreviated labels. Raid leaders and assistants use **Edit** in the right panel; **Done Editing** returns to view mode. Use the gear in the top-right of the map for personal sizing controls. Only raid leaders and assistants see the roster and assignment controls. **Map size** ranges from 35% to 130% and applies after releasing the slider and **Name size** adjusts the names independently. Use **Unlock** to drag the title bar and **Lock** to keep it in place. Mode, size and placement are saved per character. Everyone needs 1.2.7 or later to receive assistant-published updates.

Arena and boss artwork: World of Warcraft (Blizzard Entertainment). The arena image is aligned to the raid leader's reference. Clean arena source: [Sidestreet Sloots](https://www.sidestreetsloots.com/raid-guides/venomous-abyss/sszorak), which credits Blizzard game assets via Raidstrats.

## Twin Fangs Map

Open **Raid Tools → Twin Fangs Map** or type /ne twinfangs. Leaders and assistants can drag raid members onto five numbered circles under Edit. Use Edit Circles or hold Shift while dragging a circle to move the spot itself. Saved layouts and raid sharing include the circle positions. Share / Update works outside Edit mode for raid leaders and assistants. Circle Scale adjusts only the local preview; assignments are placed manually and are never cleared by roster changes. Twin Fangs layouts and sharing are separate from Sszorak. The optional AoE CC only checkbox filters the sidebar using learned spell information reported by updated NE Tools clients. It never hides or changes assigned spots on the map.
