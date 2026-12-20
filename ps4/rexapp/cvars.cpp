// The settings the PC build keeps in settings_cvars.cpp that this build uses: the five cheats.
// Put e.g. `wwe_cheat_max_health = true` in /data/wwe/wweallstars.toml and restart the game.
#include <rex/cvar.h>

REXCVAR_DEFINE_BOOL(wwe_cheat_infinite_finishers, false, "WWEAllStars",
                    "The finisher bar stays full for you and your partner; does nothing online");
REXCVAR_DEFINE_BOOL(wwe_cheat_infinite_signatures, false, "WWEAllStars",
                    "The signature bar stays full for you and your partner; does nothing online");
REXCVAR_DEFINE_BOOL(wwe_cheat_max_health, false, "WWEAllStars",
                    "You and your partner take no health damage; does nothing online");
REXCVAR_DEFINE_BOOL(wwe_cheat_weak_enemy, false, "WWEAllStars",
                    "CPU opponents lose health three times as fast; does nothing online");
REXCVAR_DEFINE_BOOL(wwe_cheat_no_reversal, false, "WWEAllStars",
                    "CPU opponents can't reverse your moves; does nothing online");
