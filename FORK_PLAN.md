# Fork: native pickers replacing fuzzel

Fork of `caelestia-dots/shell`, paired with the CLI fork at `../caelestia-cli`. Status: implemented and tested in a nested headless Hyprland. Not yet wired into the NixOS config.

## What fuzzel did, and what replaces it

The shell never used fuzzel. The CLI did, in three commands. Each now opens a launcher mode in the running shell:

| Command | Before | Now |
| --- | --- | --- |
| `caelestia emoji pick` / `pick-all` | fuzzel over the emoji list | launcher `>emoji ` mode: every emoji, emoticon and Unicode character |
| `caelestia clipboard pick` | fuzzel over `cliphist list` | launcher `>clipboard ` mode: Enter copies |
| `caelestia clipboard delete` | fuzzel, then `cliphist delete` | `>clipboard ` in delete mode: Enter deletes |

If the shell can't open the picker, the CLI falls back to fuzzel. That covers the shell not running, an upstream shell without the pickers, or a fullscreen window. Setting `CAELESTIA_PICKER=fuzzel` forces fuzzel.

## How it looks and behaves

The pickers are launcher modes, like `>calc` and `>wallpaper`, so they use the same drawer, search bar, animations, highlight, scrollbar, colours and vim keys.

- **Emoji rows:** the glyph sits in a rounded box with the name and codepoints beside it. Emoticons show the emoticon and its words. Enter copies with `wl-copy` and closes.
- **Clipboard rows:** a clipboard icon (or an image icon for images), the preview and the entry number. Shift+Delete removes the selected entry and keeps the list open. In delete mode the rows turn red and Enter deletes.
- **Action list:** "Emoji" and "Clipboard" appear in the `>` list, so you can also type `>emoji` and `>clipboard`.

## Why it's instant

- `EmojiIndex` (C++, `Caelestia.Models`) runs `caelestia emoji list` once in the background at shell start: 184,681 entries. Search runs in C++ across threads and takes 1–9 ms per keystroke. QML gets at most 200 ranked results.
- **Ranking:** whole-word matches beat word prefixes, which beat substrings. Typing the exact glyph or emoticon puts it first. Ties keep file order, which the CLI generator sorts with common characters first, including everyday Han from China's 通用规范汉字表 and Japan's Jōyō kanji.
- **Memory:** the list is kept as its original text (~10 MB) plus a table of line positions, and only the rows shown are parsed. Keeping every entry parsed took ~80 MB more.
- **Drawing the results:** emoji mode gives the list a plain array, not a `ScriptModel`, whose diff of 200 JS objects blocked the GUI thread for ~60 ms per key. Glyphs shrink in fixed font-size steps, not with `Text.Fit`, which caused font fallback lookups of up to ~260 ms.
- **Clipboard:** `cliphist list` is re-read each time the mode opens. It's small, so this is cheap.

## Audio visualiser (fork change)

- `VisualiserBars` draws one GPU mesh and updates at about 60 fps (the nearest rate that divides the refresh rate). Upstream paints a full-screen image with QPainter at the display's full rate, which used most of a CPU core per monitor.
- `Visualiser.qml` only enables the blur and its mask layer when the shell draws the wallpaper. A live layer makes every change render twice.

## Dashboard (fork change)

`modules/dashboard/Wrapper.qml` builds the dashboard once, hidden, 2 seconds after startup. The first build compiles types and loads fonts, which froze the shell for ~80 ms on first open; later opens take ~30 ms. Loading it asynchronously instead breaks its layouts (squashed calendar, wrong tab highlight).

## Desktop clock blur (fork change)

`LayerSync` (`plugin/src/Caelestia/Components/layersync.cpp`) stops the clock's blur and shadow from rendering every visualiser frame twice (~131 -> ~66 frames/s). Qt schedules a second frame whenever a live layer changes, although the current frame already updated it. The helper drops that request, using the private `updateRequested()` signal of Qt's layer texture. If a Qt update renames the signal, the clock still looks right but the extra frames return. It must stay at the root of `DesktopClock.qml`, not inside `clockContainer`, to reach the shadow's layers.

