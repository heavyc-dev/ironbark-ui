# Changelog

## Unreleased

- Swing timer on melee classes: warriors, rogues, paladins and shamans get
  the game's own swing timer bars, stacked on top of the cast bar (main hand,
  then off hand / ranged above it), scaled down to the cast bar's width so
  they stay clear of your frame and the target's. Other classes keep it off. Options >
  Swing timer on melee classes. The layout changed for this (version 9): you
  are offered the updated layout at login.
- Bars: after `/ibui arrange`, a spell you learn later goes to its button in
  the layout by itself (out of combat), e.g. a shaman's Lightning Shield on
  Shift+2 at level 8. A button already holding something of yours is left
  alone, and named in chat.
- Settings per character: a character's first copy of the settings no longer
  takes another character's saved bars (so `/ibui arrange undo` can't put a
  druid's spells on a shaman); such a copy already taken is dropped.
- Shaman bars: Fire Nova (WoW Forever's renamed Fire Nova Totem) on Ctrl+2.
  The controller summary names the shaman's buttons, not the druid's.
- Settings are now per character. Each character starts from the settings
  you had (copied on its first login) and changes only its own from then on.
  `/ibui reset` resets the current character.
- Immersive mode: swing timers, thin bars between the health / mana pair and
  the cast bar (Options > Immersive mode > Swing timers).
- Immersive mode: health and mana bars as tall as the target plate's health
  bar; your cast bar sits centered just above them (its own bar for this
  mode; the usual one is hidden meanwhile).
- Quest icons on nameplates: a sword beside the plate of something a quest
  still needs killed, a bag for something to loot from (Options > Quests).
- Immersive mode: a target with no nameplate to move (an ally, or out of
  range) gets a stand-in drawn like a nameplate instead of the party-style block.
- Immersive mode: two gold arrows over your target in the world (Options >
  Immersive mode > Arrows over your target).
- Immersive mode: the target at the top is its own nameplate, moved there from over its head, drawn by the
  game's nameplate code (Options > Immersive mode > Target shown as its
  nameplate; off: a wide party-style block). Health and mana are drawn like
  the party blocks.
- Immersive mode (/ibui immersive, a key binding under Keybindings > AddOns,
  or Options > Immersive mode): the camera moves in over your shoulder and
  the interface becomes one strip at the bottom middle. Action Bar 1 with
  health (left) and mana (right) as two slim bars above it (hold Shift or
  Ctrl for those rows) and your target as a boss-style bar at the top middle (its own nameplate
  hidden) show in combat,
  with a target, or while health or mana isn't full, then fade. Micro menu,
  bags, buffs and quest tracker show under the mouse; chat hides until
  someone talks. The minimap, XP bar, party and raid frames stay. Switches instantly,
  in combat too; leaving puts your zoom, camera and game settings back. The
  camera and the interface part can each be turned off.
- Shaman bar layout: Earthbind Totem on the Shift row, a Ctrl row of
  situational totems and cooldowns. /ibui arrange and /ibui controller now
  name the spells you know that they left off; /ibui spells saves your
  spellbook for support.

## 1.3.0

- Party circles: a shape option for the raid-style party frames (Options >
  Frames > Party frame shape, or /ibui party rings|split|blocks). The class
  icon sits in a circle with health and power around it, either as two rings
  (health outside, power inside, clockwise from the top) or one ring split
  in halves (health left, power right, from the bottom). The level badge sits
  on the rim's lower left, as on a portrait; the rim takes threat and dispel
  colors, and a gold ring marks your target. Rings are shaded like the
  game's bar texture, fill with a radial edge and a spark, and update in
  combat.
- Your frame and the target frame as circles (two options, Options >
  Frames): the portrait in a ring of health and power on the portrait's
  spot, name under it, level on the rim, the target's raid marker on top.
  Blizzard's art and bars are hidden; class resources, target auras and
  cast bars stay.
- Circles: "Dead" / "Ghost" / "Offline" across a greyed icon; the health
  percent in the middle with always-show numbers, in combat or on
  mouseover; a glow outside the rim when it takes a threat or dispel color
  (and the game's own aggro color, round, when threat is hidden); the level
  badge grows with the circle. If the game refuses to turn the rings with
  hidden values in combat, Ironbark says so once and /ibui debug counts it.
- Click-cast addons can use Ironbark's own unit buttons (circles, target of
  target, focus, pet).
- Merchants (Options > Bags, both off by default): repair automatically with
  your own gold, and sell junk automatically: grey items and anything you
  marked as junk. Buyback is the undo.
- Fast auto loot (Options > Bags, off by default): auto loot takes everything
  at once. The loot window stays out of sight and appears only for what
  can't be taken (full bags, bind confirmations, rolls).

## 1.2.1

- Internal tidy-up: settings backups and layout copies use the game's own table
  copy. No change in behaviour.

## 1.2.0

- Party blocks: Blizzard's raid-style party frames in the native look: gold
  rim, classic bar texture, gold name strip with class icon and level, mana /
  rage / energy numbers. Option, off by default; /ibui party previews it.
- Raid frames in the same look (90 x 46), with your HoTs and buff reminders
  inside the corners. Outlines take threat colors, and a debuff you can
  remove colors the outline by its type.
- Target of target, focus (above the target, with its cast bar) and pet
  (left of your frame): small frames in the same look. Each is an option.
- Party size slider (90-110%), and /ibui demo shows the party, raid and small
  frames with made-up teammates.
- Cast bars: target, focus and enemy nameplate cast bars in your spell
  colors. Tooltips in the Ironbark look (option).
- Layout: player, cast bar and target row 30 lower; pet action bar placed.
  Login offers the updated layout.
- Buff icons: a clicked icon clears in combat once the cast lands.
- Copy chat: pick messages from a list colored as in chat.
- Crafting pop-ups: what you make, and skill-ups in crafting professions,
  Cooking and First Aid, flash mid-screen like the gathering ones (option).
- Better Native Frames: when it's loaded, Ironbark leaves the party / raid
  look, the small frames and the buff icons on party / raid frames to it.
- Fixed: "the game refused ChatFrame1:EnableMouse()" when chat faded in or
  out during a fight.
- Fixed: the always-shown cast bar sat on top of the settings menus.
- Fixed: errors when the game hides combat values (buff icons, meters, small
  frames, cast bar colors).
- Options asked for during a fight open when it ends.
- Support: Lua errors from Ironbark's own code are saved for support even
  with Lua errors switched off; /ibui trace turns the game's taint log on
  or off.

- Druid bar spells: Insect Swarm on Shift+2, next to Moonfire on 2, so both
  DoTs open a fight on one finger. Thorns moves to Shift+3 and Remove Curse,
  Cure Poison and Rebirth each slide one key right; Hibernate is no longer
  placed on the bars. Run "Bar spells" again to apply it.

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
