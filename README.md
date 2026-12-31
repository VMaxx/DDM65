# DarkDelve MEGA65

A real-time, first-person dungeon crawler for the MEGA65, in 45GS02 assembly.

> Far below the ruined keep of Varghul, the Heartstone burns in the Deep Forge.
> Lead four heroes down through twelve levels of darkness and claim it.

It has 12 levels, 19 kinds of monster and a dragon, rune magic, chests, levers and gates, an
auto-map and saved games. Win it, and it makes new random dungeons. It is the MEGA65
version of DarkDelve X16, which came from DarkDelve 64, a Commodore 64 cartridge game. The code
was written by Claude, an AI, working with the game's designer.

The original motivation was to make a C64 Dungeon Master like game I tried to keep
it within 1 disk or 1 cartridge so that's the original limits.  Then I decided to 
have Claude port it to X16 so to make things go quicker I used a bunch of AI
services to make sprites and bought a sound pack and had to edit them some 
to get what I was wanting to see.  I stumbled on the Raycaster demo and had 
Claude change out the character based rendering walls to graphics.  This is the port from
the X16 Commander version to the Mega65.  It has been
an interesting venture into my AI learning experience.

## Playing

The finished game is `game\darkdelve_m65.d81`, a disk image that starts by itself; nothing needs
to be built. It needs the MEGA65's 8 MB of attic RAM; without it the game stops at a red screen.

