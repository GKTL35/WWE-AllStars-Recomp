#!/usr/bin/env bash
# WWE All Stars Recomp for the PS4, on iHaiDeeZ's PS4 SDK (the base of his Gears of War 2 and Raging Blast 2 ports).
# Run in WSL (Ubuntu), the files of this folder beside this script: icon0.png, pic1.png.
#   bash wwe-ps4-build-wsl.sh          build (or continue building)
#   bash wwe-ps4-build-wsl.sh clean    start the build folder over
#   bash wwe-ps4-build-wsl.sh full     FULL edition: the game files go inside the .pkg (for your own use; needs the
#                                      extracted recomp release, see REL below; about 6-10 GB free in WSL)
# NOT TESTED on a console by its author: errors are collected into ~/wwe-port/ps4-errors.txt for me.
set -uo pipefail
VERSION=00.21
W="$HOME/wwe-port"; WWE="$W/wwe"; KIT="$HOME/ps4-kit"
REF="$W/ref"; SDK="$W/sdk-ps4"; UP="$W/rexglue-up"; GEN="$W/gen-ps4"; ST="$W/gen-stage"; B="$W/build-rexapp"
KIT_COMMIT=9c4db0d987978a6f8220df19c1b2b7f4ca25ffb1
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
say() { printf '\n== %s\n' "$*"; }
die() { printf '\nFAILED: %s\n' "$*" >&2; exit 1; }
GENDIR=default; [ -d "$WWE/generated/ps4" ] && GENDIR=ps4
[ -d "$WWE/generated/$GENDIR" ] || die "no generated code: run wwe-codegen-wsl.sh first"
echo "generated code: $GENDIR"
[ -f "$KIT/toolchain/env.sh" ] || die "no ~/ps4-kit: run setup-ps4-wsl.sh first"
FULL=0; for a in "$@"; do [ "$a" = full ] && FULL=1; done
[ "${1:-}" = clean ] && rm -rf "$B"
mkdir -p "$W" "$REF"

say "1/6 project update"
git -C "$WWE" fetch -q origin ps4-port-groundwork && git -C "$WWE" checkout -q ps4-port-groundwork && git -C "$WWE" pull -q --ff-only origin ps4-port-groundwork
git -C "$WWE" log -1 --oneline
[ -f "$WWE/ps4/rexapp/main.cpp" ] || die "the project has no ps4/rexapp: pull failed (send me the lines above)"

say "2/6 ps4-kit (the kit with the Mesa tessellation fix and the newer runtime)"
cd "$KIT" || die "no $KIT"
if [ "$(git rev-parse HEAD)" != "$KIT_COMMIT" ]; then
  git fetch -q origin || true
  git checkout -q -f "$KIT_COMMIT" || die "cannot check out ps4-kit $KIT_COMMIT (send me this line)"
