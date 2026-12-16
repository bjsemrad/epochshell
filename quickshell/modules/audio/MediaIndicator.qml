import QtQuick
import qs.commonwidgets
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services as S
import qs.theme as T

Rectangle {
    id: root
    readonly property int marqueeMinMs: 6000
    readonly property int marqueeMsPerPx: 25

    property var popup
    readonly property var player: S.AudioService.player
    readonly property bool active: S.AudioService.hasMedia
    readonly property bool hovered: mouseArea.containsMouse
    readonly property bool buttonOnly: T.Config.barCentered
    readonly property bool roomy: T.Config.barStyle === "full"

    visible: active
    color: popup && popup.open ? T.Config.onBar(T.Config.surfaceContainer) : mouseArea.containsMouse ? T.Config.onBar(T.Config.surfaceContainer) : "transparent"
    radius: T.Config.popupRadius
    antialiasing: true
    implicitWidth: buttonOnly ? implicitHeight : Math.min(content.implicitWidth + T.Config.barModuleHorizontalPadding, (root.roomy ? Ui.mediaButtonMaxWidthFull : Ui.mediaButtonMaxWidth))
    implicitHeight: content.implicitHeight + T.Config.barModuleVerticalPadding

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            if (!popup) return;
            if (mouse.button === Qt.MiddleButton) {
                S.AudioService.runAction("next", true);
            } else if (mouse.button === Qt.RightButton) {
                if (popup.open) popup.hidePanel();
                else popup.showPanel();
            } else {
                S.AudioService.runAction("playPause", true);
            }
        }
        onWheel: wheel => {
            if (wheel.angleDelta.y > 0) S.AudioService.runAction("previous", true);
            else if (wheel.angleDelta.y < 0) S.AudioService.runAction("next", true);
        }
        onEntered: if (root.buttonOnly && popup && !popup.open) hoverOpen.restart()
        onExited: {
            hoverOpen.stop();
            if (popup && popup.open && popup._updateHover) popup._updateHover();
        }
    }

    Timer {
        id: hoverOpen
        interval: Ui.hoverOpenDelay
        onTriggered: if (root.hovered && root.popup && !root.popup.open) root.popup.showPanel()
    }

    Glyph {
        visible: root.buttonOnly
        anchors.centerIn: parent
        text: player && player.isPlaying ? "󰏤" : "󰐊"
        color: player && player.isPlaying ? T.Config.surfaceText : T.Config.inactive
        font.pixelSize: T.Config.barIconSize
        font.family: T.Config.fontFamily
    }

    RowLayout {
        id: content
        visible: !root.buttonOnly
        anchors.centerIn: parent
        width: Math.min(implicitWidth, root.width - T.Config.barModuleHorizontalPadding)
        spacing: T.Config.barIconTextSpacing

        Glyph {
            text: player && player.isPlaying ? "󰎈" : "󰏤"
            color: T.Config.surfaceText
            font.pixelSize: T.Config.barIconSize
            font.family: T.Config.fontFamily
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            id: titleClip
            Layout.preferredWidth: Math.min(titleText.implicitWidth, root.roomy ? Ui.mediaTitleMaxFull : Ui.mediaTitleMax)
            Layout.preferredHeight: titleText.implicitHeight
            Layout.alignment: Qt.AlignVCenter
            clip: true

            Text {
                id: titleText
                text: player ? ((player.trackTitle || player.identity || "Media") + (player.trackArtist ? "  ·  " + player.trackArtist : "")) : "Media"
                color: T.Config.surfaceText
                font.pixelSize: T.Config.fontSizeSubtext
                font.family: T.Config.fontFamily
                anchors.verticalCenter: parent.verticalCenter

                property bool needsScroll: implicitWidth > titleClip.width
                property bool scrolling: false
                readonly property int scrollInterval: 60000

                function startScroll() {
                    if (scrolling) return;
                    if (!needsScroll || !root.active || (root.popup && root.popup.open)) return;
                    x = 0;
                    scrolling = true;
                    scrollAnim.start();
                }

                function stopScroll() {
                    if (!scrolling) return;
                    scrolling = false;
                    scrollAnim.stop();
                    x = 0;
                }

                Timer {
                    id: scrollTimer
                    interval: titleText.scrollInterval
                    repeat: true
                    running: titleText.needsScroll && root.active && !(root.popup && root.popup.open)
                    onRunningChanged: {
                        if (running) titleText.startScroll();
                        else titleText.stopScroll();
                    }
                    onTriggered: titleText.startScroll()
                }

                NumberAnimation {
                    id: scrollAnim
                    target: titleText
                    property: "x"
                    duration: Math.max(root.marqueeMinMs, titleText.implicitWidth * root.marqueeMsPerPx)
                    from: titleClip.width
                    to: -titleText.implicitWidth
                    easing.type: Easing.Linear
                    onRunningChanged: {
                        if (!running && titleText.scrolling) {
                            titleText.scrolling = false;
                            titleText.x = 0;
                        }
                    }
                }
            }
        }
    }
}
