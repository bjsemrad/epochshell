import QtQuick
import QtQuick.Layouts
import qs.theme as T

Canvas {
    id: spark

    property var values: []
    property int capacity: 60
    property color stroke: T.Config.accent

    Layout.fillWidth: true
    implicitHeight: Ui.rowHeight * 1.5

    onValuesChanged: requestPaint()
    onStrokeChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const list = spark.values;
        if (list.length < 2) return;
        const step = width / Math.max(1, spark.capacity - 1);
        const start = width - (list.length - 1) * step;
        const yOf = v => height - 1 - Math.max(0, Math.min(1, v)) * (height - 2);
        ctx.beginPath();
        ctx.moveTo(start, height);
        for (let i = 0; i < list.length; i++) ctx.lineTo(start + i * step, yOf(list[i]));
        ctx.lineTo(width, height);
        ctx.closePath();
        ctx.fillStyle = Qt.rgba(spark.stroke.r, spark.stroke.g, spark.stroke.b, 0.15);
        ctx.fill();
        ctx.beginPath();
        for (let i = 0; i < list.length; i++) {
            const x = start + i * step;
            if (i === 0) ctx.moveTo(x, yOf(list[i]));
            else ctx.lineTo(x, yOf(list[i]));
        }
        ctx.strokeStyle = spark.stroke;
        ctx.lineWidth = 1.5;
        ctx.stroke();
    }
}
