#!/usr/bin/env bash
# Names what the game's busiest thread (the main thread, core 0) spends its time in.
#   bash wwe-mainthread-wsl.sh [path-to-profile.log]      -> writes mainthread-named.txt next to it
set -euo pipefail
D=/mnt/c/Users/alsay/OneDrive/Documents/ps4
LOG="${1:-$D/profile.log}"
ELF="$HOME/wwe-port/build-rexapp/wweallstars"
[ -f "$LOG" ] || { echo "no $LOG"; exit 1; }
[ -f "$ELF" ] || { echo "no $ELF: build first"; exit 1; }
SYM="${PS4_SYMBOLIZER:-llvm-symbolizer-21}"
NM="${SYM/symbolizer/nm}"
python3 -I - "$LOG" "$ELF" "$SYM" "$NM" > "$D/mainthread-named.txt" <<'PY'
import collections, re, subprocess, sys
log, elf, sym, nm = sys.argv[1:]
out = subprocess.run([nm, elf], capture_output=True, text=True).stdout
m = re.search(r"^([0-9a-f]+) \S __text_start$", out, re.M)
base = int(m.group(1), 16) if m else 0
secs, cur, mode = [], None, None
for l in open(log):
    m = re.match(r'-- (.*): running in (\d+) of (\d+) looks, (\d+) samples', l)
    if m:
        cur = dict(run=int(m.group(2)), looks=int(m.group(3)), n=int(m.group(4)), w=collections.Counter(), s=collections.Counter())
        secs.append(cur); mode = None; continue
    if cur is None: continue
    t = l.strip()
    if t.startswith('where:'): mode = 'w'; continue
    if t.startswith('system-library'): mode = 's'; continue
    if t.startswith('waiting'): mode = None; continue
    m = re.match(r'\s+([\d.]+)% (elf|sys|mod|jit|abs) (0x[0-9a-f]+)', l)
    if m and mode:
        c = float(m.group(1)) / 100 * cur['n']
        (cur['w'] if mode == 'w' else cur['s'])[(m.group(2), int(m.group(3), 16))] += c
# the busiest thread: the windows where it ran in at least 88 % of its looks, with a good number of samples
hot = [s for s in secs if s['looks'] >= 100 and s['run'] / s['looks'] >= 0.88]
print(f"{len(secs)} thread-windows; {len(hot)} of them are the busiest thread (ran in 88%+ of its looks)")
def name(addrs):
    if not addrs: return {}
    p = subprocess.run([sym, '--obj=' + elf, '-f', '-C', '--no-inlines'] + [hex(a + base) for a in addrs], capture_output=True, text=True).stdout.split('\n\n')
    res = {}
    for a, blk in zip(addrs, p):
        res[a] = (blk.strip().split('\n') or ['?'])[0]
    return res
for title, key in (('where its time goes (code it ran)', 'w'), ('where it waits in system libraries, called from', 's')):
    agg = collections.Counter(); sysc = collections.Counter(); tot = 0
    for s in hot:
        for (k, a), v in s[key].items():
            tot += v
            if k == 'elf': agg[a] += v
            else: sysc[k] += v
    names = name(list(agg))
    byname = collections.Counter()
    for a, v in agg.items(): byname[names.get(a, '?')] += v
    print(f"\n== {title}: {round(tot)} samples; other (system modules): {dict((k, round(v)) for k, v in sysc.items())}")
    for n, v in byname.most_common(40): print(f"  {100 * v / max(tot, 1):5.1f}%  {n}")
PY
head -60 "$D/mainthread-named.txt"
