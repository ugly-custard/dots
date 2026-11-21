import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    // One persistent window per screen, because creating a screen-sized
    // surface per open stalls the GUI thread while it gets a render thread
    // and GL context. Closed, it is a Top-layer surface with a null input
    // mask, no keyboard focus and nothing drawn.
    property var activeWindow: null

    function windowForFocusedMonitor() {
        const name = WM.focusedMonitor?.name ?? "";
        const windows = sessionWindows.instances;
        return windows.find(w => w.modelData.name === name) ?? windows[0] ?? null;
    }

    // One dispatcher, so the target is chosen before it opens.
    Connections {
        target: GlobalStates
        function onSessionOpenChanged() {
            if (GlobalStates.sessionOpen) {
                SessionWarnings.refresh();
                root.activeWindow = root.windowForFocusedMonitor();
                root.activeWindow?.open();
            } else {
                root.activeWindow?.close();
            }
        }
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                GlobalStates.sessionOpen = false;
            }
        }
    }

    Variants {
        id: sessionWindows
        model: Quickshell.screens

        PanelWindow { // Session menu
            id: sessionRoot
            required property ShellScreen modelData
            screen: modelData
            readonly property bool isOpen: GlobalStates.sessionOpen && root.activeWindow === sessionRoot
            // Outlives isOpen by the exit fade; the exit's `finished` clears it.
            property bool reallyOpen: false

            function open() {
                sessionRoot.reallyOpen = true;
                // A window mapped at boot has no focus item; without this every key is dropped.
                sessionLock.forceActiveFocus();
                // Park-then-enter: the grid is persistent, so after the first
                // open every button is already at full strength and a bare
                // enter() would have nothing to animate.
                sessionEntrance.park();
                sessionEntrance.enter();
                exitAnim.stop();
                enterAnim.restart();
            }

            function close() {
                enterAnim.stop();
                exitAnim.start();
            }

            function hide() {
                GlobalStates.sessionOpen = false;
            }

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session"
            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(sessionRoot.screen)
            // True fullscreen (hyprctl fullscreen >= 2, not maximized) on this monitor's active workspace.
            readonly property bool monitorHasFullscreen: {
                const wsId = sessionRoot.monitor?.activeWorkspace?.id;
                return wsId !== undefined && HyprlandData.windowList.some(w => w.workspace?.id === wsId && w.fullscreen >= 2);
            }
            // Hyprland draws fullscreen windows above Top, but a mapped Overlay
            // surface keeps a game off direct scanout, so promote only while open over one.
            WlrLayershell.layer: (sessionRoot.isOpen && sessionRoot.monitorHasFullscreen)
                ? WlrLayer.Overlay : WlrLayer.Top
            // Gated on the target, or every screen's surface would grab the keyboard.
            WlrLayershell.keyboardFocus: sessionRoot.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            // The scrim is a child (scrimRect) so it can fade.
            color: "transparent"

            Item {
                id: inputRegionProxy
                anchors.fill: parent
            }
            // A persistent surface with an ungated mask eats every click on the screen.
            mask: Region {
                item: sessionRoot.isOpen ? inputRegionProxy : null
            }

            anchors {
                top: true
                left: true
                right: true
            }

            implicitWidth: sessionRoot.modelData?.width ?? 0
            implicitHeight: sessionRoot.modelData?.height ?? 0

            // One scalar fades scrim and content together; started rather than a
            // Behavior because the exit's `finished` must clear reallyOpen.
            property real openProgress: 0

            NumberAnimation {
                id: enterAnim
                target: sessionRoot
                property: "openProgress"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }

            NumberAnimation {
                id: exitAnim
                target: sessionRoot
                property: "openProgress"
                to: 0
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                onFinished: sessionRoot.reallyOpen = false
            }

            Rectangle {
                id: scrimRect
                anchors.fill: parent
                visible: sessionRoot.reallyOpen
                opacity: sessionRoot.openProgress
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.05 : 0.12)
            }

            MouseArea {
                id: sessionMouseArea
                anchors.fill: parent
                enabled: sessionRoot.reallyOpen
                onClicked: {
                    sessionRoot.hide();
                }
            }

            ColumnLayout { // Content column
                id: contentColumn
                anchors.centerIn: parent
                spacing: 15
                visible: sessionRoot.reallyOpen
                opacity: sessionRoot.openProgress

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        sessionRoot.hide();
                    }
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 0
                    StyledText {
                        // Title
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        font {
                            family: Appearance.font.family.title
                            pixelSize: Appearance.font.pixelSize.title
                            variableAxes: Appearance.font.variableAxes.title
                        }
                        text: Translation.tr("Session")
                    }

                    StyledText {
                        // Small instruction
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Appearance.font.pixelSize.normal
                        text: Translation.tr("Arrow keys to navigate, Enter to select\nEsc or click anywhere to cancel")
                    }
                }

                GridLayout {
                    id: sessionGrid
                    // 3x3: session actions on top, power actions on the bottom row.
                    columns: 3
                    columnSpacing: 15
                    rowSpacing: 15

                    // The button holding the keyboard cursor is rank 0, so it
                    // is never the one kept waiting.
                    StaggerWave {
                        id: sessionEntrance
                        target: sessionGrid
                        step: Appearance.animation.staggerStep
                    }

                    SessionActionButton {
                        id: sessionLock
                        buttonIcon: "lock"
                        buttonText: Translation.tr("Lock")
                        onClicked: {
                            Session.lock();
                            sessionRoot.hide();
                        }
                        KeyNavigation.right: sessionSleep
                        KeyNavigation.down: sessionHibernate
                    }
                    SessionActionButton {
                        id: sessionSleep
                        buttonIcon: "dark_mode"
                        buttonText: Translation.tr("Sleep")
                        onClicked: {
                            Session.suspend();
                            sessionRoot.hide();
                        }
                        KeyNavigation.left: sessionLock
                        KeyNavigation.right: sessionLogout
                        KeyNavigation.down: sessionTaskManager
                    }
                    SessionActionButton {
                        id: sessionLogout
                        buttonIcon: "logout"
                        buttonText: Translation.tr("Logout")
                        onClicked: {
                            Session.logout();
                            sessionRoot.hide();
                        }
                        KeyNavigation.left: sessionSleep
                        KeyNavigation.down: sessionFirmwareReboot
                    }

                    SessionActionButton {
                        id: sessionHibernate
                        buttonIcon: "downloading"
                        buttonText: Translation.tr("Hibernate")
                        onClicked: {
                            Session.hibernate();
                            sessionRoot.hide();
                        }
                        KeyNavigation.up: sessionLock
                        KeyNavigation.right: sessionTaskManager
                        KeyNavigation.down: sessionShutdown
                    }
                    SessionActionButton {
                        id: sessionTaskManager
                        buttonIcon: "browse_activity"
                        buttonText: Translation.tr("Task Manager")
                        onClicked: {
                            Session.launchTaskManager();
                            sessionRoot.hide();
                        }
                        KeyNavigation.left: sessionHibernate
                        KeyNavigation.right: sessionFirmwareReboot
                        KeyNavigation.up: sessionSleep
                        KeyNavigation.down: sessionReboot
                    }
                    SessionActionButton {
                        id: sessionFirmwareReboot
                        buttonIcon: "settings_applications"
                        buttonText: Translation.tr("Reboot to firmware settings")
                        onClicked: {
                            Session.rebootToFirmware();
                            sessionRoot.hide();
                        }
                        KeyNavigation.left: sessionTaskManager
                        KeyNavigation.up: sessionLogout
                    }

                    SessionActionButton {
                        id: sessionShutdown
                        buttonIcon: "power_settings_new"
                        buttonText: Translation.tr("Shutdown")
                        onClicked: {
                            Session.poweroff();
                            sessionRoot.hide();
                        }
                        KeyNavigation.up: sessionHibernate
                        KeyNavigation.right: sessionReboot
                    }
                    SessionActionButton {
                        id: sessionReboot
                        buttonIcon: "restart_alt"
                        buttonText: Translation.tr("Reboot")
                        onClicked: {
                            Session.reboot();
                            sessionRoot.hide();
                        }
                        KeyNavigation.left: sessionShutdown
                        KeyNavigation.up: sessionTaskManager
                    }
                }

                DescriptionLabel {
                    Layout.alignment: Qt.AlignHCenter
                    // Bound to `focus` itself, the same flag that highlights the
                    // button. A copy written from onFocusChanged went stale: the
                    // persistent window keeps Lock's `focus` across closes, so
                    // re-focusing it on open changed nothing and never fired.
                    text: Array.prototype.find.call(sessionGrid.children, button => button.focus)?.buttonText ?? ""
                }
            }

            ColumnLayout {
                anchors {
                    top: contentColumn.bottom
                    topMargin: 10
                    horizontalCenter: contentColumn.horizontalCenter
                }
                spacing: 10
                visible: sessionRoot.reallyOpen
                opacity: sessionRoot.openProgress

                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.downloadRunning
                    visible: active
                    sourceComponent: DescriptionLabel {
                        text: Translation.tr("There might be a download in progress. Check your Downloads folder.")
                        textColor: Appearance.m3colors.m3onErrorContainer
                        color: Appearance.m3colors.m3errorContainer
                    }
                }

                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.packageManagerRunning
                    visible: active
                    sourceComponent: DescriptionLabel {
                        text: Translation.tr("Your package manager is running")
                        textColor: Appearance.m3colors.m3onErrorContainer
                        color: Appearance.m3colors.m3errorContainer
                    }
                }
            }
        }
    }

    component DescriptionLabel: Rectangle {
        id: descriptionLabel
        property string text
        property color textColor: Appearance.colors.colOnTooltip
        color: Appearance.colors.colTooltip
        clip: true
        radius: Appearance.rounding.normal
        implicitHeight: descriptionLabelText.implicitHeight + 10 * 2
        implicitWidth: descriptionLabelText.implicitWidth + 15 * 2

        Behavior on implicitWidth {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        StyledText {
            id: descriptionLabelText
            anchors.centerIn: parent
            color: descriptionLabel.textColor
            text: descriptionLabel.text
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }

        function close(): void {
            GlobalStates.sessionOpen = false;
        }

        function open(): void {
            GlobalStates.sessionOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sessionToggle"
        description: "Toggles session screen on press"

        onPressed: {
            if (Config.options.bar.layouts.middleLayout.includes("dynamicIsland")) {
                GlobalStates.diSessionOpen = !GlobalStates.diSessionOpen;
            } else {
                GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
            }
        }
    }

    CompositorGlobalShortcut {
        name: "sessionOpen"
        description: "Opens session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sessionClose"
        description: "Closes session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = false;
        }
    }
}
