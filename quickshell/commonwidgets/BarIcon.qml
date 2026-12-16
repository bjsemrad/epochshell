import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import qs.theme as T
import qs.services as S

Rectangle {
    id: root
    color: mouseArea.containsMouse ? T.Config.onBar(T.Config.surfaceContainer) : "transparent"
    radius: T.Config.popupRadius
    antialiasing: true
    implicitWidth: inner.implicitWidth + T.Config.barModuleHorizontalPadding
    implicitHeight: Ui.centredSize(inner.implicitHeight + T.Config.barModuleVerticalPadding, T.Config.barHeight)
    required property string iconText
    required property bool mouseEnabled
    property int fontPixelSize: T.Config.barIconSize
    property color iconColor: T.Config.surfaceText

    function performLeftClickAction() {
        console.log("Missing Implementation");
    }

    function performRightClickAction() {
        performLeftClickAction();
    }

    MouseArea {
        id: mouseArea
        enabled: mouseEnabled
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: mouseEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button == Qt.RightButton) {
                performRightClickAction();
            } else {
                performLeftClickAction();
            }
        }
    }

    Rectangle {
        id: inner
        implicitWidth: T.Config.barIconSize
        implicitHeight: Ui.centredSize(T.Config.barIconSize, iconText.implicitHeight)
        color: "transparent"
        anchors.centerIn: parent
        Glyph {
            id: iconText
            text: root.iconText
            font.pixelSize: root.fontPixelSize
            font.family: T.Config.fontFamily
            anchors.centerIn: parent
            color: root.iconColor
        }
    }
}
