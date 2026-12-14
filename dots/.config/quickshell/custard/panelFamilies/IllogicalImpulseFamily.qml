import QtQuick
import Quickshell

import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.ii.background
import qs.modules.ii.bar
import qs.modules.ii.cheatsheet
import qs.modules.ii.dock
import qs.modules.ii.equalizer
import qs.modules.ii.lock
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenDisplay
import qs.modules.ii.keycast
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.overview
import qs.modules.ii.polkit
import qs.modules.ii.settings
import qs.modules.ii.regionSelector
import qs.modules.ii.screenCorners
import qs.modules.ii.screenTranslator
import qs.modules.ii.screensaver
import qs.modules.ii.screenshotResult
import qs.modules.ii.sessionScreen
import qs.modules.ii.sidebarLeft
import qs.modules.ii.sidebarRight
import qs.modules.ii.overlay
import qs.modules.ii.verticalBar
import qs.modules.ii.wallpaperSelector
import qs.modules.ii.desktopMenu
import qs.modules.ii.dropover
import qs.modules.ii.frame

Scope {
    PanelLoader { extraCondition: !Config.options.bar.vertical; component: Bar {} }
    PanelLoader { component: BarPopupOverlay {} }
    PanelLoader { component: Background {} }
    PanelLoader { component: Cheatsheet {} }
    PanelLoader { extraCondition: Config.options.dock.enable; component: Dock {} }
    PanelLoader { component: EqualizerPopup {} }
    PanelLoader { component: Lock {} }
    PanelLoader { component: MediaControls {} }
    PanelLoader { component: NotificationPopup {} }
    PanelLoader { component: OnScreenDisplay {} }
    PanelLoader { extraCondition: Config.options.osk.keycastEnable && !GlobalStates.screenLocked; component: Keycast {} }
    PanelLoader { component: OnScreenKeyboard {} }
    PanelLoader { component: Overlay {} }
    PanelLoader { component: Overview {} }
    PanelLoader { component: Polkit {} }
    PanelLoader { component: RegionSelector {} }
    PanelLoader { component: ScreenCorners {} }
    PanelLoader { component: ScreenTranslator {} }
    // Ungated: the IPC handler must stay up so hypridle's `show` is a no-op
    // (Screensaver checks screensaver.enable) rather than an unknown target.
    PanelLoader { component: Screensaver {} }
    PanelLoader { component: ScreenshotResultPanel {} }
    PanelLoader { component: SessionScreen {} }
    PanelLoader { component: SidebarLeft {} }
    PanelLoader { component: SidebarRight {} }
    PanelLoader { extraCondition: Config.options.bar.vertical; component: VerticalBar {} }
    PanelLoader { component: WallpaperSelector {} }
    PanelLoader { component: Settings {} }
    PanelLoader { component: DesktopMenu {} }
    PanelLoader { extraCondition: GlobalStates.dropShelfOpen; component: DropShelfPanel {} }
    // Lives outside the shelf's loader so the key works while the shelf is closed,
    // including mid-drag: the shelf opens under the cursor to receive the drop.
    CompositorGlobalShortcut {
        name: "dropShelfSummon"
        description: "Summons the drop shelf at the cursor"
        onPressed: {
            if (GlobalStates.dropShelfOpen) GlobalStates.dropShelfOpen = false
            else DropShelf.summonAtCursor()
        }
    }
    PanelLoader { component: NiriBackdrop {} }
    // Its four edge windows also carry the dock and bar auto-hide hover strips.
    PanelLoader {
        extraCondition: Config.options.bar.showFrame || Config.options.bar.autoHide.enable
            || (Config.options.dock.enable && Config.options.dock.hoverToReveal)
        component: ScreenFrame {}
    }
}
