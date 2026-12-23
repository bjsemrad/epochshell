pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property int pollMs: 300000
    readonly property int retryMs: 5000
    readonly property string socketPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/epochoxide.sock"

    property var providers: []
    property bool loading: false
    property bool loaded: false
    property int watchers: 0

    readonly property bool connected: socketLoader.item !== null && socketLoader.item.connected
    readonly property real highest: {
        let top = 0;
        for (const provider of root.providers)
            for (const limit of provider.limits || []) top = Math.max(top, Number(limit.percent) || 0);
        return top;
    }

    function watch(on) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on) root.refresh(false);
    }

    function refresh(force) {
        const socket = socketLoader.item;
        if (!socket || !socket.connected) return;
        root.loading = true;
        socket.write(JSON.stringify({ type: "api", method: "ai.usage", params: { refresh: force === true }, version: 1 }) + "\n");
        socket.flush();
    }

    function resetsIn(unix) {
        if (!unix) return "";
        const seconds = Math.max(0, unix - Date.now() / 1000);
        const days = Math.floor(seconds / 86400);
        const hours = Math.floor((seconds % 86400) / 3600);
        const minutes = Math.floor((seconds % 3600) / 60);
        if (days > 0) return days + "d " + hours + "h";
        if (hours > 0) return hours + "h " + minutes + "m";
        return minutes + "m";
    }

    Timer {
        interval: root.pollMs
        repeat: true
        running: root.connected
        triggeredOnStart: true
        onTriggered: root.refresh(false)
    }

    Timer {
        interval: root.retryMs
        repeat: true
        running: !root.connected
        onTriggered: {
            socketLoader.active = false;
            socketLoader.active = true;
        }
    }

    Loader {
        id: socketLoader
        active: true

        sourceComponent: Socket {
            path: root.socketPath
            connected: true

            parser: SplitParser {
                onRead: function (line) {
                    let response;
                    try {
                        response = JSON.parse(line);
                    } catch (e) {
                        return;
                    }
                    root.loading = false;
                    if (response.ok === false || !Array.isArray(response.data)) return;
                    root.providers = response.data;
                    root.loaded = true;
                }
            }
        }
    }
}