fi
chmod +x toolchain/*.sh scripts/*.sh gpu/*.sh gpu/host/*.sh toolchain/bin/* 2>/dev/null || true
git log -1 --oneline
if [ ! -f "$W/.mesa-built-$KIT_COMMIT" ]; then
  echo "building the kit's Mesa with its newer patches: this takes a long time the first time. Keep the window open."
  # an existing Mesa tree got the series when it was first made: add the patches the newer kit carries on top
  MSRC="$HOME/ps4kit-build/src/mesa"
  if [ -d "$MSRC/.git" ]; then
    have=$(git -C "$MSRC" rev-list --count mesa-26.0.8..HEAD 2>/dev/null || echo 0)
    total=$(ls "$KIT"/gpu/mesa-patches/*.patch | wc -l)
    echo "Mesa tree has $have of $total patches"
    if [ "$have" -lt "$total" ]; then
      ls "$KIT"/gpu/mesa-patches/*.patch | tail -n +$((have + 1)) | xargs git -C "$MSRC" -c user.name=ps4-kit -c user.email=ps4-kit@localhost am -q \
        || { git -C "$MSRC" am --abort 2>/dev/null; die "could not add the newer Mesa patches (send me this line; delete ~/ps4kit-build/src/mesa to start it over)"; }
    fi
  fi
  bash gpu/build-mesa.sh > "$W/mesa-build.log" 2>&1 || { tail -30 "$W/mesa-build.log"; die "the Mesa build failed (send me ~/wwe-port/mesa-build.log)"; }
  touch "$W/.mesa-built-$KIT_COMMIT"
fi

say "3/6 the PS4 SDK sources (ReXGlue-nx + MP3-PS4 + Vigilante 8 + Gears of War 2 changes)"
clone() { # url dir commit
  [ -d "$2/.git" ] || git clone -q "$1" "$2" || die "clone of $1 failed"
  git -C "$2" checkout -q -f "$3" 2>/dev/null || { git -C "$2" fetch -q origin "$3" && git -C "$2" checkout -q -f "$3"; } || die "no commit $3 in $1"
}
GOW2_BASE=edac7a3c012643e771ee658a12185215f5d77295
clone https://github.com/iHaiDeeZ/Gears-of-War-2-PS4 "$REF/gow2" "$GOW2_BASE"
clone https://github.com/iHaiDeeZ/Vigilante-8-Arcade-PS4 "$REF/vig8" a222a94
clone https://github.com/iHaiDeeZ/MP3-PS4 "$REF/mp3" b6ed8a61b2502c23090af7faa13543e5fba54a53
if [ ! -f "$SDK/.wwe-sdk-ready" ]; then
  rm -rf "$SDK"
  git clone -q https://github.com/nx-mod/rexglue-sdk-nx "$SDK" || die "clone of rexglue-sdk-nx failed"
  git -C "$SDK" checkout -q -b ps4 f961303fe3c6e3a90905b379ff4bf3de9a35a757 || die "no SDK commit"
  for p in "$REF/mp3/patches/sdk-ps4.patch" "$REF/vig8/patches/sdk-vig8.patch" "$REF/gow2/patches/sdk-gow2.patch"; do
    git -C "$SDK" apply --whitespace=nowarn "$p" || die "SDK patch $(basename "$p") does not apply (send me this line)"
    git -C "$SDK" add -A >/dev/null 2>&1
    git -C "$SDK" -c user.name=wwe -c user.email=wwe@localhost commit -q -m "$(basename "$p")"
  done
  touch "$SDK/.wwe-sdk-ready"
fi
# this project's own changes to the SDK (ps4/patches/sdk-wwe.patch), applied on top of the three ports' patches;
# if the patch changed since the last run, the files it touches go back to the ports' version first
WP="$WWE/ps4/patches/sdk-wwe.patch"
if [ -f "$WP" ]; then
  WH=$(sha256sum "$WP" | cut -d' ' -f1)
  if [ "$(cat "$SDK/.wwe-patch-hash" 2>/dev/null)" != "$WH" ]; then
    git -C "$SDK" apply --numstat "$WP" | awk '{print $3}' | while read -r f; do git -C "$SDK" checkout -q -- "$f" 2>/dev/null || true; done
    git -C "$SDK" apply --whitespace=nowarn "$WP" || die "ps4/patches/sdk-wwe.patch does not apply (send me this line)"
    echo "$WH" > "$SDK/.wwe-patch-hash"
    echo "applied ps4/patches/sdk-wwe.patch to the SDK"
  fi
fi
# third-party sources the SDK does not carry: ReXGlue's own repository at the commit the ports use
if [ ! -f "$UP/.ready" ]; then
  rm -rf "$UP"; mkdir -p "$UP"; cd "$UP"
  git init -q && git remote add origin https://github.com/rexglue/rexglue-sdk.git
  UPC=$(awk '$1=="rexglue-sdk"{print $2}' "$REF/gow2/patches/BASE.txt")
  git fetch -q --depth 1 origin "$UPC" || die "fetch of rexglue-sdk $UPC failed"
  git checkout -q FETCH_HEAD || die "checkout of rexglue-sdk failed"
  for m in fmt spdlog tomlplusplus simde utfcpp cli11 imgui o1heap xxHash libmspack vulkan-headers spirv-headers sdl3 FFmpeg glslang spirv-tools vulkan-memory-allocator; do
    echo "fetching thirdparty/$m ..."
    git submodule update --init --depth 1 -- "thirdparty/$m" >/dev/null 2>&1 || die "could not fetch thirdparty/$m"
  done
  touch "$UP/.ready"
fi
rsync -a --ignore-existing --exclude=.git "$UP/thirdparty/" "$SDK/thirdparty/" || die "rsync of thirdparty failed"
for f in config.h config_ps4_x86_64.h; do
  cmp -s "$REF/gow2/patches/ffmpeg/$f" "$SDK/thirdparty/FFmpeg/$f" || cp "$REF/gow2/patches/ffmpeg/$f" "$SDK/thirdparty/FFmpeg/$f"
done

say "4/6 the game's recompiled code for the PS4"
rm -rf "$ST"; mkdir -p "$ST"
rsync -a "$WWE/generated/$GENDIR/" "$ST/" || die "no generated code in $WWE/generated/$GENDIR"
PCH="$ST/wweallstars_pch.h"
[ -f "$PCH" ] || die "no wweallstars_pch.h in the generated code"
if grep -q '^#if REX_PLATFORM_WIN32 || (REX_PLATFORM_MAC && REX_ARCH_ARM64)' "$PCH"; then
  sed -i '/^#if REX_PLATFORM_WIN32 || (REX_PLATFORM_MAC && REX_ARCH_ARM64)/s/REX_PLATFORM_WIN32/REX_PLATFORM_WIN32 || REX_PLATFORM_PS4/' "$PCH"
fi
if ! grep -q 'REX_PLATFORM_PS4' "$PCH"; then
  echo "NOTE: the precompiled header has no PS4 branch; its platform lines:"; grep -n 'REX_PLATFORM' "$PCH" | head -20
fi
python3 -I "$WWE/ps4/tools/patch_switch_traps.py" "$ST/*.cpp" > "$W/patch_switch_traps.log" 2>&1 || { tail -20 "$W/patch_switch_traps.log"; die "patch_switch_traps failed (send me the lines above)"; }
tail -1 "$W/patch_switch_traps.log"
# The Jaguar has no fused multiply-add, so std::fma runs in software (~14 % of the game's CPU time in the
# profile). wwe_fma (ps4/rexapp/wwe_fma.h) gives the same result with ordinary multiplies and adds.
[ -f "$WWE/ps4/rexapp/wwe_fma.h" ] || die "ps4/rexapp/wwe_fma.h is missing (the project pull failed?)"
cat "$WWE/ps4/rexapp/wwe_fma.h" >> "$PCH"
FMA_FILES=$(grep -l 'std::fma(' "$ST"/*.cpp 2>/dev/null | wc -l)
grep -l 'std::fma(' "$ST"/*.cpp 2>/dev/null | xargs -r sed -i 's/std::fma(/wwe_fma(/g'
echo "fast fma: $FMA_FILES files use it"
# only the files whose text changed are copied, so Ninja rebuilds only those
python3 -I - "$ST" "$GEN" <<'PY'
import filecmp, os, shutil, sys
new, old = sys.argv[1:]
os.makedirs(old, exist_ok=True)
names = set(os.listdir(new)); changed = 0
for n in sorted(names):
    a, b = os.path.join(new, n), os.path.join(old, n)
    if not os.path.isfile(a): continue
    if not os.path.isfile(b) or not filecmp.cmp(a, b, shallow=False):
        shutil.copy2(a, b); changed += 1
for n in set(os.listdir(old)) - names:
    p = os.path.join(old, n)
    if os.path.isfile(p): os.remove(p)
print(f"gen-ps4: {changed} of {len(names)} files changed")
PY

say "5/6 configure and compile (very long the first time; keep the window open)"
# shellcheck disable=SC1091
source "$KIT/toolchain/env.sh"
export PATH="$PSB/host-tools/bin:$PATH"
STUBS="$W/stubs_auto.cpp"
rm -f "$STUBS"   # recreated below for the hooks that are still not compiled (the cheats and fixes are real now)
configure() {
  local extra=""; [ -f "$STUBS" ] && extra="-DWWE_AUTO_STUBS=$STUBS"
  ps4_cmake -S "$WWE/ps4/rexapp" -B "$B" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PROJECT_wweallstars_INCLUDE="$KIT/ps4-kit.cmake" -DPS4_KIT_NETFS=OFF \
    -DREXSDK_DIR="$SDK" -DWWE_GENERATED="$GEN" -DREXGLUE_PLATFORM_PS4=ON -DREXGLUE_BUILD_HOST_TOOLS=OFF \
    -DREXGLUE_USE_VULKAN=ON -DREXGLUE_ENABLE_TRACY=OFF -DREXGLUE_BUILD_TESTS=OFF -DWWE_VERSION="$VERSION" $extra \
    > "$W/ps4-configure.log" 2>&1
}
configure || { tail -40 "$W/ps4-configure.log"; die "configure failed (send me the lines above, and ~/wwe-port/ps4-configure.log)"; }
gen_stubs() {  # stand-ins for the game's own hook functions that this build does not compile
  python3 - "$W/ps4-build.log" "$WWE" "$STUBS" <<'PY'
import re, sys, glob
log, wwe, out = sys.argv[1:4]
undef = sorted(set(re.findall(r'undefined symbol: (Wwe\w+)\(([^)]*)\)', open(log, errors='ignore').read())))
if not undef:
    sys.exit(1)
srcs = ''.join(open(f, errors='ignore').read() for f in glob.glob(wwe + '/src/**/*.cpp', recursive=True))
lines = ['// generated by wwe-ps4-build-wsl.sh: stand-ins for hooks this build does not compile\n', '#include <rex/ppc/context.h>\n']
for name, params in undef:
    m = re.search(r'^([A-Za-z_][\w:<>\s\*&]*?)\s+' + name + r'\s*\(', srcs, re.M)
    ret = re.sub(r'^(static|inline|extern)\s+', '', m.group(1).strip()) if m else 'void'
    args = ', '.join(f'{t.strip()} a{i}' for i, t in enumerate(params.split(',')) if t.strip())
    body = '' if ret == 'void' else (' return false;' if ret == 'bool' else ' return {};')
    lines.append(f'{ret} {name}({args}) {{{body} }}\n')
