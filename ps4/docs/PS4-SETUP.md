# PS4 setup

1. Delete any older WWEAllStarsRecomp app. Install the `.pkg` with GoldHEN's Package Installer.
2. Game data in `/data/wwe/`:
   - `gamedata/`: your game files, with `default.xex` **and** `default.xexp` (Title Update 2) side by side
   - `updatedata/`: title update content
   - `user/0000000000000000/54510866/00000002/<pack>/`: DLC packs
3. Optional settings file `/data/wwe/wweallstars.toml`, one `name = value` per line, read at startup:
   ```
   gamma_render_target_as_unorm16 = false
   wwe_unlock_everything = true
   wwe_short_loading_screens = true
   wwe_60fps_entrances = true
   wwe_cheat_infinite_finishers = false
   wwe_cheat_infinite_signatures = false
   wwe_cheat_max_health = false
   wwe_cheat_weak_enemy = false
   wwe_cheat_no_reversal = false
   ```
4. Logo skip: take `Coalesced.ini` and `PatchTOC.txt` from the PC launcher's `cache/mod-update` folder, copy both to `/data/wwe/updatedata/` (rename the old ones to `.bak`). They are game data and are not in this repo.
5. Logs: `/data/wwe/logs/`, `boot-trace.log`, `crash.log`.

## Mods
The PC launcher builds a merged update folder when you press Play with mods on (`cache/mod-update` in the PC release). Copy every file that differs from `/data/wwe/updatedata/` (mod packages, `Coalesced.ini`, `PatchTOC.txt`) there, renaming the originals to `.bak`. The `mods` folder itself is never read by the PS4. Mod shaders and new-wrestler (DLC-style) mods are untested.
