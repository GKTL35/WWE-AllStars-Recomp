// 60 fps entrances and arena intro (the PC build's Wwe60fpsEntrances / Wwe60fpsCrowd, game_tick_log.cpp,
// docs/research/60fps-entrances.md): the game steps flagged cinematics at 1/30 s; these two hooks make
// them step at 1/60 s. Off with `wwe_60fps_entrances = false` in /data/wwe/wweallstars.toml.
#include "generated/default/wweallstars_pch.h"

#include <cstdint>

#include <rex/cvar.h>
#include <rex/hook.h>
#include <rex/system/kernel_state.h>

#include "../../src/guest_memory.h"

REXCVAR_DEFINE_BOOL(wwe_60fps_entrances, true, "WWEAllStars",
                    "Run entrances and the arena intro at 60 fps instead of the original 30");

namespace {

using wwe::guest::LoadU32;
using wwe::guest::StoreU32;

constexpr uint32_t kHalfRateFlag = 0x83709514;       // set: the tick steps 1/30 s
constexpr uint32_t kBenchmarkFlag = 0x83709510;      // -BENCHMARK forces 1/60 s
constexpr uint32_t kDumpMovieFlag = 0x83709530;      // -DUMPMOVIE forces 1/60 s
constexpr uint32_t kHalfRateCountdown = 0x835E0088;  // the 1/30 path holds it at 5

bool InSixtyFpsCinematic() {
  if (!REXCVAR_GET(wwe_60fps_entrances)) {
    return false;
  }
  const uint8_t* base = REX_KERNEL_MEMORY()->virtual_membase();
  return LoadU32(base, kHalfRateFlag) != 0 && LoadU32(base, kBenchmarkFlag) == 0 &&
         LoadU32(base, kDumpMovieFlag) == 0;
}

}  // namespace

bool Wwe60fpsEntrances() {
  if (!InSixtyFpsCinematic()) {
    return false;
  }
  StoreU32(REX_KERNEL_MEMORY()->virtual_membase(), kHalfRateCountdown, 6);
  return true;
}

bool Wwe60fpsCrowd() { return InSixtyFpsCinematic(); }
