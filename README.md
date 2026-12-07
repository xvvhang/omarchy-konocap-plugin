# Konocap

Part of **Konochi**, a personal Omarchy plugin series by Alec Xu.

**Konocap 1.3.0** manages Omarchy floating-window titlebars across three modes:
active-window-only sliding titlebars, always-shown titlebars, or completely
hidden titlebars—with a Bar icon and popup settings panel and no manual
Hyprland configuration or system-file edits.

![Konocap: only the focused Alacritty window on the right has a titlebar](preview.png)

## Features

- Three modes from the Bar panel or IPC:
  - **Active Window (`focus`)**: 180 ms reveal / 120 ms retract, with OutCubic easing.
  - **Show All (`all`)**: always show titlebars on every floating window.
  - **Hide All (`hidden`)**: hide all floating titlebars while keeping keyboard shortcuts active.
- Left-click the Bar icon to open the settings panel (mode selector + animation durations); right-click to cycle modes.
- Hidden bars reserve no space and accept no clicks; client geometry stays fixed.
- Follows the theme and animation toggle; keeps dragging and window buttons.
- Automatically builds its native extension on first enable.
- Disabling restores stock titlebars; handles reloads, Shell restarts, and crashes.

Applies to Omarchy's titlebars on **floating workspaces**, not application-drawn
titlebars.

## Install

```sh
omarchy plugin add https://github.com/xvvhang/omarchy-konocap-plugin.git --enable
omarchy bar put konochi.konocap --section right
```

Tested on **Omarchy 4.6.0-1**, Hyprland **0.57.2-12**, and
`omarchy-hyprland-titlebars` **0.7.4-1**. Requires Python 3.9+, CMake 3.27+,
a C++23 compiler, pkg-config, `hyprgraphics`, and Hyprland's development dependencies.
Dependencies are not installed automatically; build failures leave stock bars
unchanged. Other Hyprland versions may require source updates.

## Manage

```sh
omarchy plugin enable konochi.konocap
omarchy bar put konochi.konocap --section right
omarchy plugin disable konochi.konocap
omarchy plugin update konochi.konocap
omarchy-shell konochi.konocap status
omarchy-shell konochi.konocap setMode hidden   # focus | all | hidden
omarchy-shell konochi.konocap cycleMode
```

To uninstall, disable the plugin to restore stock titlebars, then remove it:

```sh
omarchy plugin disable konochi.konocap
omarchy plugin remove konochi.konocap
```

Back up unpushed changes first: removal deletes the plugin checkout. Cached
builds may remain in `~/.cache/omarchy-focus-titlebars/`.

Optional: settings (`mode`, `showDuration`, `hideDuration`) are saved inline in
`~/.config/omarchy/shell.json` under the `konochi.konocap` entry. Defaults need
no configuration.

Builds and logs are cached in `~/.cache/omarchy-focus-titlebars/`. After a Hyprland
upgrade, restart the desktop session before re-enabling the plugin.

## Development

```sh
omarchy plugin validate .
python3 -m unittest discover -s tests -p 'test_*.py'
python3 manager.py --build-only
python3 tests/verify.py /path/to/focus-titlebars.so
```

The regression suite uses a disposable nested Hyprland, never the parent desktop.
It also requires Quickshell, Alacritty, grim, wayland-scanner, and a C compiler.
See [CHANGELOG.md](CHANGELOG.md) for release history.

## License

Integration code: [MIT](LICENSE). Native rendering derives from
[omarchy-hyprland-titlebars](https://github.com/omacom/omarchy-hyprland-titlebars)
v0.7.4; original [BSD-3-Clause](native/LICENSE) and [MIT](native/LICENSE.MIT)
notices are retained.
