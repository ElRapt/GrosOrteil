# Testing GrosOrteil

Run from the addon root with Lua 5.1 or 5.4:

```sh
lua tests/run.lua
lua tests/run_typing.lua
lua tests/run_ui.lua
lua tests/run_ui.lua legacy
lua tests/run_ui.lua invalid
```

`run.lua` runs the existing logic regressions. `run_ui.lua` loads every addon
module in TOC order, fires the login events, builds the main UI and target/raid
windows, and runs the packaged `/got` tests with the UI subscribed to Core.
The usual library test dependencies are loaded; LibDBIcon's minimap rendering
is not simulated (its unavailable-library notice is expected).

The UI doubles track scripts and hooks independently, geometry, visibility,
focus, animation completion and protected ancestors. Unknown methods fail.
The tests exercise class/pet navigation, numeric edits, grimoire editing/copying,
partial text selection and caret scrolling, signed percentage damage/healing
and floating text, full mystical restoration, per-range attacks and their
network/undo behavior, distance estimates, timed elixirs, window reopen/resize, combat
deferral and idle callbacks. UI regressions run with Slate, Legacy and an invalid
saved theme (which falls back to Slate). Removed-feature regressions now cover
Beledar migration and harmless obsolete commands; Cambuse coverage is retained.
They do not emulate Blizzard's rendering or taint engine.

`run_typing.lua` checks channel/recipient routing, no draft content on the wire,
idle/expiry/disable/world cleanup, realm-safe nameplate matching, recycled and
forbidden plates, and 40 simultaneous typists. It reports the cost of 10,000
idle and 40-peer samples and checks that heartbeats allocate no extra UI regions.
It also checks TRP names and their fallback, profile changes on heartbeat,
channel colors in the summary and nameplate bubbles, and mixed-channel crowds.

Theme picker regressions cover live previews, confirmation, exact cancellation,
combat deferral and ownership of the shared native picker. Palette tests cover
atomic validation, a single repaint, editable colors and selection derived from
the current colors. Card layout tests cover full text, wrapping, resizing,
reordering, deletion and clamping scroll position after content shrinks.
Multiline EditBoxes
grow from newlines and wrapping in the UI double; `GetStringHeight` is restricted
to FontStrings so an invalid sizing path cannot silently pass again.

Lifecycle regressions also cover canceling deferred first creation, latest queued
view/visibility intent, combat-end layout counts, roster changes, secure target
handlers, Escape registration and drag cleanup. Distance tests verify continued
measurement/category feedback without repainting unchanged mode controls and
without polling hidden windows.

## In-client acceptance

Before merging UI changes, check in WoW with Lua errors and taint logging enabled:

- With two updated clients, enable **Saisie** in `/go`. Check `/say` while
  ungrouped, inside and outside the 60-unit horizontal proximity radius; `/party`, `/raid`, and instance
  chat at distance; and `/whisper` with a third observer who must see nothing.
  Switch channels and whisper recipients while drafting, press Enter/Escape,
  clear the draft, pause for 8 seconds, resume, toggle off, and reload. Stops
  should be immediate or within one 0.2-second sample; missing stops expire
  after 7 seconds. Network throttling may add delay.
  Enable friendly nameplates for overhead icons; unavailable/forbidden plates
  use the summary for group/whispers. Say additionally needs a visible plate,
  shared realm/faction channel and accessible outdoor positions. Confirm it stays
  silent in combat/instances, across phases and outside the proximity radius.
  Check that the temporary channel joins after login and leaves on disable.
  Confirm icons follow moving players, disappear as plates recycle, and remain
  small and static in a crowd. With 40 typists the summary remains one line;
  hover for channel-colored names. Verify the toggle persists per character,
  and the footer fits the minimum window size in both themes.

- Open `/go`, visit each page, change class and switch to a named pet. Confirm
  long RP names, numeric values and tooltips stay readable with and without TRP3.
