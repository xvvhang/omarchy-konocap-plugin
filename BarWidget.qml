import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "konochi.konocap"

  readonly property var service: bar?.shell?.serviceFor(moduleName)
  readonly property var serviceState: service
    ? service.state
    : ({
        state: "starting",
        mode: setting("mode", "focus"),
        showDuration: setting("showDuration", 180),
        hideDuration: setting("hideDuration", 120)
      })
  property string modeOverride: ""
  readonly property string effectiveMode: {
    var candidate = modeOverride !== ""
      ? modeOverride
      : (service ? service.mode : setting("mode", "focus"))
    return ["focus", "all", "hidden"].indexOf(String(candidate || "")) !== -1
      ? String(candidate)
      : "focus"
  }
  readonly property string modeLabel: effectiveMode === "all"
    ? strings.t("mode.all.label")
    : effectiveMode === "hidden"
      ? strings.t("mode.hidden.label")
      : strings.t("mode.focus.label")
  readonly property string modeGlyph: effectiveMode === "all"
    ? String.fromCodePoint(0xf06fc)
    : effectiveMode === "hidden"
      ? String.fromCodePoint(0xf0b76)
      : String.fromCodePoint(0xf1513)

  readonly property bool opened: panel.opened
  readonly property bool popoutSwitchClosing: panel.popoutSwitchClosing

  function open() { panel.open() }
  function close() { panel.close() }
  function closeForPopoutSwitch() { panel.closeForPopoutSwitch() }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.modeGlyph
    dimmed: root.effectiveMode === "hidden"
    active: root.serviceState && root.serviceState.state === "error"
    tooltipText: strings.t("tooltip.format").arg(root.modeLabel)
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton)
        panel.toggle()
      else if (mouseButton === Qt.RightButton && root.service)
        root.service.cycleMode()
    }
  }

  CapPanel {
    id: panel
    bar: root.bar
    settings: root.settings
    anchorItem: button
    hostWidget: root
  }
}
