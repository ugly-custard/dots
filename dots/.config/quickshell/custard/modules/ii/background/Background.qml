pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.common.functions as CF
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: bgRoot

        required property var modelData

        readonly property real splitFraction: {
            switch (Config.options.background.splitRatio) {
                case "25": return 0.28
                case "50": return 0.54
                default:   return 1.0
            }
        }
        readonly property bool overviewBlurActive: Config.options.overview.style === "niri" && GlobalStates.overviewOpen && Config.options.overview.enable
        readonly property bool userBlurActive: Config.options.background.showBlur
        readonly property bool blurFullScreen: bgRoot.overviewBlurActive || bgRoot.splitFraction >= 1.0

        readonly property bool monitorHasFullscreen:
            HyprlandData.fullscreenByMonitorName[bgRoot.monitor?.name ?? ""] ?? false
        // Never `visible: false`: under WlrLayershell that destroys the surface and its
        // GL context, which strobes the wallpaper when flipping past a fullscreen workspace.
        visible: true

        // Debounced so flipping through workspaces does not suppress and restore the
        // wallpaper each step; restoring is deliberately immediate.
        property bool suppressedForFullscreen: false
        readonly property bool hiddenForFullscreen: bgRoot.suppressedForFullscreen
            && !GlobalStates.screenLocked
            && (Config?.options.background.hideWhenFullscreen ?? true)
        onMonitorHasFullscreenChanged: {
            if (bgRoot.monitorHasFullscreen)
                fullscreenSuppressDelay.restart();
            else {
                fullscreenSuppressDelay.stop();
                bgRoot.suppressedForFullscreen = false;
            }
        }
        Timer {
            id: fullscreenSuppressDelay
            interval: 400
            onTriggered: bgRoot.suppressedForFullscreen = bgRoot.monitorHasFullscreen
        }

        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)

        property string wallpaperPath: {
            if (GlobalStates.screenLocked && Config.options.background.lockWall !== "")
                return Config.options.background.lockWall;
            return Wallpapers.previewPath || Wallpapers.currentPath;
        }
        property bool wallpaperSafetyTriggered: {
            const enabled = Config.options.workSafety.enable.wallpaper;
            const sensitiveWallpaper = (CF.StringUtils.stringListContainsSubstring(wallpaperPath.toLowerCase(), Config.options.workSafety.triggerCondition.fileKeywords));
            const sensitiveNetwork = (CF.StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
            return enabled && sensitiveWallpaper && sensitiveNetwork;
        }

        property bool shouldBlur: (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        property color dominantColor: Appearance.colors.colPrimary
        property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
        property color colText: {
            if (wallpaperSafetyTriggered)
                return CF.ColorUtils.mix(Appearance.colors.colOnLayer0, Appearance.colors.colPrimary, 0.75);
            return (GlobalStates.screenLocked && shouldBlur) ? Appearance.colors.colOnLayer0 : CF.ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12));
        }
        Behavior on colText {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // Decode wallpapers at screen resolution. Uploading a 5K+ image and its mipmaps to the GPU
        // stalls the render thread, and the GUI thread with it while an animation is running.
        readonly property size wallpaperSourceSize: Qt.size(Math.ceil(modelData.width * modelData.devicePixelRatio),
            Math.ceil(modelData.height * modelData.devicePixelRatio))

        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: (GlobalStates.screenLocked && !scaleAnim.running) ? WlrLayer.Overlay : WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        WlrLayershell.keyboardFocus: GlobalStates.desktopWidgetKeyboardFocus
            ? WlrKeyboardFocus.OnDemand
            : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: {
            if (!bgRoot.wallpaperSafetyTriggered)
                return "transparent";
            return CF.ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colPrimary, 0.75);
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        Item {
            anchors.fill: parent
            opacity: (bgRoot.hiddenForFullscreen || GlobalStates.startupLockPending) ? 0 : 1
            enabled: !bgRoot.hiddenForFullscreen
            
            Behavior on opacity {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            WallpaperStack {
                id: wallpaper
                anchors.fill: parent
                path: bgRoot.wallpaperSafetyTriggered ? "" : bgRoot.wallpaperPath
                isVideo: path => Images.isVideo(path)
                decodeSize: bgRoot.wallpaperSourceSize
                animation: Config.options.background.wallpaperAnimation
                instant: GlobalStates.startupLockPending
                // Whenever nobody can see it move. A maximized window leaves at most a thin border.
                paused: LiveWallpaper.paused || GlobalStates.screenLocked || Collage.enabled
                    || (HyprlandData.maximizedByMonitorName[bgRoot.monitor?.name ?? ""] ?? false)
                visible: !blurLoader.active && !centeredWallpaper.centeredHidesFullWallpaper
                opacity: centeredWallpaper.centeredFullWallpaperOpacity()
                onAnimatingChanged: GlobalStates.wallpapersAnimating += animating ? 1 : -1
                Component.onDestruction: if (animating) GlobalStates.wallpapersAnimating -= 1
            }

            Loader {
                id: blurLoader
                // The blur is invisible while the centered wallpaper is active
                // (opaque shape + solid background cover it), so skip it to
                // save the expensive multi-sample blur pass on lock/unlock.
                active: Config.options.lock.blur.enable && !centeredWallpaper.centeredWallpaperEnabled
                    && (GlobalStates.screenLocked || scaleAnim.running)
                    && !(bgRoot.userBlurActive || bgRoot.overviewBlurActive)
                anchors.fill: parent
                scale: GlobalStates.screenLocked ? Config.options.lock.blur.extraZoom : 1
                Behavior on scale {
                    NumberAnimation {
                        id: scaleAnim
                        duration: 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                    }
                }
                sourceComponent: GaussianBlur {
                    source: wallpaper
                    radius: GlobalStates.screenLocked ? Config.options.lock.blur.radius : 0
                    samples: Config.options.lock.blur.size 
                    Rectangle {
                        opacity: GlobalStates.screenLocked ? 1 : 0
                        anchors.fill: parent
                        color: CF.ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                    }
                }
            }

            Loader {
                id: fastBlurLoader
                active: (bgRoot.userBlurActive || bgRoot.overviewBlurActive)
                    && (!GlobalStates.screenLocked || !centeredWallpaper.centeredWallpaperEnabled || bgRoot.blurFullScreen)
                anchors.fill: parent
                
                sourceComponent: Item {
                    id: blurRoot
                    anchors.fill: parent

                    readonly property real fadeWidth: 140
                    readonly property real blurRadius: 48
                    readonly property bool alignRight: Config.options.background.splitSide === "right"
                    property real coreWidth: bgRoot.blurFullScreen ? blurRoot.width : blurRoot.width * bgRoot.splitFraction

                    Behavior on coreWidth {
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }

                    FastBlur {
                        id: blurLayer
                        anchors.fill: parent
                        source: wallpaper
                        radius: Config.options.background.blurRadius

                        layer.enabled: !bgRoot.blurFullScreen
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: blurLayer.width
                                height: blurLayer.height
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: blurRoot.alignRight ? 1 - (blurRoot.coreWidth / blurRoot.width) : Math.max(0, (blurRoot.coreWidth - blurRoot.fadeWidth) / blurRoot.width); color: blurRoot.alignRight ? "transparent" : "white" }
                                    GradientStop { position: blurRoot.alignRight ? Math.min(1, 1 - (blurRoot.coreWidth - blurRoot.fadeWidth) / blurRoot.width) : Math.min(1, blurRoot.coreWidth / blurRoot.width); color: blurRoot.alignRight ? "white" : "transparent" }
                                }
                            }
                        }
                    }
                }
            }

            /* Multiple wallpapers */
            Loader {
                id: collageLoader
                anchors.fill: parent
                active: Collage.enabled
                sourceComponent: MultipleWalls {
                    screen: bgRoot.screen
                    transitionDone: !wallpaper.transitioning
                }
            }

            /* Wallpaper Drop Area */
            WallpaperDropArea {
                anchors.fill: parent
            }

            /* Multiple wallpapers drop targets (below widgets so their drop areas win =) */
            Loader {
                anchors.fill: parent
                active: Collage.enabled && !Config.options.background.widgetsLocked && !GlobalStates.screenLocked && !!collageLoader.item
                sourceComponent: MultipleWallsDrop {
                    collage: collageLoader.item
                }
            }

            /* Centered Wallpaper */
            CenteredWallpaper {
                id: centeredWallpaper
                anchors.fill: parent
                screen: bgRoot.screen
                wallpaperItem: wallpaper
            }

            /* Widgets Loader */
            WidgetCanvas {
                id: widgetCanvas
                anchors.fill: parent

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }

                MouseArea {
                    id: centeredDesktopThumpArea
                    width: Math.max(1, centeredWallpaper.centeredShapeSize())
                    height: width
                    anchors.centerIn: parent
                    visible: centeredWallpaper.centeredWallpaperEnabled
                        && !GlobalStates.screenLocked
                        && (centeredWallpaper.centeredProgress < 1 || centeredWallpaper.centeredAnimating)
                    acceptedButtons: Qt.LeftButton
                    onClicked: GlobalStates.centeredWallpaperThumpRequested()
                }

                WidgetsLoader {
                    screen: bgRoot.screen
                    wallpaperItem: Collage.enabled && collageLoader.item ? collageLoader.item : wallpaper
                    wallpaperSafetyTriggered: bgRoot.wallpaperSafetyTriggered
                }
            }

            /* Multiple wallpapers editor */
            Loader {
                anchors.fill: parent
                active: Collage.enabled && !Config.options.background.widgetsLocked && !GlobalStates.screenLocked && !!collageLoader.item
                sourceComponent: MultipleWallsEditor {
                    collage: collageLoader.item
                }
            }

            /* Desktop menu */
            MouseArea {
                id: desktopRightClickArea
                anchors.fill: parent
                z: -2
                acceptedButtons: Qt.RightButton
                onClicked: (mouse) => {
                    GlobalStates.desktopMenuScreen = bgRoot.screen
                    GlobalStates.desktopMenuX = mouse.x
                    GlobalStates.desktopMenuY = mouse.y
                    GlobalStates.desktopMenuOpen = true
                }
            }
        }
    }
}
