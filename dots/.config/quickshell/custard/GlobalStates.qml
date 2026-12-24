import qs.modules.common
import "modules/common/functions/bar_popup_slot.js" as BarPopupSlot
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    signal requestBluetoothDialog()
    property bool barOpen: true
    property bool barStyleEditorOpen: false
    // The style editor makes the bar's widgets inert, so a card already up
    // goes with it (BarPopupSlot refuses new claims while it is open).
    onBarStyleEditorOpenChanged: if (barStyleEditorOpen) vacateBarPopup()

    // The bar popup holding the one card BarPopupOverlay shows per screen. A
    // popup only asks for it; the rules live in bar_popup_slot.js.
    property var activeBarPopup: null

    function claimBarPopup(popup): bool {
        if (!popup) return false;
        const occupant = root.activeBarPopup;
        const verdict = BarPopupSlot.resolveClaim({
            editMode: root.barStyleEditorOpen,
            isOccupant: occupant === popup,
            occupantPresent: occupant !== null && occupant !== undefined,
            occupantPinned: occupant?.pinnedOpen ?? false,
            candidatePinned: popup.pinnedOpen ?? false,
        });
        if (verdict === BarPopupSlot.REFUSE) return false;
        if (verdict === BarPopupSlot.ALREADY) return true;

        // Tell the outgoing holder before the swap, so a neighbour lingering
        // on its hover grace collapses on the frame the pointer lands on the
        // new widget rather than 180ms later.
        if (occupant && occupant.releaseHoverHold)
            occupant.releaseHoverHold();
        root.activeBarPopup = popup;
        return true;
    }

    // Called by a popup destroyed under its own card (the tray empties), which
    // would otherwise strand the card with a live input mask, and by the
    // overlay once a card has finished exiting.
    function releaseBarPopup(popup) {
        if (root.activeBarPopup === popup)
            root.vacateBarPopup();
    }

    // Every path that empties the slot comes through here, so the occupant
    // always hears about it and drops a hover grace that was all it had left.
    function vacateBarPopup() {
        const occupant = root.activeBarPopup;
        root.activeBarPopup = null;
        if (occupant && occupant.releaseHoverHold)
            occupant.releaseHoverHold();
    }
    property bool crosshairOpen: false
    property bool equalizerOpen: false
    property bool sidebarLeftOpen: false
    // A left-sidebar page to show next ("phone"); SidebarLeftContent consumes
    // and clears it, so later opens keep whatever page the user left on.
    property string sidebarLeftTab: ""
    property bool sidebarRightOpen: false
    property bool mediaControlsOpen: false
    // The idle path: hypridle's listener blanks every screen, and the ladder
    // behind it (lock, DPMS, suspend) is meant to keep running underneath.
    property bool screensaverActive: false
    // The deliberate path: monitor names the user blacked out on purpose. Kept
    // apart from the flag above because only this one holds an idle inhibitor
    // (services/Idle.qml) - blanking a panel to work on another must not walk
    // the session into a lock, and going idle still must.
    property var screensaverScreens: []
    property bool osdBrightnessOpen: false
    property bool settingsOpen: false
    property bool osdVolumeOpen: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool regionToolbarAtTop: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool workspaceShowNumbers: false
    property var settingsTarget: null

    function openSettingsAt(pageId, label, section, subsection) {
        root.settingsOpen = true;
        Qt.callLater(() => {
            root.settingsTarget = { page: pageId, label: label ?? "", section: section ?? "", subsection: subsection ?? "" };
        });
    }
    property Item currentPageInstance: null
    property list<real> visualizerPoints: []
    property bool desktopWidgetKeyboardFocus: false
    property bool desktopMenuOpen: false
    property var desktopMenuScreen: null
    property real desktopMenuX: 0
    property real desktopMenuY: 0
    property string wallpaperSelectorTarget: "wallpaper"
    property bool dropShelfOpen: false
    property real dropShelfX: 0
    property real dropShelfY: 0
    property string osdIndicatorType: "volume"
    property bool barCenterOnly: false
    property int dashboardPage: 0
    property string dashboardGroup: ""
    property var frameHover: ({})
    function setFrameHover(screenName, side, hovered) {
        const key = `${screenName}:${side}`;
        if ((root.frameHover[key] ?? false) === hovered) return;
        const next = Object.assign({}, root.frameHover);
        next[key] = hovered;
        root.frameHover = next;
    }
    function isFrameHovered(screenName, side) {
        return root.frameHover[`${screenName}:${side}`] ?? false;
    }
    property bool diSessionOpen: false
    property int wallpapersAnimating: 0 // How many outputs are mid-transition
    property bool startupLockPending: true

    Timer {
        interval: 3000
        running: true
        onTriggered: root.startupLockPending = false
    }

    readonly property bool dynamicIslandEnabled: Config.options.bar.layouts.leftLayout.includes("dynamicIsland")
        || Config.options.bar.layouts.middleLayout.includes("dynamicIsland")
        || Config.options.bar.layouts.rightLayout.includes("dynamicIsland")

    signal centeredWallpaperThumpRequested()

    // Shared by desktop (Background) and lock screen (LockSurface) scroll-to-cycle
    readonly property var centeredShapeOptions: [
        "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
        "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
        "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
        "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
        "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
    ]
    function cycleCenteredWallpaperShape(direction) {
        const opts = root.centeredShapeOptions
        const i = opts.indexOf(Config.options.background.centeredWallpaperShape)
        Config.options.background.centeredWallpaperShape = opts[(i + direction + opts.length) % opts.length]
    }

    readonly property var hotCornerOptions: [
        { displayName: Translation.tr("None"),                  value: "none" },
        { displayName: Translation.tr("Left Sidebar"),           value: "sidebarLeftOpen" },
        { displayName: Translation.tr("Right Sidebar"),          value: "sidebarRightOpen" },
        { displayName: Translation.tr("Overview Launcher"),               value: "overviewOpen" },
        { displayName: Translation.tr("Wallpaper Selector"),     value: "wallpaperSelectorOpen" },
        { displayName: Translation.tr("Media Controls"),         value: "mediaControlsOpen" },
        { displayName: Translation.tr("Overlay"),                value: "overlayOpen" },
        { displayName: Translation.tr("ScreenShot Region"),        value: "regionSelectorOpen" },
        { displayName: Translation.tr("Screen Translator"),      value: "screenTranslatorOpen" },
        { displayName: Translation.tr("On-screen Keyboard"),     value: "oskOpen" },
        { displayName: Translation.tr("Session Menu"),           value: "sessionOpen" },
        { displayName: Translation.tr("Equalizer"),           value: "equalizerOpen" }
    ]

    function toggleState(name) {
        if (!name || name === "none") return;
        root[name] = !root[name];
    }
    
    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    Timer {
        id: barRefreshTimer
        interval: 200
        repeat: false
        onTriggered: {
            root.barOpen = true
        }
    }

    function refreshBar() {
        if (!root.barOpen) return;
        root.barOpen = false
        barRefreshTimer.restart()
    }

    CompositorGlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"
        onPressed: { root.superDown = true }
        onReleased: { root.superDown = false }
    }

    IpcHandler {
        target: "background"
        function toggleCenteredWallpaper(): void {
            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper
        }
    }

     CompositorGlobalShortcut {
        name: "centeredWallpaperToggle"
        description: "Toggles centered wallpaper"
        onPressed: {
            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper
        }
    }
}