// WWE All Stars Recomp on the PS4 (title ID PWWE00001), on the PS4 SDK of iHaiDeeZ's Gears of War 2 port.
//
// Files on the console (the folder is the app's data folder: the SDK's executable and user folder on the PS4):
//   /data/wwe/gamedata/      the disc's files (default.xex ...)
//   /data/wwe/updatedata/    Title Update 2 (default.xexp)
//   /data/wwe/user/          the profile and the saves
//   /data/wwe/cache/         the translated shaders; cache/mesa: the GPU driver's compiled shaders
//   /data/wwe/logs/          one log for every session; wweallstars.toml: the settings
//   boot-trace.log, crash.log: ps4-kit's start-up trace and crash record
// Full edition (build script option "full"): the disc's files and the title update are inside the package, in
// /app0/gamedata and /app0/updatedata (read-only). The saves, cache, logs and settings stay in /data/wwe.
#include "wweallstars_init.h"

#include <cctype>
#include <cstdlib>
#include <filesystem>
#include <string>
#include <system_error>
#include <unistd.h>

#include <ps4_kit.h>
#include <ps4_kit_diag.h>
#include <ps4_vk_wsi.h>

#include <rex/cvar.h>
#include <rex/filesystem.h>
#include <rex/kernel/xboxkrnl/video.h>
#include <rex/logging.h>
#include <rex/rex_app.h>
#include <rex/runtime.h>

PS4_DIAG_DATA_DIR("/data/wwe");

extern "C" void ps4_kit_configure_heap(ps4_kit_heap_options* options) {
  options->log_tag = "wwe";
  options->source_order = PS4_KIT_HEAP_DIRECT_FIRST;
}

namespace {

void SetDefault(const char* name, const char* value) {
  if (!rex::cvar::HasNonDefaultValue(name)) rex::cvar::SetFlagByName(name, value);
}

// The game files come from the package when it carries them (/app0/gamedata), else from /data/wwe.
bool GameInPackage() {
  std::error_code ec;
  return std::filesystem::is_directory("/app0/gamedata", ec);
}
const char* GameRoot() { return GameInPackage() ? "/app0/gamedata" : "/data/wwe/gamedata"; }
const char* UpdateRoot() {
  std::error_code ec;
  return std::filesystem::is_directory("/app0/updatedata", ec) ? "/app0/updatedata" : "/data/wwe/updatedata";
}

std::atomic<uint32_t> g_swaps{0};
void OnGuestSwap() {
  const uint32_t n = g_swaps.fetch_add(1, std::memory_order_relaxed) + 1;
  if (n == 1 || n == 60 || n % 600 == 0) REXLOG_INFO("[frames] {} frames presented", n);
}

}  // namespace

class WweApp : public rex::ReXApp {
 public:
  using rex::ReXApp::ReXApp;
  static std::unique_ptr<rex::ui::WindowedApp> Create(rex::ui::WindowedAppContext& ctx) {
    return std::unique_ptr<WweApp>(new WweApp(ctx, "wweallstars", PPCImageConfig));
  }

 protected:
  // The SDK's Xenos GPU (Vulkan back end), linked into the eboot.
  void OnPreSetup(rex::RuntimeConfig& config) override {
    if (config.gpu_plugin.empty()) config.gpu_plugin = "xenos";
    // Textures whose fetch constants Xenia calls invalid are real ones in the 360 games seen so far.
    SetDefault("gpu_allow_invalid_fetch_constants", "true");
    // The guest's vblanks at the display's, with the flips at the vblank (no tearing).
    SetDefault("vblank_from_display", "true");
    ps4kit::set_force_vsync(true);
  }

  void OnConfigurePaths(rex::PathConfig& paths) override {
    paths.game_data_root = GameRoot();
    paths.update_data_root = UpdateRoot();
    paths.user_data_root = "/data/wwe/user";
    paths.cache_root = "/data/wwe/cache";
  }

