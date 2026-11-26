import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root
    property string protectionMessage: ""
    property var focusedScreen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)

    property string currentIndicator: "volume"
    onCurrentIndicatorChanged: GlobalStates.osdIndicatorType = currentIndicator
    property var indicators: [
        {
            id: "volume",
            sourceUrl: "indicators/VolumeIndicator.qml"
        },
        {
            id: "brightness",
            sourceUrl: "indicators/BrightnessIndicator.qml"
        },
        {
            id: "gamma",
            sourceUrl: "indicators/GammaIndicator.qml"
        },
        {
            id: "keyboardLayout",
            sourceUrl: "indicators/KeyboardLayoutIndicator.qml"
        },
        {
            id: "audioOutput",
            sourceUrl: "indicators/AudioOutputIndicator.qml"
        },
        {
            id: "audioInput",
            sourceUrl: "indicators/AudioInputIndicator.qml"
        },
        {
            id: "capsLock",
            sourceUrl: "indicators/CapsLockIndicator.qml"
        },
        {
            id: "numLock",
            sourceUrl: "indicators/NumLockIndicator.qml"
        },
    ]

    function triggerOsd() {
        GlobalStates.osdVolumeOpen = true;
        osdTimeout.restart();
    }

    // The first device and layout seen are the shell's starting state, not a switch.
    property bool sinkKnown: false
    property bool sourceKnown: false
    property bool layoutKnown: false
    Component.onCompleted: {
        sinkKnown = !!Audio.sink;
        sourceKnown = !!Audio.source;
        layoutKnown = HyprlandXkb.currentLayoutName !== "";
    }

    Timer {
        id: osdTimeout
        interval: Config.options.osd.timeout
        repeat: false
        running: false
        onTriggered: {
            GlobalStates.osdVolumeOpen = false;
            root.protectionMessage = "";
        }
    }

    Connections {
        target: Brightness
        function onBrightnessChanged() {
            root.protectionMessage = "";
            root.currentIndicator = "brightness";
            root.triggerOsd();
        }
    }

    Connections {
        target: Hyprsunset
        function onGammaChangeAttempt() {
            root.protectionMessage = "";
            root.currentIndicator = "gamma";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to volume changes
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() {
            if (!Audio.ready)
                return;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
        function onMutedChanged() {
            if (!Audio.ready)
                return;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to protection triggers
        target: Audio
        function onSinkProtectionTriggered(reason) {
            root.protectionMessage = reason;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
        function onSinkChanged() {
            if (!Audio.sink) return;
            if (!root.sinkKnown) {
                root.sinkKnown = true;
                return;
            }
            root.protectionMessage = "";
            root.currentIndicator = "audioOutput";
            root.triggerOsd();
        }
        function onSourceChanged() {
            if (!Audio.source) return;
            if (!root.sourceKnown) {
                root.sourceKnown = true;
                return;
            }
            root.protectionMessage = "";
            root.currentIndicator = "audioInput";
            root.triggerOsd();
        }
    }

    Connections {
        // The first read is the startup state, not a toggle.
        target: KeyboardLocks
        function onCapsLockOnChanged() {
            if (!KeyboardLocks.ready) return;
            root.protectionMessage = "";
            root.currentIndicator = "capsLock";
            root.triggerOsd();
        }
        function onNumLockOnChanged() {
            if (!KeyboardLocks.ready) return;
            root.protectionMessage = "";
            root.currentIndicator = "numLock";
            root.triggerOsd();
        }
    }

    Connections {
        target: HyprlandXkb
        function onCurrentLayoutNameChanged() {
            if (!root.layoutKnown) {
                root.layoutKnown = true;
                return;
            }
            // With one layout there is no switch to announce.
            if (HyprlandXkb.layoutCodes.length <= 1) return;
            root.protectionMessage = "";
            root.currentIndicator = "keyboardLayout";
            root.triggerOsd();
        }
    }

    Loader {
        id: osdLoader
        active: GlobalStates.osdVolumeOpen

        sourceComponent: PanelWindow {
            id: osdRoot
            color: "transparent"

            Connections {
                target: root
                function onFocusedScreenChanged() {
                    osdRoot.screen = root.focusedScreen;
                }
            }

            WlrLayershell.namespace: "quickshell:onScreenDisplay"
            WlrLayershell.layer: WlrLayer.Overlay
            anchors {
                top: !Config.options.bar.bottom
                bottom: Config.options.bar.bottom
            }
            mask: Region {
                item: osdValuesWrapper
            }

            // Blur only the indicator's pill. Every indicator keeps an
            // elevation margin inside this surface for its drop shadow, which
            // the whole-surface blur frosted into a muddy fringe. Pairs with
            // rules.lua turning the layerrule blur off for this namespace. The
            // protection message is left out: its m3error fill is opaque, so a
            // backdrop blur behind it can never show.
            WindowBlurRegion {
                targetWindow: osdRoot
                regionItem: osdIndicatorLoader.item?.backgroundItem ?? null
                regionRadius: osdIndicatorLoader.item?.backgroundItem?.radius ?? 0
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            margins {
                top: Appearance.sizes.barHeight
                bottom: Appearance.sizes.barHeight
            }

            implicitWidth: columnLayout.implicitWidth
            implicitHeight: columnLayout.implicitHeight
            visible: osdLoader.active && !GlobalStates.dynamicIslandEnabled

            ColumnLayout {
                id: columnLayout
                anchors.horizontalCenter: parent.horizontalCenter

                Item {
                    id: osdValuesWrapper
                    // Extra space for shadow
                    implicitHeight: contentColumnLayout.implicitHeight
                    implicitWidth: contentColumnLayout.implicitWidth
                    clip: true

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: GlobalStates.osdVolumeOpen = false
                    }

                    Column {
                        id: contentColumnLayout
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                        }
                        spacing: 0

                        Loader {
                            id: osdIndicatorLoader
                            source: root.indicators.find(i => i.id === root.currentIndicator)?.sourceUrl

                            // A url cannot be interpolated, so this Behavior
                            // defers the write rather than animating it: the
                            // bare PropertyAction applies it between the two
                            // fades, so a swap under an OSD that is already up
                            // fades the old indicator out before the new one
                            // fades in. The initial source is applied at once
                            // (a Behavior does not fire before its component is
                            // finalized), so opening the OSD is not delayed.
                            Behavior on source {
                                SequentialAnimation {
                                    NumberAnimation {
                                        target: osdIndicatorLoader
                                        property: "opacity"
                                        to: 0
                                        duration: Appearance.animation.elementMoveExit.duration
                                        easing.type: Appearance.animation.elementMoveExit.type
                                        easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
                                    }
                                    PropertyAction {}
                                    NumberAnimation {
                                        target: osdIndicatorLoader
                                        property: "opacity"
                                        to: 1
                                        duration: Appearance.animation.elementMoveEnter.duration
                                        easing.type: Appearance.animation.elementMoveEnter.type
                                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                                    }
                                }
                            }
                        }

                        Item {
                            id: protectionMessageWrapper
                            anchors.horizontalCenter: parent.horizontalCenter
                            implicitHeight: protectionMessageBackground.implicitHeight
                            implicitWidth: protectionMessageBackground.implicitWidth
                            opacity: root.protectionMessage !== "" ? 1 : 0

                            StyledRectangularShadow {
                                target: protectionMessageBackground
                            }
                            Rectangle {
                                id: protectionMessageBackground
                                anchors.centerIn: parent
                                color: Appearance.m3colors.m3error
                                property real padding: 10
                                implicitHeight: protectionMessageRowLayout.implicitHeight + padding * 2
                                implicitWidth: protectionMessageRowLayout.implicitWidth + padding * 2
                                radius: Appearance.rounding.normal

                                RowLayout {
                                    id: protectionMessageRowLayout
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        id: protectionMessageIcon
                                        text: "dangerous"
                                        iconSize: Appearance.font.pixelSize.hugeass
                                        color: Appearance.m3colors.m3onError
                                    }
                                    StyledText {
                                        id: protectionMessageTextWidget
                                        horizontalAlignment: Text.AlignHCenter
                                        color: Appearance.m3colors.m3onError
                                        wrapMode: Text.Wrap
                                        text: root.protectionMessage
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "osdVolume"

        function trigger() {
            root.triggerOsd();
        }

        function hide() {
            GlobalStates.osdVolumeOpen = false;
        }

        function toggle() {
            GlobalStates.osdVolumeOpen = !GlobalStates.osdVolumeOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "osdVolumeTrigger"
        description: "Triggers volume OSD on press"

        onPressed: {
            root.triggerOsd();
        }
    }
    CompositorGlobalShortcut {
        name: "osdVolumeHide"
        description: "Hides volume OSD on press"

        onPressed: {
            GlobalStates.osdVolumeOpen = false;
        }
    }
}
