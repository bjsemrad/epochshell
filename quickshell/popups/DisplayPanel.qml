import QtQuick
import QtQuick.Layouts
import qs.commonwidgets
import qs.services as S
import qs.theme as T

HoverPopupWindow {
    id: panel

    popupWidth: Ui.panelWidth

    Component.onDestruction: S.PopupManager.unregister(panel)
    Component.onCompleted: S.PopupManager.register(panel, "display")

    onVisibleChanged: {
        if (visible) {
            S.PopupManager.closeOthers(panel);
            S.NightLight.refresh();
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Keys.onEscapePressed: panel.hidePanel()

        PageHeader {
            title: "display"
        }

        KeyRow {
            visible: S.Brightness.available
            key: "brightness"
            LevelSlider {
                trackWidth: Ui.sliderTrackWide
                value: S.Brightness.brightness
                onMoved: v => S.Brightness.set(v)
            }
        }

        KeyRow {
            visible: S.NightLight.available
            key: "night mode"
            toggles: true
            onToggled: S.NightLight.set(!S.NightLight.enabled)
            text: S.NightLight.enabled ? S.NightLight.temperature + "k" : ""
            textColor: Ui.detail
            ToggleSwitch {
                checked: S.NightLight.enabled
                onToggled: S.NightLight.set(!S.NightLight.enabled)
            }
        }

        SectionHeader {
            visible: S.Display.monitors.length > 0
            text: "scale"
        }

        MonitorLayout {
            visible: S.Display.monitors.length > 1
            maxHeight: 110
            onPicked: name => {
                panel.hidePanel();
                S.PopupManager.settingsOverlay.open("display", name);
            }
        }

        Repeater {
            model: S.Display.monitors

            delegate: KeyRow {
                required property var modelData
                key: modelData.name
                Choice {
                    options: S.Display.scaleOptions(modelData)
                    current: S.Display.currentScale(modelData)
                    onPicked: v => S.Display.setScale(modelData, Number(v))
                }
            }
        }

        Divider {
            visible: S.Display.monitors.length > 0
        }

        ListRow {
            visible: S.Display.monitors.length > 0 && S.PopupManager.settingsOverlay !== null
            icon: "󰒓"
            value: "display settings"
            onClicked: {
                panel.hidePanel();
                S.PopupManager.settingsOverlay.open("display");
            }
        }
    }
}
