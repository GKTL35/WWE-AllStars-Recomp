# WWE All Stars for PS4 (WWEAllStarsRecomp)

<p align="center"><img src="art/icon0.png" width="220" alt="icon"></p>

A native PS4 build of the WWE All Stars recompilation (Xbox 360 game, ReXGlue v0.10.0) for consoles running GoldHEN (tested on a PS4 Pro, firmware 14.02). Menus, matches, sound, controller and the DLC wrestlers work.

![splash](art/pic1.png)

> **No game files are in this repo and no `.pkg` is published.** You build the package yourself from your own legal copy of the game. A `.pkg` made from it contains code translated from the game, for your own console only.

## Requirements
- PS4 with GoldHEN
- Your own WWE All Stars (Xbox 360) game files and Title Update 2 (`default.xexp`), as in the PC release's `gamedata/` and `updatedata/`
- Windows PC with WSL, Ubuntu 24.04 (about 30 GB free; 6-10 GB more for the full edition)

## Build
Put the files of [`scripts/`](scripts) and [`art/`](art) (`icon0.png`, `pic1.png`) in one folder, then in WSL:
```
bash setup-ps4-wsl.sh            # once: toolchain and ps4-kit
bash wwe-codegen-wsl.sh          # once: turns your game into C++ (ends with ALL DONE)
bash wwe-ps4-build-wsl.sh        # the package; first run takes an hour or more
bash wwe-ps4-build-wsl.sh full   # full edition: game files inside the .pkg (own use only)
```
The package is `~/ps4-kit/out/WWEAllStarsRecomp-v<version>.pkg`. Details and failure files: [docs/BUILD.md](docs/BUILD.md).

## Install
Install the `.pkg` with GoldHEN's Package Installer, then put the game data in `/data/wwe/` (not needed for the full edition). See [docs/PS4-SETUP.md](docs/PS4-SETUP.md) for folders, settings and mods.

## Features on the PS4
Title Update 2 and DLC, correct colours, PC cheats and fixes, shorter loading screens, 60 fps entrances, everything unlocked, logo skip and mods through a data overlay.

## Performance (PS4 Pro)
1v1 smooth; 3 wrestlers about 59 fps; 4 wrestlers about 47 fps; Steel Cage about 53-56 fps. The limit is game code on one CPU core. Profiling: [docs/PROFILING.md](docs/PROFILING.md).

## How it works
The Xbox 360 CPU (PowerPC) cannot run on a PS4 (x86-64). A static recompilation translates the game's machine code into C++ once, ahead of time, with [ReXGlue](https://github.com/rexglue). That code is compiled for the PS4 together with an "Xbox 360 operating system" layer (threads, files, audio, controller) and a graphics layer that turns the 360's GPU commands into Vulkan on the PS4 GPU (Mesa RADV). It is not an emulator. Source of the PS4 app: [`rexapp/`](rexapp), SDK patch: [`patches/sdk-wwe.patch`](patches/sdk-wwe.patch).

## Credits
[WWE All Stars Recomp](https://github.com/shaneomac1337/WWE-AllStars-Recomp) (BSD-3-Clause) and ReXGlue; [iHaiDeeZ](https://github.com/iHaiDeeZ)'s ps4-kit and PS4 ports ([RB2-PS4](https://github.com/iHaiDeeZ/RB2-PS4) and others); nx-mod/rexglue-sdk-nx; OpenOrbis; GoldHEN. WWE All Stars and its logos belong to their owners. Non-commercial fan project, not affiliated with THQ, WWE or Sony.
