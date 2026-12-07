import QtQuick
import Quickshell.Io

Item {
    id: root
    property var shell: null
    property var manifest: null
    property var settings: ({})
    property var state: ({ state: "starting", mode: "focus", showDuration: 180, hideDuration: 120 })
    readonly property bool ready: manager.running && state.state === "active"
    readonly property string mode: normalizeMode(state && state.mode !== undefined ? state.mode : settings.mode)
    readonly property int showDuration: clampDuration(state && state.showDuration !== undefined ? state.showDuration : settings.showDuration, 180)
    readonly property int hideDuration: clampDuration(state && state.hideDuration !== undefined ? state.hideDuration : settings.hideDuration, 120)
    readonly property string managerPath: decodeURIComponent(Qt.resolvedUrl("manager.py").toString().replace(/^file:\/\//, ""))

    function normalizeMode(value) {
        var text = String(value || "")
        return ["focus", "all", "hidden"].indexOf(text) !== -1 ? text : "focus"
    }

    function clampDuration(value, fallback) {
        if (value === undefined || value === null || typeof value === "boolean")
            return fallback
        var parsed = Number(value)
        if (!isFinite(parsed))
            return fallback
        return Math.max(0, Math.min(290, Math.round(parsed)))
    }

    function configure(values, persist, baseEntry) {
        var src = values || ({})
        var next = {
            mode: normalizeMode(src.mode !== undefined ? src.mode : root.mode),
            showDuration: clampDuration(src.showDuration !== undefined ? src.showDuration : root.showDuration, 180),
            hideDuration: clampDuration(src.hideDuration !== undefined ? src.hideDuration : root.hideDuration, 120)
        }
        var changed = next.mode !== root.mode
            || next.showDuration !== root.showDuration
            || next.hideDuration !== root.hideDuration
        root.state = Object.assign({}, root.state, next)
        if (manager.running)
            manager.write(JSON.stringify(next) + "\n")
        if (persist !== false && changed && shell && typeof shell.updateEntryInline === "function") {
            var entry = Object.assign({}, baseEntry || root.settings || ({}), { id: "konochi.konocap" }, next)
            if (!shell.updateEntryInline("konochi.konocap", entry))
                return false
            root.settings = entry
        }
        return true
    }

    function setMode(nextMode) {
        var text = String(nextMode || "")
        if (["focus", "all", "hidden"].indexOf(text) === -1)
            return false
        return configure({ mode: text }, true)
    }

    function cycleMode() {
        var order = ["focus", "hidden", "all"]
        var idx = order.indexOf(root.mode)
        var next = order[(idx + 1) % order.length]
        setMode(next)
        return next
    }

    Process {
        id: manager
        command: ["/usr/bin/python3", root.managerPath]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    root.state = JSON.parse(data)
                }
                catch (error) { console.warn("Konocap: invalid manager status") }
            }
        }
        stderr: SplitParser { onRead: data => console.warn("Konocap:", data) }
        onExited: (code, status) => {
            if (code !== 0)
                root.state = Object.assign({}, root.state, { state: "error", exitCode: code })
        }
    }

    IpcHandler {
        target: "konochi.konocap"
        function status(): string { return JSON.stringify(root.state) }
        function setMode(mode: string): string {
            var text = String(mode || "")
            if (["focus", "all", "hidden"].indexOf(text) === -1)
                return JSON.stringify({ error: "invalid mode" })
            root.setMode(text)
            return JSON.stringify(root.state)
        }
        function cycleMode(): string { return root.cycleMode() }
    }

    onSettingsChanged: {
        if (manager.running && settings && Object.keys(settings).length > 0)
            configure(settings, false)
    }
    Component.onCompleted: manager.running = true
    Component.onDestruction: if (manager.running) manager.signal(15)
}
