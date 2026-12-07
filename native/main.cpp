#include "barDeco.hpp"
#include "appName.hpp"
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <sys/syscall.h>
#include <unistd.h>
#include <algorithm>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

namespace {
enum class TitlebarMode { Focus, All, Hidden };
bool active = false, syncing = false, captured = false, stockRequested = false;
TitlebarMode currentMode = TitlebarMode::Focus;
int ownerPid = 0, ownerFd = -1;
wl_event_source *ownerSource = nullptr;

const char *modeName(TitlebarMode mode) {
  switch (mode) {
    case TitlebarMode::Focus: return "focus";
    case TitlebarMode::All: return "all";
    case TitlebarMode::Hidden: return "hidden";
  }
  return "focus";
}

bool stockAvailable() {
  return Config::mgr()->getConfigValue("plugin:hyprbars:enabled").dataptr != nullptr;
}

void refreshDecorations() {
  if (!g_pOmarchyFloatingGlobalState)
    return;
  for (auto &b : g_pOmarchyFloatingGlobalState->bars) {
    const auto bar = b.lock();
    if (!bar)
      continue;
    bar->updateRules();
    bar->onConfigReloaded();
  }
  // Reposition BOTH decorations: stock must give back its space immediately,
  // and on release the focus bar must give that space back to stock.
  for (auto &window : Desktop::windowState()->windows()) {
    if (!validMapped(window))
      continue;
    for (auto &decoration : window->presentation().decorations())
      g_pDecorationPositioner->repositionDeco(decoration.get());
    window->presentation().updateDecorations();
    g_pHyprRenderer->damageWindow(window);
  }
  for (auto &monitor : State::monitorState()->monitors())
    monitor->m_scheduledRecalc = true;
}

void rebuildButtons() {
  const auto &config = g_pOmarchyFloatingGlobalState->config;
  const CHyprColor background{0.0, 0.0, 0.0, 0.0};
  const CHyprColor foreground{static_cast<uint64_t>(config.textColor->value())};
  g_pOmarchyFloatingGlobalState->buttons = {
    {"hyprctl dispatch 'hl.dsp.window.close({ window = \"address:%WINDOW%\" })'", true, foreground, background, 20, "×", "close"},
    {"omarchy-hyprland-window-tile %WINDOW%", true, foreground, background, 20, "◫", "tile"},
    {"hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", window = \"address:%WINDOW%\" })'", true, foreground, background, 20, "□", "maximize"},
    {"omarchy-hyprland-window-minimize %WINDOW%", true, foreground, background, 20, "−", "minimize"},
  };
}

void syncStock(bool force = false) {
  if (!g_pOmarchyFloatingGlobalState || !active || syncing || !stockAvailable())
    return;
  CConfigValue<Config::BOOL> stockEnabled("plugin:hyprbars:enabled");
  if (!force && captured && !*stockEnabled)
    return;
  syncing = true;
  if (!captured || *stockEnabled)
    stockRequested = *stockEnabled;
  captured = true;
  // Session-only state through Hyprland's public config-value API. No file,
  // load-path interception, configuration reload, or stock-plugin unload.
  *stockEnabled.ptr() = false;
  const bool wantBars = stockRequested && (currentMode != TitlebarMode::Hidden);
  g_pOmarchyFloatingGlobalState->config.enabled->data = wantBars;
  g_pOmarchyFloatingGlobalState->config.focusOnly->data = (currentMode != TitlebarMode::All);
  if (!wantBars && g_pOmarchyFloatingGlobalState->topEdgeCursorOwner) {
    g_pOmarchyFloatingGlobalState->topEdgeCursorOwner = nullptr;
    Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
  }
  Animation::mgr()->addBezierWithName("focusTitlebar", {0.33, 1.0}, {0.68, 1.0});
  rebuildButtons();
  refreshDecorations();
  syncing = false;
}

void clearOwner() {
  if (ownerSource)
    wl_event_source_remove(ownerSource);
  ownerSource = nullptr;
  if (ownerFd >= 0)
    close(ownerFd);
  ownerFd = -1;
  ownerPid = 0;
}

void deactivate() {
  clearOwner();
  if (g_pOmarchyFloatingGlobalState && g_pOmarchyFloatingGlobalState->topEdgeCursorOwner) {
    g_pOmarchyFloatingGlobalState->topEdgeCursorOwner = nullptr;
    Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
  }
  if (!active)
    return;
  active = false;
  if (g_pOmarchyFloatingGlobalState)
    g_pOmarchyFloatingGlobalState->config.enabled->data = false;
  if (captured && stockAvailable()) {
    CConfigValue<Config::BOOL> stockEnabled("plugin:hyprbars:enabled");
    *stockEnabled.ptr() = stockRequested;
  }
  captured = false;
  refreshDecorations();
}

int ownerDied(int, uint32_t, void *) {
  // pidfd readiness is event-driven and also covers SIGKILL. If the Omarchy
  // service disappears, restore stock even if no cleanup code got to run.
  deactivate();
  return 0;
}

int activateLua(lua_State *L) {
  const int pid = luaL_checkinteger(L, 1);
  const auto show = std::clamp<Config::INTEGER>(luaL_optinteger(L, 2, 180), 0, 290);
  const auto hide = std::clamp<Config::INTEGER>(luaL_optinteger(L, 3, 120), 0, 290);
  const std::string modeArg = luaL_optstring(L, 4, "focus");
  TitlebarMode nextMode = TitlebarMode::Focus;
  if (modeArg == "focus")
    nextMode = TitlebarMode::Focus;
  else if (modeArg == "all")
    nextMode = TitlebarMode::All;
  else if (modeArg == "hidden")
    nextMode = TitlebarMode::Hidden;
  else
    return luaL_error(L, "invalid mode");
  if (pid <= 1)
    return luaL_error(L, "invalid owner pid");
  const int fd = syscall(SYS_pidfd_open, pid, 0);
  if (fd < 0)
    return luaL_error(L, "could not monitor plugin owner");
  clearOwner();
  ownerFd = fd;
  ownerPid = pid;
  ownerSource = wl_event_loop_add_fd(g_pCompositor->m_wlEventLoop, fd, WL_EVENT_READABLE, ownerDied, nullptr);
  if (!ownerSource) {
    clearOwner();
    return luaL_error(L, "could not register plugin owner");
  }
  active = true;
  currentMode = nextMode;
  g_pOmarchyFloatingGlobalState->config.focusShowDuration->data = show;
  g_pOmarchyFloatingGlobalState->config.focusHideDuration->data = hide;
  syncStock(true);
  return 0;
}

int deactivateLua(lua_State *L) {
  const int pid = luaL_checkinteger(L, 1);
  if (pid == ownerPid)
    deactivate();
  return 0;
}

int statusLua(lua_State *L) {
  lua_newtable(L);
  lua_pushboolean(L, active);
  lua_setfield(L, -2, "active");
  lua_pushinteger(L, ownerPid);
  lua_setfield(L, -2, "owner");
  lua_pushboolean(L, g_pOmarchyFloatingGlobalState ? g_pOmarchyFloatingGlobalState->config.enabled->value() : false);
  lua_setfield(L, -2, "enabled");
  lua_pushstring(L, modeName(currentMode));
  lua_setfield(L, -2, "mode");
  return 1;
}

template <typename T, typename V> auto stockValue(const char *name, V fallback) {
  auto value = makeShared<T>(name, "", fallback);
  // Bind to the STOCK plugin's live option, without registering or owning it.
  value->commence();
  return value;
}

void newWindow(PHLWINDOW window) {
  if (!g_pOmarchyFloatingGlobalState)
    return;
  syncStock();
  if (std::ranges::any_of(window->presentation().decorations(), [](const auto &d) { return d->getDisplayName() == "FocusTitlebar"; }))
    return;
  auto bar = makeShared<COmarchyFloatingHyprBar>(window);
  g_pOmarchyFloatingGlobalState->bars.emplace_back(bar);
  bar->m_self = bar;
  HyprlandAPI::addWindowDecoration(OMARCHY_FLOATING_PHANDLE, window, std::move(bar));
}
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
  if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
    throw std::runtime_error("Konocap: Hyprland ABI mismatch");
  if (!stockAvailable())
    throw std::runtime_error("Konocap: stock Omarchy titlebars must be loaded first");
  OMARCHY_FLOATING_PHANDLE = handle;
  active = syncing = captured = stockRequested = false;
  currentMode = TitlebarMode::Focus;
  g_pOmarchyFloatingGlobalState = makeUnique<SOmarchyFloatingGlobalState>();
  auto &state = *g_pOmarchyFloatingGlobalState;
  auto effects = Desktop::Rule::windowEffects();
  state.nobarRuleIdx = effects->get("hyprbars:no_bar").value();
  state.barColorRuleIdx = effects->get("hyprbars:bar_color").value();
  state.titleColorRuleIdx = effects->get("hyprbars:title_color").value();
  auto &c = state.config;
  using namespace Config::Values;
  c.barColor = stockValue<CColorValue>("plugin:hyprbars:bar_color", 0x88333333);
  c.textColor = stockValue<CColorValue>("plugin:hyprbars:col.text", 0xffffffff);
  c.inactiveBarColor = stockValue<CColorValue>("plugin:hyprbars:bar_color_inactive", 0);
  c.inactiveButtonColor = stockValue<CColorValue>("plugin:hyprbars:inactive_button_color", 0);
  c.buttonBorderColor = stockValue<CColorValue>("plugin:hyprbars:button_border_color", 0);
  c.barHeight = stockValue<CIntValue>("plugin:hyprbars:bar_height", 30);
  c.barTextSize = stockValue<CIntValue>("plugin:hyprbars:bar_text_size", 12);
  c.barTextWeight = stockValue<CFontWeightValue>("plugin:hyprbars:bar_text_weight", 400);
  c.barPadding = stockValue<CIntValue>("plugin:hyprbars:bar_padding", 10);
  c.barButtonPadding = stockValue<CIntValue>("plugin:hyprbars:bar_button_padding", 8);
  c.buttonRounding = stockValue<CIntValue>("plugin:hyprbars:button_rounding", 0);
  c.buttonBorderSize = stockValue<CIntValue>("plugin:hyprbars:button_border_size", 0);
  c.barBlur = stockValue<CBoolValue>("plugin:hyprbars:bar_blur", false);
  c.barTitleEnabled = stockValue<CBoolValue>("plugin:hyprbars:bar_title_enabled", true);
  c.barAppIcon = stockValue<CBoolValue>("plugin:hyprbars:bar_app_icon", false);
  c.barPartOfWindow = stockValue<CBoolValue>("plugin:hyprbars:bar_part_of_window", true);
  c.barPrecedenceOverBorder = stockValue<CBoolValue>("plugin:hyprbars:bar_precedence_over_border", true);
  c.iconOnHover = stockValue<CBoolValue>("plugin:hyprbars:icon_on_hover", false);
  c.barTextFont = stockValue<CStringValue>("plugin:hyprbars:bar_text_font", "monospace");
  c.barTextAlign = stockValue<CStringValue>("plugin:hyprbars:bar_text_align", "left");
  c.barButtonsAlignment = stockValue<CStringValue>("plugin:hyprbars:bar_buttons_alignment", "right");
  c.onDoubleClick = stockValue<CStringValue>("plugin:hyprbars:on_double_click", "");
  c.workspaceTag = stockValue<CStringValue>("plugin:hyprbars:workspace_tag", "");
  c.enabled = makeShared<FocusLocalValue<bool>>(false);
  c.focusOnly = makeShared<FocusLocalValue<bool>>(true);
  c.focusShowDuration = makeShared<FocusLocalValue<Config::INTEGER>>(180);
  c.focusHideDuration = makeShared<FocusLocalValue<Config::INTEGER>>(120);
  Animation::mgr()->addBezierWithName("focusTitlebar", {0.33, 1.0}, {0.68, 1.0});

