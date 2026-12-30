#!/usr/bin/env bash
# Names the PS4 profiler's samples (profile.log from /data/wwe/) with the build that ran, and writes
# profile-named.txt next to it.   bash wwe-profile-wsl.sh [path-to-profile.log]
set -euo pipefail
D=/mnt/c/Users/alsay/OneDrive/Documents/ps4
LOG="${1:-$D/profile.log}"
ELF="$HOME/wwe-port/build-rexapp/wweallstars"
[ -f "$LOG" ] || { echo "no $LOG: copy /data/wwe/profile.log from the PS4 to Documents/ps4 first"; exit 1; }
[ -f "$ELF" ] || { echo "no $ELF: build first"; exit 1; }
python3 "$HOME/ps4-kit/scripts/profile.py" --elf "$ELF" --top 25 "$LOG" > "$D/profile-named.txt" 2>"$D/profile-errors.txt" || true
wc -l "$D/profile-named.txt"; head -60 "$D/profile-named.txt"