- Resize to the minimum and maximum sizes, close while dragging, and `/reload`.
  Confirm position, dimensions and preferences in the **Thèmes** tab persist.
  Slate is the default. Switch to Legacy and back with the main, target, raid
  and distance windows open; each should update without reloading. Try all
  border and background styles, border thickness, opacity (including 0), bar
  textures, decorations and the three **Choisir…** color buttons. The native
  picker previews changes live without requiring TRP3. Confirm a color, then
  try Cancel, Escape and clicking outside: each should restore the exact starting
  appearance, including an untouched preset. Leaving the tab, switching presets
  or resetting should close an unfinished picker. Another addon's picker must
  remain usable when leaving the tab.
  Check the Themes pigment icon and each of the six color palettes, including
  **Noir & blanc**. A palette changes accent, background and border colors while
  preserving border style, opacity and other appearance choices. Its highlight
  should clear after a custom color edit and return if those colors match again.
  Switching presets retains each preset's edits. **Restaurer ce thème** resets
  only the selected preset's appearance. Invalid input retains the saved value.
  In combat, edits are saved and applied together when combat ends; secure raid
  targeting must keep working. Focused drafts and class/status colors must survive.
  In Legacy, check the character crest/name and footer controls are inset from
  the wood border at minimum size and with UI scaling. Move the window using
  its header; dragging selected text inside the body must not move the window.
- Create, edit, reorder, copy and delete a grimoire entry; open the icon picker.
  Select just a few words with mouse drag or Shift+arrows, then replace them.
  Confirm each card fits its entire title, description and metadata. Try short
  text, long paragraphs, explicit newlines and unbroken words. Resize, edit,
  reorder and delete: cards should grow/shrink and remain separated; shortening
  the list while scrolled to its end must not leave an empty viewport.
  In **Modifier**, check the larger description area
  and visible blinking caret, including on empty text and at the final line.
  Paste long paragraphs and many short lines; scroll using the wheel, scrollbar,
  arrows, Home/End and Ctrl+Home/End. Resize, delete all text, then click the blank
  viewport to resume typing. Verify both form and description scrollbars at the
  minimum window size. Check Ctrl+A and Ctrl+Z/Ctrl+Y while
  typing. Change a selector or a character value before saving: title,
  description, damage/heal text, cost and use-count drafts must remain intact.
- Use damage, healing, shields, postures and undo/redo. In **Valeur**, enter `15`
  or `+15` then **Pourcentage** to heal 15% of max HP; `-15` removes 15% directly.
  Check both sheets, HP bounds, and undo/redo. Accepted magnitudes are 1–100%.
  Values and thresholds should update immediately. Red losses and green gains
  float above the HP bar using the actual HP change, including capped healing.
  No floating zero or stale animation should appear after closing/reopening.
- Edit player/pet HP, defense, attack and resource fields: one undo should restore
  that edit, and other fields must retain their exact values. Lower HP, shield
  and Chance maxima and verify the existing caps. Check enabled, disabled and
  selected button colors and tooltips in both themes.
- Leave the grimoire, change stats or techniques, then reopen it: the list must
  show current data. Repeat with the whole window closed, and with undo/reset.
  While editing a technique, change class and verify the cost selector updates
  without replacing the description, amount or use-count drafts.
- Click the new mystical-restoration icon immediately left of full HP restore.
  On Shaman, all four elements fill together; on Mage/Warlock the fixed caps
  remain 8/60. Check one undo restores all previous values. HP, pet authority
  and hidden resources stay unchanged; above-cap Insanity is not reduced.
  Mystical icons are hidden on the pet sheet.
- Expand **+ Portées** on player and pet sheets. Set short, medium and long
  values independently, collapse and reopen, then reload. **Auto** returns a
  value to the general **Distance** attack. Focusing and leaving an untouched
  range must keep inheritance; explicitly retyping its displayed value creates
  an override. Auto discards a pending edit. While an elixir expires, a focused
  draft stays intact and is interpreted using bonuses active at commit time;
  an untouched field shows the current inherited value after blur.
  Apply/expire an attack elixir and
  change Insanity: all ranges should reflect the temporary bonus. Check
  undo/redo and an older peer that only sends the general attack value.
  On a peer's target popup, click the attack row's plus icon: three range lines
  appear and the HP/resources stay below them. Reopening starts collapsed.
- Open `/go raid` with multiple members and pets. Test targeting, right-click
  actions, sorting, manual ordering and both meter modes.
- Enter combat while closing, moving or resizing the raid panel. View and
  visibility requests defer until combat ends. Escape registration for this
  protected window is temporarily suspended during combat; targeting remains
  available on its existing secure buttons.
- Activate **Élixir de puissance** (+30 melee/ranged attack) and
  **Élixir de résistance** (+6 armor). Each starts at 3 turns. At each turn's end,
  click **Tour suivant** once: it advances both character and familiar together,
  even while the familiar is hidden. Check expiry on the third click, independent
  activation, reload persistence, and undo/redo. Cambuse remains active.
