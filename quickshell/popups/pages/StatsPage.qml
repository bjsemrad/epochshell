import QtQuick
import QtQuick.Layouts
import qs.commonwidgets
import qs.services as S
import qs.theme as T

ColumnLayout {
    id: page

    property bool showBack: false
    signal back()

    Layout.fillWidth: true
    spacing: 0

    PageHeader {
        showBack: page.showBack
        title: "system"
        onBack: page.back()
        status: S.Stats.loaded ? "up " + S.Stats.duration(S.Stats.uptime) : "loading…"
    }

    Note {
        visible: !S.Stats.connected
        text: "cannot reach epochoxide"
    }

    Sparkline {
        visible: S.Stats.loaded
        Layout.leftMargin: Ui.spaceM
        Layout.rightMargin: Ui.spaceM
        Layout.bottomMargin: Ui.spaceS
        values: S.Stats.cpuHistory
        capacity: S.Stats.historyLength
    }

    KeyRow {
        visible: S.Stats.loaded
        key: "cpu"
        Gauge {
            value: S.Stats.cpu / 100
            label: Math.round(S.Stats.cpu) + "% · load " + Number(S.Stats.load[0] || 0).toFixed(1)
        }
    }
    KeyRow {
        visible: S.Stats.loaded
        key: "memory"
        Gauge {
            value: S.Stats.memoryTotal > 0 ? S.Stats.memoryUsed / S.Stats.memoryTotal : 0
            label: S.Stats.bytes(S.Stats.memoryUsed) + " / " + S.Stats.bytes(S.Stats.memoryTotal)
        }
    }
    KeyRow {
        visible: S.Stats.loaded && S.Stats.swapTotal > 0
        key: "swap"
        Gauge {
            value: S.Stats.swapTotal > 0 ? S.Stats.swapUsed / S.Stats.swapTotal : 0
            label: S.Stats.bytes(S.Stats.swapUsed) + " / " + S.Stats.bytes(S.Stats.swapTotal)
        }
    }
    KeyRow {
        visible: S.Stats.loaded && S.Stats.diskTotal > 0
        key: "disk"
        Gauge {
            value: S.Stats.diskTotal > 0 ? S.Stats.diskUsed / S.Stats.diskTotal : 0
            label: S.Stats.bytes(S.Stats.diskUsed) + " / " + S.Stats.bytes(S.Stats.diskTotal)
        }
    }
    KeyRow {
        visible: S.Stats.loaded && (S.Stats.temperature !== null || S.Stats.fan !== null)
        key: "temperature"
        text: [
            S.Stats.temperature !== null ? Math.round(S.Stats.temperature) + " °C" : "",
            S.Stats.fan !== null && S.Stats.fan > 0 ? "fan " + S.Stats.fan + " rpm" : ""
        ].filter(part => part.length > 0).join(" · ")
        textColor: S.Stats.temperature !== null && S.Stats.temperature >= 85 ? T.Config.red : Ui.value
    }

    SectionHeader {
        visible: S.Stats.processes.length > 0
        text: "busiest"
    }

    Repeater {
        model: S.Stats.processes

        delegate: KeyRow {
            required property var modelData
            key: modelData.count > 1 ? modelData.name + " ×" + modelData.count : modelData.name
            text: Math.round(modelData.cpu) + "%  ·  " + S.Stats.bytes(modelData.memory)
            textColor: Ui.detail
        }
    }
}