old = open(out).read() if glob.glob(out) else ''
have = {l.split('(')[0].split()[-1] for l in lines[2:]}
for l in old.splitlines(True)[2:]:   # keep the stand-ins from earlier rounds
    nm = l.split('(')[0].split()[-1] if '(' in l else ''
    if nm and nm not in have:
        lines.append(l if l.endswith('\n') else l + '\n')
new = ''.join(lines)
open(out, 'w').write(new)
print(f'{len(undef)} hook stand-in(s) written' + (' (unchanged)' if new == old else ''))
sys.exit(0 if new != old else 2)
PY
}
mem_mb=$(( $(awk '/^MemAvailable:/ {print $2}' /proc/meminfo) / 1024 ))
JOBS=$(( mem_mb / 1500 )); [ "$JOBS" -lt 1 ] && JOBS=1; [ "$JOBS" -gt "$(nproc)" ] && JOBS=$(nproc)
echo "compile jobs: $JOBS"
rc=1
for attempt in 1 2 3; do
  ninja -C "$B" -k 0 -j"$JOBS" wweallstars_eboot > "$W/ps4-build.log" 2>&1; rc=$?
  [ "$rc" = 0 ] && break
  if gen_stubs; then configure || break; echo "retrying with the generated hook stand-ins..."; else break; fi
