#!/usr/bin/env bash
# PS4 build setup for WSL (Ubuntu 24.04 or 22.04): everything needed to build ps4-kit's test app
# ("kit-test") into a PS4 .pkg. Written from reading ps4-kit commit 79d173b and PacBrew's package
# README. NOT TESTED by its author: expect to paste errors back.
#
#   bash setup-ps4-wsl.sh            run every phase, skipping the ones already done
#   bash setup-ps4-wsl.sh <phase>    run one phase: deps clang openorbis kit libcxx mesa kittest
#   bash setup-ps4-wsl.sh status     show which phases are done
#
# Run it as your normal user (not root, not with sudo): it calls sudo itself where needed.
# Every phase writes a log to ~/ps4kit-build/logs/. When something fails, send the last 40 lines
# of that log. Phases are safe to run again.
#
# Needs about 30 GB free disk and 8 GB RAM for WSL (see the note at the end of the script).

set -euo pipefail

KIT_COMMIT=79d173b            # the ps4-kit commit these scripts were read at
KIT_REPO=https://github.com/iHaiDeeZ/ps4-kit.git
LLVM_VER=21
SELF="$(readlink -f "${BASH_SOURCE[0]}")"
PSB="$HOME/ps4kit-build"
LOGS="$PSB/logs"
DONE="$PSB/.done"
mkdir -p "$LOGS" "$DONE" "$PSB"/{src,build,out,oelf,host-tools/bin,sysroot}

say() { printf '\n== %s\n' "$*"; }
die() { printf '\nFAILED: %s\n' "$*" >&2; exit 1; }
marked() { [ -f "$DONE/$1" ]; }
mark() { touch "$DONE/$1"; }

if [ "$(id -u)" = 0 ] && [ "${ALLOW_ROOT:-0}" != 1 ]; then die "run as your normal user, not root (the script uses sudo where it must)"; fi
grep -qi microsoft /proc/version 2>/dev/null || echo "note: this does not look like WSL; continuing anyway"
. /etc/os-release
case "$VERSION_ID" in 22.04|24.04) ;; *) die "Ubuntu 22.04 or 24.04 expected, found $VERSION_ID";; esac

run_phase() { # name, function
  local name="$1" fn="$2"
  if marked "$name" && [ "${FORCE:-0}" != 1 ]; then echo "[skip] $name (done; FORCE=1 to repeat)"; return; fi
  say "phase: $name  (log: $LOGS/$name.log)"
  # A fresh process, so errexit (set -e) is always active inside the phase, whatever called us.
  set +e
  bash "$SELF" __run "$name" 2>&1 | tee "$LOGS/$name.log"
  local rc=${PIPESTATUS[0]}
  set -e
  if [ "$rc" = 0 ]; then
    mark "$name"; echo "[done] $name"
  else
    echo; echo "---- last 40 lines of $LOGS/$name.log ----"; tail -40 "$LOGS/$name.log"
    die "phase '$name' failed. Send the lines above (or the whole log) back."
  fi
}

# --------------------------------------------------------------------------------------------
phase_deps() {
  df -BG --output=avail "$HOME" | tail -1 | awk '{ if ($1+0 < 30) { print "WARNING: only " $1 " free in your home; 30G+ recommended" } }'
  sudo apt-get update
  sudo apt-get install -y build-essential cmake ninja-build git curl wget ca-certificates unzip xz-utils \
    python3 python3-venv python3-pip pkg-config nasm autoconf libtool bison flex gettext \
    libarchive-tools zlib1g-dev libzstd-dev libxml2 glslang-tools lsb-release software-properties-common gnupg
  command -v glslangValidator >/dev/null || die "glslangValidator missing after installing glslang-tools"
}

phase_clang() {
  if command -v "clang-$LLVM_VER" >/dev/null && command -v "ld.lld-$LLVM_VER" >/dev/null; then
    echo "clang-$LLVM_VER already installed"; return
  fi
  cd "$PSB"
  wget -q -O llvm.sh https://apt.llvm.org/llvm.sh
  chmod +x llvm.sh
  sudo ./llvm.sh "$LLVM_VER"
  sudo apt-get install -y "clang-$LLVM_VER" "lld-$LLVM_VER" "llvm-$LLVM_VER"
  for t in clang clang++ ld.lld llvm-ar llvm-ranlib; do
    command -v "$t-$LLVM_VER" >/dev/null || die "$t-$LLVM_VER not found after install"
  done
  "clang-$LLVM_VER" --version | head -1
}

phase_openorbis() {
  # PacBrew's package of the OpenOrbis toolchain (the layout ps4-kit expects: /opt/pacbrew/ps4/openorbis).
  if [ "$VERSION_ID" = 22.04 ]; then
    cd "$PSB"
    wget -q http://launchpadlibrarian.net/635298936/libalpm13_13.0.2-3_amd64.deb
    wget -q http://launchpadlibrarian.net/635298938/pacman-package-manager_6.0.2-3_amd64.deb
    wget -q http://launchpadlibrarian.net/635298937/makepkg_6.0.2-3_amd64.deb
    sudo dpkg -i libalpm13_13.0.2-3_amd64.deb pacman-package-manager_6.0.2-3_amd64.deb makepkg_6.0.2-3_amd64.deb
    sudo apt-get -y -f install
  else
    sudo apt-get install -y pacman-package-manager makepkg
  fi
  if ! grep -q '^\[pacbrew\]' /etc/pacman.conf; then
    printf '\n[pacbrew]\nSigLevel = Optional TrustAll\nServer = https://pacman.mydedibox.fr/pacbrew/packages/\n' | sudo tee -a /etc/pacman.conf >/dev/null
  fi
  sudo pacman -Sy --noconfirm
  sudo pacman -S --noconfirm --needed ps4-openorbis ps4-openorbis-portlibs
  OO=/opt/pacbrew/ps4/openorbis
  for f in cmake/ps4.cmake bin/ld.lld bin/create-fself lib/crt1.o link.x include; do
    [ -e "$OO/$f" ] || die "missing $OO/$f after installing ps4-openorbis (the package layout differs from what ps4-kit expects)"
  done
  echo "OpenOrbis installed at $OO"
}

