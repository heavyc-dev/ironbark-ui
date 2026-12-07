# Changelog

## Unreleased

- Mana regen tide: your mana bar becomes water. How far it is filled still
  shows your mana; how high the water stands inside it shows how much is
  coming back, against your own range: brim full at the highest regen this
  character has had out of combat, half height at what you keep while
  casting, and a third, flat and still, with none. While mana is coming back
  the surface has small random waves. Casting lets it sink, with a tide mark
  left at your full regen for the five seconds; then it rises again. The
  mana text and the five second spark stay on top. The waterline is a bright
  line with a soft glow (grey with no regen, moonlight while mana comes back,
  gold far above normal); a faint copy of it crosses the empty part of the
  bar and a slim gauge past the bar's end repeats the level, so it reads at
  any mana. `/ibui mana rescale` forgets the remembered highest. Option under
  Frames.
- Mana regen, other displays (still available through `/ibui mana`): twelve
  more lettered ways of showing the same thing. Bars: a strip under the mana bar, under the cast
  bar, a free bar, a gauge beside the player frame, pips, a dial on the
  portrait, a line over Action Bar 1 and a tick meter. Not bars: a marker
  ahead of your mana showing where you will be in five seconds, a glow under
  the mana bar, a moon that waxes with regen, and wisps circling your
  portrait. The solid part is the
  regen you keep while casting; the paler part is the rest, dark for five
  seconds after a spell; gold is far above normal. `/ibui mana` lists them,
  `/ibui mana a c` keeps only those, `/ibui mana test` sweeps through every
  state. Option under Frames.
- Bank: Ironbark's own bank window, built like the bag window: search,
  Sections view, pins, drag to rearrange and the category sort. Its Bank bags
  button shows the game's own bank window for buying slots and swapping bank
  bags. Option under Bags; on by default.
- Bags and bank: a cog in each window for its settings: view, columns (8 to
  14), slot size, stacking, item levels, keyring, expand every section, reset
  the window position, and reset pins / junk marks / sections (asks first,
  can be undone from the same menu).
- Options: Frames, Bags, Chat & quests and Minimap & meters are now sub-pages
  under Ironbark UI; the main page is setup only.

- Bags: search box; items that don't match fade (a section name matches its
  items).
- Bags: pin items to a Pinned section at the top (the Hearthstone starts
  there), mark any item as junk, or keep an item in a section you choose.
  Hold Alt and click to pin, Alt-right-click for the menu, or drop an item on
  a section title.
- Bags: in Sections view, drag an item onto another to put it in front of it
  (onto the empty slot ending a section: at its end); dragging into another
  section moves it there. The broom puts everything back in the usual order.
- Bags: the footer shows used/total slots.
- Bags: Sell junk button at merchants (grey items and what you marked).
- Bags: item levels on weapons and armor (option), stacks of the same item
  shown as one in Sections view, sections collapse on a click, and the
  keyring as a section (key button).

## 1.1.9

- Apply: no more "Interface action failed". Bar spells are picked up by the
  spell id of their spellbook entry (the game could refuse the way 1.1.8 did
  it), and if the game refuses the reload at the end, a Reload button is
  shown instead.
- Bar spells: professions are taken from the Professions page of the
  spellbook, so they land with the icon your spellbook shows.
- Apply: an error in one step (keybinds, bars, chat tabs, layout) or on one
  button no longer stops the rest. It is named in chat, again after the
  reload, and saved for support.
- `/ibui bars` also lists the Professions page.

## 1.1.8

- Bar spells: spells are taken from their spellbook entry, so professions
  (Skinning, Leatherworking...) land on the bar as the one your spellbook
  shows, with its proper icon. Run "Bar spells" again to fix bars that were
  already arranged.
- Keybinds: applying Ironbark's keys no longer removes controller (gamepad)
  binds from the bar buttons. If yours were removed, `/ibui keybinds undo`
  puts them back.
- `/ibui bars` also lists each spell's id and icon.

## 1.1.7

- Quest tracker: drag its bottom-left corner to resize it (the grip shows
  while your mouse is over the tracker). The size is kept; right-click the
  "Quests" title for "Reset size".
- UI scale: turning off "Let Ironbark set the UI scale" now puts your own
  scale back right away. Before, the game stayed at Ironbark's scale.
  Turning it on again remembers your scale first, and "Revert everything"
  leaves the scale alone while the switch is off.

## 1.1.6

- Copy from chat: right-click a chat tab for "Copy last message" and "Copy
  chat", or use the small "Copy" label in the chat's top-right corner
  (left-click: the whole tab, right-click: the last message). The text opens
  in a window as plain text; select and Ctrl+C. `/ibui copy` does the same
  for the current tab.
