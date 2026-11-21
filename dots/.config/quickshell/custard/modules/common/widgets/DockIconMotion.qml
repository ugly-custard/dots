import QtQuick
import qs.modules.common

/**
 * Feedback motion for a dock icon: hover lift, press squish, and a bounce
 * while its app is launching. It owns transforms only, never layout size,
 * so the dock's row cannot churn on hover.
 */
Item {
    id: root

    property bool hovered: false
    property bool pressed: false
    property bool launching: false
    property bool dragging: false

    property real hoverScale: 1.15
    property real pressScale: 0.92

    default property alias content: contentContainer.data

    // Magnify already grows the hovered icon; a lift on top would double it.
    readonly property bool lifted: hovered && !pressed && !dragging && !DockStyle.magnifying
    readonly property real targetScale: dragging ? 1 : pressed ? pressScale : lifted ? hoverScale : 1
    // Toward the screen's interior, whichever edge the dock sits on.
    readonly property point liftVector: DockStyle.position === "left" ? Qt.point(1, 0)
        : DockStyle.position === "right" ? Qt.point(-1, 0)
        : Qt.point(0, -1)

    // A `Behavior on scale` gets the curve that was current before the state
    // changed, so a press would play the release's spring. Pick the curve
    // first, then start toward the new target.
    onTargetScaleChanged: {
        scaleAnim.stop();
        const pressing = root.targetScale < contentContainer.scale;
        scaleAnim.duration = pressing ? Appearance.animationCurves.expressiveEffectsDuration
            : Appearance.animationCurves.expressiveFastSpatialDuration;
        scaleAnim.easing.bezierCurve = pressing ? Appearance.animationCurves.expressiveEffects
            : Appearance.animationCurves.expressiveFastSpatial;
        scaleAnim.to = root.targetScale;
        scaleAnim.start();
    }
    NumberAnimation {
        id: scaleAnim
        target: contentContainer
        property: "scale"
        easing.type: Easing.BezierSpline
    }

    property real liftOffset: lifted ? 3 : 0
    Behavior on liftOffset {
        animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
    }

    // Rides its own offset so it composes with the lift.
    property real bounceOffset: 0
    SequentialAnimation {
        running: root.launching && !root.dragging && root.visible
        loops: Animation.Infinite
        // Stops on the ground, never mid-hop.
        alwaysRunToEnd: true
        NumberAnimation {
            target: root
            property: "bounceOffset"
            to: 8
            duration: Appearance.animationCurves.expressiveEffectsDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
        NumberAnimation {
            target: root
            property: "bounceOffset"
            to: 0
            duration: Appearance.animationCurves.expressiveEffectsDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
        PauseAnimation {
            duration: Appearance.animationCurves.expressiveEffectsDuration
        }
    }

    Item {
        id: contentContainer
        anchors.fill: parent
        transform: Translate {
            x: (root.liftOffset + root.bounceOffset) * root.liftVector.x
            y: (root.liftOffset + root.bounceOffset) * root.liftVector.y
        }
    }
}
