import QtQuick
import Quickshell
import qs.services as S

Scope {
    id: root

    property bool primed: false

    Connections {
        target: S.Brightness
        function onBrightnessChanged() {
            if (!S.Brightness.ready) return;
            if (!root.primed) {
                root.primed = true;
                return;
            }
            S.OsdService.show({
                kind: "brightness",
                icon: "󰃠",
                value: S.Brightness.brightness,
                label: Math.round(S.Brightness.brightness * 100) + "%"
            });
        }
    }
}
