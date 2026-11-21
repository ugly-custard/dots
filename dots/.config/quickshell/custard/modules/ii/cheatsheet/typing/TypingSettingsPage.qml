pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/**
 * Everything the typing test can be tuned to, inside the panel itself.
 *
 * The launcher is keyboard-first and modal: sending someone to the Settings
 * window to change a caret style would end their session. These write the same
 * Config keys the Settings window would, so the two never diverge - and they
 * are drawn by the same row widgets, so the two do not diverge in shape
 * either: every option row carries a plain leading glyph, and GroupedList
 * paints the plates.
 */
Item {
    id: root

    readonly property var options: Config.options.cheatsheet.typingTest

    /**
     * A choice row takes {displayName, value} pairs; a language and a sound
     * pack are both {id, label}. QML's JS engine has no Object.fromEntries,
     * but it does have Array.prototype.map, which is all this needs.
     */
    function chipOptions(entries) {
        return Array.from(entries).map(entry => ({
            displayName: entry.label ?? entry.id,
            value: entry.id
        }));
    }

    signal requestClose

    StyledFlickable {
        id: scroller
        anchors.fill: parent
        contentHeight: settingsColumn.implicitHeight
        clip: true

        // One column, not the two this page used to pair rows in: a
        // GroupedList row is a full-width plate with its control on the right
        // edge, and two of them side by side put two right edges on one line.
        ColumnLayout {
            id: settingsColumn
            width: scroller.width
            spacing: 12

            // ── Language ──────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Language")

                GroupedList {
                    ConfigSelectionArray {
                        icon: "translate"
                        text: Translation.tr("Word list")
                        currentValue: root.options.language
                        options: root.chipOptions(TypingLanguages.languages)
                        onSelected: value => {
                            root.options.language = value;
                            TypingLanguages.request(value);
                        }
                    }
                }
            }

            // ── Test length ───────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Test length")

                // The toolbar carries the four presets; anything else belongs
                // here rather than as a text field wedged into that row.
                GroupedList {
                    // The granularity lives in the write-back, which is the
                    // only place it ever reaches the config from anyway.
                    ConfigSlider {
                        text: Translation.tr("Time")
                        buttonIcon: "timer"
                        usePercentTooltip: false
                        from: 5
                        to: 300
                        value: root.options.time
                        onMoved: root.options.time = Math.round(value / 5) * 5
                    }

                    ConfigSlider {
                        text: Translation.tr("Words")
                        buttonIcon: "article"
                        usePercentTooltip: false
                        from: 5
                        to: 200
                        value: root.options.words
                        onMoved: root.options.words = Math.round(value / 5) * 5
                    }

                    ConfigSwitch {
                        buttonIcon: "self_improvement"
                        text: Translation.tr("Guided zen")
                        checked: root.options.zenGuided
                        onCheckedChanged: root.options.zenGuided = checked
                        StyledToolTip {
                            text: Translation.tr("Zen types generated words instead of your own, with no limit")
                        }
                    }
                }
            }

            // ── Typing surface ────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Typing surface")

                GroupedList {
                    ConfigSlider {
                        text: Translation.tr("Text size")
                        buttonIcon: "format_size"
                        usePercentTooltip: false
                        from: 16
                        to: 44
                        value: root.options.fontSize
                        onMoved: root.options.fontSize = Math.round(value)
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Visible lines")
                        icon: "table_rows"
                        currentValue: root.options.visibleLines
                        options: [
                            { displayName: "2", value: 2 },
                            { displayName: "3", value: 3 },
                            { displayName: "4", value: 4 },
                            { displayName: "5", value: 5 }
                        ]
                        onSelected: value => {
                            root.options.visibleLines = value;
                        }
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Caret")
                        icon: "text_select_start"
                        currentValue: root.options.caretStyle
                        options: [
                            { displayName: Translation.tr("line"), value: "line" },
                            { displayName: Translation.tr("block"), value: "block" },
                            { displayName: Translation.tr("underline"), value: "underline" },
                            { displayName: Translation.tr("off"), value: "off" }
                        ]
                        onSelected: value => {
                            root.options.caretStyle = value;
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "animation"
                        text: Translation.tr("Smooth caret and line motion")
                        checked: root.options.smoothCaret
                        onCheckedChanged: root.options.smoothCaret = checked
                    }

                    ConfigSwitch {
                        buttonIcon: "highlight"
                        text: Translation.tr("Highlight the current word")
                        checked: root.options.highlightCurrentWord
                        onCheckedChanged: root.options.highlightCurrentWord = checked
                        StyledToolTip {
                            text: Translation.tr("Dims every other word while you type")
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "visibility_off"
                        text: Translation.tr("Blind mode")
                        checked: root.options.blindMode
                        onCheckedChanged: root.options.blindMode = checked
                        StyledToolTip {
                            text: Translation.tr("Hides mistakes until the result")
                        }
                    }
                }
            }

            // ── Live stats ────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("While typing")

                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "speed"
                        text: Translation.tr("Live speed")
                        checked: root.options.showLiveWpm
                        onCheckedChanged: root.options.showLiveWpm = checked
                    }

                    ConfigSwitch {
                        buttonIcon: "percent"
                        text: Translation.tr("Live accuracy")
                        checked: root.options.showLiveAccuracy
                        onCheckedChanged: root.options.showLiveAccuracy = checked
                    }

                    ConfigSwitch {
                        buttonIcon: "done_all"
                        text: Translation.tr("Finish on the last word")
                        checked: root.options.finishOnLastWord
                        onCheckedChanged: root.options.finishOnLastWord = checked
                        StyledToolTip {
                            text: Translation.tr("No trailing space needed to end a words test")
                        }
                    }

                    ConfigSwitch {
                        buttonIcon: "restart_alt"
                        text: Translation.tr("Tab restarts immediately")
                        checked: root.options.quickRestart
                        onCheckedChanged: root.options.quickRestart = checked
                        StyledToolTip {
                            text: Translation.tr("Otherwise Tab points at restart and Enter presses it")
                        }
                    }
                }
            }

            // ── Keyboard ──────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Keyboard preview")

                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "keyboard"
                        text: Translation.tr("Show the keyboard")
                        checked: root.options.keyboard.enable
                        onCheckedChanged: root.options.keyboard.enable = checked
                    }

                    ConfigSwitch {
                        buttonIcon: "ads_click"
                        text: Translation.tr("Point at the next key")
                        checked: root.options.keyboard.highlightNextKey
                        onCheckedChanged: root.options.keyboard.highlightNextKey = checked
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Layout")
                        icon: "keyboard_alt"
                        currentValue: root.options.keyboard.layout
                        options: [
                            { displayName: "qwerty", value: "qwerty" },
                            { displayName: "qwertz", value: "qwertz" },
                            { displayName: "azerty", value: "azerty" },
                            { displayName: "dvorak", value: "dvorak" },
                            { displayName: "colemak", value: "colemak" }
                        ]
                        onSelected: value => {
                            root.options.keyboard.layout = value;
                        }
                    }
                }
            }

            // ── Sound ─────────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Sound")

                // Every row below the first is gated on it.
                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "volume_up"
                        text: Translation.tr("Key sounds")
                        checked: root.options.sounds.enable
                        onCheckedChanged: root.options.sounds.enable = checked
                    }

                    ConfigSwitch {
                        buttonIcon: "error"
                        text: Translation.tr("Sound on mistakes")
                        enabled: root.options.sounds.enable
                        checked: root.options.sounds.errorSound
                        onCheckedChanged: root.options.sounds.errorSound = checked
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Key sound")
                        icon: "music_note"
                        enabled: root.options.sounds.enable
                        currentValue: root.options.sounds.theme
                        options: root.chipOptions(TypingSoundPacks.clickPacks)
                        onSelected: value => {
                            root.options.sounds.theme = value;
                        }
                    }

                    ConfigSelectionArray {
                        text: Translation.tr("Mistake sound")
                        icon: "notification_important"
                        enabled: root.options.sounds.enable && root.options.sounds.errorSound
                        currentValue: root.options.sounds.errorTheme
                        options: root.chipOptions(TypingSoundPacks.errorPacks)
                        onSelected: value => {
                            root.options.sounds.errorTheme = value;
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Volume")
                        buttonIcon: "tune"
                        enabled: root.options.sounds.enable
                        from: 0
                        to: 100
                        value: root.options.sounds.volume
                        onMoved: root.options.sounds.volume = Math.round(value / 5) * 5
                    }
                }
            }

            // ── Shortcuts ─────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Keyboard shortcuts")

                // The bottom bar only has room for the common ones; the full
                // set lives here so nothing is discoverable by accident alone.
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [
                            { keys: ["Esc"], label: Translation.tr("Back, or leave this page") },
                            { keys: ["Ctrl", "R"], label: Translation.tr("Restart") },
                            { keys: ["Tab", "↵"], label: Translation.tr("Point at restart, then press it") },
                            { keys: ["Tab"], label: Translation.tr("Restart outright, when enabled above") },
                            { keys: ["Shift", "↵"], label: Translation.tr("Finish zen, or start the next test") },
                            { keys: ["Ctrl", "⌫"], label: Translation.tr("Erase the current word") },
                            { keys: ["Ctrl", "1-3"], label: Translation.tr("Time, words or zen") },
                            { keys: ["Ctrl", "G"], label: Translation.tr("Free or guided zen") },
                            { keys: ["Ctrl", "[", "]"], label: Translation.tr("Previous or next length") },
                            { keys: ["Ctrl", "P"], label: Translation.tr("Punctuation") },
                            { keys: ["Ctrl", "N"], label: Translation.tr("Numbers") },
                            { keys: ["Ctrl", "L"], label: Translation.tr("Next language") },
                            { keys: ["Ctrl", ","], label: Translation.tr("These settings") },
                            { keys: ["Ctrl", "H"], label: Translation.tr("Score history") },
                            { keys: ["Ctrl", "S"], label: Translation.tr("Statistics") }
                        ]
                        delegate: RowLayout {
                            id: shortcutRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 10

                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                color: Appearance.colors.colOnLayer1
                                text: shortcutRow.modelData.label
                            }
                            KeyHint {
                                keys: shortcutRow.modelData.keys
                                surface: Appearance.colors.colLayer1
                                onSurface: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }
            }

            // ── History ───────────────────────────────────────────────
            ContentSubsection {
                title: Translation.tr("Score history")

                GroupedList {
                    ConfigSwitch {
                        buttonIcon: "save"
                        text: Translation.tr("Keep results on this machine")
                        checked: root.options.history.enable
                        onCheckedChanged: root.options.history.enable = checked
                        StyledToolTip {
                            text: Translation.tr("Aggregate scores only — never the words or the keys")
                        }
                    }

                    ConfigSlider {
                        text: Translation.tr("Results kept")
                        buttonIcon: "format_list_numbered"
                        usePercentTooltip: false
                        enabled: root.options.history.enable
                        from: 10
                        to: 500
                        value: root.options.history.maxEntries
                        onMoved: root.options.history.maxEntries = Math.round(value / 10) * 10
                    }

                    RowLayout {
                        spacing: 10

                        MaterialSymbol {
                            text: "delete_sweep"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                color: Appearance.colors.colOnSecondaryContainer
                                text: Translation.tr("Clear every stored result")
                            }
                            StyledText {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                                text: Translation.tr("%1 results, %2 personal bests and every lifetime total")
                                    .arg(String(TypingHistory.results.length))
                                    .arg(String(TypingHistory.personalBests.length))
                            }
                        }
                        DialogButton {
                            buttonText: Translation.tr("Clear")
                            colBackground: Appearance.colors.colErrorContainer
                            colBackgroundHover: Appearance.colors.colErrorContainerHover
                            colRipple: Appearance.colors.colErrorContainerActive
                            colText: Appearance.colors.colOnErrorContainer
                            onClicked: TypingHistory.clear()
                        }
                    }
                }
            }
        }
    }

    TypingStageFade {
        target: scroller
        fadeSize: 36
    }
}