done
grep -E "error:|undefined symbol|FAILED:|missing module" "$W/ps4-build.log" | sed 's/^\/[^ ]*\/\(sdk-ps4\|wwe\|gen-ps4\)\//\1\//' | sort | uniq -c | sort -rn > "$W/ps4-errors.txt"
echo "ninja exit code $rc; $(grep -c 'error:' "$W/ps4-build.log") compiler error(s), $(grep -c 'undefined symbol' "$W/ps4-build.log") undefined symbol line(s)"
if [ "$rc" != 0 ]; then
  echo; echo "---- first 60 distinct errors ----"; head -60 "$W/ps4-errors.txt"
  echo; echo "Attach this whole file to your message (not just the lines above): $W/ps4-errors.txt   (full log: $W/ps4-build.log)"
  exit 1
fi

say "6/6 package"
EBOOT="$B/wweallstars_eboot/eboot.bin"; [ -f "$EBOOT" ] || die "no $EBOOT"
echo "built: $EBOOT"
STAGE="$B/stage"; rm -rf "$STAGE"; mkdir -p "$STAGE/sce_sys"
cp "$EBOOT" "$STAGE/eboot.bin"
findart() { for d in "$HERE" /mnt/c/Users/*/OneDrive/Documents/ps4 /mnt/c/Users/*/Documents/ps4; do [ -f "$d/$1" ] && { echo "$d/$1"; return; }; done; }
ICON="$(findart icon0.png)"; PIC="$(findart pic1.png)"
if [ -n "$ICON" ]; then cp "$ICON" "$STAGE/sce_sys/icon0.png"; echo "icon: $ICON"
else cp "$KIT/samples/kit-test/sce_sys/icon0.png" "$STAGE/sce_sys/"; echo "WARNING: icon0.png not next to the script, using the ps4-kit test icon"; fi
if [ -n "$PIC" ]; then cp "$PIC" "$STAGE/sce_sys/pic1.png"; echo "splash: $PIC"; else echo "NOTE: pic1.png not next to the script, no splash image"; fi
SUFFIX=""
if [ "$FULL" = 1 ]; then
  if [ -z "${REL:-}" ]; then
    for d in /mnt/c/Users/*/Downloads/WWEAllStarsRecomp-2.0.0-9c265f1-win-x64 /mnt/c/Users/*/Downloads/WWEAllStarsRecomp-1.0.0-4cd791d-win-x64; do
      [ -d "$d/gamedata" ] && REL="$d" && break
    done
  fi
  [ -d "${REL:-}/gamedata" ] || die "full edition: no extracted recomp release with gamedata/ (set REL=/path/to/WWEAllStarsRecomp-...)"
  echo "full edition: copying the game files from $REL into the package (this takes a while)"
  mkdir -p "$STAGE/gamedata" "$STAGE/updatedata"
  cp -r "$REL/gamedata/." "$STAGE/gamedata/" || die "could not copy gamedata"
  [ -d "$REL/updatedata" ] && cp -r "$REL/updatedata/." "$STAGE/updatedata/"
  # the app cannot copy default.xexp into the read-only package at run time: put it next to the xex now
  XEXP="$(find "$STAGE/gamedata" "$STAGE/updatedata" -maxdepth 1 -iname default.xexp | head -1)"
  [ -n "$XEXP" ] || die "full edition: no default.xexp (Title Update 2) in the release's gamedata/ or updatedata/"
  XNAME="$(basename "$(find "$STAGE/gamedata" -maxdepth 1 -iname default.xex | head -1)")"
  [ -n "$XNAME" ] || die "full edition: no default.xex in gamedata/"
  [ -f "$STAGE/gamedata/${XNAME}p" ] || cp "$XEXP" "$STAGE/gamedata/${XNAME}p"
  du -sh "$STAGE" | sed 's/^/package contents: /'
  SUFFIX="-full"
fi
PKG="$(NO_RIGHT_SPRX=1 bash "$KIT/scripts/make-pkg.sh" "$STAGE" PWWE00001 "WWEAllStarsRecomp" "$VERSION" ALLSTARSRECOMP "$PSB/out" | tail -1)"
mkdir -p "$KIT/out"; cp "$PKG" "$KIT/out/WWEAllStarsRecomp-v$VERSION$SUFFIX.pkg"
ls -la "$KIT/out/WWEAllStarsRecomp-v$VERSION$SUFFIX.pkg"
echo; echo "Copy it to Documents:  cp $KIT/out/WWEAllStarsRecomp-v$VERSION$SUFFIX.pkg /mnt/c/Users/alsay/OneDrive/Documents/ps4/"
