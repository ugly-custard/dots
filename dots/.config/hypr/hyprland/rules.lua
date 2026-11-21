-- ######## Window rules ########

-- App to Workspace rule
hl.window_rule({ match = { class = "^(firefox|zen)$" }, workspace = "2" })
hl.window_rule({ match = { title = "^(Miru)$" }, workspace = "3" })
hl.window_rule({ match = { class = "^(codium-url-handler)$" }, workspace = "4" })
hl.window_rule({ match = { class = "^(codium)$" }, workspace = "4" })
hl.window_rule({ match = { class = "^(google-chrome)$" }, workspace = "5" })
hl.window_rule({ match = { class = "^(Postman)$" }, workspace = "5" })
hl.window_rule({ match = { initial_title = "^(ONLYOFFICE Desktop Editors)$" }, workspace = "5" })
hl.window_rule({ match = { initial_class = "^(vesktop)$" }, workspace = "6" })
hl.window_rule({ match = { title = "^(osu!)$" }, workspace = "7" })
hl.window_rule({ match = { class = "^(YouTube Music)$" }, workspace = "special:music" })

-- Disable blur for xwayland context menus
hl.window_rule({ match = { class = "^()$", title = "^()$" }, no_blur = true })

-- Disable blur for every window
hl.window_rule({ match = { class = ".*" }, no_blur = true })

-- ...except the shell's own translucent toplevels (e.g. the Settings window,
-- class org.quickshell). The catch-all above would otherwise leave sharp
-- wallpaper showing through them instead of the frosted look the panels have.
hl.window_rule({ match = { class = "^(org.quickshell)$" }, no_blur = false })

-- Floating
hl.window_rule({ match = { title = "^(Open File)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Open File)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Select a File)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Select a File)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" }, size = { "(monitor_w*0.60)", "(monitor_h*0.65)" } })
hl.window_rule({ match = { title = "^(Open Folder)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Open Folder)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Save As)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Save As)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Library)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Library)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(File Upload)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(File Upload)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(.*)(wants to save)$" }, center = true })
hl.window_rule({ match = { title = "^(.*)(wants to save)$" }, float = true })
hl.window_rule({ match = { title = "^(.*)(wants to open)$" }, center = true })
hl.window_rule({ match = { title = "^(.*)(wants to open)$" }, float = true })
hl.window_rule({ match = { class = "^(blueberry\\.py)$" }, float = true })
hl.window_rule({ match = { class = "^(guifetch)$" }, float = true }) -- FlafyDev/guifetch
hl.window_rule({ match = { class = "^(pavucontrol)$" }, float = true })
hl.window_rule({ match = { class = "^(pavucontrol)$" }, size = { "(monitor_w*0.45)", "(monitor_h*0.45)" } })
hl.window_rule({ match = { class = "^(pavucontrol)$" }, center = true })
hl.window_rule({ match = { class = "^(org.pulseaudio.pavucontrol)$" }, float = true })
hl.window_rule({ match = { class = "^(org.pulseaudio.pavucontrol)$" }, size = { "(monitor_w*0.45)", "(monitor_h*0.45)" } })
hl.window_rule({ match = { class = "^(org.pulseaudio.pavucontrol)$" }, center = true })
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, float = true })
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, size = { "(monitor_w*0.45)", "(monitor_h*0.45)" } })
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, center = true })
hl.window_rule({ match = { class = ".*plasmawindowed.*" }, float = true })
hl.window_rule({ match = { class = "kcm_.*" }, float = true })
hl.window_rule({ match = { class = ".*bluedevilwizard" }, float = true })
hl.window_rule({ match = { title = ".*Welcome" }, float = true })
hl.window_rule({ match = { title = "^(custard Settings)$" }, float = true })
hl.window_rule({ match = { title = ".*Shell conflicts.*" }, float = true })
hl.window_rule({ match = { class = "org.freedesktop.impl.portal.desktop.kde" }, float = true })
hl.window_rule({ match = { class = "org.freedesktop.impl.portal.desktop.kde" }, size = { "(monitor_w*0.60)", "(monitor_h*0.65)" } })
hl.window_rule({ match = { class = "^(Zotero)$" }, float = true })
hl.window_rule({ match = { class = "^(Zotero)$" }, size = { "(monitor_w*0.45)", "(monitor_h*0.45)" } })

-- Move
-- kde-material-you-colors spawns a window when changing dark/light theme. This is to make sure it doesn't interfere at all.
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, float = true })
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, no_initial_focus = true })
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, move = { 999999, 999999 } })
-- stupid dolphin copy
hl.window_rule({ match = { title = "^(Copying — Dolphin)$" }, move = { 40, 80 } })
-- The wallpaper compatibility scanner (qs -p we_compat_scan.qml) needs a
-- MAPPED window - `rendered` is its whole instrument and an unmapped surface
-- never produces a frame - but it is not for the user to see. Without a rule
-- Hyprland tiles it into the active workspace and focuses it on every spawn
-- and respawn, once per broken wallpaper. Float it, deny initial focus, and
-- park it offscreen (same shape as plasma-changeicons above) so it stays
-- mapped but out of the way.
hl.window_rule({ match = { title = "^(Wallpaper compatibility scan)$" }, float = true })
hl.window_rule({ match = { title = "^(Wallpaper compatibility scan)$" }, no_initial_focus = true })
hl.window_rule({ match = { title = "^(Wallpaper compatibility scan)$" }, move = { 999999, 999999 } })

