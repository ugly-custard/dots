import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Qt.labs.synchronizer
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: overviewScope
    property bool dontAutoCancelSearch: false

    // One persistent surface per screen (ported from ImI): rebuilding the window on
    // every open stalled the GUI thread and left close unanimated. A closed surface
    // draws nothing, has an empty input mask and no keyboard focus; `reallyOpen`
    // (cleared by the exit animation) gates the card. The workspace grid and search
    // widget are built once per screen and only hidden; window previews capture only
    // while visible (OverviewWindow.qml). rules.lua sets no_anim for
    // quickshell:overview, so only the QML card animates.
    property var activeWindow: null // the open() / close() PanelWindow below

    // The focused monitor's window, latched at every open edge so focus moving
    // mid-open does not move the card.
    function windowForFocusedMonitor() {
        const name = WM.focusedMonitor?.name ?? "";
        const windows = overviewWindows.instances;
        return windows.find(w => w.modelData.name === name) ?? windows[0] ?? null;
    }

    // Search-prefix toggles: the open window if any, else the one about to open.
    function targetWindow() {
        if (GlobalStates.overviewOpen && overviewScope.activeWindow)
            return overviewScope.activeWindow;
        return overviewScope.windowForFocusedMonitor();
    }

    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            if (GlobalStates.overviewOpen) {
                overviewScope.activeWindow = overviewScope.windowForFocusedMonitor();
                overviewScope.activeWindow?.open();
            } else {
                overviewScope.dontAutoCancelSearch = false;
                overviewScope.activeWindow?.close();
            }
        }
    }

    Connections {
        target: GlobalFocusGrab
        function onDismissed() {
            GlobalStates.overviewOpen = false;
        }
    }

    Variants {
        id: overviewWindows
        model: Quickshell.screens

        PanelWindow {
            id: panelWindow
            required property ShellScreen modelData
            screen: modelData
            property bool reallyOpen: false
            readonly property bool isOpen: GlobalStates.overviewOpen && overviewScope.activeWindow === panelWindow
            property string searchingText: ""
            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(panelWindow.screen)
            readonly property bool barCenterOnly: Config.options.bar.layouts.leftLayout.length === 0
                && Config.options.bar.layouts.rightLayout.length === 0
                && !Config.options.bar.vertical

            readonly property bool barOverlapActive: panelWindow.barCenterOnly
                && Config.options.bar.centerOnlyReserveFrame
                && !Config.options.bar.bottom
                && !Config.options.bar.autoHide.enable

            // True fullscreen (hyprctl fullscreen >= 2, not maximized) on this monitor's active workspace.
            readonly property bool monitorHasFullscreen: {
                const wsId = panelWindow.monitor?.activeWorkspace?.id;
                return wsId !== undefined && HyprlandData.windowList.some(w => w.workspace?.id === wsId && w.fullscreen >= 2);
            }

            WlrLayershell.namespace: "quickshell:overview"
            // Hyprland draws fullscreen windows above Top. Overlay only while the card is
            // shown over one, so a closed overview never costs a game its direct scanout.
            WlrLayershell.layer: (panelWindow.reallyOpen && overviewScope.activeWindow === panelWindow && panelWindow.monitorHasFullscreen)
                ? WlrLayer.Overlay : WlrLayer.Top
            // Gated on being the target too, or every screen's surface would ask for the keyboard.
            WlrLayershell.keyboardFocus: panelWindow.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"

            // While a window preview is being dragged, take input over the whole screen.
            // Otherwise the pointer leaves the mask, Hyprland ends the focus grab and the overview closes.
            readonly property bool windowDragging: (overviewLoader.item?.draggingFromWorkspace ?? -1) !== -1
            // Input only on the painted cards; a press anywhere else misses the surface,
            // ends the focus grab and closes the overview.
            readonly property bool gridShown: gridMask.grid?.visible ?? false
            mask: Region {
                item: (panelWindow.isOpen && panelWindow.windowDragging) ? fullscreenMask : null
                Region {
                    item: panelWindow.isOpen ? searchMask : null
                }
                Region {
                    item: (panelWindow.isOpen && panelWindow.gridShown) ? gridMask : null
                }
                Region {
                    item: (panelWindow.isOpen && searchWidget.clipboardPopover.visible) ? searchWidget.clipboardPopover : null
                }
            }

            // Blur only the two cards (search widget and workspace grid); their
            // shadows sit in the elevation margins around them. Pairs with
            // rules.lua turning the layerrule blur off for this namespace. The
            // niri style paints no single card, so it contributes nothing.
            //
            // Gated on the card's own progress rather than the open flag: a
            // region is frosted whether or not anything is drawn over it, so on
            // the flag it would arrive a full entrance before the card and stay
            // a full exit after it. It cannot fade, so it switches at the half
            // way point of the card's opacity. The unscaled stand-ins below are
            // the cards' resting rects; the region ignores the open scale too.
            readonly property bool bodyFrosted: columnLayout.openProgress >= 0.5
            WindowBlurRegion {
                targetWindow: panelWindow
                region: Region {
                    Region {
                        item: panelWindow.bodyFrosted ? searchMask : null
                        radius: searchMask.card.radius
                    }
                    Region {
                        item: (panelWindow.bodyFrosted && panelWindow.gridShown && gridMask.card !== gridMask.grid) ? gridMask : null
                        radius: gridMask.card?.radius ?? 0
                    }
                }
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Take the grab two rendered frames after opening: the keyboardFocus change on a
            // mapped surface rides the next commit, and an earlier grab is cleared at once
            // and read as a click-outside that closes the overview.
            FrameAnimation {
                id: focusGrabAfterCommit
                property int framesLeft: 0
                running: framesLeft > 0
                onTriggered: {
                    if (--framesLeft > 0)
                        return;
                    if (panelWindow.isOpen)
                        GlobalFocusGrab.addDismissable(panelWindow);
                }
            }

            function open() {
                panelWindow.reallyOpen = true;
                if (!overviewScope.dontAutoCancelSearch) {
                    searchWidget.cancelSearch();
                }
                focusGrabAfterCommit.framesLeft = 2;
                // Created once without focus, so name where keys go.
                searchWidget.focusSearchInput();
                columnLayout.arrive();
            }

            function close() {
                searchWidget.disableExpandAnimation();
                focusGrabAfterCommit.framesLeft = 0;
                GlobalFocusGrab.dismiss();
                columnLayout.leave();
            }

            implicitWidth: columnLayout.implicitWidth
            implicitHeight: columnLayout.implicitHeight

            function setSearchingText(text) {
                searchWidget.setSearchingText(text);
                searchWidget.focusFirstItem();
            }

            Item {
                id: fullscreenMask
                anchors.fill: parent
            }

            // Unscaled stand-ins for the cards. Region ignores the open-animation scale,
            // so masking the scaled items directly leaves their outer edges unclickable.
            Item {
                id: searchMask
                readonly property Item card: searchWidget.backgroundItem
                x: columnLayout.x + searchWidget.x + searchMask.card.x
                y: columnLayout.y + searchWidget.y + searchMask.card.y
                width: searchMask.card.width
                height: searchMask.card.height
            }
            Item {
                id: gridMask
                readonly property var grid: overviewLoader.item
                // NiriOverview has no inset card: the whole item is the card.
                readonly property var card: gridMask.grid?.backgroundItem ?? gridMask.grid
                x: columnLayout.x + overviewLoader.x + (gridMask.card === gridMask.grid ? 0 : (gridMask.card?.x ?? 0))
                y: columnLayout.y + overviewLoader.y + (gridMask.card === gridMask.grid ? 0 : (gridMask.card?.y ?? 0))
                width: gridMask.card?.width ?? 0
                height: gridMask.card?.height ?? 0
            }

            Column {
                id: columnLayout
                visible: panelWindow.reallyOpen
                // One scalar drives both channels so opacity and scale finish together.
                // The overshoot stays on the scale; opacity is clamped.
                property real openProgress: 0
                opacity: Math.min(1, columnLayout.openProgress)
                scale: 0.9 + 0.1 * columnLayout.openProgress
                transformOrigin: Item.Top
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: panelWindow.barOverlapActive
                        ? Appearance.sizes.barHeight - Config.options.bar.frameThickness
                        : 0
                }
                spacing: -8

                function arrive() {
                    exitAnim.stop();
                    enterAnim.start();
                }
                function leave() {
                    enterAnim.stop();
                    exitAnim.start();
                }

                // Started animations, not Behaviors: the exit's `finished` hides the card.
                NumberAnimation {
                    id: enterAnim
                    target: columnLayout
                    property: "openProgress"
                    to: 1
                    // Same feel as Hyprland's layersIn/windowsIn (emphasizedDecel, speed 3 = 300 ms),
                    // which the user prefers over the springy expressive curve.
                    duration: 300
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                }

                NumberAnimation {
                    id: exitAnim
                    target: columnLayout
                    property: "openProgress"
                    to: 0
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Appearance.animation.elementMoveFast.type
                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    onFinished: panelWindow.reallyOpen = false
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        GlobalStates.overviewOpen = false;
                    } else if (event.key === Qt.Key_Left) {
                        if (!panelWindow.searchingText)
                            Hyprland.dispatch("workspace r-1");
                    } else if (event.key === Qt.Key_Right) {
                        if (!panelWindow.searchingText)
                            Hyprland.dispatch("workspace r+1");
                    }
                }

                SearchWidget {
                    id: searchWidget
                    anchors.horizontalCenter: parent.horizontalCenter
                    Synchronizer on searchingText {
                        property alias source: panelWindow.searchingText
                    }
                }

                Loader {
                    id: overviewLoader
                    active: Config?.options.overview.enable ?? true
                    sourceComponent: (Config?.options.overview.style ?? "default") === "niri" ? niriComponent : defaultComponent

                    Component {
                        id: defaultComponent
                        OverviewWidget {
                            screen: panelWindow.screen
                            visible: (panelWindow.searchingText == "")
                        }
                    }

                    Component {
                        id: niriComponent
                        NiriOverview {
                            screen: panelWindow.screen
                            panelWindow: panelWindow
                            visible: (panelWindow.searchingText == "")
                        }
                    }
                }
            }
        }
    }

    function toggleClipboard() {
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        overviewScope.targetWindow()?.setSearchingText(Config.options.search.prefix.clipboard);
        GlobalStates.overviewOpen = true;
    }

    function toggleEmojis() {
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        overviewScope.targetWindow()?.setSearchingText(Config.options.search.prefix.emojis);
        GlobalStates.overviewOpen = true;
    }

    function toggleSymbols() {
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) {
            GlobalStates.overviewOpen = false;
            return;
        }
        overviewScope.dontAutoCancelSearch = true;
        overviewScope.targetWindow()?.setSearchingText(Config.options.search.prefix.symbols);
        GlobalStates.overviewOpen = true;
    }

    IpcHandler {
        target: "search"

        function toggle() {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
        function workspacesToggle() {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
        function close() {
            GlobalStates.overviewOpen = false;
        }
        function open() {
            GlobalStates.overviewOpen = true;
        }
        function toggleReleaseInterrupt() {
            GlobalStates.superReleaseMightTrigger = false;
        }
        function clipboardToggle() {
            overviewScope.toggleClipboard();
        }
    }

    CompositorGlobalShortcut {
        name: "searchToggle"
        description: "Toggles search on press"

        onPressed: {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesClose"
        description: "Closes overview on press"

        onPressed: {
            GlobalStates.overviewOpen = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesToggle"
        description: "Toggles overview on press"

        onPressed: {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleRelease"
        description: "Toggles search on release"

        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }

        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleReleaseInterrupt"
        description: "Interrupts possibility of search being toggled on release. " + "This is necessary because GlobalShortcut.onReleased in quickshell triggers whether or not you press something else while holding the key. " + "To make sure this works consistently, use binditn = MODKEYS, catchall in an automatically triggered submap that includes everything."

        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Toggle clipboard query on overview widget"

        onPressed: {
            overviewScope.toggleClipboard();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Toggle emoji query on overview widget"

        onPressed: {
            overviewScope.toggleEmojis();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewSymbolsToggle"
        description: "Toggle material symbols search on overview widget"

        onPressed: {
            overviewScope.toggleSymbols();
        }
    }
}