  void OnPostInitLogging() override {
    REXLOG_INFO("WWE All Stars Recomp for the PS4, build {}; the CPU cores run at {} MHz; game files from {}",
                WWE_PS4_VERSION, ps4_kit_cpu_mhz(), GameRoot());
    // RADV's disk cache only runs with a folder in MESA_SHADER_CACHE_DIR; the GPU driver reads it when the SDK
    // creates its Vulkan device, which comes after this.
    const std::string dir = std::string(ps4_diag_data_dir()) + "/cache/mesa";
    std::error_code ec;
    std::filesystem::create_directories(dir, ec);
    if (!ec || std::filesystem::is_directory(dir, ec)) setenv("MESA_SHADER_CACHE_DIR", dir.c_str(), 0);
  }

  // The PS4's file system tells Default.xex from default.xex (the PC release's folder has the capital letter), and
  // the SDK checks the host path before the game's own case-blind file system gets to look: use the name that is there.
  void OnLoadXexImage(std::string& xex_image) override {
    namespace fs = std::filesystem;
    std::error_code ec;
    const fs::path root = GameRoot();
    auto lower = [](std::string v) {
      for (char& c : v) c = char(std::tolower(static_cast<unsigned char>(c)));
      return v;
    };
    bool exact = fs::is_regular_file(root / "default.xex", ec);
    std::string found;
    int listed = 0;
    for (fs::directory_iterator it(root, ec), end; !ec && it != end; it.increment(ec)) {
      const std::string name = it->path().filename().string();
      if (lower(name) == "default.xex") found = name;
      if (listed++ < 12) REXLOG_INFO("[files] {}", name);
    }
    if (!exact && !found.empty()) {
      xex_image = "game:\\" + found;
      REXLOG_INFO("[files] the executable is called '{}' here; loading it under that name", found);
    } else if (!exact) {
      REXLOG_ERROR("[files] no default.xex (in any letter case) in {}", root.string());
    }

    // Title Update 2 (default.xexp) must sit next to the xex; the generated code is for the
    // patched image (entry 0x8241A7E0), not the base one (0x8241A8E0).
    const std::string xex_name = !found.empty() ? found : std::string("default.xex");
    const fs::path want = root / (xex_name + "p");
    bool have_patch = fs::is_regular_file(want, ec);
    if (!have_patch) {
      for (const fs::path& dir : {root, fs::path(UpdateRoot()), fs::path("/data/wwe")}) {
        for (fs::directory_iterator it(dir, ec), end; !ec && it != end; it.increment(ec)) {
          if (lower(it->path().filename().string()) != "default.xexp") continue;
          fs::copy_file(it->path(), want, fs::copy_options::overwrite_existing, ec);
          REXLOG_INFO("[files] copied {} -> {} ({})", it->path().string(), want.string(),
                      ec ? ec.message() : "ok");
          have_patch = !ec;
          break;
        }
        if (have_patch) break;
      }
    }
    if (have_patch) {
      REXLOG_INFO("[files] Title Update 2 patch present: {}", want.string());
    } else {
      REXLOG_ERROR("[files] default.xexp (Title Update 2) NOT FOUND - put it in {}", root.string());
    }
  }

  void OnPreLaunchModule() override {
    rex::kernel::xboxkrnl::SetGuestSwapHook(&OnGuestSwap);
    // Diagnostics: if the file /data/wwe/profile.on exists, the kit's hot-spot profiler writes
    // /data/wwe/profile.log every 10 s (which code each thread spends its time in).
    if (access("/data/wwe/profile.on", F_OK) == 0) {
      ps4_hot_profiler_set_enabled(1);
      REXLOG_INFO("[profile] hot-spot profiler on (profile.log)");
    }
  }
  void OnShutdown() override { rex::kernel::xboxkrnl::SetGuestSwapHook(nullptr); }
};

REX_DEFINE_APP(wweallstars, WweApp::Create)
