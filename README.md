# OutRun 2006: Coast 2 Coast for PS5 (homebrew)

A PS5-only port of the PC game, title ID `PPSA99808`, rendering with Vulkan (RADV).
Based on [r4dius/outrun2-decomp](https://github.com/r4dius/outrun2-decomp), with
enhancements inspired by [OutRun2006Tweaks](https://github.com/emoose/OutRun2006Tweaks).
See [NOTICE.md](NOTICE.md).

**Status:** plays well on a console.

You need your own copy of the PC game. No game data or executable is included. The engine code
is upstream's reconstruction of the game, and it reads the game's data from your copy.

## Install a release

1. Unzip `OutRun2006-PS5-v<version>.zip`.
2. Copy everything in your installed game folder (the one with `OR2006C2C.EXE`) into `PPSA99808/pc/`.
3. Copy `PPSA99808` to `/data/homebrew/` on the console and start the title.

The first launch checks `pc/OR2006C2C.EXE` (only its data is read, it is never run) and writes a cache.

## Build

Docker is required.

```bash
./build.sh toolchain
```

```bash
./build.sh ps5
```

```bash
GAME="/path/to/installed/game" ./build.sh package
```

The first step takes one to two hours: it builds the PS5 graphics driver. The last one puts your
game files into `dist/PPSA99808`; copy that folder to `/data/homebrew/PPSA99808` on the console.

To make a release zip of the built title, without any game files:

```bash
tools/package-release.sh 1.0.0
```

## Controls

| Button | Action |
|---|---|
| Cross / Circle | confirm / back |
| Left stick | steering |
| R2 / L2 | accelerate / brake |
| Square | drift (taps the brake and lifts the throttle for a moment) |
| Triangle | change camera |
| R1 / L1 | shift up / down |
| Options | pause |
| L3 + R3 | performance panel (frame rate, frame time, CPU / GPU graphs) on / off |
| L1 + R1 + Options | quit |

## Everything unlocked

`unlock-all.txt`, next to `eboot.bin`, opens every car and colour, course set, Coast 2 Coast mission and music track
from the start. Your save keeps only what you really bought. Delete or rename it to unlock things by playing.

## Logs

`outrun2006.log` (Options > Settings > LOG FILE, on in a freshly packaged folder) and
`crash.txt`, both in the title folder.

## Differences from upstream

- PS5 only; its own build scripts (`build.sh`, `tools/container/`).
- Square is a drift button while racing, Triangle the camera.
- `unlock-all.txt` turns on upstream's two unlock switches and adds the music tracks.
- FSR is off.
- A driver change keeps a 120 Hz mode that VideoOut accepted.
- A second set of data checks for another edition of the executable
  (`src/system/exe_image_ranges_disc.inc`).

[ps5/README.md](ps5/README.md) is upstream's. It describes the settings and optional
files; its title ID, paths and build steps do not apply here. The `switch/` folder is kept because
the PS5 build compiles its shaders from it.

## Licence

The source is MIT licensed ([LICENSE](LICENSE)); other components keep their own licences
([NOTICE.md](NOTICE.md), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)). The built title
links GPL components, so the binary is distributed under GPL-3.0-or-later.
