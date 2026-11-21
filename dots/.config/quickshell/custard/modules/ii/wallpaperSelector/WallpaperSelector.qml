import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool reallyOpen: false

    // The exit animation's onFinished unmaps the window, so it can't be cut off part way out.
    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            if (GlobalStates.wallpaperSelectorOpen)
                root.reallyOpen = true;
        }
    }

    Loader {
        id: wallpaperSelectorLoader
        active: root.reallyOpen

        sourceComponent: PanelWindow {
            id: panelWindow
            readonly property var monitor: WM.monitorFor(panelWindow.screen)
            property bool monitorIsFocused: WM.compositor === "hyprland"
                ? (Hyprland.focusedMonitor?.name == monitor?.name)
                : (WM.focusedMonitor?.name == monitor?.name)

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:wallpaperSelector"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            anchors.top: true
            margins {
                top: Config?.options.bar.vertical ? Appearance.sizes.hyprlandGapsOut : Appearance.sizes.barHeight + Appearance.sizes.hyprlandGapsOut
            }

            // Not `content`: Region captures its scaled rect at the 0.85 start of
            // the open animation and never updates, cutting clicks off its edges.
            mask: Region {
                item: maskItem
            }
            Item {
                id: maskItem
                anchors.fill: content
            }

            // The selector's card carries its own shadow, and the catch-all
            // surface blur frosted it. The region covers the card and not the
            // elevation margin the shadow lives in. It is withdrawn the moment
            // the selector closes: the card fades and shrinks via `content`'s
            // scale, which the region cannot follow.
            WindowBlurRegion {
                targetWindow: panelWindow
                regionItem: GlobalStates.wallpaperSelectorOpen ? content.blurTarget : null
                regionRadius: content.blurTarget.radius
            }

            implicitHeight: Appearance.sizes.wallpaperSelectorHeight
            implicitWidth: Appearance.sizes.wallpaperSelectorWidth

            Component.onCompleted: {
                GlobalFocusGrab.addDismissable(panelWindow);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    GlobalStates.wallpaperSelectorOpen = false;
                }
            }

            WallpaperSelectorContent {
                id: content
                width: parent.width
                height: parent.height
                x: 0
                y: 0

                // One scalar drives scale and opacity so both finish together.
                property real openProgress: 0
                opacity: openProgress
                scale: 0.85 + 0.15 * openProgress
                transformOrigin: Item.Top

                // Started animations, not a Behavior: a Behavior never emits finished.
                Component.onCompleted: enterAnim.start()

                Connections {
                    target: GlobalStates
                    function onWallpaperSelectorOpenChanged() {
                        if (GlobalStates.wallpaperSelectorOpen) {
                            exitAnim.stop();
                            enterAnim.start();
                        } else {
                            enterAnim.stop();
                            exitAnim.start();
                        }
                    }
                }

                NumberAnimation {
                    id: enterAnim
                    target: content
                    property: "openProgress"
                    to: 1
                    duration: Appearance.animation.elementMoveEnter.duration
                    easing.type: Appearance.animation.elementMoveEnter.type
                    easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                }

                NumberAnimation {
                    id: exitAnim
                    target: content
                    property: "openProgress"
                    to: 0
                    // Effects curve, not emphasizedAccel: on an opacity fade the
                    // accelerating curve holds the panel visible then blinks it out.
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    onFinished: root.reallyOpen = false
                }
            }
        }
    }

    function toggleWallpaperSelector() {
        if (Config.options.wallpaperSelector.useSystemFileDialog) {
            Wallpapers.openFallbackPicker(Appearance.m3colors.darkmode);
            return;
        }
        GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen
    }

    IpcHandler {
        target: "wallpaperSelector"

        function toggle(): void {
            root.toggleWallpaperSelector();
        }

        function random(): void {
            Wallpapers.randomFromCurrentFolder();
        }
    }

    CompositorGlobalShortcut {
        name: "wallpaperSelectorToggle"
        description: "Toggle wallpaper selector"
        onPressed: {
            root.toggleWallpaperSelector();
        }
    }

    CompositorGlobalShortcut {
        name: "wallpaperSelectorRandom"
        description: "Select random wallpaper in current folder"
        onPressed: {
            Wallpapers.randomFromCurrentFolder();
        }
    }
}