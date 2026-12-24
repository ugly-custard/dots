import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import qs
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: shelfRoot
    visible: GlobalStates.dropShelfOpen
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:dropshelf"
    color: "transparent"

    anchors { top: true; left: true }
    margins {
        left: Math.max(20, GlobalStates.dropShelfX - implicitWidth / 2)
        top: Math.max(20, GlobalStates.dropShelfY - implicitHeight - 30)
    }

    implicitWidth: 360
    implicitHeight: contentColumn.implicitHeight + 24

    DropArea {
        id: shelfDropArea
        anchors.fill: parent
        keys: ["text/uri-list"]

        onEntered: (drag) => {
            drag.accepted = drag.hasUrls
        }

        onDropped: (drop) => {
            if (!drop.hasUrls) {
                drop.accepted = false
                return
            }
            DropShelf.addItems(drop.urls)
            drop.accept()
        }
    }

    // A summoned shelf auto-dismisses unless the user engages with it.
    Binding {
        target: DropShelf
        property: "autoDismissHeld"
        value: shelfDropArea.containsDrag || shelfHoverHandler.hovered
    }
    Component.onDestruction: DropShelf.autoDismissHeld = false

    StyledRectangularShadow {
        target: shelfBg
    }

    Rectangle {
        id: shelfBg
        HoverHandler {
            id: shelfHoverHandler
        }
        WindowGlass {
            anchors.fill: parent
            glassEnabled: (parent?.color.a ?? 0) > 0
            cardRadius: parent?.radius ?? 0
            tint: parent?.color ?? 'transparent'
        }
        anchors.fill: parent
        radius: Appearance.rounding.large
        color: Appearance.colors.colUiBackground
        border.width: 1
        border.color: Appearance.colors.colLayer0Border

        ColumnLayout {
            id: contentColumn
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Carousel {
                id: shelfCarousel
                Layout.fillWidth: true
                Layout.preferredHeight: 140
                showCurrentIndicator: false
                dragEnabled: false // horizontal drags take items out; the wheel scrolls
                // Keeps the other tiles and the scroll position when one is removed.
                model: ScriptModel {
                    values: DropShelf.items
                }
                // Material's multi-browse proportions: medium is halfway between large and
                // small, and small stays within 40-56px.
                // Past four items they shrink a little so the next one peeks in.
                readonly property bool overflows: DropShelf.items.length > 4
                largeItemWidthRatio: overflows ? 0.36 : 0.40
                mediumItemWidthRatio: overflows ? 0.24 : 0.26
                smallItemWidthRatio: 0.12
                itemSpacing: 8
                peekBefore: 30

                // Fades the tiles at an edge that hides more of them.
                property real fadeBefore: hiddenBefore ? 1 : 0
                property real fadeAfter: hiddenAfter ? 1 : 0
                Behavior on fadeBefore {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                Behavior on fadeAfter {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                layer.enabled: fadeBefore > 0 || fadeAfter > 0
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        id: fadeMask
                        readonly property real band: shelfCarousel.peekBefore / Math.max(64, width)
                        width: shelfCarousel.width
                        height: shelfCarousel.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 1 - shelfCarousel.fadeBefore) }
                            GradientStop { position: fadeMask.band; color: "white" }
                            GradientStop { position: 1 - fadeMask.band; color: "white" }
                            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 1 - shelfCarousel.fadeAfter) }
                        }
                    }
                }

                delegate: Item {
                    id: shelfItem
                    readonly property string path: modelData
                    readonly property string url: DropShelf.toUrl(path)
                    readonly property string name: path.replace(/\/$/, "").split("/").pop()
                    readonly property string icon: path.endsWith("/") ? "folder" : "draft"
                    readonly property bool isImage: /\.(png|jpe?g|webp|bmp|gif)$/i.test(path)

                    Item {
                        anchors.fill: parent
                        opacity: dragArea.drag.active ? 0.38 : 1
                        scale: dragArea.pressed ? 0.94 : 1
                        Behavior on opacity {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        Behavior on scale {
                            animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
                        }

                        // Keeps its full width behind a narrower tile, so resizing masks
                        // the photo instead of zooming it.
                        StyledImage {
                            anchors.centerIn: parent
                            width: Math.max(parent.width, fixedWidth)
                            height: parent.height
                            source: shelfItem.isImage ? shelfItem.url : ""
                            fillMode: Image.PreserveAspectCrop
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: !shelfItem.isImage
                            color: Appearance.colors.colSurfaceContainerHighest

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 4
                                MaterialSymbol {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: shelfItem.icon
                                    iconSize: 32
                                    color: Appearance.colors.colOnLayer1
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.maximumWidth: shelfItem.width - 16
                                    Layout.preferredHeight: implicitHeight * opacity
                                    opacity: Math.max(0, Math.min(1, (shelfItem.width - 56) / 24))
                                    visible: opacity > 0
                                    elide: Text.ElideMiddle
                                    text: shelfItem.name
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                        }
                    }

                    // Transparent, not invisible: hidden Canvas shapes never paint.
                    Item {
                        opacity: 0
                        DropShelfDragPreview {
                            id: dragPreview
                            width: implicitWidth
                            height: implicitHeight
                            name: shelfItem.name
                            icon: shelfItem.icon
                            imageUrl: shelfItem.isImage ? shelfItem.url : ""
                        }
                    }

                    // Carries the drag so the tile itself stays in place.
                    Item {
                        id: dragCarrier
                        Drag.active: dragArea.drag.active
                        Drag.dragType: Drag.Automatic
                        Drag.mimeData: { "text/uri-list": shelfItem.url }
                        Drag.supportedActions: Qt.CopyAction
                        // The cursor holds the card by its upper left corner.
                        Drag.hotSpot: Qt.point(dragPreview.margin, dragPreview.margin)
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        drag.target: dragCarrier
                        cursorShape: Qt.OpenHandCursor
                        onPressed: dragPreview.grabToImage(result => dragCarrier.Drag.imageSource = result.url)
                    }

                    HoverHandler {
                        id: tileHover
                    }

                    TapHandler {
                        acceptedButtons: Qt.MiddleButton
                        onTapped: DropShelf.removeItem(shelfItem.path)
                    }

                    RippleButton {
                        // Waits for the tile to grow, so it never covers a narrow one.
                        readonly property bool shown: tileHover.hovered && !dragArea.pressed && shelfItem.width > 72
                        // Stays clear of the fade when the tile runs past the edge.
                        x: Math.min(shelfItem.width, viewportRight - shelfCarousel.peekBefore * shelfCarousel.fadeAfter) - width - 6
                        y: 6
                        implicitWidth: 28
                        implicitHeight: 28
                        buttonRadius: height / 2
                        colBackground: Appearance.colors.colSecondaryContainer
                        colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                        colRipple: Appearance.colors.colSecondaryContainerActive
                        visible: scale > 0
                        scale: shown ? 1 : 0
                        Behavior on scale {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        Accessible.name: Translation.tr("Remove")
                        onClicked: DropShelf.removeItem(shelfItem.path)
                        middleClickAction: () => DropShelf.removeItem(shelfItem.path)
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            text: "close"
                            iconSize: 18
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                    }
                }
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Translation.tr("%1 elements").arg(DropShelf.items.length)
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnLayer0
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                uniformCellSizes: true // the copied label must not resize the buttons

                RippleButton {
                    id: copyButton
                    Layout.fillWidth: true
                    implicitHeight: 40
                    buttonRadius: height / 2
                    colBackground: Appearance.colors.colSecondaryContainer
                    colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                    toggled: copiedTimer.running
                    onClicked: DropShelf.copyAll()

                    Timer {
                        id: copiedTimer
                        interval: 1500
                    }
                    Connections {
                        target: DropShelf
                        function onCopied() {
                            copiedTimer.restart()
                        }
                    }

                    contentItem: Item {
                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: copyButton.toggled
                                text: "check"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colOnPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: copyButton.toggled ? Translation.tr("Copied!") : Translation.tr("Copy")
                                color: copyButton.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                        }
                    }
                }

                RippleButton {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignRight
                    implicitHeight: 40
                    buttonRadius: height / 2
                    colBackground: Appearance.colors.colLayer1
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    onClicked: DropShelf.clear()
                    contentItem: RowLayout {
                        anchors.fill: parent
                        spacing: 6
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: Translation.tr("Clear")
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
                RippleButton {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignRight
                    implicitHeight: 40
                    buttonRadius: height / 2
                    colBackground: Appearance.colors.colLayer1
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    onClicked: DropShelf.hide()
                    contentItem: RowLayout {
                        anchors.fill: parent
                        spacing: 6
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: Translation.tr("Close")
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }
}