import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import QtQuick.Effects
import qs.commonwidgets
import qs.theme as T
import qs.services as S

Rectangle {
    id: workspaceFrame
    radius: Ui.workspaceFrameRadius
    antialiasing: true
    color: "transparent"
    Layout.alignment: Qt.AlignVCenter

    property int padding: 7
    property int verticalPadding: 10
    readonly property bool minimapStyle: T.Config.workspaceStyle === "minimap"
    readonly property bool ledgeStyle: T.Config.workspaceStyle === "ledge" || minimapStyle
    readonly property bool pills: T.Config.workspaceStyle !== "plain" && !ledgeStyle

    implicitHeight: ledgeStyle ? T.Config.barHeight : Math.min(T.Config.barHeight, inner.implicitHeight + verticalPadding)
    implicitWidth: inner.implicitWidth + padding * 2

    visible: S.CompositorService.workspaces.length > 0

    // A wheel notch, or a touchpad's worth of scrolling, is one step; negative deltas (down or
    // right) step forward.
    property real wheelAccum: 0
    function wheelStep(wheel) {
        const d = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y) ? wheel.angleDelta.x : wheel.angleDelta.y;
        if (d === 0) return 0;
        if (workspaceFrame.wheelAccum !== 0 && Math.sign(d) !== Math.sign(workspaceFrame.wheelAccum)) workspaceFrame.wheelAccum = 0;
        workspaceFrame.wheelAccum += d;
        if (Math.abs(workspaceFrame.wheelAccum) < Ui.wheelNotch) return 0;
        const step = workspaceFrame.wheelAccum < 0 ? 1 : -1;
        workspaceFrame.wheelAccum = 0;
        return step;
    }

    property int pendingWorkspace: -1
    property double pendingAt: 0
    function stepWorkspace(step) {
        const list = S.CompositorService.workspaces.filter(w => !T.Config.hideInactiveWorkspaces || w.active === true
            || S.CompositorService.windowsForWorkspace(String(w.name)).length > 0);
        if (list.length === 0) return;
        const monitor = (S.CompositorService.monitors.find(m => m.focused === true) || {}).name;
        const current = list.findIndex(w => w.active === true && (!monitor || String(w.monitor) === String(monitor)));
        const recent = Date.now() - workspaceFrame.pendingAt < Ui.scrollSettleMs && workspaceFrame.pendingWorkspace >= 0;
        const base = recent ? workspaceFrame.pendingWorkspace : Math.max(0, current >= 0 ? current : list.findIndex(w => w.active === true));
        const next = Math.max(0, Math.min(list.length - 1, base + step));
        workspaceFrame.pendingWorkspace = next;
        workspaceFrame.pendingAt = Date.now();
        if (next !== base) S.CompositorService.focusWorkspace(String(list[next].id));
    }

    // Under everything: a wheel no workspace took switches workspace.
    MouseArea {
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            const step = workspaceFrame.wheelStep(wheel);
            if (step !== 0) workspaceFrame.stepWorkspace(step);
        }
    }

    // The titles of the windows in a hovered minimap column, hung below the bar.
    PopupWindow {
        id: cellTip
        property Item cell: null
        property bool armed: false
        readonly property var windows: cell ? cell.windows : []

        function show(target) {
            cellTip.cell = target;
            if (cellTip.armed) cellTip.place();
            else tipDelay.restart();
        }
        function hide(target) {
            if (cellTip.cell !== target) return;
            tipDelay.stop();
            cellTip.cell = null;
            cellTip.armed = false;
        }
        function place() {
            if (!cellTip.cell) return;
            const at = cellTip.cell.mapToItem(workspaceFrame, 0, 0);
            cellTip.anchor.rect.x = at.x;
            cellTip.anchor.rect.y = workspaceFrame.height + Ui.spaceS;
            cellTip.anchor.rect.width = cellTip.cell.width;
            cellTip.anchor.rect.height = 1;
            cellTip.anchor.updateAnchor();
        }

        Timer {
            id: tipDelay
            interval: Ui.tooltipDelay
            onTriggered: {
                cellTip.place();
                cellTip.armed = cellTip.cell !== null;
            }
        }

        visible: armed && cell !== null && windows.length > 0
        color: "transparent"
        anchor.item: workspaceFrame
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        implicitWidth: tipCard.width
        implicitHeight: tipCard.height

        Rectangle {
            id: tipCard
            width: tipColumn.implicitWidth + 2 * Ui.spaceL
            height: tipColumn.implicitHeight + 2 * Ui.spaceM
            radius: T.Config.popupRadius
            color: T.Config.panelBackground
            border.width: 1
            border.color: Ui.divider

            Column {
                id: tipColumn
                x: Ui.spaceL
                y: Ui.spaceM
                spacing: Ui.spaceXS

                Repeater {
                    model: cellTip.windows
                    delegate: Row {
                        required property var modelData
                        spacing: Ui.spaceM

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: T.Config.barSmallIconSize
                            source: S.CompositorService.getDesktopIcon(S.CompositorService.getDesktopEntry(String(modelData.app_id || "")))
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, Ui.tipTitleMax)
                            elide: Text.ElideRight
                            text: String(modelData.title || modelData.app_id || "")
                            color: modelData.focused ? T.Config.active : Ui.value
                            font.pixelSize: T.Config.fontSizeSubtext
                            font.family: T.Config.fontFamily
                            font.weight: modelData.focused ? Font.Bold : Font.Normal
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        id: inner
        spacing: workspaceFrame.ledgeStyle ? T.Config.barModuleSpacing : workspaceFrame.pills ? Ui.spaceM : padding / 2
        anchors.centerIn: parent

        Repeater {
            model: S.CompositorService.workspaces

            delegate: Rectangle {
                id: workspaceWrapper
                required property var modelData

                readonly property string wsId: String(modelData.id)
                readonly property string wsName: String(modelData.name)
                readonly property bool active: modelData.active === true
                readonly property bool urgent: modelData.urgent === true
                readonly property var windows: S.CompositorService.windowsForWorkspace(wsName)
                readonly property bool occupied: windows.length > 0

                visible: !T.Config.hideInactiveWorkspaces || active || occupied
                readonly property bool pilled: workspaceFrame.pills
                readonly property bool ledged: workspaceFrame.ledgeStyle
                Layout.preferredWidth: !visible ? 0 : ledged ? ledgeRow.implicitWidth : pilled ? pill.width : innerRow.implicitWidth + padding * 2
                Layout.preferredHeight: !visible ? 0 : ledged ? T.Config.barHeight : pilled ? pill.height : innerRow.implicitHeight + verticalPadding / 2

                color: !pilled && !ledged && mwrap.containsMouse ? T.Config.onBar(T.Config.activeSelection) : "transparent"
                radius: Ui.workspaceHoverRadius
                antialiasing: true

                WrapperMouseArea {
                    id: mwrap
                    visible: !workspaceWrapper.pilled && !workspaceWrapper.ledged
                    anchors.centerIn: parent
                    implicitWidth: visible ? innerRow.implicitWidth : 0
                    implicitHeight: visible ? innerRow.implicitHeight : 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onPressed: S.CompositorService.focusWorkspace(workspaceWrapper.wsId)

                    RowLayout {
                        id: innerRow
                        anchors.fill: parent
                        spacing: Ui.spaceWorkspace

                        Text {
                            text: workspaceWrapper.wsName
                            font.pixelSize: T.Config.barIconSize
                            font.weight: workspaceWrapper.active ? Font.Bold : Font.Normal
                            font.family: T.Config.fontFamily
                            color: workspaceWrapper.urgent ? T.Config.red : workspaceWrapper.active ? T.Config.active : T.Config.inactive
                        }

                        Repeater {
                            model: T.Config.workspaceIcons ? workspaceWrapper.windows : []

                            delegate: IconImage {
                                required property var modelData

                                implicitWidth: T.Config.barIconSize
                                implicitHeight: T.Config.barIconSize
                                source: S.CompositorService.getDesktopIcon(S.CompositorService.getDesktopEntry(String(modelData.app_id || "")))
                                opacity: modelData.focused ? 1.0 : Ui.windowUnfocusedAlpha
                            }
                        }
                    }
                }

                Item {
                    id: pill
                    visible: workspaceWrapper.pilled
                    anchors.centerIn: parent
                    readonly property int diameter: T.Config.barHeight - Ui.pillInsetV
                    readonly property int iconSize: Math.round(diameter * 0.58)
                    readonly property int iconSpacing: 6
                    readonly property var shownWindows: T.Config.workspaceIcons ? workspaceWrapper.windows : []
                    readonly property int sidePadding: Math.round(diameter * 0.45)
                    readonly property int iconsWidth: shownWindows.length * iconSize + Math.max(0, shownWindows.length - 1) * iconSpacing
                    readonly property int innerWidth: number.implicitWidth + (shownWindows.length > 0 ? iconSpacing + iconsWidth : 0)
                    width: shownWindows.length === 0 ? diameter : innerWidth + sidePadding * 2
                    height: diameter
                    readonly property color ring: workspaceWrapper.urgent ? T.Config.red
                        : workspaceWrapper.active ? T.Config.accent : T.Config.surfaceVariant

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(height / 2, T.Config.cardRadius)
                        antialiasing: true
                        color: pillMouse.containsMouse ? T.Config.onBar(T.Config.surfaceContainerHigh) : "transparent"
                        border.width: 1
                        border.color: pill.ring
                        opacity: workspaceWrapper.occupied || workspaceWrapper.active ? 1 : Ui.workspaceEmptyAlpha

                        Row {
                            anchors.centerIn: parent
                            spacing: pill.iconSpacing

                            Text {
                                id: number
                                anchors.verticalCenter: parent.verticalCenter
                                text: workspaceWrapper.wsName
                                color: workspaceWrapper.urgent ? T.Config.red
                                    : workspaceWrapper.active ? T.Config.accent
                                    : workspaceWrapper.occupied ? T.Config.surfaceText : T.Config.inactive
                                font.pixelSize: T.Config.barIconSize
                                font.bold: workspaceWrapper.active
                                font.family: T.Config.fontFamily
                            }

                            Repeater {
                                model: pill.shownWindows
                                delegate: IconImage {
                                    required property var modelData
                                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                    implicitWidth: pill.iconSize
                                    implicitHeight: pill.iconSize
                                    source: S.CompositorService.getDesktopIcon(S.CompositorService.getDesktopEntry(String(modelData.app_id || "")))
                                    opacity: modelData.focused || pill.shownWindows.length === 1 ? 1.0 : Ui.windowDimAlpha
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: S.CompositorService.focusWorkspace(workspaceWrapper.wsId)
                    }
                }

                Item {
                    id: ledgeItem
                    visible: workspaceWrapper.ledged
                    anchors.fill: parent

                    readonly property var ordered: workspaceWrapper.windows.slice().sort((a, b) => (Number(a.x) || 0) - (Number(b.x) || 0))
                    readonly property int limit: Math.max(0, T.Config.workspaceIconLimit)
                    readonly property var shown: T.Config.workspaceIcons ? ordered.slice(0, limit) : []
                    readonly property int overflow: T.Config.workspaceIcons ? ordered.length - shown.length : 0
                    readonly property int iconSize: T.Config.barSmallIconSize
                    readonly property bool mono: T.Config.workspaceIconsMono

                    // Every workspace gets a map at the same size; the active one adds column
                    // bars and lit icons, the rest stay quiet.
                    readonly property bool mapped: workspaceFrame.minimapStyle && S.CompositorService.hasColumns
                    readonly property bool full: mapped && workspaceWrapper.active
                    readonly property var columns: mapped ? S.CompositorService.columnsForWorkspace(workspaceWrapper.wsName) : []
                    readonly property int cellIcon: T.Config.barIconSize - 2
                    readonly property int stackIcon: T.Config.barIconSize - 6
                    readonly property var focusedWindow: workspaceWrapper.windows.find(window => window.focused === true) || null

                    // One entry per app in a column, top to bottom: three terminals become one
                    // icon with a count.
                    function groupsOf(windows) {
                        const groups = [];
                        for (const window of windows) {
                            const app = String(window.app_id || "");
                            let group = groups.find(g => g.app === app);
                            if (!group) {
                                group = { app: app, window: window, count: 0 };
                                groups.push(group);
                            }
                            group.count += 1;
                            if (window.focused === true) group.window = window;
                        }
                        return groups;
                    }

                    function isAway(window) {
                        const home = T.Config.workspaceHomeFor(window.app_id);
                        return home.length > 0 && home !== String(window.workspace);
                    }

                    function badgeRoom(label) {
                        return 1 + Math.ceil(label.length * Ui.stackCountSize * 0.62);
                    }

                    // What a cell draws: one icon, with a count when an app repeats, or on the
                    // active map two stacked icons for a column of different apps. On a quiet map
                    // one icon stands for the column and the count is every window in it.
                    function contentOf(column) {
                        const groups = groupsOf(column.windows);
                        const stacked = full && groups.length > 1;
                        let label = "";
                        if (stacked) {
                            const rest = column.windows.length - groups[0].count - groups[1].count;
                            if (rest > 0) label = "+" + rest;
                        } else if (full) {
                            if (groups.length === 1 && groups[0].count > 1) label = String(groups[0].count);
                        } else if (column.windows.length > 1) {
                            label = String(column.windows.length);
                        }
                        const glyph = stacked ? stackIcon : cellIcon;
                        return {
                            groups: stacked ? groups.slice(0, 2) : groups.slice(0, 1),
                            stacked: stacked,
                            label: label,
                            glyph: glyph,
                            away: column.windows.some(window => isAway(window)),
                            width: glyph + (label.length > 0 ? badgeRoom(label) : 0)
                        };
                    }

                    readonly property var strip: {
                        const cols = ledgeItem.columns;
                        const contents = cols.map(c => ledgeItem.contentOf(c));
                        const gap = 3;
                        const pad = Ui.cellPad;
                        const minPad = Ui.cellMinPad;
                        const monitorWidth = S.CompositorService.monitorWidthForWorkspace(workspaceWrapper.wsName);
                        const proportional = monitorWidth > 0 && cols.some(c => !c.floating && c.width > 0);
                        const least = i => contents[i].width + minPad;
                        let widths = cols.map((c, i) => (c.floating || !proportional) ? contents[i].width + pad
                            : Math.max(least(i), Math.min(Ui.cellMaxWidth, Math.round(c.width / monitorWidth * Ui.fullColumnWidth))));
                        const max = Math.max(ledgeItem.cellIcon + minPad, T.Config.workspaceMinimapMaxWidth);
                        const total = list => list.reduce((a, b) => a + b, 0) + gap * Math.max(0, list.length - 1);
                        if (total(widths) > max) widths = cols.map((c, i) => least(i));
                        let start = 0;
                        let end = cols.length;
                        if (total(widths) > max) {
                            const more = 22;
                            const cell = ledgeItem.cellIcon + minPad;
                            const fit = Math.max(1, Math.floor((max - 2 * more + gap) / (cell + gap)));
                            const focus = Math.max(0, cols.findIndex(c => c.focused));
                            start = Math.max(0, Math.min(focus - Math.floor((fit - 1) / 2), cols.length - fit));
                            end = Math.min(cols.length, start + fit);
                        }
                        const cells = [];
                        let x = 0;
                        for (let i = start; i < end; i++) {
                            cells.push({ column: cols[i], content: contents[i], width: widths[i], x: x });
                            x += widths[i] + gap;
                        }
                        return { cells: cells, hiddenLeft: start, hiddenRight: cols.length - end, width: Math.max(0, x - gap) };
                    }

                    // Scrolling over the active map walks its columns. Rapid steps build on the
                    // last one asked for rather than waiting for the compositor to report it.
                    property int pendingColumn: -1
                    property double pendingAt: 0
                    function stepColumn(step) {
                        const cols = ledgeItem.columns.filter(c => !c.floating);
                        if (cols.length === 0) return;
                        const recent = Date.now() - ledgeItem.pendingAt < Ui.scrollSettleMs && ledgeItem.pendingColumn >= 0;
                        const base = recent ? ledgeItem.pendingColumn : Math.max(0, cols.findIndex(c => c.focused));
                        const next = Math.max(0, Math.min(cols.length - 1, base + step));
                        ledgeItem.pendingColumn = next;
                        ledgeItem.pendingAt = Date.now();
                        if (next === base && recent) return;
                        const windows = cols[next].windows;
                        const target = windows.find(window => window.focused === true) || windows[0];
                        if (target) S.CompositorService.focusWindow(target.id);
                    }

                    // Snapped to whole device pixels: at a fractional scale a 2px line straddles
                    // rows and blurs.
                    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
                    function px(value) {
                        return Math.max(1, Math.round(value * dpr)) / dpr;
                    }
                    function snap(value) {
                        return Math.round(value * dpr) / dpr;
                    }

                    MouseArea {
                        id: ledgeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: S.CompositorService.focusWorkspace(workspaceWrapper.wsId)
                        onWheel: wheel => {
                            if (!ledgeItem.full || ledgeItem.columns.length === 0) {
                                wheel.accepted = false;
                                return;
                            }
                            const step = workspaceFrame.wheelStep(wheel);
                            if (step !== 0) ledgeItem.stepColumn(step);
                        }
                    }

                    Row {
                        id: ledgeRow
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: ledgeItem.snap((parent.height - height) / 2)
                        spacing: Ui.spaceWorkspace

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: workspaceWrapper.wsName
                            font.pixelSize: T.Config.barIconSize
                            font.family: T.Config.fontFamily
                            font.weight: workspaceWrapper.active ? Font.Bold : Font.Normal
                            color: workspaceWrapper.urgent ? T.Config.red
                                : workspaceWrapper.active || ledgeMouse.containsMouse ? T.Config.active : T.Config.inactive
                        }

                        Row {
                            visible: ledgeItem.shown.length > 0 && !ledgeItem.mapped
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Ui.spaceXS

                            Repeater {
                                model: ledgeItem.shown

                                delegate: Item {
                                    id: ledgeIcon
                                    required property var modelData
                                    width: ledgeItem.iconSize
                                    height: ledgeItem.iconSize

                                    readonly property bool away: ledgeItem.isAway(modelData)
                                    readonly property bool inColour: away || (workspaceWrapper.active && modelData.focused === true)

                                    IconImage {
                                        anchors.fill: parent
                                        source: S.CompositorService.getDesktopIcon(S.CompositorService.getDesktopEntry(String(ledgeIcon.modelData.app_id || "")))
                                        opacity: ledgeIcon.inColour ? 1.0 : Ui.iconQuietAlpha
                                        layer.enabled: ledgeItem.mono
                                        layer.effect: MultiEffect {
                                            saturation: -1.0
                                        }
                                    }

                                    Rectangle {
                                        visible: ledgeIcon.away
                                        x: 0
                                        y: ledgeItem.snap(parent.height + Ui.spaceS)
                                        width: parent.width
                                        height: ledgeItem.px(2)
                                        color: T.Config.inactive
                                    }
                                }
                            }
                        }

                        Text {
                            visible: ledgeItem.overflow > 0 && !ledgeItem.mapped
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+" + ledgeItem.overflow
                            color: T.Config.inactive
                            font.pixelSize: T.Config.fontSizeSubtext
                            font.family: T.Config.fontFamily
                        }

                        Item {
                            id: stripSlot
                            visible: ledgeItem.mapped && ledgeItem.columns.length > 0
                            width: minimap.implicitWidth
                            height: 1
                        }

                        Text {
                            readonly property string title: ledgeItem.focusedWindow ? String(ledgeItem.focusedWindow.title || "") : ""
                            visible: ledgeItem.full && T.Config.workspaceShowTitle && title.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 1
                            text: title.length > 28 ? title.slice(0, 27) + "…" : title
                            color: Ui.alpha(T.Config.surfaceText, Ui.titleAlpha)
                            font.pixelSize: T.Config.fontSizeSubtext
                            font.family: T.Config.fontFamily
                        }
                    }

                    // The ledge style underlines the active workspace; the minimap's column bars
                    // and bright number already mark it.
                    Rectangle {
                        readonly property real inset: ledgeItem.px(4)
                        visible: workspaceWrapper.active && !workspaceFrame.minimapStyle
                        x: ledgeRow.x
                        height: ledgeItem.px(Ui.tick)
                        y: Math.floor((parent.height - inset - height) * ledgeItem.dpr) / ledgeItem.dpr
                        width: ledgeRow.width
                        color: T.Config.accent
                    }

                    Item {
                        id: minimap
                        visible: stripSlot.visible
                        x: ledgeRow.x + stripSlot.x
                        width: implicitWidth
                        height: parent.height
                        readonly property real lead: hiddenLeft.visible ? hiddenLeft.implicitWidth + Ui.spaceS : 0
                        implicitWidth: lead + ledgeItem.strip.width + (hiddenRight.visible ? hiddenRight.implicitWidth + Ui.spaceS : 0)
                        readonly property real centre: ledgeRow.y + ledgeRow.height / 2
                        readonly property real barHeight: ledgeItem.px(Ui.tick)
                        readonly property real barY: Math.floor((height - ledgeItem.px(Ui.spaceS) - barHeight) * ledgeItem.dpr) / ledgeItem.dpr

                        component More: Text {
                            y: minimap.centre - height / 2
                            color: T.Config.inactive
                            font.pixelSize: T.Config.fontSizeSubtext
                            font.family: T.Config.fontFamily
                        }

                        More {
                            id: hiddenLeft
                            visible: ledgeItem.strip.hiddenLeft > 0
                            x: 0
                            text: "+" + ledgeItem.strip.hiddenLeft
                        }

                        Repeater {
                            model: ledgeItem.strip.cells
                            delegate: Item {
                                id: cell
                                required property var modelData
                                readonly property var column: modelData.column
                                readonly property var content: modelData.content
                                readonly property var windows: column.windows
                                readonly property var target: windows.find(window => window.focused === true) || windows[0]
                                readonly property bool hovered: cellMouse.containsMouse
                                readonly property real iconAlpha: ledgeItem.full
                                    ? (column.focused || hovered || content.away ? 1.0 : Ui.cellDimAlpha)
                                    : (hovered || content.away ? 1.0 : Ui.iconQuietAlpha)
                                x: minimap.lead + modelData.x
                                width: modelData.width
                                height: minimap.height

                                component CellIcon: IconImage {
                                    required property var window
                                    property int size: ledgeItem.cellIcon
                                    implicitWidth: size
                                    implicitHeight: size
                                    source: S.CompositorService.getDesktopIcon(S.CompositorService.getDesktopEntry(String(window.app_id || "")))
                                    opacity: cell.iconAlpha
                                    layer.enabled: ledgeItem.mono
                                    layer.effect: MultiEffect {
                                        saturation: -1.0
                                    }
                                }

                                Row {
                                    id: glyphRow
                                    x: Math.round((cell.width - width) / 2)
                                    // Floored: an odd-sized icon centred on an even bar lands on a
                                    // half pixel, and rounding it sends every icon a pixel low.
                                    y: Math.floor(minimap.centre - height / 2)
                                    spacing: 1

                                    Item {
                                        id: glyph
                                        width: cell.content.glyph
                                        height: cell.content.stacked ? 2 * cell.content.glyph + 1 : cell.content.glyph

                                        Column {
                                            spacing: 1
                                            Repeater {
                                                model: cell.content.groups
                                                delegate: CellIcon {
                                                    required property var modelData
                                                    window: modelData.window
                                                    size: cell.content.glyph
                                                }
                                            }
                                        }

                                        // An app away from its home workspace.
                                        Rectangle {
                                            visible: cell.content.away
                                            width: ledgeItem.px(Ui.awayDot)
                                            height: width
                                            radius: width / 2
                                            x: parent.width - width / 2
                                            y: -height / 2
                                            color: T.Config.active
                                        }
                                    }

                                    Text {
                                        visible: cell.content.label.length > 0
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: -2
                                        text: cell.content.label
                                        color: cell.hovered || cell.column.focused ? T.Config.active : T.Config.inactive
                                        font.pixelSize: Ui.stackCountSize
                                        font.family: T.Config.fontFamily
                                    }
                                }

                                Rectangle {
                                    visible: ledgeItem.full && !cell.column.floating
                                    y: minimap.barY
                                    width: cell.width
                                    height: minimap.barHeight
                                    radius: height / 2
                                    color: cell.column.focused ? (ledgeItem.mono ? T.Config.active : T.Config.accent)
                                        : Ui.alpha(T.Config.surfaceText, cell.hovered ? Ui.columnBarHoverAlpha : Ui.columnBarAlpha)
                                }

                                MouseArea {
                                    id: cellMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: if (cell.target) S.CompositorService.focusWindow(cell.target.id)
                                    onContainsMouseChanged: {
                                        if (containsMouse) cellTip.show(cell);
                                        else cellTip.hide(cell);
                                    }
                                }
                            }
                        }

                        More {
                            id: hiddenRight
                            visible: ledgeItem.strip.hiddenRight > 0
                            x: minimap.lead + ledgeItem.strip.width + Ui.spaceS
                            text: "+" + ledgeItem.strip.hiddenRight
                        }
                    }
                }
            }
        }
    }
}
