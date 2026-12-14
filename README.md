# CCamy — CC:Tweaked Automation Controller

Interactive crafting, inventory routing, and looping action-queue controller for CC:Tweaked computers and touch monitors.

## Installation (CC:Tweaked)

Copy `install_fixed.lua` to a CC:Tweaked computer, run `install_fixed`, then reboot or run `/automation/main.lua` (or `/automation/main.lua left` for a touch monitor, replacing `left` with its peripheral name).

Installation backs up replaced programs to adjacent `.bak` files. Existing recipes and queued jobs live in `/automation/data` and survive reinstalling.

## Features

### Crafting & Recipe Editor

- If a recipe lacks ingredients at the stock check, the queue skips that craft before loading the machine and tries it again on the next lap.
- For a vanilla Minecraft crafter, choose **Vanilla-Crafter (3x3)** after the ingredient preview and select the inventory once. The editor maps the grid to slots 1–9 in row order; smaller grids use the top-left corner. Use **Felder einzeln zuordnen** for Create assemblies or custom inventories.
- **New recipe** opens a 3×3 grid on first use. Tap a field to choose and place the first ingredient, then tap other fields to reuse it. **Zutat** changes the ingredient. **Weiter** previews quantities and guides you through connecting each occupied field to its physical crafter, counting rows from the top and columns from the left. With the keyboard use arrows and Enter to paint, `Z` to choose ingredients, `W` to continue, and `M` for more tools.
- Choose **Zuordnung merken** to name and reuse the machine. On your next recipe, **Gespeicherte Maschine** restores its dimensions, slots, and pulse settings. **Mehr** contains the eraser, resizing, cell mapping, and importing ingredients from the machine. Saved recipes and queued jobs retain their own setup snapshot.
- **Craft recipe** fills empty target inventories or pulses a fully loaded recipe with exactly one matching item in each required slot. Extra, different, or missing items in a loaded recipe stop the job. After the pulse ends, CCamy waits four ticks by default (adjustable in the action editor) and checks that all target inventories are empty. If any still contain items, the queue stops at that craft job.
- **Edit recipe relay** changes the device, side, and pulse duration for future jobs from a saved recipe. Requeue existing jobs to apply the change. Use **Redstone / Create control → Pulse** to test an output directly. Choose **All sides** to pulse all six outputs on the selected device. Pulse starts by setting the selected outputs low, then raises them briefly and sets them low again.

### Inventory Transfers

- Item selection and queued transfers show the inventory's display name, including custom names when available (older jobs use a readable name derived from the stored item ID).
- Transfers operate on one selected item type: choose `1::1` for one source and destination, `1::n` to fill several destinations from one source, `n::1` to collect from every other inventory, or `n::m` to choose both sets.
- In a multi-selection, Enter or a tap toggles an inventory; selected rows are green and numbered in selection order, confirmed with **Done**.
- Pick destinations in fill order — each receives as much as it accepts before the next is tried. The default limit choice is **No** (move everything that fits); **Yes** caps the whole job at 64 items.

### Action Queue & Fuzzy Search

- The queue marker `>` shows the next job while idle and the current job while running. Use Left/Right in the dashboard or **Action queue → Set next job** to choose a starting position.
- **Start queue** starts at the marker and repeats the entire queue, wrapping from the last job to the first. Press Enter on **Stop queue** while running to finish the current job and pause before the next; all jobs remain available for replay. Rebooting resets the marker to the first job.
- Changes to the working queue are saved automatically. Use **Action queue → Save queue as** to keep a named copy, and **Load saved queue** to restore one (loading starts at the first job; changes to the working queue leave named copies intact until explicitly overwritten).
- Fuzzy search matches any ordered sequence of letters from an action's full name (for example, `crc` finds **Craft recipe**). Use Up and Down to select a result, Backspace to edit the search, and Enter to open the selected action; the footer shows its full name. The action editor shows fields on the left and values or choices on the right. Use Left/Right to switch panes and Up/Down, Page Up/Down or the mouse wheel to scroll. On touch monitors, tap a column header to page through its list. Choose **Enqueue** (F2) or **Run** (F3) for a new job — the right pane previews queued jobs in execution order, and **Action queue** lets you edit a job, set the next job, or remove an entry. With a queue row focused, Enter or a second tap opens its editor directly. Save (F2) replaces that job in place. Escape or Cancel discards the draft. A craft job has its own recipe snapshot, relay settings, and check delay.

### Touch & Keyboard Controls

- On a touch monitor, pass its peripheral name (e.g. `/automation/main.lua left`); on the computer, use the mouse.
- Tap a queue row to mark it, then tap **[Del]** in the Queue header to remove it (the Delete key also removes the marked job while idle).
- Tap an action to select it and tap the selected action to open it; tap a pane heading to page through a long list. The bottom two rows show the selection and a short description. Search and text or number entry use the keyboard.

## Development & Testing

Edit the controller modules in `src/automation/` and the boot entry in `src/startup.lua`, then refresh the standalone installer and run the test suite:

```sh
python3 tools/build.py
lua tests/recipe_editor.lua
lua tests/action_editor.lua
```

The historical `install.lua` and standalone `router.lua` are separate entry points.

## License

Licensed under the [MIT License](LICENSE).
