import qs
import qs.modules.common
import "../functions/bar_popup_slot.js" as BarPopupSlot
import QtQuick

// A bar popup is a declaration plus a hover state machine; it owns no surface.
// Its content is declared here, unparented and windowless, and BarPopupOverlay
// parents it into the one card it hosts on one layer surface per screen when
// this popup claims GlobalStates.activeBarPopup.
QtObject {
    id: root
    property Item hoverTarget
    default property Item contentItem
    // Inset between the card's body and this popup's content.
    property real contentPadding: 8
    // Interactive popups can remain open after the pointer leaves the bar.
    // Passive users keep the hover-only behaviour, and are not gated by the
    // tooltip settings: a pin is a deliberate click.
    property bool pinnedOpen: false

    // Set while this popup is animating its OWN size. The card normally eases
    // to whatever it shows; chasing content that is easing too, it trails and
    // clips the overhang. While set the card takes the content's size directly.
    property bool contentDrivesSize: false
    // With click-to-show the widget's MouseArea has hover off, so containsMouse
    // only reads true while it is pressed.
    readonly property bool targetHovered: (hoverTarget?.containsMouse ?? false)
        && Config.options.bar.tooltips.enable
        && (!Config.options.bar.tooltips.clickToShow || ((hoverTarget.pressedButtons ?? Qt.LeftButton) & Qt.LeftButton))
    property bool popupHovered: false
    property bool hoverHeld: false
    readonly property bool popupVisible: pinnedOpen || hoverHeld

    // Written by the overlay showing this popup, for consumers that need to
    // know whether this popup currently holds the card.
    property var surfaceWindow: null

    // Raised by the overlay's focus grab when a click lands outside the card.
    // A signal rather than the overlay writing `pinnedOpen = false`: SysTray
    // binds pinnedOpen, and assigning would break the binding.
    signal dismissRequested()

    // Raised immediately before the overlay unparents this popup's content.
    // Anything holding the content's window - a menu anchored to it - must let
    // go here: once the reparent starts Qt tears the window association down
    // and re-evaluates every binding that read it, with the item half destroyed.
    signal aboutToRelease()

    // Windows that belong to this popup but are not the card (a tray item's
    // context menu). The overlay's focus grab counts them as inside, or opening
    // one would read as a click outside and dismiss the popup that owns it.
    property var extraGrabWindows: []

    // A click-toggled popup's widget never reports hover, so becoming visible
    // is the only moment it can claim the card.
    onPopupVisibleChanged: if (popupVisible) claimSlot()
    Component.onCompleted: if (popupVisible) claimSlot()

    // A widget dropped from the bar while its card is up destroys this popup
    // and its content under the overlay; vacate so the card exits instead of
    // stranding with a live input mask.
    Component.onDestruction: GlobalStates.releaseBarPopup(root)

    function updateHoverHold() {
        if (targetHovered || popupHovered) {
            hoverCloseTimer.stop();
            hoverHeld = true;
        } else if (hoverHeld) {
            hoverCloseTimer.restart();
        }
    }

    property Timer hoverCloseTimer: Timer {
        interval: 180
        onTriggered: root.hoverHeld = false
    }

    function claimSlot() {
        GlobalStates.claimBarPopup(root);
    }

    // Asked by the slot when another popup takes the card.
    function releaseHoverHold() {
        if (BarPopupSlot.shouldDropHoverHold({
            hoverHeld: root.hoverHeld,
            targetHovered: root.targetHovered,
            popupHovered: root.popupHovered,
        })) {
            root.hoverCloseTimer.stop();
            root.hoverHeld = false;
        }
    }

    // Claim the moment the widget is hovered, so a neighbour still open
    // collapses before it can paint over this one.
    onTargetHoveredChanged: {
        if (targetHovered) claimSlot();
        updateHoverHold();
    }
    onPopupHoveredChanged: updateHoverHold()
}
