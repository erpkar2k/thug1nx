#include "app/app.h"

// what the runtime asks of the game; strings must be set, hooks may stay null
const app::GameInfo app::kGame = {
    .title = L"Tony Hawk's Underground",
    .short_title = L"THUG1NX",
    .name = L"THUG1NX",
    .log = "thug1nx",
    .settings = "thug1nx-settings.toml",
    .splash = L"splash",
    .missing = L"Put the game in the game folder: its disc image (.iso), or default.xbe with its folders beside it.",
    .images = {{"default.xbe", "THUG1NX"}},
    .options = {},
    .load = nullptr,
    .save = nullptr,
    .init = nullptr,
    .loaded = nullptr,
    .window = nullptr,
    .message = nullptr,
    .ui = nullptr,
    .pad = nullptr,
    .rumble = nullptr,
};
