import QtQuick
import QtQuick.Layouts
import qs.commonwidgets
import qs.services as S
import qs.theme as T

ColumnLayout {
    id: page

    property bool showBack: false
    property int headerInset: 0
    property string selected: ""
    signal back()

    Layout.fillWidth: true
    spacing: 0

    readonly property var monitor: S.Display.monitors.find(m => String(m.name) === page.selected)
        || S.Display.monitors.find(m => String(m.name) === S.Display.focusedName())
        || null

    PageHeader {
        showBack: page.showBack
        title: "display"
        endInset: page.headerInset
        onBack: page.back()
    }

    Note {
        visible: S.Display.monitors.length === 0
        text: "the compositor reports no monitors"
    }

    MonitorLayout {
        visible: S.Display.monitors.length > 0
        Layout.topMargin: Ui.spaceL
        selected: page.monitor ? String(page.monitor.name) : ""
        onPicked: name => page.selected = name
    }

    ColumnLayout {
        visible: page.monitor !== null
        Layout.fillWidth: true
        spacing: 0

        SectionHeader {
            text: page.monitor ? page.monitor.name : ""
            trailing: page.monitor ? S.Display.workspaceSize(page.monitor) : ""
        }
        KeyRow {
            key: "scale"
            Choice {
                options: page.monitor ? S.Display.scaleOptions(page.monitor) : []
                current: page.monitor ? S.Display.currentScale(page.monitor) : ""
                onPicked: v => S.Display.setScale(page.monitor, Number(v))
            }
        }
        KeyRow {
            key: "rotation"
            Choice {
                options: S.Display.rotations
                current: page.monitor ? S.Display.transformOf(page.monitor) : ""
                onPicked: v => S.Display.setTransform(page.monitor, v)
            }
        }
    }

    Note {
        visible: S.Display.monitors.length > 0
        Layout.topMargin: Ui.spaceL
        text: "changes last until you log out; set them in the compositor config to keep them"
    }
}
