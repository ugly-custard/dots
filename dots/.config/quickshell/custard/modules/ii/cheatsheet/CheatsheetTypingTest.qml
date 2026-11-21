pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.cheatsheet.typing
import qs.services

/**
 * The typing test as a cheatsheet page.
 *
 * The test itself is TypingTestSurface (ported from the p3drovfx fork, where
 * the launcher hosts the same surface; here the cheatsheet is its only host).
 * This file is only the frame: the key hint bar under the stage, and the
 * focus and Escape wiring the cheatsheet expects from a page. It fills the
 * page area it is given, and exists only while its tab is current.
 */
Item {
    id: root

    // The surface wants the focus on its own input sink when it comes up, or
    // the first keystroke goes nowhere.
    Component.onCompleted: Qt.callLater(surface.focusInput)

    // Escape closes an open settings, history or stats page before it reaches
    // the cheatsheet and closes the whole window.
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && surface.handleEscape())
            event.accepted = true;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.sizes.elevationMargin
        spacing: 4

        TypingTestSurface {
            id: surface
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        RowLayout {
            Layout.fillWidth: true
            visible: surface.statusText.length > 0
                || surface.hints.length > 0 || Object.keys(surface.primaryHint).length > 0

            StyledText {
                Layout.fillWidth: true
                visible: surface.statusText.length > 0
                text: surface.statusText
                elide: Text.ElideRight
                color: Appearance.colors.colOnSurfaceVariant
                font.pixelSize: Appearance.font.pixelSize.small
            }

            Item {
                Layout.fillWidth: true
                visible: surface.statusText.length === 0
            }

            KeyHintBar {
                hints: surface.primaryHint.label
                    ? [surface.primaryHint].concat(surface.hints) : surface.hints
                surface: Appearance.colors.colSurfaceContainerHigh
                onSurface: Appearance.colors.colOnSurface
            }
        }
    }
}
