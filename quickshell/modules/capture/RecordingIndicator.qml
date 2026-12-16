import QtQuick
import qs.commonwidgets
import QtQuick.Layouts
import qs.services as S
import qs.theme as T

Rectangle {
    id: root
    visible: S.Capture.recording
    color: mouseArea.containsMouse ? T.Config.onBar(T.Config.surfaceContainer) : "transparent"
    radius: T.Config.popupRadius
    antialiasing: true
    border.width: 1
    border.color: "transparent"
    implicitWidth: contents.implicitWidth + T.Config.barModuleHorizontalPadding
    implicitHeight: contents.implicitHeight + T.Config.barModuleVerticalPadding

    RowLayout {
        id: contents
        anchors.centerIn: parent
        spacing: T.Config.barIconTextSpacing

        Glyph {
            id: dot
            text: mouseArea.containsMouse ? "󰓛" : "󰑊"
            font.pixelSize: T.Config.barIconSize
            font.family: T.Config.fontFamily
            color: T.Config.red
            Layout.alignment: Qt.AlignVCenter

            SequentialAnimation on opacity {
                running: S.Capture.recording && !mouseArea.containsMouse
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: Ui.pulseLowAlpha; duration: Ui.pulseMs; easing.type: Easing.InOutQuad }
                NumberAnimation { from: Ui.pulseLowAlpha; to: 1.0; duration: Ui.pulseMs; easing.type: Easing.InOutQuad }
            }
        }

        Text {
            text: mouseArea.containsMouse ? "Stop" : S.Capture.recordingElapsed
            font.pixelSize: T.Config.fontSizeNormal
            font.family: T.Config.fontFamily
            color: T.Config.surfaceText
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: dot.opacity = 1
        onClicked: S.Capture.stopRecording()
    }
}
