<p align="center"><img src="https://raw.githubusercontent.com/paradosi/ForeverAddonControlPanel/main/media/art/logo_400.png" width="120" alt="Forever Addon Control Panel logo"></p>

# Forever Addon Control Panel (FACP)

**Your addons in one window.** Turn them on and off for this character or all of them, save sets of
them as profiles that switch by themselves when you log in as a certain character, class or level
or enter a dungeon or raid, share profiles as a string, and see what each addon costs in CPU and
memory, live, with graphs.

For **WoW Forever** only.

> [!NOTE]
> **Version 0.1.0 has not been tried in game yet.** Everything in it has been checked headless
> against a stubbed copy of the game's API (`tests/smoke.lua`) and against the API reference for
> Forever, but the first in-game session may still turn something up.

## Features

- **One window**, in wowdb.dev's look (navy, gold, Oswald and JetBrains Mono): drag it, resize it
  from the corner, and scale it from 80% to 150%. It remembers its place and size.
- **Addons tab**
  - Every installed addon with its version, its state (**loaded**, **on demand**, **reload**,
    **off**, or why it can't load: *out of date*, *needs an addon that isn't installed*...), its
    **CPU** share, a **sparkline** of the last 30 seconds and its **memory**.
  - **This character / All characters**: the same choice as Blizzard's list. With *All characters*,
    a half-filled box means it's on for some of them.
  - **Parts fold under their addon**: GatherMate2_Data under GatherMate2, HidingBar_Options under
    HidingBar, AllClassPlan_Mage under AllClassPlan. Click the row to fold or unfold.
  - Turning an addon on also turns on the addons it needs. Turning a parent off turns its parts
    off too; Shift-click turns a parent on with its parts.
  - **Search** names and notes; **filter** All / On / Off / Loaded / Problems; **sort** by name,
    CPU or memory (click the column header, again to reverse).
  - **Tooltip**: notes, author, what it needs and what needs it (in colour when something is off
    or missing), CPU now, this session and in boss fights, its slowest frame, how many frames went
    over 50/100/1000 ms, memory, and which profiles include it.
  - **Right-click**: *Load now* (load-on-demand addons, no reload needed), *Turn on only this one*
    (everything else off, to find the addon behind a problem), *Lock* (profiles and Disable all
    never turn it off), add it to or take it out of a profile, copy its website.
  - **Enable all / Disable all**, and a **Reload UI** button in the footer that turns gold, with a
    count, when changes are waiting for a reload.
