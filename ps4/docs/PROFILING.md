# Profiling

Create `/data/wwe/profile.on` (see `scripts/profile.on`), play 30 seconds, and the app writes `/data/wwe/profile.log` every 10 s. Copy it next to the scripts and run `bash wwe-mainthread-wsl.sh` (names the busiest thread's functions) or `bash wwe-profile-wsl.sh`. Delete `profile.on` afterwards. The log's `[cp] 10 s: N swaps (X/s)` lines give the frame rate.
