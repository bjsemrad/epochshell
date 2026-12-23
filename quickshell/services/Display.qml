pragma Singleton

import QtQuick
import Quickshell
import qs.services as S

Singleton {
    id: root

    readonly property var monitors: S.CompositorService.monitors

    readonly property var scales: [
        { value: 1, label: "1" },
        { value: 150 / 120, label: "1.25" },
        { value: 160 / 120, label: "1.33" },
        { value: 180 / 120, label: "1.5" },
        { value: 192 / 120, label: "1.6" },
        { value: 200 / 120, label: "1.67" },
        { value: 2, label: "2" }
    ]

    readonly property var rotations: [
        { value: "normal", label: "normal" },
        { value: "90", label: "90°" },
        { value: "180", label: "180°" },
        { value: "270", label: "270°" }
    ]

    property var pendingScale: ({})
    property var pendingTransform: ({})

    Connections {
        target: S.CompositorService
        function onStateUpdated() {
            const scales = Object.assign({}, root.pendingScale);
            const transforms = Object.assign({}, root.pendingTransform);
            for (const monitor of S.CompositorService.monitors) {
                if (scales[monitor.name] !== undefined && Math.abs(scales[monitor.name] - monitor.scale) < 0.01)
                    delete scales[monitor.name];
                if (transforms[monitor.name] !== undefined && transforms[monitor.name] === monitor.transform)
                    delete transforms[monitor.name];
            }
            root.pendingScale = scales;
            root.pendingTransform = transforms;
        }
    }

    function scaleOf(monitor) {
        const asked = root.pendingScale[monitor.name];
        return asked !== undefined ? asked : Number(monitor.scale) || 1;
    }

    function transformOf(monitor) {
        const asked = root.pendingTransform[monitor.name];
        return asked !== undefined ? asked : String(monitor.transform || "normal");
    }

    function rotated(transform) {
        return /(^|-)(90|270)$/.test(transform);
    }

    function pixelSize(monitor) {
        let w = monitor.pixel_width > 0 ? monitor.pixel_width : Math.round(monitor.width * monitor.scale);
        let h = monitor.pixel_height > 0 ? monitor.pixel_height : Math.round(monitor.height * monitor.scale);
        if (root.rotated(String(monitor.transform || "normal")) !== root.rotated(root.transformOf(monitor)))
            [w, h] = [h, w];
        return { width: w, height: h };
    }

    function fits(monitor, scale) {
        if (!S.CompositorService.isHyprland) return true;
        const size = root.pixelSize(monitor);
        if (size.width <= 0 || size.height <= 0) return true;
        const whole = v => Math.abs(v - Math.round(v)) < 0.01;
        return whole(size.width / scale) && whole(size.height / scale);
    }

    function scaleOptions(monitor) {
        const current = root.scaleOf(monitor);
        return root.scales
            .filter(s => root.fits(monitor, s.value) || Math.abs(s.value - current) < 0.01)
            .map(s => ({ value: String(s.value), label: s.label }));
    }

    function currentScale(monitor) {
        const current = root.scaleOf(monitor);
        const match = root.scales.find(s => Math.abs(s.value - current) < 0.01);
        return match ? String(match.value) : "";
    }

    function scaleLabel(monitor) {
        const current = root.scaleOf(monitor);
        const match = root.scales.find(s => Math.abs(s.value - current) < 0.01);
        return match ? match.label : String(Math.round(current * 100) / 100);
    }

    function logicalRect(monitor) {
        const size = root.pixelSize(monitor);
        const scale = root.scaleOf(monitor);
        return {
            x: Number(monitor.x) || 0,
            y: Number(monitor.y) || 0,
            width: Math.max(1, Math.round(size.width / scale)),
            height: Math.max(1, Math.round(size.height / scale))
        };
    }

    function focusedName() {
        const focused = root.monitors.find(m => m.focused === true) || root.monitors[0];
        return focused ? String(focused.name) : "";
    }

    function workspaceSize(monitor) {
        const size = root.pixelSize(monitor);
        const scale = root.scaleOf(monitor);
        if (!(size.width > 0 && size.height > 0)) return "";
        return Math.round(size.width / scale) + " × " + Math.round(size.height / scale);
    }

    function setScale(monitor, scale) {
        const next = Object.assign({}, root.pendingScale);
        next[monitor.name] = scale;
        root.pendingScale = next;
        S.CompositorService.call("compositor.setScale", { output: String(monitor.name), scale: scale });
    }

    function setTransform(monitor, transform) {
        const next = Object.assign({}, root.pendingTransform);
        next[monitor.name] = transform;
        root.pendingTransform = next;
        S.CompositorService.call("compositor.setTransform", { output: String(monitor.name), transform: transform });
    }
}
