pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.widgets
import "bar_popup_unroll.js" as BarPopupUnroll

// One layer surface per screen, hosting the single card every bar popup morphs
// (from ImI). The surface never moves or resizes: on a layer-shell surface
// position *is* `margins`, so sliding a popup along the bar would reconfigure
// its surface every frame. The card carries all the motion, and
// `mask: Region { item: card }` keeps the rest of the screen click-through - a
// 0x0 card builds an empty input region, which Qt reads as fully transparent
// for input.
Scope {
    id: overlayScope

    component Fillet: Shape {
        id: fillet
        property real r: 0
        property bool flipH: false
        property bool flipV: false
        property color fillColor: "transparent"
        width: r
        height: r
        visible: r > 0
        layer.enabled: true
        layer.samples: 4
        transform: Scale {
            origin.x: fillet.width / 2
            origin.y: fillet.height / 2
            xScale: fillet.flipH ? -1 : 1
            yScale: fillet.flipV ? -1 : 1
        }
        ShapePath {
            fillColor: fillet.fillColor
            strokeWidth: -1
            startX: fillet.r
            startY: fillet.r
            PathLine { x: 0; y: fillet.r }
            PathArc {
                x: fillet.r
                y: 0
                radiusX: fillet.r
                radiusY: fillet.r
                direction: PathArc.Counterclockwise
            }
            PathLine { x: fillet.r; y: fillet.r }
        }
    }

    Variants {
        // Same screen set as the bar: the vertical bar loads the same widget
        // files, so one overlay serves either orientation.
        model: {
            const screens = Quickshell.screens;
            const list = Config.options.bar.screenList;
            if (!list || list.length === 0)
                return screens;
            return screens.filter(screen => list.includes(screen.name));
        }

        PanelWindow {
            id: overlayWindow
            required property ShellScreen modelData

            screen: modelData
            color: "transparent"
            // Mapped only while it has something to show: a screen-sized
            // Overlay surface left mapped is composited over every fullscreen
            // window for the whole session. It outlasts the exit because the
            // popup's content is reparented into this window while it shows,
            // so the window may only go once finishExit() has released it.
            // It reads the card's INPUTS, never its drawn size: the card's
            // across-the-bar coordinate is derived from the window's size, and
            // reading it here would loop through this very property.
            visible: overlayWindow.current !== null
                || overlayWindow.outgoing !== null
                || overlayWindow.exiting
                || card.openProgress > 0
                || card.width > 0
                || card.openHeight > 0
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            // Blurred through the card's region only (rules.lua turns the
            // layer blur off for it), so the shadow and the transparent rest
            // of the screen are left alone.
            WlrLayershell.namespace: "quickshell:barPopup"
            WlrLayershell.layer: WlrLayer.Overlay

            mask: Region {
                item: card
            }

            WindowBlurRegion {
                targetWindow: overlayWindow
                region: Region {
                    item: card
                    topLeftRadius: card.topLeftRadius
                    topRightRadius: card.topRightRadius
                    bottomLeftRadius: card.bottomLeftRadius
                    bottomRightRadius: card.bottomRightRadius
                }
            }

            // The popup the card is showing or morphing to, and the one still
            // fading out inside it. Never more than two content trees at once.
            property var current: null
            property var outgoing: null
            property bool exiting: false
            // Where along the bar the card collapses to on exit, remembered
            // because the owning popup may be destroyed by the time it runs.
            property var exitAnchor: null
            readonly property bool morphing: card.alongBarAnim.running || card.widthAnim.running
                || card.heightAnim.running || card.openAnim.running

            readonly property var requested: {
                const popup = GlobalStates.activeBarPopup;
                if (!popup || !popup.popupVisible) return null;
                if (popup.hoverTarget?.QsWindow?.window?.screen !== overlayWindow.modelData) return null;
                return popup;
            }

            onRequestedChanged: {
                if (requested) takeOver(requested);
                else beginExit();
            }

            readonly property string barEdge: {
                if (!Config.options.bar.vertical)
                    return Config.options.bar.bottom ? "bottom" : "top";
                return Config.options.bar.bottom ? "right" : "left";
            }
            // No sensible interpolation between "below the top edge" and
            // "right of the left edge": an orientation change idles the card.
            onBarEdgeChanged: overlayWindow.finishExit()
            readonly property bool barVertical: Config.options.bar.vertical
            readonly property real barThickness: overlayWindow.barVertical
                ? Appearance.sizes.verticalBarWidth
                : Appearance.sizes.barHeight

            // pC's "morph" tooltip style: the card is fused to the hovered
            // widget's group - flush against it, the group's corners squared
            // where the card covers them and fillets where it does not.
            readonly property bool morph: Config.options.bar.tooltips.style === "morph"
            readonly property real filletRadius: 10
            function findGroup(item) {
                let p = item;
                while (p) {
                    if (p.morphEdge !== undefined) return p;
                    p = p.parent;
                }
                return null;
            }
            // The fused group and its box in this window, both taken up in
            // retarget(): mapped coordinates are not reactive, and a bound
            // group looped through the morphEdge the Bindings below write.
            property Item group: null
            property var groupBox: null
            readonly property bool fused: overlayWindow.groupBox !== null

            // Bar items' coordinates on the screen. The bar window can sit off
            // its edge (a floating bar's margins), so add its own origin.
            function toScreen(item, x, y) {
                const win = item.QsWindow.window;
                const p = item.QsWindow.mapFromItem(item, x, y);
                const ox = win.anchors.left ? win.margins.left : overlayWindow.width - win.width - win.margins.right;
                const oy = win.anchors.top ? win.margins.top : overlayWindow.height - win.height - win.margins.bottom;
                return Qt.point(p.x + ox, p.y + oy);
            }

            // Edge of whatever the card sits against, measured from the bar's
            // screen edge.
            readonly property real barInner: {
                const b = overlayWindow.groupBox;
                if (!b) return overlayWindow.barThickness;
                switch (overlayWindow.barEdge) {
                case "top": return b.y + b.height;
                case "bottom": return overlayWindow.height - b.y;
                case "left": return b.x + b.width;
                default: return overlayWindow.width - b.x;
                }
            }

            // The fused group's span relative to the card's live position, so
            // the fillets and squared corners track the card as it slides.
            readonly property real boxStart: !overlayWindow.groupBox ? 0
                : overlayWindow.barVertical ? overlayWindow.groupBox.y - card.y : overlayWindow.groupBox.x - card.x
            readonly property real boxEnd: !overlayWindow.groupBox ? 0
                : overlayWindow.boxStart + (overlayWindow.barVertical ? overlayWindow.groupBox.height : overlayWindow.groupBox.width)
            readonly property real cardExtent: overlayWindow.barVertical ? card.height : card.width
            function filletSpec(isStart) {
                const d = isStart ? overlayWindow.boxStart : overlayWindow.boxEnd - overlayWindow.cardExtent;
                const wide = isStart ? d > 0 : d < 0;
                const r = overlayWindow.fused ? Math.min(overlayWindow.filletRadius, Math.abs(d)) : 0;
                const edge = overlayWindow.barEdge;
                const sideDir = isStart ? -1 : 1;
                const alongCorner = isStart ? (wide ? d : 0) : (wide ? overlayWindow.boxEnd : overlayWindow.cardExtent);
                let cx, cy, sx, sy;
                if (!overlayWindow.barVertical) {
                    cx = alongCorner;
                    cy = edge === "top" ? 0 : card.height;
                    sx = sideDir;
                    sy = edge === "top" ? (wide ? -1 : 1) : (wide ? 1 : -1);
                } else {
                    cy = alongCorner;
                    cx = edge === "left" ? 0 : card.width;
                    sy = sideDir;
                    sx = edge === "left" ? (wide ? -1 : 1) : (wide ? 1 : -1);
                }
                return { r: r, x: cx + (sx < 0 ? -r : 0), y: cy + (sy < 0 ? -r : 0), flipH: sx > 0, flipV: sy > 0 };
            }
            function flat(corner) {
                if (!overlayWindow.fused) return false;
                const e = overlayWindow.barEdge;
                const s = overlayWindow.boxStart <= 0, n = overlayWindow.boxEnd >= overlayWindow.cardExtent;
                if (e === "top") return (corner === "tl" && s) || (corner === "tr" && n);
                if (e === "bottom") return (corner === "bl" && s) || (corner === "br" && n);
                if (e === "left") return (corner === "tl" && s) || (corner === "bl" && n);
                return (corner === "tr" && s) || (corner === "br" && n);
            }
            readonly property bool groupFused: overlayWindow.fused && !overlayWindow.exiting && card.height > 0
            Binding {
                target: overlayWindow.group
                property: "morphEdge"
                value: ({ top: "bottom", bottom: "top", left: "right", right: "left" })[overlayWindow.barEdge]
                when: overlayWindow.groupFused
            }
            Binding {
                target: overlayWindow.group
                property: "morphStartFlat"
                value: overlayWindow.boxStart >= 0
                when: overlayWindow.groupFused
            }
            Binding {
                target: overlayWindow.group
                property: "morphEndFlat"
                value: overlayWindow.boxEnd <= overlayWindow.cardExtent
                when: overlayWindow.groupFused
            }

            function takeOver(popup) {
                exitTimer.stop();
                overlayWindow.exiting = false;
                // An exit disables the leaving content; a re-hover of the very
                // widget the card was leaving hands its controls back.
                if (overlayWindow.current?.contentItem)
                    overlayWindow.current.contentItem.enabled = true;

                if (overlayWindow.current === popup) {
                    sinkFade.stop();
                    if (popup.contentItem) popup.contentItem.opacity = 1;
                    retargetTimer.restart();
                    return;
                }

                // A third takeover before the second cross-fade finished would
                // leave a tree parented with nothing left to unparent it.
                if (overlayWindow.outgoing && overlayWindow.outgoing !== popup)
                    overlayWindow.release(overlayWindow.outgoing);
                overlayWindow.outgoing = null;

                const previous = overlayWindow.current;
                if (previous) previous.popupHovered = false;
                overlayWindow.current = popup;

                if (previous && previous !== popup && previous.contentItem) {
                    overlayWindow.outgoing = previous;
                    // The outgoing tree fades as a picture, not a control: a
                    // click mid-morph is aimed at the content the pointer moved
                    // toward. It holds still pinned top-left in its own host
                    // under the arriving one, with its own padding, so it
                    // neither shows its middle band as the slot shrinks nor
                    // jumps by the padding difference on the first frame.
                    previous.contentItem.enabled = false;
                    const leaving = previous.contentItem;
                    leaving.anchors.centerIn = null;
                    leaving.parent = leaveHost;
                    leaving.anchors.top = leaveHost.top;
                    leaving.anchors.left = leaveHost.left;
                    contentExit.target = leaving;
                    contentExit.restart();
                }

                const arriving = popup.contentItem;
                const fresh = card.width <= 0 || card.openHeight <= 0;
                if (arriving) {
                    arriving.parent = contentSlot;
                    arriving.anchors.centerIn = contentSlot;
                    arriving.enabled = true;
                    arriving.opacity = 0;
                    contentEnter.stop();
                    contentEnter.item = arriving;
                    contentEnter.restart();
                }
                popup.surfaceWindow = overlayWindow;
                popup.popupHovered = cardHover.hovered;

                if (fresh) overlayWindow.park();
                retargetTimer.restart();
            }

            // The incoming content's implicit size is not readable until it has
            // been parented into a window and polished, so the first correct
            // target is one frame away.
            function retarget() {
                if (overlayWindow.exiting) return;
                const popup = overlayWindow.current;
                const content = popup?.contentItem;
                const target = popup?.hoverTarget;
                if (!content || !target?.QsWindow?.window) return;

                overlayWindow.group = overlayWindow.morph ? overlayWindow.findGroup(target) : null;
                const box = overlayWindow.group?.box ?? null;
                if (box && box.QsWindow?.window) {
                    const p = overlayWindow.toScreen(box, 0, 0);
                    overlayWindow.groupBox = { x: p.x, y: p.y, width: box.width, height: box.height };
                } else {
                    overlayWindow.groupBox = null;
                }

                const margin = Appearance.sizes.elevationMargin;
                const cardWidth = content.implicitWidth + popup.contentPadding * 2;
                const cardHeight = content.implicitHeight + popup.contentPadding * 2;
                const size = overlayWindow.barVertical ? cardHeight : cardWidth;
                const screenLength = overlayWindow.barVertical ? overlayWindow.height : overlayWindow.width;

                // The clamp reads the SETTLED size, never the animating one.
                if (overlayWindow.fused) {
                    // Snapped flush to the screen end when the group is within
                    // reach of it, so the fused card never leaves a sliver.
                    const b = overlayWindow.groupBox;
                    const start = overlayWindow.barVertical ? b.y : b.x;
                    const length = overlayWindow.barVertical ? b.height : b.width;
                    const snap = 10 + overlayWindow.filletRadius * 2;
                    const lo = start < snap ? start : 10;
                    const hi = screenLength - start - length < snap ? start + length - size : screenLength - size - 10;
                    card.alongBar = Math.max(lo, Math.min(start + length / 2 - size / 2, hi));
                } else {
                    const base = overlayWindow.barVertical
                        ? overlayWindow.toScreen(target, 0, (target.height - cardHeight) / 2).y
                        : overlayWindow.toScreen(target, (target.width - cardWidth) / 2, 0).x;
                    const hi = screenLength - size - margin - (overlayWindow.barVertical ? 15 : 10);
                    card.alongBar = Math.max(margin, Math.min(base, hi));
                }

                card.width = cardWidth;
                card.openHeight = cardHeight;
                card.heroHeight = BarPopupUnroll.heroSectionHeight(content.children, popup.contentPadding);
                // Written last: the hero and full height it interpolates between
                // must be the arriving popup's first. Writing 1 while it is
                // already 1 is not a restart.
                card.openProgress = 1;
                overlayWindow.exitAnchor = overlayWindow.anchorAlongBar();
            }

            // The point ALONG the bar the card parks at, centred on its widget.
            function anchorAlongBar() {
                const popup = overlayWindow.current ?? overlayWindow.outgoing;
                const target = popup?.hoverTarget;
                if (!target?.QsWindow?.window) return overlayWindow.exitAnchor;
                const centre = overlayWindow.toScreen(target, target.width / 2, target.height / 2);
                return (overlayWindow.barVertical ? centre.y : centre.x) - card.parkedSize / 2;
            }

            function park() {
                const anchor = overlayWindow.anchorAlongBar();
                if (anchor === null || anchor === undefined) return;
                card.animate = false;
                card.openProgress = 0;
                card.heroHeight = 0;
                card.openHeight = card.parkedSize;
                card.width = card.parkedSize;
                card.alongBar = anchor;
                card.animate = true;
                overlayWindow.exitAnchor = anchor;
            }

            // Shrink toward the owning widget and fade on the one scalar, then
            // collapse: an opacity-0 card still publishes its input region.
            // The content vanishes in place as the sink starts, so the
            // shrinking clip has little left to crop.
            function beginExit() {
                if (overlayWindow.exiting) return;
                // Already idle; finishExit() vacating the slot re-enters here.
                if (card.width <= 0 && card.openHeight <= 0) {
                    if (overlayWindow.current || overlayWindow.outgoing) overlayWindow.finishExit();
                    return;
                }
                const anchor = overlayWindow.anchorAlongBar();
                if (anchor === null || anchor === undefined) {
                    overlayWindow.finishExit();
                    return;
                }
                // Before the progress write: the rest height becomes the parked
                // square's here, which changes nothing at progress 1.
                overlayWindow.exiting = true;
                const content = overlayWindow.current?.contentItem ?? null;
                if (content) {
                    content.enabled = false;
                    sinkFade.stop();
                    sinkFade.target = content;
                    sinkFade.restart();
                }
                card.alongBar = anchor;
                card.width = card.parkedSize;
                card.openProgress = 0;
                exitTimer.restart();
            }

            function finishExit() {
                exitTimer.stop();
                contentEnter.stop();
                contentExit.stop();
                sinkFade.stop();

                const leaving = overlayWindow.current;
                overlayWindow.release(overlayWindow.outgoing);
                overlayWindow.release(leaving);
                overlayWindow.outgoing = null;
                overlayWindow.current = null;
                overlayWindow.exiting = false;
                overlayWindow.groupBox = null;
                overlayWindow.group = null;

                card.animate = false;
                card.openProgress = 0;
                card.heroHeight = 0;
                card.openHeight = 0;
                card.width = 0;
                card.animate = true;

                if (leaving)
                    GlobalStates.releaseBarPopup(leaving);
            }

            function release(popup) {
                if (!popup) return;
                // Before the reparent: setParentItem() re-evaluates every
                // binding that read the old window while the item is mid-
                // teardown, and a tray menu anchored to it segfaults there.
                popup.aboutToRelease();
                const content = popup.contentItem;
                if (content) {
                    content.anchors.centerIn = undefined;
                    content.anchors.top = undefined;
                    content.anchors.left = undefined;
                    content.parent = null;
                    content.opacity = 1;
                    content.enabled = true;
                }
                popup.popupHovered = false;
                if (popup.surfaceWindow === overlayWindow) popup.surfaceWindow = null;
            }

            Timer {
                id: retargetTimer
                interval: 0
                onTriggered: overlayWindow.retarget()
            }

            // The driver's own tier: a Timer is not covered by a Behavior's
            // scaled duration, so the motion multiplier reaches it here.
            Timer {
                id: exitTimer
                interval: Appearance.animation.elementMove.duration
                onTriggered: overlayWindow.finishExit()
            }

            // Outside-click dismissal for pinned popups. Armed only once the
            // card has stopped moving at full size: Hyprland classifies a click
            // by the surface's input region, which is the card, so a grab armed
            // while it is still the parked square reads the next click anywhere
            // as outside.
            HyprlandFocusGrab {
                active: !!overlayWindow.current?.pinnedOpen
                    && !overlayWindow.exiting
                    && !overlayWindow.morphing
                    && card.width > Appearance.sizes.elevationMargin * 2
                windows: [
                    overlayWindow,
                    overlayWindow.current?.hoverTarget?.QsWindow?.window,
                    ...(overlayWindow.current?.extraGrabWindows ?? [])
                ].filter(window => window)
                onCleared: overlayWindow.current?.dismissRequested()
            }

            // The content can change size while shown (the clock ticking a row
            // in). One-off changes defer a tick so a burst settles into one
            // retarget; a popup animating its own size is followed on the spot.
            Connections {
                target: overlayWindow.current?.contentItem ?? null
                ignoreUnknownSignals: true
                function onImplicitWidthChanged() { overlayWindow.retargetNow() }
                function onImplicitHeightChanged() { overlayWindow.retargetNow() }
            }
            function retargetNow() {
                if (overlayWindow.current?.contentDrivesSize) overlayWindow.retarget();
                else retargetTimer.restart();
            }

            // A layer window that has just gone visible reports a placeholder
            // size until its configure lands; the clamp reads it, so run again.
            onWidthChanged: if (overlayWindow.current) overlayWindow.retarget()
            onHeightChanged: if (overlayWindow.current) overlayWindow.retarget()

            // The pause is the outgoing content's whole fade, so the two trees
            // are never both legible.
            SequentialAnimation {
                id: contentEnter
                property Item item: null
                PauseAnimation {
                    duration: Appearance.animation.elementMoveExit.duration
                }
                NumberAnimation {
                    target: contentEnter.item
                    property: "opacity"
                    to: 1
                    duration: Appearance.animation.elementMoveEnter.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                }
            }

            NumberAnimation {
                id: contentExit
                property: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedAccel
                onFinished: {
                    const leaving = overlayWindow.outgoing;
                    if (leaving && leaving.contentItem === contentExit.target) {
                        overlayWindow.release(leaving);
                        overlayWindow.outgoing = null;
                    }
                }
            }

            NumberAnimation {
                id: sinkFade
                property: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }

            StyledRectangularShadow {
                target: card
                visible: card.visible && !overlayWindow.fused
                opacity: card.opacity
                // A cached shadow re-renders its texture on every size change.
                cached: !overlayWindow.morphing
            }

            Rectangle {
                id: card
                // Gates the Behaviors so the card can be placed instantly when
                // there is no previous geometry to travel from.
                property bool animate: true

                // THE driver: one 0 -> 1 scalar the fade and the unroll both
                // ride, so they cannot disagree about where the card is.
                property real openProgress: 0
                // Assigned by retarget(), a turn of the event loop behind the
                // takeover: an unparented tree's implicit size is stale.
                property real openHeight: 0
                property real heroHeight: 0
                readonly property real parkedSize: Appearance.sizes.elevationMargin * 2
                // The only travel; the across-the-bar coordinate is derived.
                property real alongBar: 0

                width: 0
                height: BarPopupUnroll.cardHeight(card.openHeight, card.heroHeight,
                    card.parkedSize, overlayWindow.exiting, card.openProgress)
                // Bindings: on the bottom and right edges the bar-adjacent
                // coordinate is a function of the animating size, so deriving
                // it keeps the card's edge where its content is.
                readonly property real offBar: overlayWindow.fused ? 0 : Appearance.sizes.elevationMargin
                x: overlayWindow.barVertical
                    ? (overlayWindow.barEdge === "right"
                        ? overlayWindow.width - overlayWindow.barInner - card.offBar - card.width
                        : overlayWindow.barInner + card.offBar)
                    : card.alongBar
                y: overlayWindow.barVertical
                    ? card.alongBar
                    : (overlayWindow.barEdge === "bottom"
                        ? overlayWindow.height - overlayWindow.barInner - card.offBar - card.height
                        : overlayWindow.barInner + card.offBar)
                // Clamped: the spatial tier overshoots, an alpha cannot.
                opacity: Math.max(0, Math.min(1, card.openProgress))
                visible: width > 0 && height > 0

                color: Appearance.colors.colUiPopupBackground
                radius: Appearance.rounding.large + 5
                topLeftRadius: overlayWindow.flat("tl") ? 0 : radius
                topRightRadius: overlayWindow.flat("tr") ? 0 : radius
                bottomLeftRadius: overlayWindow.flat("bl") ? 0 : radius
                bottomRightRadius: overlayWindow.flat("br") ? 0 : radius
                border.width: overlayWindow.fused ? 0 : 1
                border.color: Appearance.colors.colLayer0Border

                WindowGlass {
                    anchors.fill: parent
                    cardRadius: card.radius
                    topLeftRadius: card.topLeftRadius
                    topRightRadius: card.topRightRadius
                    bottomLeftRadius: card.bottomLeftRadius
                    bottomRightRadius: card.bottomRightRadius
                    tint: card.color
                }

                // Named so `morphing` can ask whether the card is travelling.
                readonly property NumberAnimation openAnim: Appearance.animation.elementMove.numberAnimation.createObject(card)
                readonly property NumberAnimation alongBarAnim: Appearance.animation.elementMove.numberAnimation.createObject(card)
                readonly property NumberAnimation widthAnim: Appearance.animation.elementMove.numberAnimation.createObject(card)
                readonly property NumberAnimation heightAnim: Appearance.animation.elementMove.numberAnimation.createObject(card)

                Behavior on openProgress {
                    enabled: card.animate
                    animation: card.openAnim
                }
                readonly property bool followsContent: (overlayWindow.current?.contentDrivesSize ?? false) && !overlayWindow.exiting
                Behavior on alongBar {
                    enabled: card.animate && !card.followsContent
                    animation: card.alongBarAnim
                }
                Behavior on width {
                    enabled: card.animate && !card.followsContent
                    animation: card.widthAnim
                }
                // Only across a takeover: assigned, a shorter popup taking over
                // cut the card's bottom third in one frame. An entrance keeps
                // its unroll and the exit rides the driver.
                Behavior on openHeight {
                    enabled: card.animate && overlayWindow.outgoing !== null && !card.followsContent
                    animation: card.heightAnim
                }

                HoverHandler {
                    id: cardHover
                    onHoveredChanged: if (overlayWindow.current) overlayWindow.current.popupHovered = cardHover.hovered
                }

                Fillet {
                    readonly property var spec: overlayWindow.filletSpec(true)
                    r: spec.r
                    x: spec.x
                    y: spec.y
                    flipH: spec.flipH
                    flipV: spec.flipV
                    fillColor: card.color
                }
                Fillet {
                    readonly property var spec: overlayWindow.filletSpec(false)
                    r: spec.r
                    x: spec.x
                    y: spec.y
                    flipH: spec.flipH
                    flipV: spec.flipV
                    fillColor: card.color
                }

                // Clipping is load-bearing: while the card shrinks, content
                // larger than it would paint outside the rounded body.
                Item {
                    id: leaveHost
                    anchors.fill: parent
                    anchors.margins: overlayWindow.outgoing?.contentPadding ?? 0
                    clip: true
                }
                Item {
                    id: contentHost
                    anchors.fill: parent
                    anchors.margins: overlayWindow.current?.contentPadding ?? 0
                    clip: true

                    // Held at the SETTLED height and pinned to the top, so the
                    // unroll reveals the content rather than squeezing it.
                    Item {
                        id: contentSlot
                        width: parent.width
                        height: Math.max(0, card.openHeight
                            - 2 * (overlayWindow.current?.contentPadding ?? 0))
                    }
                }
            }
        }
    }
}
