import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

Item {
    id: root

    property var model: []
    property Component delegate: null
    property bool showCurrentIndicator: true
    property real largeItemWidthRatio: 0.52
    property real mediumItemWidthRatio: 0.32
    property real smallItemWidthRatio: 0.12
    property real itemSpacing: 6
    property real peekBefore: 0 // room left of the current item for the previous one
    property alias currentIndex: listView.currentIndex
    // 1px of slack: widths that fill the row can miss it by a rounding error.
    readonly property bool hiddenBefore: listView.contentX > listView.originX + 1
    readonly property bool hiddenAfter: listView.contentX + listView.width < listView.originX + listView.contentWidth - 1

    property bool wheelEnabled: true
    property bool dragEnabled: true

    property int hoveredIndex: -1
    onModelChanged: hoveredIndex = -1 // replaced items never report the pointer leaving
    readonly property int focusedIndex: hoveredIndex >= 0 ? hoveredIndex : listView.currentIndex
    
    property var clickAction: null

    signal wallpaperSelected(string path)

    implicitHeight: 220

    // Up to three items always fit the row exactly; more only stretch if they leave a gap.
    readonly property real fillScale: {
        const count = listView.count
        const available = width - itemSpacing * (count - 1)
        let total = 0
        for (let i = 0; i < count; i++) {
            total += width * ratioForOffset(i - focusedIndex)
            if (count > 3 && total >= available) return 1
        }
        return total > 0 ? available / total : 1
    }

    function ratioForOffset(offset) {
        if (offset === 0) return largeItemWidthRatio
        if (Math.abs(offset) === 1) return mediumItemWidthRatio
        return smallItemWidthRatio
    }

    function handleItemClick(index, modelData) {
        if (root.clickAction) {
            root.clickAction(index, modelData);
            return;
        }
        listView.currentIndex = index;
        root.wallpaperSelected(modelData);
    }

    ListView {
        id: listView
        anchors.fill: parent
        orientation: ListView.Horizontal
        spacing: root.itemSpacing
        clip: true
        interactive: root.dragEnabled
        // Snapping also reacts to resizing, so without flicks it would scroll on hover.
        snapMode: root.dragEnabled ? ListView.SnapOneItem : ListView.NoSnap
        // Strict pins the current item left even at the end of the list, leaving a gap
        // after it, but flicking needs it to update currentIndex.
        highlightRangeMode: root.dragEnabled ? ListView.StrictlyEnforceRange : ListView.ApplyRange
        preferredHighlightBegin: root.peekBefore
        preferredHighlightEnd: root.peekBefore
        highlightMoveDuration: Appearance.animation.elementMoveSmall.duration
        model: root.model
        onCountChanged: root.hoveredIndex = -1 // a removed item never reports it either

        WheelHandler {
            id: wheelHandler
            target: listView
            enabled: root.wheelEnabled
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property bool coolingDown: false
            onWheel: (event) => {
                if (coolingDown) return
                coolingDown = true
                debounceTimer.restart()

                if (event.angleDelta.y < 0 || event.angleDelta.x > 0)
                    listView.incrementCurrentIndex()
                else
                    listView.decrementCurrentIndex()
            }
        }

        Timer { // just in case =P
            id: debounceTimer
            interval: 80
            onTriggered: wheelHandler.coolingDown = false
        }

        delegate: Item {
            id: itemRoot
            required property var modelData
            required property int index

            property real fullWidth: root.width * root.ratioForOffset(index - root.focusedIndex) * root.fillScale
            property real presence: 1
            // Ends at minus the spacing, so the gap closes along with the tile.
            width: fullWidth * presence - root.itemSpacing * (1 - presence)
            height: listView.height
            opacity: presence

            Behavior on fullWidth {
                animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
            }

            ListView.onRemove: removeAnimation.start()
            SequentialAnimation {
                id: removeAnimation
                PropertyAction { target: itemRoot; property: "ListView.delayRemove"; value: true }
                NumberAnimation {
                    target: itemRoot
                    property: "presence"
                    to: 0
                    duration: Appearance.animation.elementMoveFast.duration
                    easing.type: Easing.OutCubic
                }
                PropertyAction { target: itemRoot; property: "ListView.delayRemove"; value: false }
            }

            Rectangle {
                id: cardBg
                anchors.fill: parent
                radius: Appearance.rounding.large
                color: Appearance.colors.colSurfaceContainerHigh
                clip: true

                Loader {
                    anchors.fill: parent
                    sourceComponent: root.delegate ?? defaultImageDelegate
                    property var modelData: itemRoot.modelData
                    property real fixedWidth: root.width * root.largeItemWidthRatio
                    property real fixedHeight: listView.height
                    // The carousel's right edge in this tile's coordinates.
                    property real viewportRight: listView.contentX + listView.width - itemRoot.x
                }

                Rectangle { // later I'll see if I remove it
                    id: currentIndicator
                    visible: itemRoot.index === 0 && root.showCurrentIndicator
                    anchors.centerIn: parent
                    width: 32
                    height: 32
                    radius: width / 2
                    color: Appearance.colors.colPrimary

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colOnPrimary
                        fill: 1
                    }
                }

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: cardBg.width
                        height: cardBg.height
                        radius: cardBg.radius
                    }
                }

                HoverHandler {
                    onHoveredChanged: {
                        if (hovered)
                            root.hoveredIndex = itemRoot.index
                        else if (root.hoveredIndex === itemRoot.index)
                            root.hoveredIndex = -1
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    visible: !root.delegate // custom delegates handle their own presses
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.handleItemClick(itemRoot.index, itemRoot.modelData)
                }
            }
        }
    }

    Component {
        id: defaultImageDelegate
        // Freedesktop thumbnails rather than the full wallpapers. The wallpaper selector keeps
        // the x-large ones up to date and missing ones are generated on the fly.
        ThumbnailImage {
            id: img
            property real fixedWidth: parent?.fixedWidth ?? width
            property real fixedHeight: parent?.fixedHeight ?? height
            sourcePath: FileUtils.trimFileProtocol(modelData)
            thumbnailSizeName: (sourceSize.width > 512 || sourceSize.height > 512) ? "xx-large" : "x-large"
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: fixedWidth * 1.5
            sourceSize.height: fixedHeight * 1.5
        }
    }
}