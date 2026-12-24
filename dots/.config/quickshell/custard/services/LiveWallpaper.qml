pragma Singleton

import qs.modules.common
import Quickshell
import QtQuick

/*
 * Play and pause for the live wallpaper, which Background.qml draws.
 *
 * `paused` is what was asked for. The background also pauses on its own while
 * the wallpaper is covered or the screen is locked; that does not show here.
 */
Singleton {
    id: root

    readonly property string path: Config.options?.background.wallpaperPath ?? ""
    readonly property bool available: Images.isVideo(root.path)
    property bool paused: false

    readonly property bool pauseOnBattery: Config.options?.background.liveWallpaper.pauseOnBattery ?? false
    readonly property real pauseBelowPercent: Config.options?.background.liveWallpaper.pauseBelowPercent ?? 0

    function toggle() { root.paused = !root.paused }

    // Policies: a laptop on battery has better things to do than loop a video
    readonly property bool shouldPauseForPower: root.available
        && Battery.available && !Battery.isPluggedIn
        && (root.pauseOnBattery
            || (root.pauseBelowPercent > 0 && Battery.percentage * 100 <= root.pauseBelowPercent))

    onShouldPauseForPowerChanged: root.paused = root.shouldPauseForPower
    // A newly picked video plays, whatever was asked of the last one
    onPathChanged: root.paused = root.shouldPauseForPower
}
