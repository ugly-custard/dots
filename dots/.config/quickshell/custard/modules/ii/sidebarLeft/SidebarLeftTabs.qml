import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Qt5Compat.GraphicalEffects

Item {
    id: root
    required property var pages
    property int sidebarPadding: 10
    // TaildropPanel shows only while the Tailnet page is the open one.
    readonly property int tailnetIndex: root.pages.findIndex(page => page.key === "tailnet")

    function focusActiveItem() {
        swipeView.currentItem?.forceActiveFocus()
    }

    function goTo(key) {
        const index = root.pages.findIndex(page => page.key === key)
        if (index >= 0) swipeView.currentIndex = index
    }

    Keys.onPressed: (event) => {
        if (event.modifiers === Qt.ControlModifier) {
            if (event.key === Qt.Key_PageDown) {
                swipeView.incrementCurrentIndex()
                event.accepted = true;
            }
            else if (event.key === Qt.Key_PageUp) {
                swipeView.decrementCurrentIndex()
                event.accepted = true;
            }
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: sidebarPadding
        }
        spacing: verticalTabBar.expanded ? -2 : 0

        VerticalTabBar {
            id: verticalTabBar
            visible: root.pages.length > 0
            Layout.fillWidth: true
            tabButtonList: root.pages
            currentIndex: swipeView.currentIndex
            onCurrentIndexRequested: index => {
                swipeView.currentIndex = Math.max(0, Math.min(swipeView.count - 1, index));
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: swipeView.implicitWidth
            implicitHeight: swipeView.implicitHeight
            topLeftRadius: 0
            bottomLeftRadius: Appearance.rounding.normal
            topRightRadius: 0
            bottomRightRadius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1

            SwipeView { // Content pages
                id: swipeView
                anchors.fill: parent
                spacing: 12

                clip: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: swipeView.width
                        height: swipeView.height
                        radius: Appearance.rounding.small
                    }
                }

                Repeater {
                    // Keyed by string so a page toggling on or off adds or
                    // drops only its own page; the others keep their state.
                    model: ScriptModel { values: root.pages.map(page => page.key) }
                    delegate: Loader {
                        required property string modelData
                        sourceComponent: root.pages.find(page => page.key === modelData)?.component ?? null
                    }
                }
            }

            StyledText {
                visible: root.pages.length === 0
                anchors.centerIn: parent
                text: Translation.tr("Enjoy your empty sidebar...")
                color: Appearance.colors.colSubtext
            }
        }

        TaildropPanel {
            // The column's own spacing keeps the tab bar flush against the
            // content pane, so this asks for its gap itself.
            Layout.topMargin: sidebarPadding
            visible: root.tailnetIndex >= 0 && swipeView.currentIndex === root.tailnetIndex
            Layout.fillWidth: true
        }
    }
}
