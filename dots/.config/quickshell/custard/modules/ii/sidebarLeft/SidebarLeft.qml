import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool detach: false
    property bool pin: false
    // Shell-wide, not per window: with one surface per screen a state kept on
    // the window would be a preference set on one monitor and lost by opening
    // the panel on another.
    property bool extend: false
    property Component contentComponent: SidebarLeftContent {}
    property Item sidebarContent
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

    // The content is ONE tree that MOVES between windows, built once and never
    // destroyed: the AI chat, the translator and the rest hold drafts, scroll
    // positions and conversations the user is in the middle of, and N copies
    // or a rebuild per open would forget them. A plain reparent rather than an
    // assignment to `children`, which would replace the whole list and take
    // the background's own click-eating MouseArea out with it.
    function hostContent(host) {
        if (!root.sidebarContent || !host)
            return;
        if (root.sidebarContent.parent === host)
            return;
        root.sidebarContent.parent = host;
    }

    function toggleDetach() {
        root.detach = !root.detach;
    }

    Process { // Dodge cursor away, pin, move cursor back
        id: pinWithFunnyHyprlandWorkaroundProc
        property var hook: null
        property int cursorX;
        property int cursorY;
        function doIt() {
            command = ["hyprctl", "cursorpos"]
            hook = (output) => {
                cursorX = parseInt(output.split(",")[0]);
                cursorY = parseInt(output.split(",")[1]);
                doIt2();
            }
            running = true;
        }
        function doIt2(output) {
            command = ["bash", "-c", "hyprctl dispatch 'hl.dsp.cursor.move({x=9999,y=9999})'"];
            hook = () => {
                doIt3();
            }
            running = true;
        }
        function doIt3(output) {
            root.pin = !root.pin;
            command = ["bash", "-c", `sleep 0.01; hyprctl dispatch 'hl.dsp.cursor.move({x=${cursorX},y=${cursorY}})'`];
            hook = null
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                pinWithFunnyHyprlandWorkaroundProc.hook(text);
            }
        }
    }

    function togglePin() {
        if (!root.pin) pinWithFunnyHyprlandWorkaroundProc.doIt()
        else root.pin = !root.pin;
    }

    // Built into the boot-focused monitor's window rather than left
    // parentless: an unparented tree has no scene graph, so the first open
    // would pay the build the persistent surface exists to avoid.
    Component.onCompleted: {
        root.sidebarContent = contentComponent.createObject(null, {
            "scopeRoot": root,
        });
        root.activeWindow = root.windowForFocusedMonitor();
        root.hostContent(root.activeWindow?.contentParent ?? null);
    }

    onDetachChanged: {
        if (root.detach) {
            root.activeWindow?.close(); // Slide the panel out and drop its grab
            detachedSidebarLoader.active = true; // Load detached window
            root.hostContent(detachedSidebarLoader.item.contentParent);
        } else {
            root.activeWindow = root.windowForFocusedMonitor();
            root.hostContent(root.activeWindow?.contentParent ?? null);
            detachedSidebarLoader.active = false; // Unload detached window once the content has left it
            if (GlobalStates.sidebarLeftOpen)
                root.activeWindow?.open();
        }
    }

    // One dispatcher for the whole family: the latch is written, the content
    // moved to the window about to show it, and THEN that one window opens.
    // Per-window handlers would race the latch.
    Connections {
        target: GlobalStates
        function onSidebarLeftOpenChanged() {
            if (root.detach)
                return; // The floating window follows the flag on its own
            if (GlobalStates.sidebarLeftOpen) {
                root.activeWindow = root.windowForFocusedMonitor();
                root.hostContent(root.activeWindow?.contentParent ?? null);
                root.activeWindow?.open();
            } else {
                root.activeWindow?.close();
            }
        }
    }

    Connections {
        target: GlobalFocusGrab
        function onDismissed() {
            GlobalStates.sidebarLeftOpen = false;
        }
    }

    Variants {
        id: sidebarWindows
        model: Quickshell.screens

        PanelWindow { // Window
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
                travel: panelWindow.implicitWidth
                direction: -1
            }

            // The grab waits for two rendered frames with the panel open. On
            // a surface that is never remapped the new `keyboardFocus` reaches
            // the compositor with the next commit; a grab that arrives before
            // it is on a surface Hyprland still sees as keyboard-interactivity
            // None, so Hyprland clears it at once and `onDismissed` closes the
            // panel that just opened. A 1ms Timer lost that race here, so the
            // wait is counted in frames, which is what the commit rides on.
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

            function open() {
                panelWindow.panelOpen = true;
                focusGrabAfterCommit.framesLeft = 2;
                // A window created once at boot activates with no focus item,
                // and every key would be dropped at the content root.
                root.sidebarContent?.focusActiveItem();
            }

            function close() {
                panelWindow.panelOpen = false;
                focusGrabAfterCommit.framesLeft = 0;
                GlobalFocusGrab.removeDismissable(panelWindow);
            }

            property real sidebarWidth: root.extend ? Appearance.sizes.sidebarWidthExtended : Appearance.sizes.sidebarWidth
            property var contentParent: sidebarLeftBackground

            function hide() {
                GlobalStates.sidebarLeftOpen = false
            }

            exclusionMode: ExclusionMode.Normal
            // Only the target reserves space, or a pinned sidebar would take
            // its width on every monitor at once.
            exclusiveZone: (root.pin && panelWindow.isTarget) ? panelWindow.sidebarWidth : 0
            implicitWidth: Appearance.sizes.sidebarWidthExtended + Appearance.sizes.elevationMargin
            WlrLayershell.namespace: "quickshell:sidebarLeft"
            // Hyprland 0.49: OnDemand is Exclusive, Exclusive just breaks click-outside-to-close.
            // An always-mapped surface with OnDemand holds the keyboard while
            // showing nothing; the target predicate keeps N surfaces from
            // asking for it on one open.
            WlrLayershell.keyboardFocus: (GlobalStates.sidebarLeftOpen && panelWindow.isTarget) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"

            anchors {
                top: true
                left: true
                bottom: true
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

            // A mapped surface with an unconditional mask takes every click on
            // the left edge of the screen, panel or not; and without the target
            // predicate every screen's edge takes them at once.
            mask: Region {
                item: (GlobalStates.sidebarLeftOpen && panelWindow.isTarget) ? sidebarLeftBackground : null
            }

            // Blur only the panel body. The drop shadow is drawn in the
            // surface's elevation margin, outside this region, so the
            // compositor's blur can't frost it. Pairs with rules.lua turning
            // the whole-surface layerrule blur off for this namespace. Follows
            // the body as it slides (its own `x`), withdrawn once it is off
            // screen.
            WindowBlurRegion {
                targetWindow: panelWindow
                regionItem: panelWindow.slide.shown ? sidebarLeftBackground : null
                regionRadius: sidebarLeftBackground.radius
            }

            // Content
            StyledRectangularShadow {
                target: sidebarLeftBackground
                radius: sidebarLeftBackground.radius
                visible: sidebarLeftBackground.visible
                opacity: sidebarLeftBackground.opacity
            }
            WindowGlass {
                anchors.fill: sidebarLeftBackground
                cardRadius: sidebarLeftBackground.radius
                tint: Appearance.colors.colUiBackground
                visible: sidebarLeftBackground.visible
                opacity: sidebarLeftBackground.opacity
            }

            Rectangle {
                id: sidebarLeftBackground
                // On `shown`, not on the open flag: the flag drops on the
                // first frame of the exit, and the exit is this item moving.
                visible: panelWindow.slide.shown
                anchors.top: parent.top
                anchors.topMargin: Appearance.sizes.hyprlandGapsOut
                width: panelWindow.sidebarWidth - Appearance.sizes.hyprlandGapsOut - Appearance.sizes.elevationMargin
                height: parent.height - Appearance.sizes.hyprlandGapsOut * 2
                color: Config.options.background.widgets.glass.enable ? "transparent" : Appearance.colors.colUiBackground
                border.width: 1
                border.color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8) 
                radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

                // An `x`, not a transform: the mask, the blur region and the
                // shadow all follow the item's geometry, and a transform moves
                // none of them.
                x: Appearance.sizes.hyprlandGapsOut + panelWindow.slide.offset
                // The slide's curtain (see EdgeSlide.reveal): entrances run
                // under it, so a member still parked is dimness, not a hole.
                opacity: panelWindow.slide.reveal

                Behavior on width {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        panelWindow.hide();
                    }
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_O) {
                            root.extend = !root.extend;
                        } else if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        } else if (event.key === Qt.Key_P) {
                            root.togglePin();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    Loader {
        id: detachedSidebarLoader
        active: false

        sourceComponent: FloatingWindow {
            id: detachedSidebarRoot
            title: "custard Sidebar"
            property var contentParent: detachedSidebarBackground
            color: "transparent"

            visible: GlobalStates.sidebarLeftOpen
            onVisibleChanged: {
                if (!visible) GlobalStates.sidebarLeftOpen = false;
            }
            
            WindowGlass {
                anchors.fill: detachedSidebarBackground
                cardRadius: detachedSidebarBackground.radius
                tint: Appearance.colors.colUiBackground
            }

            Rectangle {
                id: detachedSidebarBackground
                anchors.fill: parent
                color: Config.options.background.widgets.glass.enable ? "transparent" : Appearance.colors.colUiBackground

                Keys.onPressed: (event) => {
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    // At the scope, never inside the family: an IpcHandler is registered by
    // its `target` and a shortcut by its `name`, both process-wide, so a
    // second instance would be a startup failure.
    IpcHandler {
        target: "sidebarLeft"

        function toggle(): void {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        }

        function close(): void {
            GlobalStates.sidebarLeftOpen = false
        }

        function open(): void {
            GlobalStates.sidebarLeftOpen = true
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggle"
        description: "Toggles left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftOpen"
        description: "Opens left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftClose"
        description: "Closes left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = false;
        }
    }

    CompositorGlobalShortcut {
        name: "sidebarLeftToggleDetach"
        description: "Detach left sidebar into a window/Attach it back"

        onPressed: {
            root.detach = !root.detach;
        }
    }

}
