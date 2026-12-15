import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services as S

Scope {
    id: root
    readonly property int screensOnDelay: 500
    readonly property int releasePollMs: 50
    readonly property int releaseTimeoutMs: 3000
    readonly property int inhibitedRetryMs: 30000
    readonly property int logindRestartMs: 2000
    readonly property int screensAfterWakeMs: 2000

    readonly property string settingsPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/epochshell-idle.json"

    property bool configured: false
    property int lockAfter: 0
    property int screenOffAfter: 0
    property int suspendAfter: 0
    property int idleHintAfter: 0
    property bool lockBeforeSleep: false
    property string afterSleepCommand: ""

    property string sessionPath: ""

    function applySettings(text) {
        let data;
        try {
            data = JSON.parse(text);
        } catch (e) {
            console.log("idle: cannot parse " + root.settingsPath + ":", e);
            root.configured = false;
            return;
        }
        root.lockAfter = Math.max(0, Number(data.lockAfter) || 0);
        root.screenOffAfter = Math.max(0, Number(data.screenOffAfter) || 0);
        root.suspendAfter = Math.max(0, Number(data.suspendAfter) || 0);
        root.idleHintAfter = Math.max(0, Number(data.idleHintAfter) || 0);
        root.lockBeforeSleep = data.lockBeforeSleep === true;
        root.afterSleepCommand = String(data.afterSleepCommand || "");
        root.configured = true;
        console.log("idle: lock " + root.lockAfter + "s, screen off " + root.screenOffAfter + "s, suspend "
            + root.suspendAfter + "s, idle hint " + root.idleHintAfter + "s, lock before sleep " + root.lockBeforeSleep);
    }

    FileView {
        path: root.settingsPath
        watchChanges: true
        printErrors: false
        onFileChanged: this.reload()
        onLoaded: root.applySettings(this.text())
        onLoadFailed: root.configured = false
    }

    function screens(on, force) {
        // On Hyprland an "on" sent to a lit screen blanks it, so only the first "on" after our own
        // "off" goes out.
        if (on && !force && !root.screensOff && root.compositor === "hypr") return;
        console.log("idle: screens " + (on ? "on" : "off") + " (" + (root.compositor || "unknown") + ")");
        root.screensOff = !on;
        if (screensProcess.running) {
            screensProcess.pending = on ? 1 : 0;
            return;
        }
        screensProcess.command = ["sh", "-c", `
            backend="$1"; on="$2"
            niri_() {
                if [ "$on" = 1 ]; then niri msg action power-on-monitors; else niri msg action power-off-monitors; fi
            }
            hypr_() {
                if [ "$on" = 1 ]; then lua=enable; classic=on; else lua=disable; classic=off; fi
                # Nothing to light: every output already on.
                if [ "$on" = 1 ] && mons=$(hyprctl monitors -j 2>/dev/null) && [ -n "$mons" ] \
                    && ! printf '%s' "$mons" | grep -q '"dpmsStatus": *false'; then return 0; fi
                out=$(hyprctl dispatch "hl.dsp.dpms({ action = \"$lua\" })" 2>/dev/null)
                [ "$out" = ok ] || [ "$(hyprctl dispatch dpms "$classic" 2>/dev/null)" = ok ]
            }
            sway_() {
                if [ "$on" = 1 ]; then swaymsg 'output * power on'; else swaymsg 'output * power off'; fi
            }
            umbriel_() {
                if [ "$on" = 1 ]; then umbriel msg dpms-on; else umbriel msg dpms-off; fi
            }
            case "$backend" in
              niri) niri_ ;;
              hypr) hypr_ ;;
              sway) sway_ ;;
              umbriel) umbriel_ ;;
              *) niri_ 2>/dev/null || umbriel_ 2>/dev/null || hypr_ || sway_ ;;
            esac`, "screens", root.compositor, on ? "1" : "0"];
        screensProcess.running = true;
    }

    readonly property string compositor: S.CompositorService.backend

    Process {
        id: screensProcess
        property int pending: -1
        stderr: StdioCollector {
            onStreamFinished: if (this.text.trim().length > 0) console.log("idle: screens:", this.text.trim())
        }
        onExited: {
            const next = screensProcess.pending;
            screensProcess.pending = -1;
            if (next >= 0) root.screens(next === 1);
        }
    }

    property bool screensOff: false

    // Only if we turned them off: on Hyprland 0.56 an "on" to a lit screen during unlock left it
    // dark.
    Connections {
        target: S.Lock
        function onLockedChanged() {
            if (S.Lock.locked) screensAfterUnlock.stop();
            else if (root.screensOff) screensAfterUnlock.restart();
        }
    }

    Timer {
        id: screensAfterUnlock
        interval: root.screensOnDelay
        onTriggered: if (root.screensOff && !S.Lock.locked) root.screens(true)
    }

    // setpriv --pdeathsig TERM: helpers die with the shell instead of being orphaned (an orphaned
    // sleep inhibitor blocked suspend).
    function orphanSafe(command) {
        return ["setpriv", "--pdeathsig", "TERM", "--"].concat(command);
    }

    // Stop the fingerprint verify before asking to suspend: fprintd suspends the reader on
    // PrepareForSleep, and a verify across that wedges it.
    function suspend() {
        S.Lock.pauseFingerprint();
        suspendWhenReleased.restart();
    }

    Timer {
        id: suspendWhenReleased
        interval: root.releasePollMs
        repeat: true
        property int waited: 0
        onRunningChanged: if (running) waited = 0
        onTriggered: {
            waited += interval;
            const released = !S.Lock.fingerprintActive
                && Date.now() - S.Lock.fingerprintStoppedAt >= root.fingerprintSettleMs;
            if (released || waited >= root.releaseTimeoutMs) {
                suspendWhenReleased.stop();
                suspendProcess.running = true;
            }
        }
    }

    Process {
        id: suspendProcess
        command: ["systemctl", "suspend"]
    }

    // Queued, not a single slot: stages with the same timeout (lock and idle hint at 1800s) fire
    // together, and a second caller used to replace the first while the check was running.
    function unlessInhibited(then) {
        inhibitCheck.waiting.push(then);
        inhibitCheck.running = true;
    }

    Process {
        id: inhibitCheck
        property var waiting: []
        command: ["busctl", "--system", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "BlockInhibited"]
        stdout: StdioCollector {
            onStreamFinished: {
                const blocked = this.text.split(/[":\s]+/).indexOf("idle") >= 0;
                const waiting = inhibitCheck.waiting;
                inhibitCheck.waiting = [];
                for (const then of waiting) then(blocked);
            }
        }
        // A caller that arrived after the answer was read waits for a fresh one.
        onExited: if (inhibitCheck.waiting.length > 0) inhibitCheck.running = true
    }

    // Not an inline component: those cannot see this file's ids.
    function fire(stage) {
        root.unlessInhibited(function (blocked) {
            if (!stage.isIdle) return;
            if (blocked && !stage.held) console.log("idle: held back by a logind idle inhibitor (" + stage.timeout + "s stage)");
            stage.held = blocked;
            if (!blocked) root.stageIdle(stage);
        });
    }

    function changed(stage) {
        if (stage.isIdle) {
            root.fire(stage);
            return;
        }
        const wasHeld = stage.held;
        stage.held = false;
        if (!wasHeld) root.stageActive(stage);
    }

    function stageIdle(stage) {
        if (stage === lockStage) {
            S.Lock.lock();
        } else if (stage === screenStage) {
            root.screens(false);
        } else if (stage === suspendStage) {
            S.Lock.pauseFingerprint();
            S.Lock.lock();
            root.screens(false);
            root.suspend();
        } else if (stage === hintStage) {
            root.idleHint(true);
        }
    }

    function stageActive(stage) {
        if (stage === screenStage || stage === suspendStage) root.screens(true);
        else if (stage === hintStage) root.idleHint(false);
    }

    // logind's IdleHint, for whatever decides on sleep outside the shell (autosuspend's
    // LogindSessionsIdle, logind's IdleAction). Gated like the other stages, so Stay Awake and other
    // idle inhibitors keep it at "no".
    property bool idleHintSet: false

    function idleHint(idle) {
        if (idle === root.idleHintSet) return;
        root.sendIdleHint(idle);
    }

    function sendIdleHint(idle) {
        console.log("idle: logind idle hint " + (idle ? "yes" : "no"));
        root.idleHintSet = idle;
        if (idleHintProcess.running) {
            idleHintProcess.pending = idle ? 1 : 0;
            return;
        }
        // "auto" is the caller's session, or the user's display session for a shell run as a user
        // service.
        idleHintProcess.command = ["busctl", "--system", "call", "org.freedesktop.login1",
            root.sessionPath || "/org/freedesktop/login1/session/auto",
            "org.freedesktop.login1.Session", "SetIdleHint", "b", idle ? "true" : "false"];
        idleHintProcess.running = true;
    }

    // A hint left at "yes" (stage turned off, file removed) would read as idle forever.
    onIdleHintAfterChanged: if (root.idleHintAfter === 0) root.idleHint(false)
    onConfiguredChanged: if (!root.configured) root.idleHint(false)

    Process {
        id: idleHintProcess
        property int pending: -1
        stderr: StdioCollector {
            onStreamFinished: if (this.text.trim().length > 0) console.log("idle: idle hint:", this.text.trim())
        }
        onExited: {
            const next = idleHintProcess.pending;
            idleHintProcess.pending = -1;
            if (next >= 0) root.sendIdleHint(next === 1);
        }
    }

    IdleMonitor {
        id: lockStage
        property bool held: false
        respectInhibitors: true
        enabled: root.configured && root.lockAfter > 0
        timeout: Math.max(1, root.lockAfter)
        onIsIdleChanged: root.changed(lockStage)
    }

    IdleMonitor {
        id: screenStage
        property bool held: false
        respectInhibitors: true
        enabled: root.configured && root.screenOffAfter > 0
        timeout: Math.max(1, root.screenOffAfter)
        onIsIdleChanged: root.changed(screenStage)
    }

    IdleMonitor {
        id: suspendStage
        property bool held: false
        respectInhibitors: true
        enabled: root.configured && root.suspendAfter > 0
        timeout: Math.max(1, root.suspendAfter)
        onIsIdleChanged: root.changed(suspendStage)
    }

    IdleMonitor {
        id: hintStage
        property bool held: false
        respectInhibitors: true
        enabled: root.configured && root.idleHintAfter > 0
        timeout: Math.max(1, root.idleHintAfter)
        onIsIdleChanged: root.changed(hintStage)
    }

    Timer {
        interval: root.inhibitedRetryMs
        repeat: true
        running: lockStage.held || screenStage.held || suspendStage.held || hintStage.held
        onTriggered: {
            for (const stage of [lockStage, screenStage, suspendStage, hintStage]) {
                if (stage.held && stage.isIdle) root.fire(stage);
            }
        }
    }

    Process {
        id: sessionLookup
        running: root.configured
        command: ["busctl", "--system", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1/user/self",
            "org.freedesktop.login1.User", "Display"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = this.text.match(/"(\/org\/freedesktop\/login1\/session\/[^"]+)"/);
                root.sessionPath = match ? match[1] : "";
                // A shell that stopped while idle may have left the hint at "yes".
                if (root.idleHintAfter > 0 && !hintStage.isIdle) root.sendIdleHint(false);
            }
        }
    }

    // One line per signal, e.g. `/org/freedesktop/login1/session/_326:
    // org.freedesktop.login1.Session.Lock ()`. Unlock is ignored on purpose.
    Process {
        id: logind
        running: root.configured
        command: root.orphanSafe(["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"])
        stdout: SplitParser {
            onRead: function (line) {
                if (line.indexOf("org.freedesktop.login1.Session.Lock ") >= 0) {
                    const path = line.split(":")[0].trim();
                    if (root.sessionPath === "" || path === root.sessionPath) S.Lock.lock();
                } else if (line.indexOf("org.freedesktop.login1.Manager.PrepareForSleep") >= 0) {
                    if (line.indexOf("true") >= 0) root.goingToSleep();
                    else root.wokeUp();
                }
            }
        }
        onExited: if (root.configured) logindRestart.start()
    }

    Timer {
        id: logindRestart
        interval: root.logindRestartMs
        onTriggered: logind.running = root.configured
    }

    // A delay inhibitor is held throughout so logind waits (InhibitDelayMaxSec) while we lock and
    // release the reader before sleep.

    property bool delayReleased: false

    Process {
        id: sleepDelay
        running: root.configured && root.lockBeforeSleep && !root.delayReleased
        command: root.orphanSafe(["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=epochshell",
            "--why=Lock the screen before sleeping", "sleep", "infinity"])
    }

    function goingToSleep() {
        S.Lock.pauseFingerprint();
        if (!root.lockBeforeSleep) return;
        S.Lock.lock();
        sleepRelease.restart();
    }

    readonly property int fingerprintSettleMs: 1000

    function readyToSleep() {
        return S.Lock.secure && !S.Lock.fingerprintActive
            && Date.now() - S.Lock.fingerprintStoppedAt >= root.fingerprintSettleMs;
    }

    function wokeUp() {
        S.Lock.resumeFingerprint();
        sleepRelease.stop();
        root.delayReleased = false;
        root.screens(true);
        // Again shortly after: PrepareForSleep(false) can arrive before the compositor has its
        // outputs back, and an "on" then is lost.
        screensAfterWake.restart();
        if (root.afterSleepCommand.length > 0) {
            afterSleep.command = ["sh", "-c", root.afterSleepCommand];
            afterSleep.running = true;
        }
    }

    Timer {
        id: sleepRelease
        interval: root.releasePollMs
        repeat: true
        property int waited: 0
        onRunningChanged: if (running) waited = 0
        onTriggered: {
            waited += interval;
            if (root.readyToSleep() || waited >= root.releaseTimeoutMs) {
                sleepRelease.stop();
                root.delayReleased = true;
            }
        }
    }

    Timer {
        id: screensAfterWake
        interval: root.screensAfterWakeMs
        onTriggered: root.screens(true, true)
    }

    Process {
        id: afterSleep
    }
}
