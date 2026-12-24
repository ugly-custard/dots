//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QT_LOGGING_RULES=qt.text.font.db.info=false
// On NVIDIA/Wayland Qt otherwise picks the basic render loop (QML on the GUI
// thread), which lets a GPU-saturating process block the shell for seconds.
//@ pragma Env QSG_RENDER_LOOP=threaded
// Qt's own order. Left unset, the first video makes Qt open every GPU API on
// the machine from the GUI thread, which can take most of a second on NVIDIA.
//@ pragma Env QT_FFMPEG_DECODING_HW_DEVICE_TYPES=cuda,vaapi
//@ pragma Env QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=cuda,vaapi
// Remove two slashes below and adjust the value to change the UI scale
////@ pragma Env QT_SCALE_FACTOR=1
import "modules/common"
import "services"
import "panelFamilies"
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    ReloadPopup {}

    // Keep the recorder service alive: its replay daemon, IPC handler and
    // global shortcuts must exist even before any UI references it.
    readonly property var _screenRecord: ScreenRecord
    readonly property var _gameDetector: Config.ready && WM.compositor === "hyprland" ? GameDetector : null

    Process {
        id: autostartProc
        command: ["python3", `${Directories.scriptPath}/hyprland/autostart.py`]
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (!Config.ready) return

            if (WM.compositor === "niri") {
                Config.options.background.lockWall = ""
                Config.options.overview.enable = false
            }

            if (Config.options.hyprland.autostartApps.enable &&
                Config.options.hyprland.autostartApps.apps.length > 0) {
                autostartProc.running = true
            }

            // Gated here, not in onCompleted: before the file loads every
            // option still reads its default.
            if (Config.options.sidebar.football.enable)
                Football.load()
            if (Config.options.sidebar.media.showLyrics || Config.options.bar.media.showLyrics)
                LyricsService.restartLyrics()
        }
    }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        FirstRunExperience.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        Updates.load()
        Idle.load()
    }
    
    PanelFamilyLoader {
        identifier: "ii"
        component: IllogicalImpulseFamily {}
    }

    component PanelFamilyLoader: LazyLoader {
        required property string identifier
        active: Config.ready && Config.options.panelFamily === identifier
    }
}