phase_kit() {
  if [ ! -d "$HOME/ps4-kit/.git" ]; then git clone "$KIT_REPO" "$HOME/ps4-kit"; fi
  cd "$HOME/ps4-kit"
  git fetch -q origin || true
  git checkout -q "$KIT_COMMIT" 2>/dev/null || echo "note: commit $KIT_COMMIT not found, staying on $(git rev-parse --short HEAD)"
  git log -1 --oneline
  # The kit's scripts call each other directly, but several are committed without the executable
  # bit ("Permission denied" on prepare-sysroot.sh).
  chmod +x toolchain/*.sh scripts/*.sh gpu/*.sh gpu/host/*.sh samples/kit-test/build.sh toolchain/bin/* 2>/dev/null || true
  # seed-build-tree.sh would copy a sysroot from the author's machine (~/vita3k-build/sysroot),
  # which does not exist here. The dirs it makes are created at the top of this script; the
  # libc overlay and sysroot are built from source in the next phase.
}

phase_libcxx() {
  cd "$HOME/ps4-kit"
  chmod +x toolchain/*.sh scripts/*.sh gpu/*.sh gpu/host/*.sh samples/kit-test/build.sh toolchain/bin/* 2>/dev/null || true
  bash toolchain/prepare-sysroot.sh
  bash toolchain/build-libcxx.sh
  [ -f "$PSB/sysroot/lib/libc++.a" ] || die "libc++.a was not produced"
  ls -la "$PSB/sysroot/lib/libc++.a" "$PSB/sysroot/lib/libc++abi.a"
}

phase_mesa() {
  cd "$HOME/ps4-kit"
  echo "Mesa clone is about 1 GB and the build takes a long time. Do not close the terminal."
  bash gpu/build-mesa.sh
}

phase_kittest() {
  cd "$HOME/ps4-kit"
  # Fixes found on a real run:
  # 1) the kit expects sysroot/lib/libz.a (OpenOrbis ships it elsewhere)
  [ -f "$PSB/sysroot/lib/libz.a" ] || cp /opt/pacbrew/ps4/openorbis/usr/lib/libz.a "$PSB/sysroot/lib/libz.a"
  # 2) network filesystem support needs libsmb2/libnfs, which are not available: turn it off
  grep -q 'PS4_KIT_NETFS=OFF' samples/kit-test/build.sh || sed -i 's|cmake |cmake -DPS4_KIT_NETFS=OFF |' samples/kit-test/build.sh
  # 3) lld drops the real getaddrinfo unless it is forced in
  grep -q 'undefined=getaddrinfo' ps4-kit.cmake || sed -i 's|^    foreach (fn ${PS4_KIT_STDIO_WRAPS})|    target_link_options(${target} PRIVATE --undefined=getaddrinfo)\n    foreach (fn ${PS4_KIT_STDIO_WRAPS})|' ps4-kit.cmake
  KIT_TEST_VERSION=00.01 bash samples/kit-test/build.sh
  ls -la "$HOME/ps4-kit/out/"*.pkg
  # Copy the package to your Windows Documents\ps4 folder when it exists (adjust the user name if needed).
  for d in /mnt/c/Users/*/OneDrive/Documents/ps4 /mnt/c/Users/*/Documents/ps4; do
    if [ -d "$d" ]; then cp -v "$HOME/ps4-kit/out/"PS4Kit-Test-v*.pkg "$d/" && break; fi
  done
}

status() {
  for p in deps clang openorbis kit libcxx mesa kittest; do
    if marked "$p"; then echo "done     $p"; else echo "pending  $p"; fi
  done
}

# hidden: tests of the phase runner itself
phase__test_ok() { echo hello; }
phase__test_fail() { echo before; false; echo SHOULD_NOT_PRINT; }

case "${1:-all}" in
  __run) "phase_$2" ;;
  status) status ;;
  _test_ok|_test_fail) run_phase "$1" "phase_$1" ;;
  deps|clang|openorbis|kit|libcxx|mesa|kittest) run_phase "$1" "phase_$1" ;;
  all)
    for p in deps clang openorbis kit libcxx mesa kittest; do run_phase "$p" "phase_$p"; done
    say "ALL DONE. The package is in ~/ps4-kit/out/ (and copied to Documents\\ps4 if that folder was found)."
    ;;
  *) die "unknown phase '$1' (deps clang openorbis kit libcxx mesa kittest status all)" ;;
esac

# WSL memory: the Mesa build wants about 8 GB. If it is killed ("Killed" / out of memory), create
# C:\Users\<you>\.wslconfig containing:
#     [wsl2]
#     memory=10GB
#     swap=8GB
# then run "wsl --shutdown" in PowerShell and open Ubuntu again.
