import QtQuick
import QtQuick.Layouts
import qs.commonwidgets
import qs.services as S
import qs.theme as T

Item {
    id: root

    property string screenName: ""
    property real maxWidth: Ui.windowTitleMax

    readonly property var window: {
        const active = S.CompositorService.activeWindow;
        if (!active) return null;
        const monitor = String(active.monitor || "");
        return monitor.length === 0 || monitor === root.screenName ? active : null;
    }
    readonly property string title: root.window ? String(root.window.title || root.window.app_id || "") : ""
    readonly property bool wanted: T.Config.barWindowTitle && !T.Config.barCentered && root.title.length > 0
        && root.maxWidth >= Ui.windowTitleMin

    visible: wanted
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: wanted ? Math.min(row.implicitWidth, root.maxWidth) : 0
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        width: root.implicitWidth
        spacing: T.Config.barIconTextSpacing

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: root.title
            elide: Text.ElideRight
            color: Ui.detail
            font.pixelSize: T.Config.fontSizeSubtext
            font.family: T.Config.fontFamily
        }
    }
}
