# Changelog

## 1.3.1 — 2026-12-11

- Keep the Bar widget icon fixed (`md-dock_top`) without switching glyphs or
  dimming when changing titlebar modes; left-clicking opens the settings panel.

## 1.3.0 — 2026-12-07

- Add a Bar widget (`BarWidget.qml`) and popup settings panel (`CapPanel.qml`)
  with English and Simplified Chinese (`i18n/`) translations.
- Support three titlebar modes across native C++, `manager.py`, `Service.qml`,
  and IPC (`setMode`, `cycleMode`):
  - `focus`: show only the active floating window's sliding titlebar.
  - `all`: show titlebars on all floating windows.
  - `hidden`: hide all floating titlebars while keeping keyboard shortcuts active.
- Persist mode and reveal/retract animation durations inline in `shell.json`
  (reading from `bar.layout` entries as well as `plugins[]`).

## 1.2.0 — 2026-12-07

- Adapt native extension to Omarchy **4.6.0-1**, Hyprland **0.57.2-12**, and
  `omarchy-hyprland-titlebars` **0.7.4-1**.
- Adopt Hyprland 0.57.2 `WindowPresentation` / `CRenderContext` APIs and
  re-sync `appName` / `decorationMode` helpers from upstream v0.7.4.
- Support Omarchy 4.6 titlebar features: `bar_app_icon`, `hyprbars:no_bar = "csd"`,
  backdrop blur under rounded bars, top-edge resize cursor shape, and the four
  vector-shape buttons (`close`, `tile`, `maximize`, `minimize`).
- Preserve full symbol isolation (`-fno-gnu-unique` and macro prefixing) and
  vertical scissor clipping over both button backgrounds and button shapes.

## 1.1.0 — 2026-11-05

- Rename Focus Titlebars to **Konocap**, part of the Konochi plugin series.
- Use `konochi.konocap` for the Omarchy plugin ID and status IPC target.
- Rename the GitHub repository to `xvvhang/omarchy-konocap-plugin` and update
  installation URLs and existing-checkout migration instructions.
- Align manifest, native module version, build metadata, logs, and documentation.
- Confirm compatibility with Omarchy **4.5.0-3 stable**, Hyprland **0.56.2-4**,
  and `omarchy-hyprland-titlebars` **0.2.2-2** using the isolated regression suite.
- Read settings from legacy `xvvhang.focus-titlebars` / `alec.focus-titlebars`
  entries when no canonical entry exists. Native library, lock, and cache names
  remain unchanged to keep upgrades serialized and safe.
- No titlebar behavior changes: 180ms reveal / 120ms retract, focus-only drawing,
  and automatic stock restoration remain the defaults.

## 1.0.0 — 2026-11-04

- Initial Focus Titlebars release as a self-contained Omarchy service plugin.
- Automatic native builds, focus-only sliding titlebars, theme integration,
  pidfd-based crash recovery, and isolated lifecycle/rendering tests.
