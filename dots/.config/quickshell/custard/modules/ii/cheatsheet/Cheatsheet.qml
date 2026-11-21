import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../common/functions/cheatsheetFit.js" as CheatsheetFit

/**
 * A layer surface, like the dots-hyprland ii cheatsheet: it opens on the focused
 * monitor's current workspace, which a toplevel window could not (it stayed on
 * the workspace it was opened on). It exists only while open, and only the
 * current tab's page is built.
 */
Scope {
    id: root

    property bool open: false
    // The focused screen at the moment of opening, held while open.
    property ShellScreen targetScreen: null
    readonly property bool showTypingTest: Config.options?.cheatsheet?.enableTypingTest ?? true

    function show() {
        root.targetScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)
            ?? Quickshell.screens[0] ?? null;
        root.open = true;
    }
    function hide() {
        root.open = false;
    }
    function toggle() {
        if (root.open)
            root.hide();
        else
            root.show();
    }

    LazyLoader {
        active: root.open && root.targetScreen !== null

        component: PanelWindow {
            id: cheatsheetRoot
            screen: root.targetScreen

            // The page list lives on the window: the page Components are
            // declared inside it, and an id in one component scope is not
            // visible from a binding in another.
            readonly property var pages: {
                const list = [
                    { "icon": "keyboard", "name": Translation.tr("Keybinds"), "component": keybindsPage },
                    { "icon": "experiment", "name": Translation.tr("Elements"), "component": elementsPage },
                ];
                if (root.showTypingTest)
                    list.push({ "icon": "speed", "name": Translation.tr("Typing test"), "component": typingTestPage });
                return list;
            }
            readonly property var tabButtonList: cheatsheetRoot.pages.map(page => ({ "icon": page.icon, "name": page.name }))

            // One card size for every tab, from the screen: switching tabs swaps
            // the content and never resizes the card. 70% of the screen's
            // width, at most 1400; the page area is 16:9, which is the typing
            // stage's shape and holds the ~1.9:1 periodic table and the keybind
            // columns, unless that runs past 80% of the screen's height or the
            // room the bar and dock leave (hyprctl's reserved area). Pages
            // larger than the area (the keybinds on a small screen) shrink to
            // fit it, as in ImI.
            readonly property var monitorData: HyprlandData.monitors.find(m => m.name === cheatsheetRoot.screen?.name) ?? null
            readonly property real screenWidth: cheatsheetRoot.screen?.width ?? 1920
            readonly property real screenHeight: cheatsheetRoot.screen?.height ?? 1080
            readonly property real usableWidth: CheatsheetFit.usableWidth(
                cheatsheetRoot.screenWidth, cheatsheetRoot.monitorData?.reserved, Appearance.sizes.hyprlandGapsOut)
            readonly property real usableHeight: CheatsheetFit.usableHeight(
                cheatsheetRoot.screenHeight, cheatsheetRoot.monitorData?.reserved, Appearance.sizes.hyprlandGapsOut)
            readonly property real cardPadding: 20
            readonly property real cardSpacing: 10
            readonly property real cardWidth: Math.min(1400, cheatsheetRoot.screenWidth * 0.7, cheatsheetRoot.usableWidth)
            readonly property real chromeHeight: cheatsheetRoot.cardPadding * 2 + cheatsheetToolbar.implicitHeight + cheatsheetRoot.cardSpacing
            readonly property real pageWidth: cheatsheetRoot.cardWidth - cheatsheetRoot.cardPadding * 2
            readonly property real pageHeight: Math.max(0, Math.min(cheatsheetRoot.pageWidth * 9 / 16,
                Math.min(cheatsheetRoot.screenHeight * 0.8, cheatsheetRoot.usableHeight) - cheatsheetRoot.chromeHeight))

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:cheatsheet"
            // Keys for the typing test. OnDemand is exclusive on Hyprland
            // 0.49+ and, unlike Exclusive, keeps click-outside-to-close
            // working (SidebarLeft.qml).
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            mask: Region {
                item: cheatsheetBackground
            }

            Component.onCompleted: GlobalFocusGrab.addDismissable(cheatsheetRoot)
            Component.onDestruction: GlobalFocusGrab.removeDismissable(cheatsheetRoot)
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    root.hide();
                }
            }

            StyledRectangularShadow {
                target: cheatsheetBackground
            }
            Rectangle {
                id: cheatsheetBackground
                anchors.centerIn: parent
                width: cheatsheetRoot.cardWidth
                height: cheatsheetRoot.pageHeight + cheatsheetRoot.chromeHeight
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.windowRounding

                // Keyboard input lands here and bubbles up: a text field takes
                // focus, and an Escape it does not consume reaches this handler.
                focus: true

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape)
                        root.hide();
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_PageDown) {
                            tabBar.incrementCurrentIndex();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_PageUp) {
                            tabBar.decrementCurrentIndex();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            tabBar.setCurrentIndex((tabBar.currentIndex + 1) % cheatsheetRoot.tabButtonList.length);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backtab) {
                            tabBar.setCurrentIndex((tabBar.currentIndex - 1 + cheatsheetRoot.tabButtonList.length) % cheatsheetRoot.tabButtonList.length);
                            event.accepted = true;
                        }
                    }
                }

                CloseButton {
                    anchors {
                        top: parent.top
                        right: parent.right
                        topMargin: cheatsheetRoot.cardPadding
                        rightMargin: cheatsheetRoot.cardPadding
                    }
                    onClicked: root.hide()
                }

                Component {
                    id: keybindsPage
                    CheatsheetKeybinds {}
                }
                Component {
                    id: elementsPage
                    CheatsheetPeriodicTable {
                        maxContentWidth: pageArea.width
                        maxContentHeight: pageArea.height
                    }
                }
                Component {
                    id: typingTestPage
                    CheatsheetTypingTest {}
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: cheatsheetRoot.cardPadding
                    spacing: cheatsheetRoot.cardSpacing

                    Toolbar {
                        id: cheatsheetToolbar
                        Layout.alignment: Qt.AlignHCenter
                        enableShadow: false
                        ToolbarTabBar {
                            id: tabBar
                            tabButtonList: cheatsheetRoot.tabButtonList
                            // Clamped: the typing test is the last tab and can
                            // go away under a persisted index that named it.
                            currentIndex: Math.min(Persistent.states.cheatsheet.tabIndex, cheatsheetRoot.pages.length - 1)
                            onCurrentIndexChanged: Persistent.states.cheatsheet.tabIndex = tabBar.currentIndex
                        }
                    }

                    Item { // Pages: only the current one is built
                        id: pageArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Repeater {
                            model: cheatsheetRoot.pages
                            delegate: Loader {
                                id: pageLoader
                                required property var modelData
                                required property int index
                                anchors.fill: parent
                                active: pageLoader.index === tabBar.currentIndex
                                sourceComponent: pageLoader.modelData.component
                                onLoaded: pageFadeIn.restart()

                                NumberAnimation {
                                    id: pageFadeIn
                                    target: pageLoader.item
                                    property: "opacity"
                                    from: 0
                                    to: 1
                                    duration: Appearance.animation.elementMoveFast.duration
                                    easing.type: Appearance.animation.elementMoveFast.type
                                    easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "cheatsheet"

        function toggle(): void {
            root.toggle();
        }

        function close(): void {
            root.hide();
        }

        function open(): void {
            root.show();
        }
    }

    GlobalShortcut {
        name: "cheatsheetToggle"
        description: "Toggles cheatsheet on press"

        onPressed: root.toggle()
    }

    GlobalShortcut {
        name: "cheatsheetOpen"
        description: "Opens cheatsheet on press"

        onPressed: root.show()
    }

    GlobalShortcut {
        name: "cheatsheetClose"
        description: "Closes cheatsheet on press"

        onPressed: root.hide()
    }
}
