import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "konochi.konocap"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var service: hostWidget ? hostWidget.service : null
  readonly property var serviceState: hostWidget ? hostWidget.serviceState : ({ state: "starting" })
  readonly property string effectiveMode: hostWidget ? hostWidget.effectiveMode : setting("mode", "focus")
  readonly property int currentShowDuration: service ? service.showDuration : Math.max(0, Math.min(290, Number(setting("showDuration", 180)) || 0))
  readonly property int currentHideDuration: service ? service.hideDuration : Math.max(0, Math.min(290, Number(setting("hideDuration", 120)) || 0))

  property int cursorIndex: 0
  property string feedback: ""

  readonly property var modeOptions: [
    {
      id: "focus",
      glyph: String.fromCodePoint(0xf1513),
      label: strings.t("mode.focus.label"),
      desc: strings.t("mode.focus.desc")
    },
    {
      id: "all",
      glyph: String.fromCodePoint(0xf06fc),
      label: strings.t("mode.all.label"),
      desc: strings.t("mode.all.desc")
    },
    {
      id: "hidden",
      glyph: String.fromCodePoint(0xf0b76),
      label: strings.t("mode.hidden.label"),
      desc: strings.t("mode.hidden.desc")
    }
  ]

  readonly property string statusLabel: {
    var st = serviceState ? String(serviceState.state || "starting") : "starting"
    if (st === "active") return strings.t("status.active")
    if (st === "building") return strings.t("status.building")
    if (st === "error") return strings.t("status.error")
    return strings.t("status.starting")
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  component PresetButton: Button {
    foreground: Commons.Color.popups.text
    accent: Commons.Color.accent
    bordered: true
    focusable: true
    fontSize: Style.font.caption
  }

  function open() {
    feedback = ""
    for (var i = 0; i < modeOptions.length; i++) {
      if (modeOptions[i].id === effectiveMode) {
        cursorIndex = i
        break
      }
    }
    controller.show()
  }

  function applySettings(values) {
    var next = {
      mode: values.mode !== undefined ? values.mode : effectiveMode,
      showDuration: values.showDuration !== undefined ? values.showDuration : currentShowDuration,
      hideDuration: values.hideDuration !== undefined ? values.hideDuration : currentHideDuration
    }
    var changed = next.mode !== effectiveMode
      || next.showDuration !== currentShowDuration
      || next.hideDuration !== currentHideDuration
    if (!changed) {
      feedback = ""
      return
    }
    if (service) {
      var ok = service.configure(next, true, root.settings)
      if (ok && hostWidget) {
        hostWidget.settings = Object.assign({}, root.settings, { id: root.moduleName }, next)
        feedback = ""
      } else if (!ok) {
        feedback = strings.t("error.save")
      }
      return
    }
    var entry = Object.assign({}, root.settings, { id: root.moduleName }, next)
    if (root.bar?.shell?.updateEntryInline(root.moduleName, entry)) {
      if (hostWidget) hostWidget.settings = entry
      feedback = ""
    } else {
      feedback = strings.t("error.save")
    }
  }

  function selectMode(modeId) {
    for (var i = 0; i < modeOptions.length; i++) {
      if (modeOptions[i].id === modeId) {
        cursorIndex = i
        break
      }
    }
    applySettings({ mode: modeId })
  }

  KeyboardPanel {
    id: popup
    anchorItem: root.anchorItem
    bar: root.bar
    owner: root.hostWidget
    open: root.opened
    focusTarget: content
    contentWidth: fittedContentWidth(Style.space(320))
    contentHeight: fittedContentHeight(column.implicitHeight)

    Flickable {
      id: content
      anchors.fill: parent
      clip: true
      contentWidth: width
      contentHeight: column.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      Keys.onEscapePressed: root.close()
      Keys.onUpPressed: root.cursorIndex = (root.cursorIndex + root.modeOptions.length - 1) % root.modeOptions.length
      Keys.onDownPressed: root.cursorIndex = (root.cursorIndex + 1) % root.modeOptions.length
      Keys.onReturnPressed: root.selectMode(root.modeOptions[root.cursorIndex].id)
      Keys.onEnterPressed: root.selectMode(root.modeOptions[root.cursorIndex].id)
      Keys.onSpacePressed: root.selectMode(root.modeOptions[root.cursorIndex].id)

      Column {
        id: column
        width: content.width
        spacing: Style.space(12)

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            id: titleText
            width: parent.width - statusText.implicitWidth - Style.space(8)
            textFormat: Text.PlainText
            text: strings.t("title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            id: statusText
            textFormat: Text.PlainText
            text: root.statusLabel
            color: root.serviceState && root.serviceState.state === "error"
              ? Commons.Color.accent
              : Qt.darker(Commons.Color.popups.text, 1.4)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        PanelSectionHeader {
          text: strings.t("section.mode")
          foreground: Commons.Color.popups.text
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: root.modeOptions

            delegate: BorderSurface {
              id: modeCard
              required property var modelData
              required property int index

              readonly property bool selected: root.effectiveMode === modelData.id
              readonly property bool hot: cardMouse.containsMouse || (root.cursorIndex === index && content.activeFocus)

              width: parent.width
              implicitHeight: cardRow.implicitHeight + Style.space(16)
              height: implicitHeight
              radius: Style.cornerRadius
              color: selected
                ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
                : (hot ? Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent) : "transparent")
              borderSpec: Border.controlSpec(
                selected ? "selected" : (hot ? "hover-cursor" : "normal"),
                Commons.Color.popups.text,
                Commons.Color.accent)

              Behavior on color { ColorAnimation { duration: Style.duration(80) } }

              Row {
                id: cardRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.spacing.controlPaddingX
                anchors.rightMargin: Style.spacing.controlPaddingX
                spacing: Style.space(10)

                Text {
                  textFormat: Text.PlainText
                  text: modeCard.modelData.glyph
                  color: modeCard.selected ? Commons.Color.accent : Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.icon
                  anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                  width: parent.width - Style.font.icon - Style.font.body - Style.space(22)
                  spacing: Style.space(2)
                  anchors.verticalCenter: parent.verticalCenter

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: modeCard.modelData.label
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: modeCard.selected
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: modeCard.modelData.desc
                    color: Qt.darker(Commons.Color.popups.text, 1.35)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }
                }

                Text {
                  visible: modeCard.selected
                  textFormat: Text.PlainText
                  text: "✓"
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              MouseArea {
                id: cardMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.cursorIndex = modeCard.index
                onClicked: root.selectMode(modeCard.modelData.id)
              }
            }
          }
        }

        PanelSeparator {
          foreground: Commons.Color.popups.text
        }

        PanelSectionHeader {
          text: strings.t("section.animation")
          foreground: Commons.Color.popups.text
        }

        Row {
          width: parent.width
          spacing: Style.space(12)
          opacity: root.effectiveMode === "hidden" ? 0.55 : 1.0

          NumberField {
            label: strings.t("animation.show")
            value: root.currentShowDuration
            from: 0
            to: 290
            stepSize: 10
            fieldWidth: (parent.width - Style.space(12)) / 2
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            onModified: function(v) { root.applySettings({ showDuration: v }) }
          }

          NumberField {
            label: strings.t("animation.hide")
            value: root.currentHideDuration
            from: 0
            to: 290
            stepSize: 10
            fieldWidth: (parent.width - Style.space(12)) / 2
            foreground: Commons.Color.popups.text
            accent: Commons.Color.accent
            onModified: function(v) { root.applySettings({ hideDuration: v }) }
          }
        }

        Flow {
          width: parent.width
          spacing: Style.space(6)
          opacity: root.effectiveMode === "hidden" ? 0.55 : 1.0

          PresetButton {
            text: strings.t("preset.instant")
            selected: root.currentShowDuration === 0 && root.currentHideDuration === 0
            onClicked: root.applySettings({ showDuration: 0, hideDuration: 0 })
          }

          PresetButton {
            text: strings.t("preset.default")
            selected: root.currentShowDuration === 180 && root.currentHideDuration === 120
            onClicked: root.applySettings({ showDuration: 180, hideDuration: 120 })
          }

          PresetButton {
            text: strings.t("preset.smooth")
            selected: root.currentShowDuration === 260 && root.currentHideDuration === 180
            onClicked: root.applySettings({ showDuration: 260, hideDuration: 180 })
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: strings.t("hint.footer")
          color: Qt.darker(Commons.Color.popups.text, 1.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          visible: text !== ""
          text: root.feedback
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
