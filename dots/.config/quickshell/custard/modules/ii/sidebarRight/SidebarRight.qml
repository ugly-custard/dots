import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical
    readonly property real barCenterOnlyOffset: (Config.options.bar.centerOnlyReserveFrame && root.centerOnly)
        ? Config.options.bar.frameThickness
        : Appearance.sizes.barHeight

    // One surface PER SCREEN, and the open picks which one shows. A persistent
    // PanelWindow with no `screen:` lands on whichever monitor had focus when
    // it was created - at boot, forever - so the family is one window per
    // output, and `targetScreen` (the focused monitor, read once at the open
    // edge and held for the open) decides which of them opens. Latched, not
    // live: focus moving mid-open must not teleport the panel.
    property string targetScreen: ""
    property PanelWindow activeWindow: null

    // Called at EVERY open edge. Asking "already open?" first would always
    // answer yes once the flag has flipped, and every open after the first
    // would reuse the first screen's window.
    function windowForFocusedMonitor() {
        root.targetScreen = WM.focusedMonitor?.name ?? "";
        const windows = sidebarWindows.instances;
        return windows.find(w => w.modelData.name === root.targetScreen) ?? windows[0] ?? null;
    }

    // Without a target before the first open, `keepRightSidebarLoaded` would
    // preload nothing and the first open would pay the content build.
    Component.onCompleted: {
        root.activeWindow = root.windowForFocusedMonitor();
    }

    // One dispatcher for the whole family, so the latch is written before the
    // one target is opened; per-window handlers would race it.
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen) {
                root.activeWindow = root.windowForFocusedMonitor();
                root.activeWindow?.open();
            } else {
                root.activeWindow?.close();
            }
        }
    }

    Connections {
        target: GlobalFocusGrab
        function onDismissed() {
            GlobalStates.sidebarRightOpen = false;
        }
    }

    Variants {
        id: sidebarWindows
        model: Quickshell.screens

        PanelWindow {
            id: panelWindow
            required property ShellScreen modelData
            screen: modelData
            readonly property bool isTarget: root.activeWindow === panelWindow

            // Written only by open()/close(), which only the scope's
            // dispatcher calls, so exactly one window ever slides.
            property bool panelOpen: false

            // No `visible:` binding: the surface stays mapped for the life of
            // the shell and only the panel slides (see EdgeSlide.qml).
            readonly property EdgeSlide slide: EdgeSlide {
                open: panelWindow.panelOpen
                travel: entranceWrapper.width
                direction: 1
            }

            // A mapped surface with no mask takes every click on its
            // rectangle. Gated on the target too, or every screen's sibling
            // would take input on the same open.
            mask: Region {
                item: (GlobalStates.sidebarRightOpen && panelWindow.isTarget) ? entranceWrapper : null
            }

            function hide() {
                GlobalStates.sidebarRightOpen = false;
            }

            function open() {
                panelWindow.panelOpen = true;
                focusGrabAfterCommit.framesLeft = 2;
            }

            function close() {
                panelWindow.panelOpen = false;
                focusGrabAfterCommit.framesLeft = 0;
                GlobalFocusGrab.removeDismissable(panelWindow);
            }

            // The grab waits for two rendered frames with the panel open. On
            // a surface that is never remapped the new `keyboardFocus` reaches
            // the compositor with the next commit; a grab that arrives before
            // it is on a surface Hyprland still sees as keyboard-interactivity
            // None, so Hyprland clears it at once and `onDismissed` closes the
            // panel that just opened. A 1ms Timer lost that race on the left
            // sidebar and won it on the right, so the wait is counted in
            // frames, which is what the commit rides on.
            FrameAnimation {
                id: focusGrabAfterCommit
                property int framesLeft: 0
                running: framesLeft > 0
                onTriggered: {
                    if (--framesLeft > 0)
                        return;
                    if (panelWindow.panelOpen)
                        GlobalFocusGrab.addDismissable(panelWindow);
                }
            }

            exclusiveZone: 0
            implicitWidth: root.sidebarWidth
            WlrLayershell.namespace: "quickshell:sidebarRight"
            // An always-mapped surface with OnDemand focus holds the keyboard
            // while showing nothing; the target predicate keeps N surfaces
            // from asking for it on one open.
            WlrLayershell.keyboardFocus: (GlobalStates.sidebarRightOpen && panelWindow.isTarget) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"

            anchors {
                top: true
                right: true
                bottom: true
            }

            // Blur only the panel body (exposed by SidebarRightContent) - the drop
            // shadow in the elevation margin stays outside the region, so the
            // compositor's blur can't frost it. Pairs with rules.lua turning the
            // whole-surface layerrule blur off for this namespace. Withdrawn once
            // the panel is off screen, or a frosted rectangle would sit there
            // with no panel over it.
            WindowBlurRegion {
                id: blurRegion
                targetWindow: panelWindow
                regionItem: panelWindow.slide.shown ? (sidebarContentLoader.item?.backgroundItem ?? null) : null
                regionRadius: sidebarContentLoader.item?.backgroundItem?.radius ?? 0
            }

            // A Region only re-reads its item's geometry when that item's own
            // x/y/size change, and the body rides inside the wrapper that
            // slides, so tell it to follow on every step of the slide.
            Connections {
                target: panelWindow.slide
                function onOffsetChanged() {
                    blurRegion.region.changed();
                }
            }

            margins {
                top: {
                    if (Config.options.bar.bottom) return 0;
                    if (Config?.options.bar.autoHide.enable) return 0;
                    if (!root.centerOnly) return 0;
                    switch (Config.options.bar.cornerStyle) {
                    case 0:
                    case 4:
                    case 6: return -root.barCenterOnlyOffset;
                    case 1: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 2: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 3: return -root.barCenterOnlyOffset - Appearance.sizes.hyprlandGapsOut;
                    default: return 0;
                    }
                }
                bottom: {
                    if (!Config.options.bar.bottom) return 0;
                    if (Config?.options.bar.autoHide.enable) return 0;
                    if (!root.centerOnly) return 0;
                    switch (Config.options.bar.cornerStyle) {
                    case 0:
                    case 4:
                    case 6: return -root.barCenterOnlyOffset;
                    case 1: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 2: return -root.barCenterOnlyOffset + Appearance.sizes.hyprlandGapsOut;
                    case 3: return -root.barCenterOnlyOffset - Appearance.sizes.hyprlandGapsOut;
                    default: return 0;
                    }
                }
            }

            Item {
                anchors.fill: parent

                Item {
                    id: entranceWrapper
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: root.sidebarWidth
                    clip: true
                    // On `shown`, not on the open flag: the flag drops on the
                    // first frame of the exit, and the exit is this item moving.
                    visible: panelWindow.slide.shown

                    property real cachedParentWidth: root.sidebarWidth
                    readonly property real restX: cachedParentWidth - width
                    // An `x`, not a transform: the mask follows the item's
                    // geometry, and a transform moves nothing it reads.
                    x: restX + panelWindow.slide.offset
                    // The slide's curtain (see EdgeSlide.reveal): entrances run
                    // under it, so a member still parked is dimness, not a hole.
                    opacity: panelWindow.slide.reveal

                    Connections {
                        target: entranceWrapper.parent
                        function onWidthChanged() {
                            if (entranceWrapper.parent.width > 0)
                                entranceWrapper.cachedParentWidth = entranceWrapper.parent.width;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: (mouse) => { mouse.accepted = true }
                        z: -1
                    }

                    Loader {
                        id: sidebarContentLoader
                        // Preloaded only on the target, the screen the next
                        // open lands on, rather than one tree per monitor.
                        active: panelWindow.slide.shown
                            || (Config?.options.sidebar.keepRightSidebarLoaded && panelWindow.isTarget)
                        anchors {
                            fill: parent
                            margins: Appearance.sizes.hyprlandGapsOut
                            leftMargin: Appearance.sizes.elevationMargin
                        }
                        width: root.sidebarWidth - Appearance.sizes.hyprlandGapsOut - Appearance.sizes.elevationMargin
                        height: parent.height - Appearance.sizes.hyprlandGapsOut * 2

                        focus: GlobalStates.sidebarRightOpen && panelWindow.isTarget
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                panelWindow.hide();
                            }
                        }

                        sourceComponent: SidebarRightContent {}
                    }
                }
            }
        }
    }

    // At the scope, never inside the family: an IpcHandler is registered by
    // its `target` and a shortcut by its `name`, both process-wide, so a
    // second instance would be a startup failure.
    IpcHandler {
        target: "sidebarRight"

        function toggle(): void {
            GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        }

        function close(): void {
            GlobalStates.sidebarRightOpen = false;
        }

        function open(): void {
            GlobalStates.sidebarRightOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarRightToggle"
        description: "Toggles right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "sidebarRightOpen"
        description: "Opens right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = true;
        }
    }
    CompositorGlobalShortcut {
        name: "sidebarRightClose"
        description: "Closes right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = false;
        }
    }
}
