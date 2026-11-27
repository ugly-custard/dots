pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

/**
 * Manages a HyprlandFocusGrab that's to be shared by all windows.
 * "Persistent" is for windows that should always be included but not closed on dismiss, like bar and onscreen keyboard.
 * "Dismissable" is for stuff like sidebars.
 **/
 
Singleton {
    id: root

    signal dismissed()

    property list<var> persistent: []
    property list<var> dismissable: []

    function dismiss() {
        root.dismissable = [];
        root.dismissed();
    }


    function addPersistent(window) {
        if (root.persistent.indexOf(window) === -1) {
            root.persistent.push(window);
        }
    }

    function removePersistent(window) {
        var index = root.persistent.indexOf(window);
        if (index !== -1) {
            root.persistent.splice(index, 1);
        }
    }

    function addDismissable(window) {
        if (root.dismissable.indexOf(window) === -1) {
            root.dismissable.push(window);
        }
    }

    function removeDismissable(window) {
        var index = root.dismissable.indexOf(window);
        if (index !== -1) {
            root.dismissable.splice(index, 1);
        }
    }

    // Whether anything inside `item` has active focus. Walking up from the window's
    // focus item instead of down the tree: a downward walk inside the binding below
    // made it depend on every item's children, so opening settings re-walked the
    // whole tree per created item (~100 s frozen).
    function hasFocusIn(item) {
        for (let f = item?.Window.activeFocusItem; f; f = f.parent)
            if (f === item) return true;
        return false;
    }

    HyprlandFocusGrab {
        id: grab
        windows: root.dismissable.every(w => !w?.focusable) || root.dismissable.some(w => root.hasFocusIn(w?.contentItem)) ? [...root.dismissable, ...root.persistent] : [...root.dismissable]
        active: WM.compositor === "hyprland" && root.dismissable.length > 0
        onCleared: () => {
            root.dismiss();
        }
    }
}