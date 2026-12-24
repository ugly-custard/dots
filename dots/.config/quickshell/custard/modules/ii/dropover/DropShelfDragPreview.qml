import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Qt5Compat.GraphicalEffects

/**
 * What the cursor carries while an item is dragged out of the shelf: a tilted
 * card with a shape badge. It is snapshotted into the drag icon, so nothing in
 * here animates.
 */
Item {
    id: root

    required property string name
    required property string icon
    property string imageUrl: ""

    readonly property int margin: 18 // room for the shadow and the tilted corners
    readonly property bool showPhoto: photo.status === Image.Ready
    readonly property string typeLabel: icon === "folder" ? Translation.tr("Folder")
        : /[^.]\.[^.]{1,8}$/.test(name) ? name.split(".").pop().toUpperCase()
        : Translation.tr("File")

    implicitWidth: 134 + margin * 2
    implicitHeight: 112 + margin * 2

    layer.enabled: true
    layer.effect: DropShadow {
        radius: 12
        samples: radius * 2 + 1
        verticalOffset: 2
        color: Appearance.colors.colShadow
    }

    Item {
        x: root.margin - 2
        y: root.margin - 2
        width: 128
        height: 104
        rotation: -5

        // Rotated as one texture; its 2px clear border is what the edges blend into.
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(width * 2, height * 2)

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Appearance.rounding.large
            color: root.showPhoto ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colPrimaryContainer
        }

        Image {
            id: photo
            anchors.fill: parent
            anchors.margins: 6
            source: root.imageUrl
            sourceSize: Qt.size(width * 2, height * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: root.showPhoto

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: photo.width
                    height: photo.height
                    radius: Appearance.rounding.large - 4
                }
            }
        }

        Column {
            visible: !root.showPhoto
            x: 16
            y: 14
            width: parent.width - x * 2
            spacing: 2

            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: root.typeLabel
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.Bold
                color: Appearance.colors.colPrimary
            }
            StyledText {
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: root.name
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    MaterialShapeWrappedMaterialSymbol {
        x: root.margin + 86
        y: root.margin + 64
        implicitSize: 48
        wrappedShape: root.showPhoto ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Clover4Leaf
        color: Appearance.colors.colPrimary
        colSymbol: Appearance.colors.colOnPrimary
        text: root.showPhoto ? "image" : root.icon
        iconSize: 24
        fill: 1
    }
}
