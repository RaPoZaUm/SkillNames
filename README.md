# Skill Names: Perk and Ability Names on the Skill Tree

A UE4SS Lua mod for **The Blood of Dawnwalker**, by **RaPoZaUm**.

The skill tree only shows icons, so you have to select a perk to see what it's called.
Skill Names puts each perk's and ability's name right next to its icon, on all three trees
(Witchcraft, Swordmastery and Vampirism).

- **Perks:** the name sits above the icon.
- **Ultimate perks and abilities:** the name sits below the icon, clear of the headers and
  dividers.
- **Locked perks:** names of perks you haven't bought are shown dimmer, like their icons.
- **Undiscovered perks:** the "?" perks keep their secret. Their name appears only once the game
  reveals it.
- **Any language:** names come from the game itself, so they follow your game language.

## Requirements

- The Blood of Dawnwalker (Steam), tested on Update 1.2.
- **UE4SS** for Dawnwalker (tested with v3.0.1).
- Optional: **Dawnwalker Mod Menu** (Mod Settings Menu), to change the options in game.

## Install

- **Vortex:** install and deploy as usual.
- **Manual:** extract the archive into the game folder, the one that contains `Dawnwalker`. You
  should end up with
  `Dawnwalker\Binaries\Win64\ue4ss\Mods\SkillNames\Scripts\main.lua` and `enabled.txt` next to
  `Scripts`.

Then start the game and open the skill tree (Character tab, or the level-up screen at a shrine).

## First opening after starting the game

The first time you open the skill tree after launching the game, the names take **about a
second** to appear. The shrine level-up screen is a separate screen, so the same short wait
happens the first time you open it too. The mod builds them in the background while you look at the tree, then
shows them all at once. After that they stay for the rest of the session, however often you
open the screen or switch trees.

## Settings

**In game:** Mod Settings → **Skill Names**. Changes apply when you press Apply, with no restart.

- **Show Skill Names:** on/off.
- **Text Size:** 50–200%. 100% is small and keeps the tree uncluttered.
- **Abilities Column Too:** also name the abilities on the right.
- **Dim Locked Perks:** show names of perks you haven't bought dimmer.

**Without the menu:** edit `Mods\SkillNames\config.ini`. It's created on first start.

## Uninstall or disable

- **Disable:** delete `Mods\SkillNames\enabled.txt`, or disable the mod in Vortex.
- **Remove:** delete the `Mods\SkillNames` folder.

The mod changes nothing else and never touches your saves.

## Is it safe?

- The mod only **adds text** to the skill tree screen. It reads each perk's name and whether you
  own it, and never buys, resets or changes anything.
- **Performance:** while you play it does practically nothing. When a skill tree opens (Character
  tab or shrine), it reads that screen straight from the game's menu event, with no searching and
  no stutter, and while the tree is on screen
  it checks two numbers (points spent, perks bought) every 1.5 s, only updating the names when
  one changes.
- Works alongside other UE4SS mods, including Next Step.

## Screen resolutions

The names are part of the game's own interface, sized and placed in its UI units, so they scale
with the icons at any resolution and keep the same spot relative to them. The screenshots were
taken in 4K; at 1080p everything is simply smaller, like the game's own text.

- **1080p or smaller screens:** if the names feel too small, raise **Text Size** in the settings.
- **Ultrawide or 16:10:** the names follow their icons. Tested in 16:9 only, so feedback is
  welcome.

## Known limitations

- The ~1 second build on the first opening per game launch (see above).
- If a game update renames the skill tree screen, the mod simply shows no names and writes a
  line to `UE4SS.log`.

## Credits

- **Mod:** RaPoZaUm.
- **Made with generative AI:** the code, the game research and the documentation were produced
  with Claude, an AI assistant by Anthropic. RaPoZaUm directed the design, tested every version
  in game and decided what shipped.
- **Mod Settings Menu integration** uses the API file (`dmm_api.lua`) from Dawnwalker Mod Menu's
  integration kit.
- **UE4SS team:** for the scripting framework.

## Changelog

**1.0.4:** fixes. Names now show on both the Character tab and the shrine screen whichever you
open first (before, only the first one opened got names). No more stutter at a shrine: the mod
no longer searches for the skill tree while the shrine menu is open, it reads it directly when
the screen opens. Two-line names no longer overlap their icons.

**1.0.3:** performance. No more periodic searching for the skill tree during play (each search
caused a short stutter every few seconds until the tree was first opened); names now appear in
about a second instead of 5 to 10; no checks run while the tree isn't on screen.

**1.0.2:** fixed some skill icons looking stretched while the names were loading (a long name
could widen the icon's frame). The mod's version now shows in the Mod Settings menu (it showed
"Unknown" before).

**1.0.1:** names now also show on the shrine level-up screen (it uses its own copy of the
skill tree).

**1.0.0:** first public release.
- Names above perks, below ultimate perks and abilities, on all three trees.
- Locked perks dimmed, undiscovered perks hidden.
- Mod Settings Menu support (on/off, text size, abilities, dimming).
