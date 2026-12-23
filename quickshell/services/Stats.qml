pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property int pollMs: 2000
    readonly property int retryMs: 5000
    readonly property int historyLength: 60
    readonly property string socketPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/epochoxide.sock"

    property int watchers: 0
    property bool loaded: false
    property real cpu: 0
    property int cores: 0
    property var load: [0, 0, 0]
    property real memoryTotal: 0
    property real memoryUsed: 0
    property real swapTotal: 0
    property real swapUsed: 0
    property var temperature: null
    property var fan: null
    property real diskTotal: 0
    property real diskUsed: 0
    property int uptime: 0
    property var processes: []
    property var cpuHistory: []
    property var memoryHistory: []

    readonly property bool connected: socketLoader.item !== null && socketLoader.item.connected

    function watch(on) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on) root.refresh();
    }

    function refresh() {
        const socket = socketLoader.item;
        if (!socket || !socket.connected) return;
        socket.write(JSON.stringify({ type: "api", method: "system.stats", params: {}, version: 1 }) + "\n");
        socket.flush();
    }

    function push(list, value) {
        const next = list.concat([value]);
        return next.length > root.historyLength ? next.slice(next.length - root.historyLength) : next;
    }

    function apply(data) {
        if (data.cpu === undefined) return;
        root.cpu = Number(data.cpu) || 0;
        root.cores = Number(data.cores) || 0;
        root.load = Array.isArray(data.load) ? data.load : [0, 0, 0];
        root.memoryTotal = Number(data.memory_total) || 0;
        root.memoryUsed = Number(data.memory_used) || 0;
        root.swapTotal = Number(data.swap_total) || 0;
        root.swapUsed = Number(data.swap_used) || 0;
        root.temperature = data.temperature === null || data.temperature === undefined ? null : Number(data.temperature);
        root.fan = data.fan === null || data.fan === undefined ? null : Number(data.fan);
        root.diskTotal = Number(data.disk_total) || 0;
        root.diskUsed = Number(data.disk_used) || 0;
        root.uptime = Number(data.uptime) || 0;
        root.processes = Array.isArray(data.processes) ? data.processes : [];
        root.cpuHistory = root.push(root.cpuHistory, root.cpu / 100);
        root.memoryHistory = root.push(root.memoryHistory, root.memoryTotal > 0 ? root.memoryUsed / root.memoryTotal : 0);
        root.loaded = true;
    }

    function bytes(value) {
        const gb = value / 1e9;
        if (gb >= 100) return Math.round(gb) + " GB";
        if (gb >= 1) return gb.toFixed(1) + " GB";
        return Math.round(value / 1e6) + " MB";
    }

    function duration(seconds) {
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
        running: root.watchers > 0 && root.connected
        onTriggered: root.refresh()
    }

    Timer {
        interval: root.retryMs
        repeat: true
        running: root.watchers > 0 && !root.connected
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
                    if (response.ok !== false) root.apply(response.data || {});
                }
            }
        }
    }
}
