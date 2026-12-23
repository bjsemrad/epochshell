import qs.commonwidgets
import qs.services as S
import qs.theme as T

BarIconPopup {
    id: root
    visible: S.Brightness.available || S.CompositorService.monitors.length > 0
    mouseEnabled: true
    hoverEnabled: false
    iconColor: T.Config.surfaceText
    iconText: "󰍹"
}
