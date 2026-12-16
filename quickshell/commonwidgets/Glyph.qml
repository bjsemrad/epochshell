import QtQuick

// Text whose ink, not its line box, is centred: icon fonts draw most glyphs low in the line
// (and some off to one side), so a glyph centred by its box sits a pixel or two off its
// neighbours. The shift is measured from the glyph's tight bounds and snapped to whole device
// pixels, so it moves the drawing without blurring it or changing the item's size.
Text {
    id: glyph

    // Centre the ink across as well as up and down; off for text laid out by its advance width.
    property bool centreInkX: true
    // Added after centring, for optical alignment: text that fills its full height reads high
    // beside icons even when its ink is exactly centred.
    property real nudgeY: 0

    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    function _snap(value) {
        return Math.round(value * _dpr) / _dpr;
    }

    TextMetrics {
        id: ink
        font: glyph.font
        text: glyph.text
    }

    // tightBoundingRect is relative to the start of the baseline, y growing downward.
    readonly property real inkShiftY: text.length === 0 || ink.tightBoundingRect.height <= 0 ? 0
        : _snap(height / 2 - (baselineOffset + ink.tightBoundingRect.y + ink.tightBoundingRect.height / 2))
    readonly property real inkShiftX: !centreInkX || text.length === 0 || ink.tightBoundingRect.width <= 0 ? 0
        : _snap(implicitWidth / 2 - (ink.tightBoundingRect.x + ink.tightBoundingRect.width / 2))

    transform: Translate {
        x: glyph.inkShiftX
        y: glyph.inkShiftY + glyph.nudgeY
    }
}