- **Profiles tab**
  - A profile is a named list of addons. **New** saves what is on now; **Switch and reload** makes
    exactly that list on; **Save the addons on now into it** updates it. Rename, Copy, Delete,
    and right-click to reorder.
  - Tick addons in or out of a profile on the right; ticking one in also ticks what it needs.
    Addons a profile names that aren't installed here stay in it, marked *not installed*, for the
    PC or the day they are.
  - **Rules** make a profile switch by itself: **characters**, **classes**, a **level range**, and
    **where** (open world, dungeon, raid, battleground, arena). At login, and on entering or
    leaving an instance, FACP checks the automatic profiles in order; when the first one that
    matches differs from what is on, a prompt offers **Switch and reload** or **Not now** (which
    lasts the session). Never during combat: it waits until the fight ends.
  - The list marks the profile that is **current** (exactly what's on) and the one that **applies
    here** by its rules.
- **Import / export**
  - **Export** gives a share string (`FACP1:…`) for one profile or all of them; **Import** reads it
    back on any account and renames clashes (*Raid (2)*).
  - **Copy as list of names** (right-click a profile) gives one addon name per line, for someone
    without FACP; Import also reads such a list (lines or commas) as a new profile.
- **Performance tab**
  - Cards: all addons' **CPU now** (share of each frame, and milliseconds per frame), **this
    session**, the **slowest frame**, **frame rate**, and **addon memory**.
  - A **CPU graph** of all addons together and the five busiest, over 1, 5 or 10 minutes. Hover it
    for the values at that moment.
  - Every loaded addon in a table by CPU: now, session, slowest frame, frames over 50 ms, memory.
    Click one to find it in the Addons tab.
  - A **memory graph** of all addons together.
- **A button in the game menu** (Esc): *Addon Control Panel*, right under *AddOns*.
- **Minimap button** (left-click: the window, right-click: settings; it can be hidden), the addon
  compartment entry, and a settings page under Esc > Options > AddOns.
- **Help and bug reports:** the settings page shows the version, and its button gives you this
  page's address to copy.

## Requirements

- WoW Forever (interface 16001).
- Nothing else: the libraries it uses for the minimap button (LibStub, CallbackHandler,
  LibDataBroker, LibDBIcon) are included.

## Install

Not on CurseForge or Wago yet. Download the zip from
[Releases](https://github.com/paradosi/ForeverAddonControlPanel/releases), or copy the folder into
`World of Warcraft\_forever_\Interface\AddOns\` so that it reads
`…\AddOns\ForeverAddonControlPanel\ForeverAddonControlPanel.toc`. Then `/reload` or restart the
game.

## Usage

Type `/facp`, click the minimap button, or press Esc and pick **Addon Control Panel**.

### Examples

**A lean profile for dungeons.** On the Addons tab, turn off what you don't need in a dungeon, then
on the Profiles tab click **New** and call it *Dungeon*. Tick **Switch by itself when these match**,
and under *Where* pick **Dungeon**. Turn your addons back on, click **New** again and call that one
*World*, with **Open world** as its rule. From now on, entering a dungeon offers to switch to
*Dungeon* and reload, and leaving it offers *World*.

**Your bank alt runs only the bank addons.** Make a profile with your auction and mail addons, tick
the automatic box, and under *Characters* pick the bank alt. Every login on that character lines
its addons up; the others are untouched.

**Find the addon behind an error.** Right-click the addon you suspect, **Turn on only this one**,
reload. If the error is gone, it was another one: switch back to your profile and try the next.

**Share your setup.** Right-click a profile, **Export**, Ctrl+C, and paste it to a friend. On their
side: Profiles > **Import**, paste, **Import**. Addons they don't have are listed as *not installed*.

**What is slowing the game down?** Open the Performance tab during the moment that stutters. The
graph shows which line climbs; the table under it shows the addon with the most frames over 50 ms.

### Slash commands

| Command | Does |
|---|---|
| `/facp` | Open or close the window |
| `/facp addons`, `profiles`, `perf` | Open on that tab |
| `/facp profile <name>` | Switch to a profile and reload (for a macro) |
| `/facp why` | Which profile's rules match here, and why the others don't |
| `/facp export <name>` | A share string for one profile |
| `/facp import` | Paste a share string or a list of addon names |
| `/facp options` | The settings page |
| `/facp scale 80-150` | Window size in percent |
| `/facp reset` | Window back to the middle, default size, 100% |
| `/facp minimap` | Show or hide the minimap button |
| `/facp gamemenu` | Show or hide the button in the game menu (Esc) |
| `/facp help` | This list, with the version and the help address |

## Configuration

Esc > Options > AddOns > **Forever Addon Control Panel**, or the window's **Settings** button.
Everything is account-wide, saved in `FACPDB`.

| Setting | Default | What it does |
|---|---|---|
| Window scale | 100% | Text and spacing together, 80–150% |
| Show the minimap button | on | Also `/facp minimap` |
| Add a button to the game menu (Esc) | on | Also `/facp gamemenu`; applies the next time the menu opens |
| Offer to switch profiles by their rules | on | Off: rules are kept but never prompt |
| Also on entering or leaving an instance | on | Off: rules are checked at login and on level-up only |
| Record CPU while the window is closed | on | One reading a second, so the graphs have history |
| Memory reading every | 10 s | Only while the window is open; 5–60 s |

Also saved: the scope (this character / all), filter and sort of the Addons tab, the graphs' time
span, which parents are folded, the locked addons, the profiles, and each character's class and
level (for the *Characters* rule).

## How it works

**Turning addons on and off** uses the same calls as Blizzard's AddOn List
(`C_AddOns.EnableAddOn` / `DisableAddOn`), with the character's GUID for *This character* and no
character for *All characters*, then `C_AddOns.SaveAddOns()` straight away. As in Blizzard's list,
the change takes effect at the next reload; a load-on-demand addon whose requirements are loaded
can be loaded at once with `C_AddOns.LoadAddOn`. FACP never turns itself off.

**Which parts fold under which addon**: an addon whose `## Group:` names another, or one that
requires an addon its own name starts with (`GatherMate2_Data` requires `GatherMate2`). Only one
level deep.

**A reload is needed** when an addon is on but not loaded (and isn't load-on-demand, and has no
problem that would stop it loading), or off but still loaded.

**CPU** comes from the game's addon profiler, `C_AddOnProfiler`, which Retail-engine clients run all
the time. It costs nothing extra and needs no `scriptProfile` setting or reload, unlike the old
`GetAddOnCPUUsage`. Every second FACP reads each loaded addon's `RecentAverageTime` (its
milliseconds per frame over the last frames) and turns it into a share the way Blizzard's own list
does:

```
share = addon / (application − all addons + addon)
```

that is, the addon's time against the time the game spent outside the *other* addons. Readings go
into ring buffers of 600 (ten minutes). The list shows the mean of the last 10 seconds, the
sparkline the last 30, and the graph squeezes 1–10 minutes into at most 150 points, each the
highest reading it covers, so a one-second spike still shows at ten minutes' width. The tooltip and
the table add the profiler's session, boss-fight and peak numbers and its counts of slow frames.

**Memory** is `GetAddOnMemoryUsage` after `UpdateAddOnMemoryUsage()`, which walks the whole Lua heap
and can stutter a frame with many addons. Blizzard's list calls it at most every 15 seconds; FACP
calls it only while the window is open, every 10 seconds by default, or when you press *Read now*.

**Profiles** are stored as sets of addon names. Applying one turns on what's in it and off
everything else, except FACP and locked addons. **Rules**: each kind left empty matches anything;
the kinds that are set must all match. The first automatic profile in the list that matches
applies. The check runs 3 seconds after login, on level-up, and 2 seconds after
`PLAYER_ENTERING_WORLD` when the instance type (`IsInInstance`) changed. *Not now* is remembered per
profile and instance type until the next reload.

**The game menu button** is FACP's own, made once from Blizzard's `GameMenuFrameButtonTemplate`
and parented to the menu. Blizzard rebuilds the menu on every open (`InitButtons`), numbering its
buttons with `layoutIndex`; a hook gives FACP's button the AddOns button's index plus 0.5, and the
menu's own layout places it there. The more common way, calling the menu's `AddButton` from that
hook, writes addon values into Blizzard's tables, which also drive Log Out (`Logout()` is
protected on Forever) and could get it blocked as "Interface action failed because of an AddOn".

