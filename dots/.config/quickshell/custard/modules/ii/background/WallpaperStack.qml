pragma ComponentBehavior: Bound

import QtQuick

/**
 * Shows `path`, a picture or a video, and animates from one to the next.
 *
 * Two slots: `front` is what is on screen, `back` loads what comes next and
 * is only revealed once it has something to draw. The animation therefore
 * always starts from the picture the user is really looking at, and asking for
 * the path that is already up is a no-op.
 *
 * Paths that change faster than they can be shown are coalesced: the running
 * animation is cut short and only the latest path follows it.
 */
Item {
    id: root

    property string path
    property bool paused: false
    property size decodeSize
    property string animation: "" // A shader name, "random", or "" for none
    property bool instant: false
    property int duration: 1000
    property var isVideo: path => false

    readonly property string shownPath: root.front.path
    readonly property bool shownIsVideo: root.front.video
    readonly property bool transitioning: root.loading || root.animating

    readonly property var shaders: ["circlePit", "circleSelect", "magic", "Doom", "Peel", "transition", "pixelate", "stripes", "crt", "dissolve", "glitch", "ripple", "shatter"]
    readonly property int hurryDuration: 150

    property Item front: slotA
    readonly property Item back: root.front === slotA ? slotB : slotA
    property bool loading: false
    property bool animating: false
    property string shader: ""
    property real progress: 0

    onPathChanged: root.advance()
    Component.onCompleted: root.advance()

    function advance() {
        if (root.animating) {
            if (root.path !== root.back.path) root.hurry();
            return;
        }
        root.loading = root.path !== root.front.path;
        root.back.load(root.loading ? root.path : "");
        root.scheduleCheck();
    }

    // Deferred: a slot's status bindings are only consistent with each other
    // once the change that triggered them has fully propagated.
    function scheduleCheck() {
        Qt.callLater(root.checkBack);
    }

    function checkBack() {
        if (!root.loading) return;
        if (root.back.failed) {
            root.loading = false;
            root.back.load("");
        } else if (root.back.ready) {
            root.reveal();
        }
    }

    function reveal() {
        if (root.animation === "" || root.instant || root.path === "" || root.front.path === "") {
            root.settle();
            return;
        }
        root.shader = root.animation === "random"
            ? root.shaders[Math.floor(Math.random() * root.shaders.length)]
            : root.animation;
        root.progress = 0;
        root.animating = true;
        root.loading = false;
        root.animate(0, root.duration, Easing.InOutQuad);
    }

    function hurry() {
        if (transition.duration !== root.hurryDuration)
            root.animate(root.progress, root.hurryDuration, Easing.OutQuad);
    }

    function animate(from, duration, easing) {
        transition.stop();
        transition.from = from;
        transition.duration = duration;
        transition.easing.type = easing;
        transition.start();
    }

    function settle() {
        const old = root.front;
        root.front = root.back;
        root.loading = root.path !== root.front.path;
        root.animating = false;
        old.load("");
        root.advance();
    }

    NumberAnimation {
        id: transition
        target: root
        property: "progress"
        to: 1
        onFinished: root.settle()
    }

    component Slot: Item {
        id: slot
        property string path
        property bool video: false
        readonly property bool ready: slot.path === ""
            || (slot.video ? (videoLoader.item?.ready ?? false) : picture.status === Image.Ready)
        readonly property bool failed: slot.video
            ? videoLoader.status === Loader.Error || (videoLoader.item?.failed ?? false)
            : picture.status === Image.Error

        // File names may hold '#', '?' or '%', which a plain path-to-url
        // conversion would read as url syntax.
        function toUrl(path) {
            return "file://" + path.replace(/^file:\/\//, "").split("/").map(encodeURIComponent).join("/");
        }

        function load(path) {
            if (path === slot.path) return;
            videoLoader.active = false;
            slot.video = path !== "" && root.isVideo(path);
            slot.path = path;
            picture.source = path === "" || slot.video ? "" : slot.toUrl(path);
            if (!slot.video) return;
            videoLoader.setSource("WallpaperVideo.qml", {
                source: slot.toUrl(path),
                paused: Qt.binding(() => root.paused)
            });
            videoLoader.active = true;
        }

        onReadyChanged: root.scheduleCheck()
        onFailedChanged: root.scheduleCheck()

        anchors.fill: parent
        visible: root.front === slot && !root.animating

        Image {
            id: picture
            anchors.fill: parent
            sourceSize: root.decodeSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            mipmap: true
        }

        Loader {
            id: videoLoader
            anchors.fill: parent
            active: false
        }
    }

    Slot { id: slotA }
    Slot { id: slotB }

    Loader {
        anchors.fill: parent
        active: root.animating

        sourceComponent: ShaderEffect {
            id: effect

            property var fromImage: ShaderEffectSource { sourceItem: root.front }
            property var toImage: ShaderEffectSource { sourceItem: root.back }
            property var source1: effect.fromImage
            property var source2: effect.toImage
            property real time: 0
            property real progress: root.progress
            property real aspectX: width / height
            property real aspectY: 1
            property vector2d aspectRatio: Qt.vector2d(aspectX, aspectY)
            property vector2d origin: Qt.vector2d(0.5, 0.5)

            fragmentShader: Qt.resolvedUrl(`shaders/${root.shader}.frag.qsb`)

            NumberAnimation on time {
                from: 0
                to: 3600
                duration: 3600000
            }
        }
    }
}