- Repeatedly open/close windows in both themes. No stale fade should hide a
  reopened window. Animations stay active; the former toggle is removed.
- Open **Distances** or `/go distance` outside an instance. Test **Cible** with
  a nearby party member, then move apart. Use **Mémoriser ici** and walk away
  from the origin. Place a native map pin with Ctrl+left click and switch to
  **Repère carte**. Check no-target/no-pin, a different continent, combat and
  instance entry show an unavailable message rather than a false zero.
  Close the panel and confirm its update callback stops.

## Distance capabilities and limits

The tool uses accessible unit positions, a position remembered for the current
session, or a native world-map waypoint. It does not implement arbitrary clicks
on 3D terrain: no ground-cursor world-position API was found in the examined
Blizzard API documentation. The map-pin alternative uses the game's normal
[Ctrl+click placement handler](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedMapDataProviders/WaypointLocationDataProvider.lua).

Distances keep WoW's numeric range convention (displayed as metres in French),
so the usual displayed 40 m range remains the reference; there is no physical
yard-to-metre conversion. Categories have no overlapping endpoints:

| Category | Distance |
| --- | --- |
| Contact | 0 to less than 1 |
| Distance restreinte | 1 to less than 5 |
| Courte distance | 5 to less than 25 |
| Moyenne distance | 25 to 40 inclusive |
| Longue distance | Greater than 40 |

These are horizontal estimates, not spell-range or line-of-sight guarantees.
Terrain height, obstacles and combat reach are not modelled. A non-group target
may have no accessible position. The module conservatively suspends measuring
in combat and all instances, rejects secret/invalid values, and polls only
while its panel is visible (four times per second).