## Memory (fork change)

`flake.nix` builds Quickshell against a jemalloc with `thp:never,narenas:8` built in. The defaults (4 arenas per CPU thread, huge pages) wasted ~235-300 MB on a 32-thread CPU. Don't set it through `MALLOC_CONF` instead: Quickshell starts every child with its original environment, so launched apps would inherit it even if the shell unsets it. Because of this override, Quickshell is always built locally.

## Ways to open it, fastest first

1. **Hyprland global shortcuts** (no process spawn): `caelestia:emoji`, `caelestia:clipboard` and `caelestia:clipboardDelete`.
   ```lua
   hl.bind(mod .. " + period", hl.dsp.global("caelestia:emoji"))
   hl.bind(mod .. " + V", hl.dsp.global("caelestia:clipboard"))
   ```
2. **IPC:** `caelestia-shell ipc call picker emoji` (or `clipboard`, `clipboardDelete`), about 120 ms. Returns `ok`, or the reason it didn't open (for example `fullscreen`).
3. **CLI:** `caelestia emoji pick` and the others, about 200 ms. They try the IPC, then fuzzel.

## Files

New files:
- `plugin/src/Caelestia/Models/emojiindex.{hpp,cpp}`: the index and search
- `modules/launcher/items/EmojiItem.qml` and `ClipboardItem.qml`: the rows
- `modules/launcher/services/Clipboard.qml`: the cliphist list, copy and delete
- `modules/launcher/services/Picker.qml`: hands the IPC request to the right screen's launcher
- `daemons/Pickers.qml`: IPC target `picker`, the global shortcuts, and the preload of the index

Small edits to upstream files, each marked `Fork`:
- `modules/launcher/AppList.qml`: the two modes, their delegates, and loading data on entry
- `modules/launcher/Content.qml`: Shift+Delete, picking up IPC requests, and resetting delete mode on close
- `plugin/src/Caelestia/Config/launcherconfig.hpp`: the Emoji and Clipboard default actions
- `plugin/src/Caelestia/Models/CMakeLists.txt`: one source line
- `shell.qml`: `Pickers {}`

If upstream changes the launcher (`AppList`, `Content`, or the action list) or starts using fuzzel, revisit these.

## Testing

The test setup leaves the live session alone:
- **Compositor:** a nested Hyprland whose window output is removed, leaving only a headless monitor (`hyprctl output create headless`).
- **Isolation:** the shell runs with `XDG_STATE_HOME` and `XDG_CACHE_HOME` in a scratch folder, so its cliphist database is a throwaway one.
- **Driving it:** screenshots via `grim`, typing via `wtype`.

What was checked:
- Opening each mode by IPC, by global shortcut and by the CLI. All four CLI commands opened the shell picker and spawned no fuzzel.
- Searches for emoji, kaomoji, Han by meaning, and `u+` codepoints.
- Copying, confirmed by `wl-paste` in the nested session.
- Shift+Delete and delete mode, confirmed by `cliphist list`.
- The CLI tests have the same 7 failures as unmodified upstream on NixOS: the fake test scripts expect `/usr/bin` tools. The fork adds no new failures.

## Building and syncing

The `caelestia-cli` input points at the CLI fork ([gravesxe/caelestia-cli](https://github.com/gravesxe/caelestia-cli), branch `custom`). Branches here work the same way: `main` mirrors upstream, `custom` holds the fork.

```fish
nix build .# -o result
# testing unpushed CLI changes from a local checkout:
nix build .#with-cli -o result-cli --override-input caelestia-cli git+file://~/Projects/caelestia-cli
# syncing:
git switch custom; git fetch upstream; git merge upstream/main
nix flake update caelestia-cli  # pick up new CLI fork commits
```

Nix flakes only see git-tracked files, so run `git add -N` on new files before building.
