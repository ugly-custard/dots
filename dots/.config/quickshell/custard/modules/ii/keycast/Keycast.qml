import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: !GlobalStates.oskOpen && (chord.length > 0 || history.length > 0)
    color: "transparent"
    WlrLayershell.namespace: "quickshell:keycast"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors.bottom: true
    margins.bottom: Appearance.sizes.barHeight + 12
    mask: Region {}
    implicitWidth: tray.implicitWidth
    implicitHeight: tray.implicitHeight

    property string chord: ""
    property var history: []
    property int repeats: 1
    // Each pair is the left and right evdev code for the same modifier.
    readonly property var modifiers: [[29, 97, "Ctrl"], [56, 100, "Alt"], [42, 54, "Shift"], [125, 126, "Super"]]
    readonly property var specialNames: ({
        1: "Esc", 12: "-", 13: "=", 14: "⌫", 15: "Tab", 26: "[", 27: "]",
        28: "Enter", 39: ";", 40: "'", 41: "`", 43: "\\", 51: ",", 52: ".", 53: "/",
        57: "Space", 58: "Caps", 87: "F11", 88: "F12", 96: "Enter",
        102: "Home", 103: "↑", 104: "PgUp", 105: "←", 106: "→", 107: "End",
        108: "↓", 109: "PgDn", 110: "Ins", 111: "Del"
    })
    readonly property var rows: [[2, "1234567890"], [16, "QWERTYUIOP"], [30, "ASDFGHJKL"], [44, "ZXCVBNM"]]

    function nameFor(code) {
        if (code >= 59 && code <= 68) return "F" + (code - 58);
        for (const [start, letters] of root.rows) {
            const i = code - start;
            if (i >= 0 && i < letters.length) return letters[i];
        }
        return root.specialNames[code] ?? "";
    }

    function showKey(code, pressed) {
        if (GlobalStates.oskOpen) return;
        const key = root.nameFor(code);
        const parts = [];
        let isModifier = false;
        let otherModifier = false;
        for (const [left, right, label] of root.modifiers) {
            if (left === code || right === code) isModifier = true;
            if (pressed[left] || pressed[right]) {
                parts.push(label);
                if (label !== "Shift") otherModifier = true;
            }
        }
        if (key) parts.push(key);
        else if (!isModifier) return;

        if (!otherModifier && key) {
            // Plain typing (Shift+letter is just a capital): keep last five.
            if (key === "⌫") root.history = root.history.slice(0, -1);
            else root.history = root.history.concat(key).slice(-5);
            root.chord = "";
            root.repeats = 1;
        } else {
            const next = parts.join("+");
            root.repeats = next === root.chord && !isModifier ? root.repeats + 1 : 1;
            root.chord = next;
        }
        fade.stop();
        tray.opacity = 1;
        timeout.restart();
    }

    Connections {
        target: KeyMonitor
        function onKeyDown(code) { root.showKey(code, KeyMonitor.pressed); }
    }

    Timer {
        id: timeout
        interval: 1400
        onTriggered: fade.start()
    }

    NumberAnimation {
        id: fade
        target: tray
        property: "opacity"
        to: 0
        duration: Appearance.animation.elementMoveFast.duration
        onFinished: { root.chord = ""; root.history = []; root.repeats = 1; }
    }

    Rectangle {
        id: tray
        anchors.fill: parent
        implicitWidth: keys.implicitWidth + 24
        implicitHeight: keys.implicitHeight + 20
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3surfaceContainerLow
        border.color: Appearance.m3colors.m3outlineVariant

        Row {
            id: keys
            anchors.centerIn: parent
            spacing: 7

            Repeater {
                id: keycaps
                model: root.chord ? root.chord.split("+") : root.history
                delegate: KeyboardKey {
                    required property string modelData
                    required property int index
                    readonly property bool primary: index === keycaps.count - 1
                    key: modelData
                    pixelSize: root.chord ? Appearance.font.pixelSize.huge : Appearance.font.pixelSize.larger
                    horizontalPadding: 14
                    verticalPadding: 7
                    borderRadius: Appearance.rounding.small
                    borderColor: Appearance.m3colors.m3outline
                    keyColor: primary ? Appearance.m3colors.m3primary : Appearance.m3colors.m3surfaceContainerHigh
                    textColor: primary ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.chord && root.repeats > 1
                text: "×" + root.repeats
                font.pixelSize: Appearance.font.pixelSize.larger
                color: Appearance.m3colors.m3onSurface
            }
        }
    }
}
