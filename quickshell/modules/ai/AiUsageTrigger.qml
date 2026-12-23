import qs.commonwidgets
import qs.services as S
import qs.theme as T

BarIconPopup {
    id: root
    visible: S.AiUsage.providers.length > 0
    mouseEnabled: true
    hoverEnabled: false
    iconColor: S.AiUsage.highest >= 90 ? T.Config.red : S.AiUsage.highest >= 75 ? T.Config.orange : T.Config.surfaceText
    iconText: "󰚩"
}
