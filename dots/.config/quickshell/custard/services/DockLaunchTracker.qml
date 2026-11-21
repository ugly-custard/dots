pragma Singleton

import QtQuick
import Quickshell
import qs.services

/**
 * Tracks dock app launches between the launch click and the window mapping,
 * so the icon can bounce until the app shows up.
 */
Singleton {
    id: root

    readonly property int timeoutMs: 10000
    // appId (lowercased) -> Timer; bump revision on every mutation so
    // isLaunching() bindings re-evaluate.
    property var pendingLaunches: ({})
    property int revision: 0

    function markLaunching(appId) {
        const key = (appId ?? "").toLowerCase();
        if (!key)
            return;
        if (root.pendingLaunches[key])
            root.pendingLaunches[key].restart();
        else
            root.pendingLaunches[key] = timeoutTimerComponent.createObject(root, { appId: key });
        root.revision++;
    }

    function clearLaunching(appId) {
        const key = (appId ?? "").toLowerCase();
        const timer = root.pendingLaunches[key];
        if (!timer)
            return;
        delete root.pendingLaunches[key];
        timer.destroy();
        root.revision++;
    }

    function isLaunching(appId) {
        void root.revision; // reactive dependency
        return !!root.pendingLaunches[(appId ?? "").toLowerCase()];
    }

    Component {
        id: timeoutTimerComponent
        Timer {
            property string appId
            interval: root.timeoutMs
            running: true
            onTriggered: root.clearLaunching(appId)
        }
    }

    Connections {
        target: TaskbarApps
        function onAppsChanged() {
            // A pending launch resolves as soon as its app has a real window.
            for (const key of Object.keys(root.pendingLaunches)) {
                if (TaskbarApps.apps.some(a => a.appId === key && a.toplevels.length > 0))
                    root.clearLaunching(key);
            }
        }
    }
}
