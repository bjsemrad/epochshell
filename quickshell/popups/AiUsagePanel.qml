import QtQuick
import QtQuick.Layouts
import qs.commonwidgets
import qs.services as S
import qs.theme as T

HoverPopupWindow {
    id: panel

    popupWidth: Ui.panelWidth

    Component.onDestruction: S.PopupManager.unregister(panel)
    Component.onCompleted: S.PopupManager.register(panel, "ai")

    onVisibleChanged: {
        if (visible) {
            S.PopupManager.closeOthers(panel);
            S.AiUsage.refresh(false);
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Keys.onEscapePressed: panel.hidePanel()

        PageHeader {
            title: "ai usage"
            status: S.AiUsage.loading ? "checking…" : "refresh"
            switchable: !S.AiUsage.loading
            onStatusClicked: S.AiUsage.refresh(true)
        }

        Note {
            visible: S.AiUsage.loaded && S.AiUsage.providers.length === 0
            text: "no signed-in claude code or codex found"
        }

        Repeater {
            model: S.AiUsage.providers

            delegate: ColumnLayout {
                id: provider
                required property var modelData
                Layout.fillWidth: true
                spacing: 0

                SectionHeader {
                    text: provider.modelData.name.toLowerCase()
                    trailing: provider.modelData.plan.toLowerCase()
                }
                Note {
                    visible: text.length > 0
                    text: provider.modelData.stale && provider.modelData.status.length > 0
                        ? provider.modelData.status + "; showing the last numbers"
                        : provider.modelData.status
                }
                Repeater {
                    model: provider.modelData.limits

                    delegate: KeyRow {
                        required property var modelData
                        key: modelData.label
                        Gauge {
                            value: modelData.percent / 100
                            filled: modelData.percent >= 90 ? T.Config.red : modelData.percent >= 75 ? T.Config.orange : Ui.segmentOn
                            label: Math.round(modelData.percent) + "%" + (modelData.resets_at ? " · resets in " + S.AiUsage.resetsIn(modelData.resets_at) : "")
                        }
                    }
                }
            }
        }
    }
}
