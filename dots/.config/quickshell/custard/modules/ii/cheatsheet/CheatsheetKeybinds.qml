pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import "../../common/functions/cheatsheetLayout.js" as CheatsheetLayout

/**
 * The keybinds tab, laid out as in dots-hyprland ii: section cards flow top
 * to bottom into as many columns as the page's height allows, always at
 * `cheatsheet.fontSize.*`, and the page scrolls sideways (with an edge fade)
 * when they do not all fit. The cards themselves are ImI's.
 */
Item {
    id: root
    readonly property var keybinds: HyprlandKeybinds.keybinds
    // A comment wraps at this width onto a second line, and elides past that.
    readonly property real maxCommentWidth: 260
    readonly property real keyPixelSize: Config.options.cheatsheet.fontSize.key
    readonly property real commentPixelSize: Config.options.cheatsheet.fontSize.comment || Appearance.font.pixelSize.smaller

    // Every node that actually holds keybinds, flattened out of the tree, with
    // the comment's category prefix dropped where it repeats the heading.
    readonly property var sections: CheatsheetLayout.sections(root.keybinds)

    // Excellent symbol explaination and source :
    // http://xahlee.info/comp/unicode_computing_symbols.html
    // https://www.nerdfonts.com/cheat-sheet
    property var macSymbolMap: ({
        "Ctrl": "󰘴",
        "Alt": "󰘵",
        "Shift": "󰘶",
        "Space": "󱁐",
        "Tab": "↹",
        "Equal": "󰇼",
        "Minus": "",
        "Print": "",
        "BackSpace": "󰭜",
        "Delete": "⌦",
        "Return": "󰌑",
        "Period": ".",
        "Escape": "⎋"
      })
    property var functionSymbolMap: ({
        "F1":  "󱊫",
        "F2":  "󱊬",
        "F3":  "󱊭",
        "F4":  "󱊮",
        "F5":  "󱊯",
        "F6":  "󱊰",
        "F7":  "󱊱",
        "F8":  "󱊲",
        "F9":  "󱊳",
        "F10": "󱊴",
        "F11": "󱊵",
        "F12": "󱊶",
    })

    property var mouseSymbolMap: ({
        "mouse_up": "󱕐",
        "mouse_down": "󱕑",
        "mouse:272": "L󰍽",
        "mouse:273": "R󰍽",
        "Scroll ↑/↓": "󱕒",
        "Page_↑/↓": "⇞/⇟",
    })

    // Section glyphs, keyed on the group names keybinds.lua uses today,
    // with a neutral fallback for any group added later. Each glyph sits in
    // a Material shape chip, and the shape rotates per section - the design
    // language's way of making a list of headers scannable.
    property var sectionShapes: [
        MaterialShape.Shape.Cookie9Sided,
        MaterialShape.Shape.Clover4Leaf,
        MaterialShape.Shape.Sunny,
        MaterialShape.Shape.Gem,
        MaterialShape.Shape.Slanted,
        MaterialShape.Shape.Cookie6Sided,
        MaterialShape.Shape.Ghostish
    ]
    property var sectionIcons: ({
        "Utilities": "handyman",
        "Session": "power_settings_new",
        "Apps": "apps",
        "Screen": "desktop_windows",
        "Window": "select_window",
        "Media": "music_note",
        "Workspace": "workspaces",
        "Shell": "terminal"
    })

    property var keyBlacklist: ["Super_L"]
    property var keySubstitutions: Object.assign({
        "Super": "",
        "mouse_up": "Scroll ↓",    // ikr, weird
        "mouse_down": "Scroll ↑",  // trust me bro
        "mouse:272": "LMB",
        "mouse:273": "RMB",
        "mouse:275": "MouseBack",
        "Slash": "/",
        "Hash": "#",
        "Return": "Enter",
        "XF86AudioRaiseVolume": Translation.tr("Volume Up"),
        "XF86AudioLowerVolume": Translation.tr("Volume Down"),
        "XF86AudioMute": Translation.tr("Mute"),
        "XF86AudioMicMute": Translation.tr("Mic Mute"),
        "XF86AudioPlay": Translation.tr("Play"),
        "XF86AudioPause": Translation.tr("Pause"),
        "XF86AudioNext": Translation.tr("Next Track"),
        "XF86AudioPrev": Translation.tr("Prev Track"),
        "XF86AudioStop": Translation.tr("Stop"),
        "XF86MonBrightnessUp": Translation.tr("Brightness Up"),
        "XF86MonBrightnessDown": Translation.tr("Brightness Down"),
        "XF86KbdBrightnessUp": Translation.tr("Kbd Light Up"),
        "XF86KbdBrightnessDown": Translation.tr("Kbd Light Down"),
        // "Shift": "",
      },
      !!Config.options.cheatsheet.superKey ? {
          "Super": Config.options.cheatsheet.superKey,
      }: {},
      Config.options.cheatsheet.useMacSymbol ? macSymbolMap : {},
      Config.options.cheatsheet.useFnSymbol ? functionSymbolMap : {},
      Config.options.cheatsheet.useMouseSymbol ? mouseSymbolMap : {},
    )

    // Masonry: as many columns as the widest card allows, each section in
    // order into the currently shortest column. Computed from the cards' own
    // implicit sizes, which do not depend on where a card is placed, so this
    // is a plain binding the cards' x/y read - no measuring pass. It depends on
    // `cardsRevision` because Repeater.itemAt() is not itself a notifying read.
    readonly property real cardSpacing: 10
    property int cardsRevision: 0
    readonly property var placement: {
        root.cardsRevision;
        const cards = [];
        for (let i = 0; i < cardRepeater.count; i++) {
            const card = cardRepeater.itemAt(i);
            if (!card)
                return { "positions": [], "columnWidth": 0, "width": 0, "height": 0 };
            cards.push({ "w": card.implicitWidth, "h": card.implicitHeight });
        }
        const columnWidth = Math.max(0, ...cards.map(card => card.w));
        const columnCount = Math.max(1, Math.floor((flickable.width + root.cardSpacing) / (columnWidth + root.cardSpacing)));
        const heights = new Array(columnCount).fill(0);
        const positions = cards.map(card => {
            let target = 0;
            for (let c = 1; c < columnCount; c++) {
                if (heights[c] < heights[target]) target = c;
            }
            const position = { "x": target * (columnWidth + root.cardSpacing), "y": heights[target] };
            heights[target] += card.h + root.cardSpacing;
            return position;
        });
        const usedColumns = Math.min(columnCount, cards.length);
        return {
            "positions": positions,
            "columnWidth": columnWidth,
            "width": usedColumns * columnWidth + Math.max(0, usedColumns - 1) * root.cardSpacing,
            "height": Math.max(0, Math.max(0, ...heights) - root.cardSpacing)
        };
    }

    StyledFlickable {
        id: flickable
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: root.placement.height

        Item { // The columns, centred
            x: Math.max(0, (flickable.width - root.placement.width) / 2)
            width: root.placement.width
            height: root.placement.height

            Repeater {
                id: cardRepeater
                model: root.sections
                onItemAdded: root.cardsRevision++
                onItemRemoved: root.cardsRevision++

                delegate: Rectangle { // Section card
                    id: keybindSection
                    required property var modelData
                    required property int index
                    readonly property real cardPadding: 12
                    x: root.placement.positions[keybindSection.index]?.x ?? 0
                    y: root.placement.positions[keybindSection.index]?.y ?? 0
                    width: root.placement.columnWidth
                    height: keybindSection.implicitHeight
                    implicitWidth: sectionColumn.implicitWidth + cardPadding * 2
                    implicitHeight: sectionColumn.implicitHeight + cardPadding * 2
                    color: Appearance.colors.colLayer1
                    radius: Appearance.rounding.normal

                    Column {
                        id: sectionColumn
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: keybindSection.cardPadding
                        spacing: 8

                        Row {
                            visible: keybindSection.modelData.name.length > 0
                            spacing: 8
                            MaterialShapeWrappedMaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                wrappedShape: root.sectionShapes[keybindSection.index % root.sectionShapes.length]
                                text: root.sectionIcons[keybindSection.modelData.name] ?? "keyboard"
                                iconSize: Appearance.font.pixelSize.normal
                                implicitSize: 32
                                color: Appearance.colors.colPrimaryContainer
                                colSymbol: Appearance.colors.colPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                font {
                                    family: Appearance.font.family.title
                                    pixelSize: Appearance.font.pixelSize.title
                                    variableAxes: Appearance.font.variableAxes.title
                                }
                                color: Appearance.colors.colOnLayer1
                                text: keybindSection.modelData.name
                            }
                        }

                        GridLayout {
                            columns: 2
                            columnSpacing: 4
                            rowSpacing: 4

                            Repeater {
                                // Two cells per bind: the keys, then the comment.
                                model: {
                                    const cells = [];
                                    for (const binding of keybindSection.modelData.keybinds) {
                                        cells.push({ "isKeys": true, "chord": CheatsheetLayout.chord(binding, root.keySubstitutions,
                                            root.keyBlacklist, Config.options.cheatsheet.splitButtons) });
                                        cells.push({ "isKeys": false, "comment": binding.comment ?? "" });
                                    }
                                    return cells;
                                }

                                delegate: Item {
                                    id: keybindCell
                                    required property var modelData
                                    readonly property bool isKeys: keybindCell.modelData.isKeys
                                    implicitWidth: keybindCell.isKeys ? keysRow.implicitWidth : commentText.width + 8 * 2
                                    implicitHeight: keybindCell.isKeys ? keysRow.implicitHeight : commentText.height

                                    Row {
                                        id: keysRow
                                        visible: keybindCell.isKeys
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4

                                        Repeater {
                                            model: keybindCell.isKeys ? keybindCell.modelData.chord.mods : []
                                            delegate: KeyboardKey {
                                                required property var modelData
                                                key: modelData
                                                pixelSize: root.keyPixelSize
                                            }
                                        }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: keybindCell.isKeys && keybindCell.modelData.chord.plus
                                            text: "+"
                                        }
                                        KeyboardKey {
                                            visible: keybindCell.isKeys && keybindCell.modelData.chord.key.length > 0
                                            key: keybindCell.isKeys ? keybindCell.modelData.chord.key : ""
                                            pixelSize: root.keyPixelSize
                                            color: Appearance.colors.colOnLayer0
                                        }
                                    }

                                    StyledText {
                                        id: commentText
                                        visible: !keybindCell.isKeys
                                        x: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        // Natural width up to the cap, then two lines.
                                        width: Math.min(implicitWidth, root.maxCommentWidth)
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        font.pixelSize: root.commentPixelSize
                                        text: keybindCell.isKeys ? "" : keybindCell.modelData.comment
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ScrollEdgeFade {
        target: flickable
        vertical: true
        color: Appearance.colors.colLayer0Base
    }
}
