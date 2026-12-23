import QtQuick
import QtQuick.Layouts
import qs.services as S
import qs.theme as T

Item {
    id: layout

    property string selected: ""
    property real maxHeight: 180
    signal picked(string name)

    Layout.fillWidth: true
    implicitHeight: Math.min(maxHeight, Math.max(Ui.rowHeight * 2, width * bounds.height / Math.max(1, bounds.width)) + 2 * pad)

    readonly property int pad: Ui.spaceL
    readonly property var rects: S.Display.monitors.map(m => Object.assign({ name: String(m.name), monitor: m }, S.Display.logicalRect(m)))
    readonly property var bounds: {
        if (rects.length === 0) return { x: 0, y: 0, width: 1, height: 1 };
        const left = Math.min(...rects.map(r => r.x));
        const top = Math.min(...rects.map(r => r.y));
        const right = Math.max(...rects.map(r => r.x + r.width));
        const bottom = Math.max(...rects.map(r => r.y + r.height));
        return { x: left, y: top, width: right - left, height: bottom - top };
    }
    readonly property real ratio: Math.min((width - 2 * pad) / bounds.width, (height - 2 * pad) / bounds.height)
    readonly property real offsetX: (width - bounds.width * ratio) / 2
    readonly property real offsetY: (height - bounds.height * ratio) / 2

    Repeater {
        model: layout.rects

        delegate: Rectangle {
            id: screenRect
            required property var modelData
            readonly property bool chosen: modelData.name === layout.selected

            x: layout.offsetX + (modelData.x - layout.bounds.x) * layout.ratio + 1
            y: layout.offsetY + (modelData.y - layout.bounds.y) * layout.ratio + 1
            width: Math.max(0, modelData.width * layout.ratio - 2)
            height: Math.max(0, modelData.height * layout.ratio - 2)
            radius: Math.min(T.Config.popupRadius, width / 8)
            antialiasing: true
            color: chosen ? T.Config.accentLightShade : screenMouse.containsMouse ? T.Config.surfaceContainerHigh : T.Config.surfaceContainer
            border.width: chosen ? 2 : 1
            border.color: chosen ? T.Config.accent : T.Config.outline

            Behavior on width { NumberAnimation { duration: Ui.drawerSlideMs; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: Ui.drawerSlideMs; easing.type: Easing.OutCubic } }

            Column {
                anchors.centerIn: parent
                spacing: 2
                visible: screenRect.height > nameText.implicitHeight * 2

                Text {
                    id: nameText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: screenRect.modelData.name
                    color: screenRect.chosen ? T.Config.accent : Ui.value
                    font.pixelSize: Ui.valueSize
                    font.family: Ui.font
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: S.Display.scaleLabel(screenRect.modelData.monitor) + "× · " + S.Display.workspaceSize(screenRect.modelData.monitor)
                    color: Ui.detail
                    font.pixelSize: Ui.detailSize
                    font.family: Ui.font
                }
            }

            Rectangle {
                visible: screenRect.modelData.monitor.focused === true
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Ui.spaceM
                width: Ui.dotSize
                height: Ui.dotSize
                radius: Ui.dotSize / 2
                color: T.Config.accent
            }

            MouseArea {
                id: screenMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: layout.picked(screenRect.modelData.name)
            }
        }
    }
}
