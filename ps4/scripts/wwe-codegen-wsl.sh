#!/usr/bin/env bash
# Step 1 of the WWE All Stars PS4 port: turn YOUR game executable (+ Title Update 2) into C++ with the
# ReXGlue recompiler, inside WSL. Nothing here touches the PS4. NOT TESTED by its author: paste errors back.
#   bash wwe-codegen-wsl.sh
# Needs: Ubuntu in WSL (any), ~3 GB free. Your game files are only read from the Windows folder below.
set -euo pipefail

# Your extracted recomp release (the folder with gamedata/ and updatedata/). The first one that exists is used.
if [ -z "${REL:-}" ]; then
  for d in /mnt/c/Users/alsay/Downloads/WWEAllStarsRecomp-2.0.0-9c265f1-win-x64 \
           /mnt/c/Users/alsay/Downloads/WWEAllStarsRecomp-1.0.0-4cd791d-win-x64; do
    [ -d "$d" ] && REL="$d" && break
  done
fi
[ -n "${REL:-}" ] || { echo "no recomp release folder found in Downloads; run: REL=/mnt/c/.../folder bash $0" >&2; exit 1; }
XEX_SHA=521c2325d89470ff490efee257885a465360ffb64f9db2491eda6af7ab3a6892
XEXP_SHA=a6a4570439c1a26114199b829461e772a077638d11add2b6faeff31acb1ced6a
SDK_VER=0.10.0
SDK_URL="https://github.com/rexglue/rexglue-sdk/releases/download/v$SDK_VER/rexglue-sdk-$SDK_VER-linux-amd64.zip"
REPO=https://github.com/GKTL35/WWE-AllStars-Recomp.git
BRANCH=ps4-port-groundwork
W="$HOME/wwe-port"
mkdir -p "$W"; cd "$W"

say() { printf '\n== %s\n' "$*"; }
die() { printf '\nFAILED: %s\n' "$*" >&2; exit 1; }

say "1/5 tools"
sudo apt-get update -q
sudo apt-get install -y -q git curl unzip python3 libstdc++6 >/dev/null

say "2/5 recompiler (ReXGlue $SDK_VER, Linux build from the SDK's own releases)"
if [ -z "$(find sdk -type f -name rexglue 2>/dev/null | head -1)" ]; then
  rm -rf sdk sdk.zip sdk-x
  curl -fL -o sdk.zip "$SDK_URL" || die "could not download $SDK_URL (send me this line)"
  mkdir sdk-x && unzip -q sdk.zip -d sdk-x
  BIN="$(find sdk-x -type f -name rexglue | head -1)"
  [ -n "$BIN" ] || die "no 'rexglue' program inside the SDK zip"
  # the program (bin/) needs the libraries beside it (lib/): copy the whole SDK folder
  cp -a "$(dirname "$(dirname "$BIN")")" sdk
  chmod +x "$(find sdk -type f -name rexglue | head -1)"
fi
RX="$(find "$W/sdk" -type f -name rexglue | head -1)"
"$RX" --version || die "the recompiler does not start on this system"

say "3/5 project (branch $BRANCH from your GitHub fork)"
[ -d wwe/.git ] || git clone -q "$REPO" wwe
cd wwe
git fetch -q origin "$BRANCH" && git checkout -q "$BRANCH" && git pull -q --ff-only origin "$BRANCH" || true
git log -1 --oneline

say "4/5 your game files (read only; copied into the project's assets/ folder, which Git ignores)"
mkdir -p assets
for pair in "gamedata/Default.xex:default.xex" "updatedata/default.xexp:default.xexp"; do
  src="$REL/${pair%%:*}"; dst="assets/${pair##*:}"
  [ -f "$src" ] || die "missing $src (set REL=/mnt/c/... to your recomp folder)"
  cp -f "$src" "$dst"
done
x="$(sha256sum assets/default.xex | cut -d' ' -f1)"; p="$(sha256sum assets/default.xexp | cut -d' ' -f1)"
echo "xex  : $x"; echo "xexp : $p"
[ "$x" = "$XEX_SHA" ]  || die "default.xex is not the expected base v5 executable (expected $XEX_SHA). Send me this line."
[ "$p" = "$XEXP_SHA" ] || die "default.xexp is not Title Update 2 (expected $XEXP_SHA). Send me this line."

say "5/5 recompile for the PS4 (faster code: ctr, xer and cr registers kept in local variables)"
mkdir -p analysis
# The PS4's one busy core runs the game's main thread, so the translator is told to keep these registers
# in fast local variables. Written to a copy of the manifest; generated/default (the PC settings) is not touched.
{ printf 'ctr_as_local = true\nxer_as_local = true\ncr_as_local = true\n'; \
  sed 's#out_directory_path = "generated/default"#out_directory_path = "generated/ps4"#' wweallstars_manifest.toml; } > wweallstars_manifest_ps4.toml
grep -q 'generated/ps4' wweallstars_manifest_ps4.toml || die "could not set the output folder in the manifest copy"
rm -rf generated/ps4
"$RX" codegen wweallstars_manifest_ps4.toml --ignore-stamp 2>&1 | tee analysis/codegen-ps4.log | tail -40
echo
du -sh generated/ps4; find generated/ps4 -type f | wc -l
[ -f generated/ps4/wweallstars_pch.h ] || die "codegen made no code (send me analysis/codegen-ps4.log)"
echo "ALL DONE. Generated code for the PS4: $W/wwe/generated/ps4"