**In the emulator** (xmega65, from [Xemu](https://github.com/lgblgblgb/xemu), set up with a
MEGA65 ROM):

```powershell
.\xmega65.exe -besure -8 "C:\DarkDelve\game\darkdelve_m65.d81" -autoload
```

**On a real MEGA65**, copy the .d81 to the SD card, mount it as drive 8 and start from it. So far the
game has only been tried in the emulator, so please say how it goes.

Your saved game is on the disk image too, and so is the note that the random dungeons are open. There is
one saved game. Do not write other files to this disk, and keep a copy of the original.

### Controls

| Key | Action |
| --- | --- |
| `W` / `S`, cursor up/down | step forward / back |
| `A` / `D` | step left / right |
| `Q` / `E`, cursor left/right | turn left / right |
| `SPACE` | open or close a door, pull a lever, drink, pray at a shrine, read |
| `1`-`4` | a hero attacks the square ahead (3 and 4 need a sling, bow or wand, or the hero in front of them to be dead) |
| `F1` `F3` `F5` `F7` | choose the caster (hero 1-4) |
| `Z X C V B N` | runes: Ember, Tide, Stone, Gale, Dawn, Mend |
| `RETURN` / `DEL` | cast the spell / clear the runes |
| `G` | pick up an item; open a chest you stand on |
| `I` | inventory: `W/S` select, `U` use, `E` equip, `D` drop, `T` take, `I` leave |
| `R` | rest (any key wakes) |
| `K` / `L` | save / load |
| `P` | gliding on or off |
| `H` | help and the list of spells |

Steps and turns glide from square to square. `P` turns that off and on again; it is on whenever the
game starts. Walk into stairs to use them.

Watch your step: some plates in the floor set off arrows or poison gas, and a few traps
cannot be seen. Poisoned heroes have green HP, which does not heal by itself: use a red
vial, a healing spell or a shrine.

A joystick in port 2 steps and turns; fire opens and uses.

### Spells

| Spell | Runes | Mana | Effect |
| --- | --- | --- | --- |
| Firebolt | Z V | 6 | fire damage to the first monster in line |
| Firestorm | Z V C | 15 | heavy fire damage |
| Frost Shard | X V | 5 | cold damage, slows the target |
| Glow | B | 4 | full magical light |
| Mend | N | 5 | heals the most wounded hero |
| Great Mend | N B | 12 | heals the whole party |
| Stoneward | C N | 8 | halves damage taken for 60 seconds |
| Nourish | N X | 10 | +60 food for the party |

## Building

On Windows, with Python 3 and numpy (`pip install numpy`),
[64tass](https://sourceforge.net/projects/tass64/) and Xemu's xmega65:

```powershell
.\build.ps1 -Run -Tass C:\path\64tass.exe -Emulator C:\path\xmega65.exe
```

The last two can be left out if the programs are in the `PATH`. The build makes
`build\darkdelve_m65.d81`, a new disk every time, without the old one's saved game; `game` stays as
it is. If PowerShell will not run the script, use
`powershell -ExecutionPolicy Bypass -File .\build.ps1`.

**A build from here has the simple sounds**, not the recorded ones, except for one
monster: the recordings may not be passed on as files (see *Credits*). To have others, put your
own WAV files in `sounds`.

How to edit levels is in `src\MAPS.md`, the monsters' stats and simple sounds in
`monsters\README.md`, pictures and recordings below.

To try a level without playing up to it:

```powershell
.\build.ps1 -Level 12 -Run
```

A new game then starts beside that level's stairs up, with a party about as strong as one that
walked there. It is on a disk of its own, `build\darkdelve_m65_level.d81`.

## Random dungeons

Once the Heartstone has been taken, the title page offers `R: RANDOM DUNGEON`:
as many levels as the built-in dungeon has, new every time, with the Heartstone
on the last one. The game makes them itself (`src\random.asm`) from a 16-bit
number that is kept in the save. That they are
open is noted on the disk, so a new disk closes them again; a `build.ps1 -Level n` build always offers them. They start on level 1 with a new
party in every build.

- Monsters come from the files in `monsters\`, sorted by `xp`: each level picks
  from 5 types, stronger ones further down. New monsters join in by themselves.
- Each level has food, water, a torch, a red vial, one more item and a chest
  (`RD_GEAR` in `tools\build_data.py` has what it may hold), 9 to 12 monsters (2
  more guard the Heartstone), up to 8 doors, perhaps a fountain, a shrine and
  false walls. There are no locked doors, gates, levers, pits, traps or teleporters.
- After a change to the generator, the monsters' order or xp, `RD_GEAR` or the
  number of levels, a dungeon comes out differently: raise `RD_VER` in
  `src\random.asm`, and saves of older random dungeons are refused.

## How it works

`src\m65.inc` has the memory map. The game code (`game.asm`, `ui.asm`, `level.asm`,
`random.asm`) is nearly the X16 version's. It writes text into a character screen and sounds into
copies of the SID registers, in ordinary RAM; `m65.asm` shows and plays them.

- **Picture**: 320x200. The view is made of 256-colour characters (24x16 of them), the text of
  ordinary ones. There are two views: one is shown while the other is drawn.
- **3D view** (`cast.asm`): the X16's ray casting with the same 64x64 textures. The DMA controller
  draws each column, scaling it as it copies.
- **Monsters and items** (`things.asm`): drawn into the same hidden view by DMA, one job a
  column, leaving out the transparent dots. No hardware sprites.
- **Gliding** (`glide.asm`): a step or turn shows 11 pictures on the way, one a tick, in the time it takes
  anyway. They come from 33 fixed places, whose rays are worked out in advance (`tools\build_glide.py`).
  Their floors would not fit on the disk, so the game draws them when it starts, which takes 4 seconds. Monsters
  and items are scaled to their distance. If a machine is too slow, pictures are left out, not time added.
- **Speed**: about 4 to 6 ms for a new view, measured in the emulator, also while gliding. A step still takes 240 ms, as on
  every version (`STEP_TIME` in `main.asm`).
- **Attic RAM**: pictures, textures, palettes, levels and songs in the first megabyte, the recorded
  sounds in the second (`tools\build_m65.py`), the stretched textures and the glide's tables in the third, its
  floors and rays in the other five. All 8 MB are in use.
- **Disk** (`f011.asm`, `boot.asm`): one small program and a packed stream of sectors, made by
  `tools\make_d81.py`. The game drives the floppy controller itself. After loading, the disk is
  only needed for saving, loading and the note that random dungeons are open. To the MEGA65's own
  DOS the data looks like two partitions; do not write other files on this disk.
- **Recorded sounds**: `sounds\*.wav`, played by the audio DMA on both sides. `sounds\names.txt`
  says what each is for. Whatever has no recording gets the simple sound on the SIDs.
- **Music**: arranged from the MIDI files for four SIDs, 12 voices (`SONGS` in
  `tools\build_music.py`).
- On an NTSC picture every sixth frame is left out of the game's clock, so it runs at 50 ticks
  a second everywhere.

The view uses the raycasting method from JeffreyH's X16 raycaster demo, posted on
the [Commander X16 forum](https://cx16forum.com/forum/viewtopic.php?p=8443); the code and the
textures are DarkDelve's own. The party moves a square and turns 90 degrees at a time, so
`tools\build_cast.py` and `build_glide.py` work all the rays out beforehand. The view ends in
darkness 3 squares ahead, 2 when half the torch is gone and 1 when it is out.

## Walls and floors

Their pictures are 64x64 PNG files in `art\walls`. Paint over one in any program
and build. To see them all together, run `python tools\build_cast.py` after a build: it makes
`gen\cast_preview.png` (in the X16's slightly coarser colours).

| How it is painted | What the game shows |
| --- | --- |
| Greys | stone, in the level's wall colour |
| Greens (as in `stairs_down.png`) | stone in the level's floor colour |
| Other colours | the nearest of 14: 5 browns, 3 blue-greys (steel), 2 golds, red, blue, light blue, off-white |
| Pure black | black |
| Transparent | what is behind: `wall.png`, or `floor.png` for the plate and teleporter. In `open_door.png`: the opening, which you see through |

So a change to `wall.png` also shows round the fountain, the levers and so on.
`floor.png` and `ceiling.png` only have shades: colours count as greys. Those two,
`plate.png` and `teleporter.png` are seen from above, the far side at the top.

`open_door.png` is an opened door and a raised gate alike. It is drawn over what
is behind it, leaving out the transparent part.

The fountain, shrine and teleporter move: while one is in view, the game changes
between `fountain.png` and `fountain2.png` and so on every half second
(`ANIM_TIME` in `src\main.asm`). Without its second file a picture stands still.

The pit is drawn by `flat_pictures` in `tools\build_cast.py`, and while gliding by `pit_walls` and
`pits` in `tools\build_glide.py`.

`tools\draw_walls.py` drew the originals. It makes only the missing files, or
the ones you name (`draw_walls.py door gate`), which **writes over** what you
painted there. The colours are in `tools\walls.py`.
`art\walls\DarkDelve X16 walls.txt` has them as a paint.net palette; run
`tools\walls.py` to make it again after changing them.

## Monsters and items

Their pictures are PNG files with a transparent background, one for each
monster (`art\monsters`, 192x64) and item (`art\items`, 128x32). To change one,
paint over it in any program and build.

| | Boxes, left to right | Width of each |
| --- | --- | --- |
| Monster | 1 square away, attacking, 2 away, 3 away | 64, 64, 32, 32 |
| Item | on your own square, 1 away, 2 away, 3 away | 64, 32, 16, 16 |

Each picture stands on the last line, in the middle of its box. Use any
colours: `tools\build_art.py` picks the 32 that suit all the pictures best (they
can also use some of the doors' colours), and darkens the ones further away.
`gen\art_preview.png` shows them as the game does.

The originals are little sculptures, made of shaded balls, tubes and flat
pieces in `tools\figures.py`. `tools\draw_art.py` turns those into the PNG
files: only the missing ones, or the ones you name (`draw_art.py RAT SWORD`),
which **writes over** what you painted there.

A new monster (`monsters\NN_name.txt`) without a PNG file gets the C64 picture
from its text file. The pictures of the others in `monsters\*.txt` have no
effect here. The build stops if there are too many pictures.

**The boss** is a monster whose PNG file is 384x96: four boxes of 96x96, standing
and three pictures of its attack. The build makes the smaller ones for 2 and 3
squares away. `src\boss.asm` places it. There can be one boss, on one level, and it is never in the
random dungeons. `'boss_drops'` in its level (`tools\build_data.py`) is what it
leaves behind when it dies.

`src\things.asm` draws them. It shows the nearest monster and items ahead, to
the left and to the right, up to 3 squares away, and leaves out the columns
where a wall is nearer. A monster that is hit flashes white.

A chest keeps its full size, with up to three of the items on its square in a
heap in front of it (`heap_dx`, `heap_dy`). Without a chest, two are shown.

## Recorded sounds

The monsters' attacks and the other effects are recordings, from the WAV files in `sounds`,
played by the audio DMA. Anything without a recording has a simple sound on the SIDs: the
`sound:` lines in `monsters\*.txt` and the `sfx_` tables in `src\data.asm`.

- Name a file after its monster: `rat.wav` (or `01_rat.wav`). A monster without
  a file keeps its `sound:` line.
- Or keep a file's own name and say in `sounds\names.txt` what it is for:
  `gate = chain-mechanism-rattle.wav`. That file lists all the effects: `step`,
  `bump`, `swing`, `hit`, `hurt`, `spell`, `door`, `pick`, `die`, `tele`,
  `click`, `switch`, `locked`, `lockedchest`, `openchest`, `gate`, `unlock`,
  `drop`, `fountain`, `shrine`, `arrow`, `gas` (the traps). The build names any WAV that is not used.
- Any uncompressed WAV will do (8 to 32 bit, mono or stereo, any rate).
  `tools\build_sound.py` makes it 8 bit mono at 16 kHz and equally loud, and
  cuts silence off the ends. For a quieter one put a volume in `names.txt`:
  `step = step.wav, 25%`. There is room for about 34 seconds in all; with more, the
  rate of all of them goes down to 12 or 8 kHz. One sound can last 4 seconds. The
  build prints the rate and the room taken.
- One recording plays at a time: a new one cuts off the last, so a `step.wav`
  would cut off a spell. Only a gate waits for the switch, and a door or chest for
  its lock, and a new level for the death that brought it (`sfx_next`).
- **Death sounds:** `rat_death.wav`, or in `names.txt` a line such as
  `demon_death, troll_death = roar.wav`; a file with several uses is stored only
  once. A monster without one plays its attack sound at 70% speed (`DYING` in
  `build_sound.py`), fading out within 1.6 seconds (`FADE_LEN` in `src\m65.asm`).
  When room gets short, the deaths go down to 12 or 8 kHz before the rest does.
- An attack sound should not be longer than the time between two attacks,
  `speed:` / 50 seconds or a little more.
- `tools\make_sounds.py` made a first set: the monsters, `door`, `openchest` and
  `tele`. It makes only the files that are missing.
- `SND_VOL` in `src\m65.asm` is their volume against the other effects.

## Testing

`sh tools/asm.sh` (from Git Bash, after a build) makes a test build of the program. Then

```powershell
python tools\test.py "SPACE wait:50 SPACE wait:50 SPACE wait:50 W snap go:12,5,4,N snap"
```

plays keys in the emulator, without a window, and puts the pictures on `build\test\sheet.png`. The notes
at the top of `test.py` have all the words, and `--emulator` for where xmega65 is. The grey number in a
test build is the time for the last view, in tenths of a millisecond (hexadecimal).

## Licence

Copyright (c) 2026 Shane Bumpurs. The [MIT License](LICENSE) covers this project,
**except** the music, the recorded sounds and the public domain parts:

| Part | Terms |
| --- | --- |
| Code, tools, levels and pictures | MIT |
| Music (`music`, and the arrangements in the built game) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); the funeral march is public domain |
| Recorded sounds (in the disk image in `game`) | only as part of this game; they may not be taken out and passed on (see *Credits*) |
| Font, and the two pictures the skull key was made from | public domain / CC0 |

## Credits

Raycasting method: JeffreyH's
[raycaster demo for the X16](https://cx16forum.com/forum/viewtopic.php?p=8443) (2021).

Recorded sounds: [Outta This World Audio](https://moneywithjjcom.itch.io/), from this
[itch.io bundle](https://itch.io/s/221343/christmas-sale-30-off-sound-effects-libraries-and-packs);
all but `icemosq.wav`, which `tools\make_sounds.py` made. They are royalty-free for use
in a game ([licence](https://sounds.moneywithjj.net/licensing/)), but the files
**may not be passed on by themselves**. So they
are only in the built game, not in `sounds`. The maker
says they were generated with AI (ElevenLabs) and edited by hand.

Music: title music *Opening 03* and victory music *Opening 02* from
**Fantasy Musica** by [Beau Buckley](https://opengameart.org/users/fantasy-musica),
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), arranged from the MIDI
files for four SIDs; the arrangements are under the same licence. Funeral
march by Chopin (public domain).

Font: [Intrepid Monochrome 8-bit Font](https://opengameart.org/content/intrepid-monochrome-8-bit-font)
from OpenGameArt ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)).

Pictures: nearly all were made with AI tools, then most were edited by hand.

- [Sprite AI](https://www.sprite-ai.art/): rat, spider, imp, golem, bat, beetle, zombie,
  fungoid, serpent, gargoyle, demon, troll, shade, the dragon
  and the dragon key.
- Google's generative AI (Nano Banana in Gemini): slime, skeleton, wraith, ice goblin, ice lice and ice
  mosquito; the walls, floor, ceiling, doors, gate, stairs, switches, fountain,
  shrine and teleporter; and the splash picture.
- Skull key: put together by the game's designer from two pictures on rawpixel.com, a
  [skull](https://www.rawpixel.com/image/2301019) drawn by D.K. Winter (public
  domain) and a [key](https://www.rawpixel.com/image/7739759) from the Cooper Hewitt museum (CC0).
- Claude: the wall inscription and most of the items.
