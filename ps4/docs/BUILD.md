# Build guide (Windows + WSL Ubuntu 24.04)

Put the files of `scripts/` and `assets/` in one folder (the scripts expect `icon0.png` and `pic1.png` beside them). Edit the Windows paths at the top of `wwe-codegen-wsl.sh` to match your PC.

1. **Setup (once):** `bash setup-ps4-wsl.sh` installs the toolchain and ps4-kit.
2. **Generate game code (once, needs your files):** extract the PC recomp release so it has `gamedata/` (with `default.xex` and `default.xexp`) and run `bash wwe-codegen-wsl.sh`. It ends with `ALL DONE`.
3. **Build:** `bash wwe-ps4-build-wsl.sh`. First run takes an hour or more (Mesa, SDK sources, game). The package is `~/ps4-kit/out/WWEAllStarsRecomp-v<version>.pkg`. Add `clean` to start the build folder over.
4. If it fails, send `~/wwe-port/ps4-errors.txt` (plus `mesa-build.log` / `ps4-configure.log` if those steps failed).

Never commit the generated code or game data. The generated code is created on your PC from your own game.

## Full edition
`bash wwe-ps4-build-wsl.sh full` copies `gamedata/` and `updatedata/` of your extracted release into the package (set `REL=/mnt/c/.../WWEAllStarsRecomp-...` if it is not in Downloads). The app then reads `/app0/gamedata`. Saves, cache, logs and settings stay in `/data/wwe/`. Own use only: never share that package.
