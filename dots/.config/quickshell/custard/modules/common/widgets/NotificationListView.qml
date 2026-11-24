pragma ComponentBehavior: Bound

import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell

StyledListView { // Scrollable window
    id: root
    property bool popup: false
    // Where the cards' groups come from and what their buttons do; the default
    // is the shell's own notification server.
    property NotificationController controller: NotificationController {}

    spacing: 3

    // Entrance transitions only while the view is on screen: a delegate
    // built while hidden started its add transition (opacity and scale from
    // 0) and the transition never advanced, leaving cards stuck part-faded.
    // A view that is not visible adds its cards at rest, and coming on
    // screen settles anything a transition left half way.
    animateAppearance: root.visible
    onVisibleChanged: {
        if (root.visible)
            Qt.callLater(root.settleDelegates);
    }
    function settleDelegates(): void {
        const children = root.contentItem?.children ?? [];
        for (let i = 0; i < children.length; i++) {
            const card = children[i];
            if (!card?.blurItem)
                continue;
            if (card.opacity < 1)
                card.opacity = 1;
            if (card.scale !== 1)
                card.scale = 1;
        }
    }

    // The painted card of every realized delegate, for a caller that needs the
    // list's painted area rather than its bounding box - the popup window's
    // blur region (see NotificationPopup.qml). The bounding box would swallow
    // the gaps between cards, and blurring a gap frosts bare wallpaper exactly
    // where the card's shadow falls.
    //
    // Recomputed on membership changes only: a Region tracks its item's
    // geometry itself, so cards resizing or sliding need no rebuild.
    property var cardItems: []

    function refreshCardItems(): void {
        let items = [];
        const children = root.contentItem?.children ?? [];
        for (let i = 0; i < children.length; i++) {
            // contentItem also holds children that are not delegates (the
            // highlight items a ListView makes), which have no card.
            const card = children[i]?.blurItem ?? null;
            if (card)
                items.push(card);
        }
        root.cardItems = items;
    }

    // Observe the delegates, not the model count: a delegate can be torn down
    // and rebuilt while `count` reads 1 throughout (a notification times out,
    // the popup hides, another arrives from the same app), and `count` is
    // raised from the layout pass, which does not run while the popup's
    // surface is down. Qt.callLater coalesces a burst and defers the read
    // until the pass that built the delegates has finished.
    Connections {
        target: root.contentItem
        function onChildrenChanged() {
            Qt.callLater(root.refreshCardItems);
        }
    }
    Component.onCompleted: Qt.callLater(root.refreshCardItems)

    model: ScriptModel {
        values: root.controller.appNames(root.popup)
    }
    delegate: NotificationGroup {
        required property int index
        required property var modelData
        popup: root.popup
        width: ListView.view.width // https://doc.qt.io/qt-6/qml-qtquick-listview.html
        controller: root.controller
        notificationGroup: root.controller.groupForApp(modelData, popup)
    }
}