API references: Blizzard's [unit API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
(`UnitDistanceSquared` includes a validity flag; `UnitPosition` includes map ID)
and [map API definitions](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
(`GetUserWaypoint`, `GetPlayerMapPosition`, `GetWorldPosFromMapPos` may return
nothing). All unavailable paths need verification with the actual client.

## Presentation ownership

`GrosOrteil_Theme.lua` owns both palettes, surfaces and animation lifecycle.
It initializes after SavedVariables load, before any UI is built, and preserves
captured color-table references. `settings.theme` selects the preset;
`settings.themeOptions[preset]` holds that preset's overrides, validated on read/write.
The existing tab builders and controls provide the **Thèmes** page in a formerly
unused navigation slot. Theme bindings retain current presentation on existing
regions (including selected, disabled and focused colors), then repaint on a
settings change. They do not rebuild frames, refresh Core or poll for changes.
The tab uses Blizzard's [native color picker](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_ColorPickerFrame/Mainline/ColorPickerFrame.lua)
callbacks and retains the existing hex overrides for storage. `GetOption` also
reports whether a value is customized; `ResetOptions(key)` removes just that
override so canceling a preview can restore the original preset exactly.
Color presets are static recipes for those same three overrides. `SetOptions`
validates the whole change before saving and repainting once; individual edits
use that same path. No palette identifier or card heights are saved. Grimoire
cards measure their existing FontStrings after setting the available width;
the list's existing refresh/resize path stacks the resulting card heights.
Combat defers application until `PLAYER_REGEN_ENABLED`, using the latest saved
settings. Window insets fit either preset without moving controls on a switch.
Backdrop descriptions are replaced because Blizzard's
[`SetBackdrop`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXML/Backdrop.lua)
skips reapplying the same table identity. RGB tables remain stable.
Existing `Shared` skin functions delegate to Theme. Use `Theme.BindColor` for
every write to a palette-driven property, including a later class/status color;
otherwise a stale binding would restore the earlier tint on a theme change.
Use `Theme.AddHover` only on ordinary addon buttons,
never on secure targeting buttons. `Theme.WatchBar` animates a texture; it never
interpolates the authoritative bar value or replaces its event handler.

`ns.UI_Show(false)` is synchronous for slash commands and callers expecting an
immediate hide. Pointer controls use `ns.UI_Show(false, true)` to request a fade.


## Cambuse / mounts acceptance (2.6)

`test_mounts.lua` covers riding/dismounting, independent mount sheets, shared pet
health, damage/armor/dodge, wound caps, undo, reload, old-peer fallback, active-only
network payloads and Cambuse migration/regeneration. `test_mounts_ui.lua` exercises
the actual controls, footer routing and TRP tooltip stacking/hide lifecycles.

In WoW, with two updated clients:

- Load a save with active old Cambuse bonuses. Verify +25 HP, +10 dodge and +2
  regeneration, then toggle off/on and reload to check no bonus accumulates.
- Summon a travel mount without enabling it. Check no sheet is created, nothing
  is shown to peers, and normal dodge works. Activate two journal mounts in RP
  explicitly, edit their sheets, then dismount, remount and reload. Check the
  stats and per-mount opt-in persist. Disable RP and check stats are kept and
  normal dodge returns while still riding.
- Switch from a recognized RP mount to an HRP mount, including one with no
  journal entry; test login while already mounted. Confirm rider dodge is zero
  only on an opted-in mount (including true damage); mount dodge still works.
  Old sheets remain accessible but do not become active until opted in.
- Toggle the pet link, damage/heal from both sheets, undo/redo, then unlink. Verify
  a single health pool while linked and restoration of the separate mount sheet.
- Hover the mounted rider with and without a TRP mount profile. Check the mount
  stats sit above the mount profile, the rider bars beside the character profile,
  and no overlapping/stale popup after dismount, profile change, hover change,
  disabled GrosOrteil popups or TRP loading later. Repeat without TRP installed.
- Check the Montures page and five affix buttons at minimum window size in both
  themes. Check the mount title/HP bar and footer restoration target after tab
  switches and window reopen. Validate actual Blizzard rendering and taint in game;
  the offline frame doubles cannot certify those.

TRP integration follows the upstream
[RegisterTooltip.lua](https://github.com/Total-RP/Total-RP-3/blob/main/totalRP3/Modules/Register/Main/RegisterTooltip.lua)
(`TRP3_CompanionTooltip`, distinct from `TRP3_CharacterTooltip`) and the active-mount
lookup in
[CompanionProviderJournal.lua](https://github.com/Total-RP/Total-RP-3/blob/main/totalRP3/Core/CompanionProviderJournal.lua).

## Custom affixes acceptance (2.7)

`test_custom_affixes.lua` covers multi-stat validation, signed/fractional deltas,
caps and opposing effects, independent player/pet libraries, ranged attacks,
expiry, reload/malformed saves, undo/redo, editing/deletion, shaman armor and
linked mounts. `test_custom_affixes_ui.lua` drives the actual editor, stat menus,
duration toggle, native color picker, cards and turn controls, including invalid
drafts, cancellation, stale callbacks, frame reuse and layout. The existing CI
matrix runs these with Lua 5.1 and 5.4 and all three theme initialization cases.

In WoW:

- Create an affix with at least three stats (for example +25 maximum HP, +10
  attack and -5 dodge), choose a color and a two-turn duration. Activate it,
  take damage, advance a turn and reload. Verify HP and remaining turns persist
  without reapplying effects; the second turn removes the effects and retains
  the definition. Also check an unlimited affix and manual regeneration.
- Edit an inactive affix, add/remove stat rows, and test duplicate stats and
  invalid values. Change an active affix's name/color and check its timer and
  current HP stay unchanged. Mechanical edits require deactivation. Delete an
  active affix and use undo/redo to restore its definition, effects and timer.
- Repeat on the pet, including with a linked mount and with the pet hidden.
  Verify separate lists and shared turn advancement. On another updated client,
  check effective stats and ranged attacks in the target/raid UI.
- At minimum window size in both themes, scroll through a long list and all
  nine stat rows. Check menus, long names, error messages and card spacing.
  Accept/cancel the native color picker, switch tabs while it is open and check
  that another addon's picker is not closed. Offline tests do not render WoW
  fonts/menus or certify the live client; this remains an in-game check.

## Flat button outlines (live client)

In the character sheet with flat borders, scroll slowly past the Chance and
resource `-` / `+` buttons, then check the wide Cambuse and elixir buttons
as well as the Bordures and Fond chips in Thèmes. Check several UI scales and the default 1-unit
border. All four edges should remain continuous while a button is fully
visible; a button crossing the scroll viewport must remain clipped normally.
Compare with the wider `+ Portées` button, and check hover and clicks. Switch
between flat, tooltip and no borders to confirm the previous styling still
works. The mocked test checks edge placement, scale and theme state, not the
game client's rasterization.