  HyprlandAPI::addLuaFunction(handle, "focus_titlebars", "activate", activateLua);
  HyprlandAPI::addLuaFunction(handle, "focus_titlebars", "deactivate", deactivateLua);
  HyprlandAPI::addLuaFunction(handle, "focus_titlebars", "status", statusLua);

  state.listeners.windowOpen = Event::bus()->m_events.window.open.listen([](PHLWINDOW w) { newWindow(w); });
  state.listeners.windowUpdateRules = Event::bus()->m_events.window.updateRules.listen([](PHLWINDOW w) {
    if (!g_pOmarchyFloatingGlobalState)
      return;
    syncStock();
    for (auto &b : g_pOmarchyFloatingGlobalState->bars) {
      const auto bar = b.lock();
      if (!bar || bar->getOwner() != w)
        continue;
      bar->updateRules();
      w->updateWindowData();
      break;
    }
  });
  state.listeners.preConfigReload = Event::bus()->m_events.config.preReload.listen([] {
    captured = false;
    omarchyAppCacheInvalidate();
  });
  state.listeners.configReloaded = Event::bus()->m_events.config.reloaded.listen([] { syncStock(true); });
  state.listeners.configPropsRefreshed = Event::bus()->m_events.config.props_refreshed.listen([](bool) { syncStock(true); });

  for (auto &window : Desktop::windowState()->windows())
    if (validMapped(window))
      newWindow(window);
  return {"focus-titlebars", "Konocap: focus-only animated floating titlebars", "alec", "1.3.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
  if (!g_pOmarchyFloatingGlobalState)
    return;
  deactivate();
  g_pOmarchyFloatingGlobalState->listeners = {};

  const auto existingBars = g_pOmarchyFloatingGlobalState->bars;
  for (auto &b : existingBars) {
    if (const auto bar = b.lock())
      HyprlandAPI::removeWindowDecoration(OMARCHY_FLOATING_PHANDLE, bar.get());
  }

  for (auto &m : State::monitorState()->monitors())
    m->m_scheduledRecalc = true;

  if (g_pHyprRenderer)
    g_pHyprRenderer->context().m_pass.removeAllOfType("CFocusTitlebarPassElement");

  // Stock owns its options, Lua functions, rules, buttons, and .so. Leave all
  // of those intact so disabling this service immediately restores stock.
  g_pOmarchyFloatingGlobalState.reset();
}