- "Copy last message" selects everything printed at once, so a `/dump` or an
  addon's report comes out whole, not just its last line.
- Part of "Chat polish" in the options. Pasting into chat is the game's own
  Ctrl+V.

## 1.1.5

- Party row: when someone died (or was raised, joined or left) during a
  fight the game stacked the party frames vertically until combat ended. The
  row is now put back within a moment, in combat too.

## 1.1.4

- Options > "Apply one part": buttons to apply just the screen layout, the
  keybinds, your class's bar spells or the chat tabs, instead of everything.
  `/ibui chatsetup undo` puts your chat tabs back.
- Druid bar layout: Travel Form on X, on the caster bar and on the bear, cat
  and prowl pages (next to Bear on F and Cat on Z).

## 1.1.3

- Quest tracker: Shift-click a quest to put its link in chat.

## 1.1.2

- Health / mana numbers are now always shown on your own, target and party
  frames, not just on mouseover and in combat (Options > "Always show health
  / mana numbers" to go back).

## 1.1.1

- Removed "HoT healing on health bars": it only worked some of the time. The
  HoT icons under the frames stay.
- Fixed a stream of "attempt to compare a secret number value" errors from
  the player / target / party health and mana text once you had been in
  combat. The text is now held on during fights through the game's own
  status-text setting.
- Loot pop-ups: every item you pick up flashes mid-screen like the gathering
  pop-ups do, its name in the item's quality color (Options > Loot pop-ups).

## 1.1.0

- UI scale slider (Options > Setup), 64% up to the biggest size your screen
  fits. The cast bar, player/target and party row are now placed from the
  bottom edge instead of the screen's center, so scaling up never pushes them
  into the action bars. Existing users are offered the updated layout at login.
- Quest tracker right-click menus: open, hide objectives, stop tracking,
  link in chat, share and abandon on a quest; pin / collapse on a zone; track
  all again, sort and collapse / expand all on the title.
- Quest tracker scrolls with the mouse wheel when the list is taller than
  its window (it used to stop at "+N more").
- Your HoT icons also show under your own frame, not just party frames.
- HoT healing on health bars: what your HoTs still have to heal, drawn past
  the end of the health fill on your, target, party and raid frames.
- Gathering pop-ups: skinned, mined, picked and fished items flash mid-screen
  like quest progress, with how many you now carry; gathering skill-ups too.
- Buff and dispel reminder icons stay up and clickable in combat (new switch,
  on by default).
- Tooltips in combat: only friendly units and action buttons hide theirs now.
  Enemies, items, loot, buffs and debuffs, minimap pins and interface buttons
  show as usual.
- Plays along with EllesmereUI's QoL modules: Ironbark's bag window stands down
  while EllesmereUI's bags are enabled, and the UI scale stays the one set here.

## 1.0.0

First release.

**Layout**
- One Edit Mode layout, "Ironbark UI": three stacked bars framed by gryphons,
  player and target around a centered cast bar, a classic party row (tank on
  the left, level circles), raid above the chat, XP bar along the top, buffs
  beside the minimap.
- Apply saves a copy of everything it changes; Revert everything puts it back.
  Layout updates are offered at login (`/ibui layout`).

**Bars**
- Bar layouts for every class (`/ibui arrange`), with stance, stealth and
  Shadowform pages, and the keybinds 1-5 Q E R F Z X Tab plus Shift and Ctrl rows.
- Grey keybind text, red icons out of range, macro names hidden.
- Auto loot and press-and-hold casting on.

**Frames**
- Class-colored health, compact health text, cast bar colored by spell type,
  optional always-visible cast bar, class-colored XP bar, mana regen spark.
- Tooltips follow the mouse and hide in combat (hold Alt to see one).

**Group play**
- Buff reminders for every class, dispel icons for every class that can
  dispel: click to cast.
- Your HoTs and shields on teammates' frames, in combat too.
- Damage and healing meters in WoW Forever's bronze HUD frame: top 5 with
  rank and class icon, your row always shown, this fight or overall. Always up
  in dungeons, otherwise only in combat.

**Everything else**
- One bag window with Sections view and category sort.
- Chat: tabs (General, Combat Log, Social, World, Loot), short tags, timestamps,
  links, history, spam and loot filters; group loot rolls in Social; auto-hide.
- Ironbark's own quest tracker, grouped by zone.
- Addon minimap buttons tucked into one slide-out button.
- `/ibui help` lists every command.