-- Tiling
hl.window_rule({ match = { class = "^dev\\.warp\\.Warp$" }, tile = true })

-- Picture-in-Picture
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, keep_aspect_ratio = true })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, move = { "(monitor_w*0.73)", "(monitor_h*0.72)" } })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, size = { "(monitor_w*0.25)", "(monitor_h*0.25)" } })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, pin = true })

-- Screen sharing
hl.window_rule({ match = { title = ".*is sharing (a window|your screen).*" }, float = true })
hl.window_rule({ match = { title = ".*is sharing (a window|your screen).*" }, pin = true })
hl.window_rule({ match = { title = ".*is sharing (a window|your screen).*" }, move = { "(monitor_w*.5-window_w*.5)", "(monitor_h-window_h-12)" } })

-- --- Tearing ---
hl.window_rule({ match = { title = ".*\\.exe" }, immediate = true })
hl.window_rule({ match = { title = ".*minecraft.*" }, immediate = true })
hl.window_rule({ match = { class = "^(steam_app).*" }, immediate = true })

-- No shadow for tiled windows
hl.window_rule({ match = { float = 0 }, no_shadow = true })

-- ######## Workspace rules ########
hl.workspace_rule({ workspace = "special:scratchpad", on_created_empty = "kitty", gaps_out = 30 })
hl.workspace_rule({
    workspace = "special:music",
    on_created_empty = "youtube-music --enable-features=UseOzonePlatform --enable-features=WaylandWindowDecorations --ozone-platform=wayland",
    gaps_out = 80,
})
hl.workspace_rule({ workspace = "1", layout = "scrolling" })
hl.workspace_rule({ workspace = "special:scratchpad", layout = "scrolling" })

-- ######## Layer rules ########
hl.layer_rule({ match = { namespace = ".*" }, xray = false })
hl.layer_rule({ match = { namespace = "walker" }, no_anim = true })
hl.layer_rule({ match = { namespace = "selection" }, no_anim = true })
hl.layer_rule({ match = { namespace = "overview" }, no_anim = true })
-- The frame bands stay mapped and only change colour; no map animation.
hl.layer_rule({ match = { namespace = "quickshell:screenframe" }, no_anim = true })
hl.layer_rule({ match = { namespace = "anyrun" }, no_anim = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, no_anim = true })
hl.layer_rule({ match = { namespace = "osk" }, no_anim = true })
hl.layer_rule({ match = { namespace = "hyprpicker" }, no_anim = true })

hl.layer_rule({ match = { namespace = "noanim" }, no_anim = true })
hl.layer_rule({ match = { namespace = "gtk-layer-shell" }, blur = true })
hl.layer_rule({ match = { namespace = "gtk-layer-shell" }, ignore_alpha = 0 })
hl.layer_rule({ match = { namespace = "launcher" }, blur = true })
hl.layer_rule({ match = { namespace = "launcher" }, ignore_alpha = 0.5 })
hl.layer_rule({ match = { namespace = "notifications" }, blur = true })
hl.layer_rule({ match = { namespace = "notifications" }, ignore_alpha = 0.69 })
hl.layer_rule({ match = { namespace = "logout_dialog" }, blur = true }) -- wlogout