**Share strings** are `FACP1:` followed by base64 of deflate of CBOR, all from the game's own
`C_EncodingUtil`, so no serialiser library is shipped. Pasted text is treated as untrusted: every
field is checked for type and size, names with escape codes or control characters are dropped,
classes and places must be known ones, and nothing in it is ever run.

## Design decisions

- **Its own window, not a reskin of Blizzard's AddOn List.** Hooking Blizzard's frame (as
  AddOn List+ does) is seamless but breaks when Blizzard changes it and risks taint; a separate
  window has room for tabs, graphs and profiles. Blizzard's list still works and sees the same
  state.
- **Profiles are complete lists, not overlays.** One profile describes everything that should be on,
  so switching is predictable. AddOn List+'s model, several sets combined at once, is more powerful
  but harder to reason about; *Lock* covers the common need for "always on" addons.
- **Rules prompt, never switch silently.** A reload in the wrong moment loses chat and state, so
  the switch is always a click.
- **Written from scratch.** AddOn List+ (GPL-3) inspired the feature list; no code was taken from it.
- **CPU as a share of frame time, like Blizzard's list**, rather than raw milliseconds, so the
  numbers match what players see there; milliseconds are in the tooltip.
- **Line graphs from `CreateLine`**, not a charting library: a few hundred line objects made once
  and reused.

## Troubleshooting

- **The CPU column is empty.** The game's addon profiler is off; the Performance tab says so. It is
  on by default.
- **An addon shows RELOAD after I reloaded.** It is on but couldn't load: hover it for the reason
  (often a missing or out-of-date requirement).
- **The prompt keeps asking.** The profile still differs from what is on, for example because an
  addon in it is turned off again by another profile's rules. `/facp why` shows which rules match.
  *Not now* silences it for the session; untick *Switch by itself* to stop it.
- **Memory shows —.** It is read only while the window is open; it fills in within a few seconds,
  or press *Read now* on the Performance tab.
- **Something else:** `/facp help` gives the address of this page; open an issue with what you did
  and what happened, and a BugSack report if there was a Lua error.

## Development

```sh
cd ~/projects/wowaddons
./check ForeverAddonControlPanel            # syntax, luacheck, TOC lint, API scan
./check ForeverAddonControlPanel --package  # + build the release zip and inspect it
cd ForeverAddonControlPanel && lua5.1 tests/smoke.lua   # headless run against a stubbed API
```

Project layout:

| File | Holds |
|---|---|
| `Core.lua` | Saved variables, defaults, event bus, formatting helpers |
| `Game.lua` | The only code that reads or changes the game's addon state; the catalog |
| `Profiles.lua` | Profiles, rules and the automatic check |
| `Codec.lua` | Share strings and plain lists, in and out |
| `Perf.lua` | The profiler sampler and its ring buffers |
| `Graph.lua` | Line graphs and sparklines |
| `Dialogs.lua` | Switch prompt, import/export box, name box, confirm box |
| `UI.lua` | The window: header, tabs, footer, drag, resize, scale; the right-click menu |
| `AddonsView.lua`, `ProfilesView.lua`, `PerfView.lua` | The three tabs |
| `Options.lua`, `Minimap.lua`, `GameMenu.lua`, `Slash.lua` | Settings page, minimap button, the Esc menu button, `/facp` |
| `Theme.lua`, `Widgets.lua`, `List.lua`, `MinimapButton.lua` | Shared with the other Forever addons (byte-identical) |
| `tests/smoke.lua` | The headless test (not packaged) |

Releases follow the other addons: `wowdev bump ForeverAddonControlPanel X.Y.Z -w`, fill in
`CHANGELOG.md`, `./check … --package`, commit, tag `vX.Y.Z`, push the tag.

## License

MIT. The bundled fonts are under the SIL Open Font License (licence files in `media/fonts`); the
libraries under `Libs/` keep their own licences.
