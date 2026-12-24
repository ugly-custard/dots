import QtQuick
import QtMultimedia

// Loaded by URL, so QtMultimedia is only brought in once a video is shown.
Item {
    id: root

    required property string source
    property bool paused: false
    property bool ready: false
    readonly property bool failed: player.error !== MediaPlayer.NoError

    // Pausing a player that never played still decodes its first frame.
    function sync() {
        if (root.paused) player.pause();
        else player.play();
    }

    onPausedChanged: root.sync()
    Component.onCompleted: root.sync()

    // No audioOutput: the wallpaper is silent and its audio is never decoded.
    MediaPlayer {
        id: player
        source: root.source
        videoOutput: output
        loops: MediaPlayer.Infinite
    }

    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }

    Connections {
        target: output.videoSink
        enabled: !root.ready
        function onVideoFrameChanged() { root.ready = true }
    }
}