-- ags
hl.layer_rule({ match = { namespace = "sideleft.*" }, animation = "slide left" })
hl.layer_rule({ match = { namespace = "sideright.*" }, animation = "slide right" })
hl.layer_rule({ match = { namespace = "session[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "bar[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "bar[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "barcorner.*" }, blur = true })
hl.layer_rule({ match = { namespace = "barcorner.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "dock[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "dock[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "indicator.*" }, blur = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "overview[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "overview[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "cheatsheet[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "cheatsheet[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "sideright[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "sideright[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "sideleft[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "sideleft[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "indicator.*" }, blur = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "osk[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "osk[0-9]*" }, ignore_alpha = 0.6 })

-- Quickshell
-- Quickshell: custard
hl.layer_rule({ match = { namespace = "quickshell:.*" }, blur_popups = true })
hl.layer_rule({ match = { namespace = "quickshell:.*" }, blur = true })
hl.layer_rule({ match = { namespace = "quickshell:.*" }, ignore_alpha = 0.79 })
hl.layer_rule({ match = { namespace = "quickshell:bar" }, animation = "slide" })
hl.layer_rule({ match = { namespace = "quickshell:actionCenter" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:cheatsheet" }, animation = "slide bottom" })
-- The Modes & Routines manager and its start/end banner: the shell animates
-- both itself (a scale/opacity entrance on the card), so the compositor's
-- map animation stays out.
hl.layer_rule({ match = { namespace = "quickshell:modes" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:modeFlashPopup" }, no_anim = true })
-- The subject selector: a full-screen surface that opens and closes on a
-- button, so a map animation on something this size reads as the desktop
-- lurching.
hl.layer_rule({ match = { namespace = "quickshell:clockDepthSelect" }, no_anim = true })
-- Bare `slide`, like the bar above: the compositor slides toward whichever
-- edge the surface is anchored to, so the dock's exit and entry follow its
-- configured edge. Naming the edge here pinned it to the bottom, and a top
-- dock then slid downward, into the screen, to leave.
hl.layer_rule({ match = { namespace = "quickshell:dock" }, animation = "slide" })
-- Edit Mode's chrome: another full-screen surface that is transparent
-- everywhere except two opaque toolbars, because the desktop it frames is the
-- real one underneath it. Under a low catch-all threshold its transparent
-- pixels clear the threshold and the compositor
-- is asked to blur the whole screen - answered the other way round, because the
-- toolbar bodies are m3surfaceContainer and therefore fully opaque: at
-- ignore_alpha = 1 the bodies are the only thing blurred, and their shadows and
-- everything else on the surface are left alone. That is the treatment
-- quickshell:overlay and quickshell:recordingRegion already carry for this
-- shape. The surface is created and destroyed by a toggle, so a map animation
-- on something screen-sized reads as the desktop lurching.
hl.layer_rule({ match = { namespace = "quickshell:editMode" }, ignore_alpha = 1 })
hl.layer_rule({ match = { namespace = "quickshell:editMode" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:screenCorners" }, animation = "popin 120%" })
hl.layer_rule({ match = { namespace = "quickshell:lockWindowPusher" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:notificationPopup" }, animation = "fade" })
hl.layer_rule({ match = { namespace = "quickshell:overlay" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:overlay" }, ignore_alpha = 1 })
-- The overview owns its own entrance and exit in QML (Overview.qml: the
-- card unfurls from its top edge on one scalar, and the window outlives
-- the open flag by exactly that exit animation). A compositor map
-- animation on top of it would animate the whole screen-sized surface
-- underneath the card that is already animating, so the layerrule stays
-- off. Removing this line does not give the overview an animation - it
-- gives it two, one of them the desktop lurching.
hl.layer_rule({ match = { namespace = "quickshell:overview" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:osk" }, animation = "slide bottom" })
hl.layer_rule({ match = { namespace = "quickshell:polkit" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:popup" }, xray = false }) -- No weird color for bar tooltips (this in theory should suffice)
hl.layer_rule({ match = { namespace = "quickshell:popup" }, ignore_alpha = 1 }) -- No weird color for bar tooltips (but somehow this is necessary)
hl.layer_rule({ match = { namespace = "quickshell:mediaControls" }, ignore_alpha = 1 }) -- Same as above
hl.layer_rule({ match = { namespace = "quickshell:reloadPopup" }, animation = "slide" })
-- The recording controls are a small toolbar in a window that is mostly
-- transparent: the extra room is for the toolbar's own shadow. The
-- catch-all above blurs anything over its alpha threshold, which frosts that shadow
-- into a haze the size of the window. Same treatment as the popup and
-- overlay surfaces, and for the same reason.
hl.layer_rule({ match = { namespace = "quickshell:recordingRegion" }, ignore_alpha = 1 })
hl.layer_rule({ match = { namespace = "quickshell:recordingRegion" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:regionSelector" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:screenshot" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:session" }, blur = true })
hl.layer_rule({ match = { namespace = "quickshell:session" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:session" }, ignore_alpha = 0 })
-- The sidebars' surfaces stay mapped and the panels slide in QML (EdgeSlide,
-- on tiers pinned to the layersIn/layersOut this used to draw), so there is
-- no map to animate. The slide rules these replaced fired only on map, which
-- on a persistent surface is once, at startup, on an empty window.
hl.layer_rule({ match = { namespace = "quickshell:sidebarRight" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:sidebarLeft" }, no_anim = true })
-- The wallpaper layer is opaque edge to edge, so the catch-all blur above
-- bought nothing there - and cost a fullscreen three-pass blur on every frame
-- the desktop widgets changed it. With the Visualizer running that was every
-- frame: GPU 81% with this rule absent, 62% with it (measured live, music
-- playing, 5120x1440).
hl.layer_rule({ match = { namespace = "quickshell:background" }, blur = false })
hl.layer_rule({ match = { namespace = "quickshell:verticalBar" }, animation = "slide" })
hl.layer_rule({ match = { namespace = "quickshell:osk" }, order = -1 })
-- Quickshell: waffles
hl.layer_rule({ match = { namespace = "quickshell:wallpaperSelector" }, animation = "slide top" })
hl.layer_rule({ match = { namespace = "quickshell:wNotificationCenter" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:wOnScreenDisplay" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:wStartMenu" }, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell:wTaskView" }, ignore_alpha = 0 })
hl.layer_rule({ match = { namespace = "quickshell:wTaskView" }, no_anim = true })

-- Launchers need to be FAST
hl.layer_rule({ match = { namespace = "gtk4-layer-shell" }, no_anim = true })
