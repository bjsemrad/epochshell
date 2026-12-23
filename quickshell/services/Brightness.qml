pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property int pollMs: 250
    readonly property real floor: 0.01

    property bool available: false
    property bool ready: false
    property real brightness: 0
    property real _wanted: -1

    function set(value) {
        if (!root.available) return;
        root._wanted = Math.max(root.floor, Math.min(1, value));
        root.brightness = root._wanted;
        if (!writeProc.running) root._write();
    }

    function _write() {
        if (root._wanted < 0) return;
        writeProc.command = ["brightnessctl", "--quiet", "set", Math.round(root._wanted * 100) + "%"];
        root._wanted = -1;
        writeProc.running = true;
    }

    Process {
        running: true
        command: ["brightnessctl", "--list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.available = text.indexOf("class 'backlight'") !== -1;
                if (root.available) readProc.running = true;
            }
        }
    }

    Process {
        id: readProc
        command: ["sh", "-c", "echo \"$(brightnessctl get) $(brightnessctl max)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(" ");
                const max = parseInt(parts[1]);
                if (parts.length < 2 || !(max > 0)) return;
                if (writeProc.running || root._wanted >= 0) return;
                root.brightness = parseInt(parts[0]) / max;
                root.ready = true;
            }
        }
    }

    Process {
        id: writeProc
        onExited: root._write()
    }

    Timer {
        interval: root.pollMs
        running: root.available
        repeat: true
        onTriggered: if (!readProc.running) readProc.running = true
    }
}
