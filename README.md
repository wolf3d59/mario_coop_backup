# mario2p: simultaneous 2-player co-op for Super Mario Bros. (Famicom Disk System)

Mario and Luigi on screen at the same time, in the original *Super Mario Brothers* (Japan) FDS
release. Each player has a controller and their own size and fire power. Neither can scroll the
other off the screen, and if either dies, both lose the life.

The patch is 361 bytes of 6502 code and data at 23 places in the game's RAM. It can go in two
ways:

- **With arbitrary code execution (ACE), using only controller input.** This builds on
  **[threecreepio/smb1j-ace-tc](https://github.com/threecreepio/smb1j-ace-tc)**, which turns the
  SMB1 FDS ACE into "controller input in, code out". threecreepio did the hard part. This
  project adds a second stage for his loader that streams our patch in through the controllers,
  then restarts the game at the title with co-op installed.
- **Without ACE:** a Lua script writes the same patch in Mesen, for when you just want to play.

This repository has no game images, BIOS files or emulators. You need your own copy of
*Super Mario Brothers (Japan).fds* (SHA-1 `383ad8e3890a95de9595f0a6087648f51177da13`, headerless)
and the FDS BIOS.

## Quick start: play co-op in Mesen

1. Install [Mesen](https://www.mesen.ca/) (2.x, or 0.9.9). Set the FDS BIOS and open your `.fds`.
2. Give Player 1 and Player 2 a controller each in the input settings.
3. Open `lua/coop-install-dual.lua`: Debug → Script Window → Open → Run.
4. When "Luigi is in" shows on the title, press Start. Pad 1 is Mario and pad 2 is Luigi.

More, including the ACE route in Mesen: [docs/mesen.md](docs/mesen.md).

## The ACE route (BizHawk)

threecreepio's movies start **after** the ACE trigger. As his README says, you set `$9C9D` = `08`
and `$07FC` = `01` yourself; the trigger's setup isn't part of his repo. With that state in place,
these inputs install co-op:

```sh
scripts/build.sh            # Linux / macOS (Windows: scripts\build.ps1)
# -> out/mario2p-dual.fm2: his setup inputs + his trampoline-building inputs + our stage and stream
```

1. In BizHawk (threecreepio used 2.11.1), load your disk and open `lua/bizhawk-ace-pokes.lua` in
   the Lua Console. It sets the two bytes as soon as the game is loaded.
2. Play or import `out/mario2p-dual.fm2`.
3. After the trigger you'll see a frozen, garbled screen for about 4 s while his trampoline loads
   our 255-byte second stage. Then a black screen for about 3.5 s while the patch streams in. Then
   the title comes back. Press Start for co-op.

The whole movie is 1848 frames (about 31 s). Our part is the last 469 frames: run
`python3 tools/mario2p.py inputs` for a frame-by-frame list.

Status: the second stage, stream and restart are verified in Mesen 0.9.9 and in a libretro build
of Mesen, with the controllers driving them. The trigger itself fires only with BizHawk's timing,
so the complete movie still needs a run in BizHawk. See [docs/testing.md](docs/testing.md).

## What's here

| Path | What |
|---|---|
| `src/coop.s`, `src/coop.cfg` | the co-op patch (ca65). `DUALDRAW=1` builds `dual` (both players drawn every frame), `0` builds `flicker` (smaller; players drawn on alternate frames) |
| `src/smb_fds.inc` | RAM names and FDS code addresses (names from the community SMB1 disassembly, matched against the FDS build) |
| `src/loader.s`, `src/loader.cfg` | the second stage (77 of the 255 bytes threecreepio's trampoline copies to `$0301`) |
| `dist/` | prebuilt outputs: `coop-<variant>.json` patch lists (`[address, hex]`), `loader.bin` |
| `lua/coop-install-*.lua` | install the patch without ACE (Mesen 0.9 / 2) |
| `lua/mesen-ace-standin-*.lua` | stand in for the trigger in Mesen, then deliver through the controllers like the movie |
| `lua/bizhawk-ace-pokes.lua` | the `$9C9D`/`$07FC` setup threecreepio's movies expect, for BizHawk |
| `tools/mario2p.py` | check your disk, write the `.fm2`, print the button sequence, regenerate the Lua (Python 3, standard library only) |
| `scripts/build.sh`, `scripts/build.ps1` | build everything on Linux/macOS or Windows. They use cc65 when installed, else the prebuilt `dist/` |
| `docs/` | [how co-op works](docs/how-it-works.md), [how the ACE delivery works](docs/ace-delivery.md), [Mesen](docs/mesen.md), [testing](docs/testing.md) |

### Tools

```sh
python3 tools/mario2p.py verify "Super Mario Brothers (Japan).fds"  # right disk?
python3 tools/mario2p.py movie -v dual -o mario2p-dual.fm2           # full input movie
python3 tools/mario2p.py inputs              # our 469 frames: buttons per pad, hex, names
python3 tools/mario2p.py inputs --all --csv  # the whole movie as CSV
python3 tools/mario2p.py lua                 # regenerate lua/ from dist/
```

`movie` needs threecreepio's `initial_setup.fm2`. It uses a local clone at
`third_party/smb1j-ace-tc` if you have one. Otherwise it downloads the file from his repository at
the commit this was tested with (`e253ddb`). To use a clone:

```sh
git clone https://github.com/threecreepio/smb1j-ace-tc third_party/smb1j-ace-tc
git -C third_party/smb1j-ace-tc checkout e253ddbb5fb9e95303305aeeee2dda7a152c9f9e
```

## Known limitations

- Star power and the flashing invincibility after a hit are shared by both players.
- Fire power recolours Mario's palette, so fire Luigi doesn't change colour, and Mario does when
  Luigi gets the flower.
- Only the player who was hit plays the death animation. On the victory walk to Toad (`dual`), the
  partner stands still.
- The title's 1P/2P choice is locked (co-op is always on), and the attract demo is off. Its space
  holds the new code.
- About 1% of frames run long in `dual` (brief hitches); `flicker` about 0.2%.
- Warp zones and the small castle elevator lifts haven't been tested.
- After the ACE route, world select stays on: B on the title picks the starting world.
- Doing the ACE by hand is still unsolved. threecreepio's trampoline-building inputs change every
  frame, so they need a TAS.

## Credits

- **threecreepio**, [smb1j-ace-tc](https://github.com/threecreepio/smb1j-ace-tc): the ACE setup,
  the controller-driven trampoline and the payload loader this builds on. `tools/mario2p.py`
  rebuilds his trampoline-building inputs following his `make_tas.js`; his `initial_setup.fm2` is
  fetched from his repository, not copied here.
- The SMB1 ACE discovery and TAS work it comes from (TASVideos submission 7167M and the people
  behind it).
- The community SMB1 disassembly (doppelganger and others), for names and structure.
