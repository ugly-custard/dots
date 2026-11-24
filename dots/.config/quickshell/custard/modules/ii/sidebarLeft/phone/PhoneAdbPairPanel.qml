pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "phone_cards.js" as PhoneCards

/**
 * What the Android Apps page draws when App Mode has no transport, which
 * on Android 11+ is a job rather than a paragraph.
 *
 * The page used to print a recipe - open a terminal, type `adb pair
 * host:port code`, then `adb connect host:port` - and the maintainer's
 * objection was the right one: the shell can run those. It does, as
 * constant argv through `PhoneDeps` (which owns every other adb fact the
 * tab has), and each step's line here is the one adb actually printed
 * rather than a sentence written for it.
 *
 * Three states, because "no phone on ADB" was three facts wearing one
 * message:
 *
 *   absent    - adb is not installed at all, which the old panel assumed
 *               away. Nothing on this page can work and no amount of
 *               fiddling with the phone changes it.
 *   broken    - adb is installed and cannot start. The dynamic loader's
 *               own missing library is what is drawn, because "is the app
 *               open on your phone" is the message that class of failure
 *               used to get (see PhoneDeps.parseLoaderFailure).
 *   noDevice  - adb works and lists nothing, which is the state the
 *               pairing form is for.
 *
 * Pairing is a QR code first: the phone's "Pair device with QR code" scans
 * it and PhoneAdb finishes the job over adb's own mDNS browser, so nothing
 * is read off the phone. Without qrencode, or when the user prefers, the
 * six-digit code form remains, its ports prefilled from `adb mdns services`
 * and the host from the address KDE Connect already reaches the phone on.
 * Connect needs no address at all: it asks mDNS for `_adb-tls-connect._tcp`.
 */
ColumnLayout {
    id: root

    // "" while there is nothing to say. Read as a tri-state through
    // PhoneDeps.ready: every flag in that singleton starts false, so a plain
    // falsy test would draw this panel for the first frames of every session
    // (b591575c4's rule, one surface along).
    readonly property string mode: {
        if (!PhoneDeps.ready)
            return "";
        if (!PhoneDeps.adbPresent)
            return "absent";
        if (PhoneDeps.adbRunError.length > 0)
            return "broken";
        if (!PhoneDeps.adbDevice)
            return "noDevice";
        return "";
    }

    readonly property bool shown: root.mode.length > 0

    // The install command for this machine, so the absent state carries the
    // one thing that fixes it. `PhoneDeps.dependency` is the same table the
    // install guide draws, and `initialDistro` is the same fallback.
    readonly property var adbDependency: PhoneDeps.dependency("android-tools")
    readonly property string adbInstallCommand:
        PhoneCards.firstCommand(PhoneCards.commandFor(root.adbDependency,
                                                      PhoneCards.initialDistro(PhoneDeps.distro)))

    // The host half of both addresses, which is the part the shell honestly
    // knows: KDE Connect reports where it reaches the phone, and that is the
    // same LAN address wireless debugging listens on. The PORTS are not
    // knowable from it - Android re-rolls both every time the switch is
    // flipped - so a suggestion with no port is offered as a head start
    // rather than as an address, and the Pair button stays refused until the
    // port is there.
    readonly property string knownHost: PhoneDeps.preferredWirelessHost()

    // What was last put into each field on the shell's behalf. A suggestion
    // is an ASSIGNMENT and never a binding on `text`: a binding would be
    // destroyed by the first keystroke (#158's shape), and comparing against
    // what was last suggested is what stops a discovery landing after the
    // user has typed from taking their typing away.
    property string pairSuggested: ""
    property string connectSuggested: ""

    function offerPairAddress(next: string): void {
        if (next.length === 0)
            return;
        if (pairAddressField.text.length > 0 && pairAddressField.text !== root.pairSuggested)
            return;
        pairAddressField.text = next;
        root.pairSuggested = next;
    }

    function offerConnectAddress(next: string): void {
        if (next.length === 0)
            return;
        if (connectAddressField.text.length > 0 && connectAddressField.text !== root.connectSuggested)
            return;
        connectAddressField.text = next;
        root.connectSuggested = next;
    }

    function offerEverythingKnown(): void {
        root.offerPairAddress(PhoneAdb.pairingAddress.length > 0
                              ? PhoneAdb.pairingAddress : root.knownHost);
        root.offerConnectAddress(PhoneAdb.connectAddress.length > 0
                                 ? PhoneAdb.connectAddress : root.knownHost);
    }

    Component.onCompleted: {
        root.offerEverythingKnown();
        if (root.wantsQr) PhoneAdb.startQrPairing();
    }
    onKnownHostChanged: root.offerEverythingKnown()

    // A QR code is drawn whenever the panel is asking for a phone, and given
    // up when it stops asking, so nothing polls mDNS behind a closed page.
    // Read from the flags rather than `mode`, which blanks while any probe
    // re-runs: the card stack's device poll would otherwise swap the code for
    // a new one every few seconds, under a phone that may be scanning it.
    readonly property bool wantsQr: PhoneDeps.qrencode && PhoneDeps.adb && !PhoneDeps.adbDevice
    onWantsQrChanged: {
        if (root.wantsQr) PhoneAdb.startQrPairing();
        else PhoneAdb.cancelQrPairing();
    }
    Component.onDestruction: PhoneAdb.cancelQrPairing()

    // An observation of the two results, rather than a poll or a binding on
    // `text`: a discovery that answers while the panel is open has to reach
    // the fields, and a discovery that answers with nothing must leave them
    // exactly as they were.
    Connections {
        target: PhoneAdb

        function onPairingAddressChanged(): void {
            root.offerPairAddress(PhoneAdb.pairingAddress);
        }

        function onConnectAddressChanged(): void {
            root.offerConnectAddress(PhoneAdb.connectAddress);
        }
    }

    Layout.fillWidth: true
    // A layout nested in a layout fills by default, which would take the
    // page's whole leftover and leave the app list nothing.
    Layout.fillHeight: false
    spacing: 8

    // ---- what is wrong, and the route that needs no shell at all ----------
    NoticeBox {
        id: diagnosis

        Layout.fillWidth: true
        // A phone that is simply not connected yet is the normal first state
        // of the page, not a fault; only a missing or broken adb is an error.
        colBackground: root.mode === "noDevice" ? Appearance.colors.colSecondaryContainer : Appearance.colors.colErrorContainer
        colOnBackground: root.mode === "noDevice" ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnErrorContainer
        materialIcon: root.mode === "broken" ? "warning" : root.mode === "noDevice" ? "phonelink" : "usb_off"
        text: {
            if (root.mode === "absent")
                return Translation.tr("App Mode starts each app over ADB, and adb is not installed on this machine.");
            if (root.mode === "broken")
                return Translation.tr("adb is installed and cannot start: the dynamic loader cannot find %1. The package was built against an older library than this system ships, so it needs rebuilding or reinstalling.").arg(PhoneDeps.adbRunError);
            return Translation.tr("Connect your phone. Turn on Wireless debugging and pair it below, or use a USB cable. Its apps show here once it is connected.");
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: 6

            StyledText {
                id: installCommandLabel
                Layout.fillWidth: true
                visible: (root.mode === "absent" || root.mode === "broken")
                    && root.adbInstallCommand.length > 0
                // A package manager command is not markup, and it is not this
                // repo's string either - it comes out of the dependency table.
                textFormat: Text.PlainText
                text: root.adbInstallCommand
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: diagnosis.colOnBackground
                wrapMode: Text.WrapAnywhere
            }

            StyledText {
                id: usbRouteTitle
                Layout.fillWidth: true
                visible: root.mode === "noDevice"
                text: Translation.tr("Over a USB cable")
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: diagnosis.colOnBackground
                wrapMode: Text.WordWrap
            }

            StyledText {
                id: usbRouteBody
                Layout.fillWidth: true
                visible: root.mode === "noDevice"
                text: Translation.tr("Settings → System → Developer options → USB debugging. Plug the cable in and accept the fingerprint the phone asks about.")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: diagnosis.colOnBackground
                wrapMode: Text.WordWrap
            }
        }
    }

    // ---- ...and the route that is a job the shell can do ------------------
    ContentSubsection {
        id: wirelessSection

        visible: root.mode === "noDevice"
        title: Translation.tr("Pair over Wi-Fi")

        StyledText {
            id: wirelessIntro
            Layout.fillWidth: true
            visible: PhoneDeps.qrencode
            text: Translation.tr("On the phone: Developer options → Wireless debugging → Pair device with QR code, then scan this.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            wrapMode: Text.WordWrap
        }

        Rectangle {
            id: qrCard

            Layout.fillWidth: true
            Layout.topMargin: 4
            visible: PhoneDeps.qrencode
            implicitHeight: qrColumn.implicitHeight + 12 * 2
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2

            ColumnLayout {
                id: qrColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 12
                }
                spacing: 8

                QrCode {
                    id: qrCode
                    Layout.alignment: Qt.AlignHCenter
                    matrix: PhoneAdb.qrMatrix
                    // Scanned codes are dimmed so an old one is not scanned twice.
                    opacity: PhoneAdb.qrState === "waiting" ? 1 : 0.25
                }

                StatusLine {
                    id: qrStatus
                    shownWhen: PhoneAdb.qrState !== "idle"
                    glyph: PhoneAdb.qrState === "failed" ? "error"
                        : PhoneAdb.qrState === "paired" ? "check_circle"
                        : PhoneAdb.qrState === "pairing" ? "sync" : "qr_code_scanner"
                    message: {
                        switch (PhoneAdb.qrState) {
                        case "generating": return Translation.tr("Drawing the code…");
                        case "waiting": return Translation.tr("Waiting for the phone to scan the code…");
                        case "pairing": return Translation.tr("Scanned. Pairing…");
                        case "paired": return Translation.tr("Paired. Connecting…");
                        case "failed": return PhoneAdb.qrMessage;
                        }
                        return "";
                    }
                }

                RippleButtonWithIcon {
                    id: newCodeButton
                    Layout.alignment: Qt.AlignHCenter
                    visible: PhoneAdb.qrState === "failed" || PhoneAdb.qrState === "waiting"
                    materialIcon: "refresh"
                    materialIconFill: false
                    colBackground: Appearance.colors.colLayer3
                    colBackgroundHover: Appearance.colors.colLayer3Hover
                    colRipple: Appearance.colors.colLayer3Active
                    mainText: Translation.tr("New code")
                    onClicked: PhoneAdb.startQrPairing()
                }
            }
        }

        StyledText {
            id: codeIntro
            Layout.fillWidth: true
            Layout.topMargin: 4
            text: PhoneDeps.qrencode
                ? Translation.tr("Or with a code: Wireless debugging → Pair device with pairing code. Find the ports fills both addresses in.")
                : Translation.tr("On the phone: Developer options → Wireless debugging → Pair device with pairing code. That screen shows an address and a six-digit code; Find the ports fills both addresses in.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            wrapMode: Text.WordWrap
        }

        Rectangle {
            id: formCard

            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: formColumn.implicitHeight + 12 * 2
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2

            ColumnLayout {
                id: formColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 12
                }
                spacing: 6

                // ---- step one: pair ---------------------------------------
                StyledText {
                    id: pairStepLabel
                    Layout.fillWidth: true
                    text: Translation.tr("1 · Pairing address and code")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    // ToolbarTextField declares Layout.fillHeight of its own,
                    // which makes a row holding one unbounded and lets it eat
                    // the column (f29079c51).
                    Layout.fillHeight: false
                    spacing: 6

                    ToolbarTextField {
                        id: pairAddressField
                        Layout.fillWidth: true
                        enabled: PhoneDeps.pairState !== "busy"
                        placeholderText: Translation.tr("192.168.1.42:37129")
                    }

                    ToolbarTextField {
                        id: pairCodeField
                        Layout.fillWidth: false
                        Layout.preferredWidth: Appearance.font.pixelSize.huge * 5
                        enabled: PhoneDeps.pairState !== "busy"
                        maximumLength: 6
                        inputMethodHints: Qt.ImhDigitsOnly
                        placeholderText: Translation.tr("123456")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    spacing: 6

                    RippleButtonWithIcon {
                        id: pairButton
                        enabled: PhoneDeps.pairState !== "busy"
                            && PhoneDeps.pairInputsReady(pairAddressField.text, pairCodeField.text)
                        materialIcon: "link"
                        materialIconFill: false
                        colBackground: Appearance.colors.colLayer3
                        colBackgroundHover: Appearance.colors.colLayer3Hover
                        colRipple: Appearance.colors.colLayer3Active
                        mainText: PhoneDeps.pairState === "busy"
                            ? Translation.tr("Pairing…") : Translation.tr("Pair")
                        onClicked: PhoneDeps.pairWireless(pairAddressField.text, pairCodeField.text)
                    }

                    RippleButtonWithIcon {
                        id: discoverButton
                        enabled: PhoneAdb.portsState !== "searching"
                        materialIcon: "wifi_find"
                        materialIconFill: false
                        colBackground: Appearance.colors.colLayer3
                        colBackgroundHover: Appearance.colors.colLayer3Hover
                        colRipple: Appearance.colors.colLayer3Active
                        mainText: PhoneAdb.portsState === "searching"
                            ? Translation.tr("Looking…") : Translation.tr("Find the ports")
                        onClicked: PhoneAdb.findPorts()

                        StyledToolTip {
                            text: Translation.tr("Ask the network which ports the phone is advertising")
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                StatusLine {
                    id: discoveryStatus
                    shownWhen: PhoneAdb.portsState !== "idle"
                    glyph: PhoneAdb.portsState === "searching" ? "search"
                        : (PhoneAdb.pairingAddress.length > 0
                           || PhoneAdb.connectAddress.length > 0) ? "check_circle" : "info"
                    message: {
                        if (PhoneAdb.portsState === "searching")
                            return Translation.tr("Asking the network…");
                        if (PhoneAdb.pairingAddress.length === 0
                            && PhoneAdb.connectAddress.length === 0)
                            return Translation.tr("Nothing is advertising wireless debugging. The pairing screen only advertises while it is open, so leave it on the phone and try again.");
                        if (PhoneAdb.pairingAddress.length === 0)
                            return Translation.tr("Found the connect port. The pairing one is only advertised while the pairing screen is open on the phone.");
                        return Translation.tr("Found both ports.");
                    }
                }

                StatusLine {
                    id: pairStatus
                    shownWhen: PhoneDeps.pairState === "ok" || PhoneDeps.pairState === "failed"
                    glyph: PhoneDeps.pairState === "ok" ? "check_circle" : "error"
                    // What adb printed, never a sentence written here: the
                    // whole point of running the command instead of quoting
                    // it is that its answer is the one the user gets.
                    message: PhoneDeps.pairMessage
                }

                // ---- step two: connect ------------------------------------
                StyledText {
                    id: connectStepLabel
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    text: Translation.tr("2 · Connect. Empty asks the network for the address.")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    spacing: 6

                    ToolbarTextField {
                        id: connectAddressField
                        Layout.fillWidth: true
                        enabled: PhoneDeps.connectState !== "busy"
                        placeholderText: Translation.tr("192.168.1.42:41235")
                    }

                    RippleButtonWithIcon {
                        id: connectButton
                        // A typed address is the user's; anything else - empty,
                        // or only what discovery suggested - is asked of mDNS
                        // afresh, because the port changes with every toggle.
                        readonly property bool typed: connectAddressField.text.length > 0
                            && connectAddressField.text !== root.connectSuggested
                        enabled: PhoneDeps.connectState !== "busy" && PhoneAdb.autoState !== "searching"
                            && (!connectButton.typed || PhoneDeps.connectInputReady(connectAddressField.text))
                        materialIcon: "power"
                        materialIconFill: false
                        colBackground: Appearance.colors.colLayer3
                        colBackgroundHover: Appearance.colors.colLayer3Hover
                        colRipple: Appearance.colors.colLayer3Active
                        mainText: PhoneDeps.connectState === "busy" || PhoneAdb.autoState === "searching"
                            ? Translation.tr("Connecting…") : Translation.tr("Connect")
                        onClicked: {
                            if (connectButton.typed) PhoneDeps.connectWireless(connectAddressField.text);
                            else PhoneAdb.autoConnect();
                        }
                    }
                }

                StatusLine {
                    id: autoConnectStatus
                    shownWhen: PhoneAdb.autoState === "notFound"
                    glyph: "info"
                    message: Translation.tr("No phone is advertising wireless debugging. Turn it on under Developer options, on the same network.")
                }

                StatusLine {
                    id: connectStatus
                    shownWhen: PhoneDeps.connectState === "ok" || PhoneDeps.connectState === "failed"
                    glyph: PhoneDeps.connectState === "ok" ? "check_circle" : "error"
                    message: PhoneDeps.connectMessage
                }

                StyledText {
                    id: closingNote
                    Layout.fillWidth: true
                    text: Translation.tr("The tab keeps asking while it is open. As soon as a device answers, this goes and the app list is fetched on its own.")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    // One line of feedback: a glyph and whatever the step has to say. A
    // component rather than four copies, because the four differ only in
    // which property they read and a fourth hand-written copy is how three
    // come to disagree about their own spacing.
    component StatusLine: RowLayout {
        id: statusLine

        property bool shownWhen: false
        property string glyph: "info"
        property string message: ""

        Layout.fillWidth: true
        Layout.fillHeight: false
        visible: statusLine.shownWhen && statusLine.message.length > 0
        spacing: 4

        MaterialSymbol {
            Layout.alignment: Qt.AlignTop
            text: statusLine.glyph
            iconSize: Appearance.font.pixelSize.normal
            color: statusLine.glyph === "error"
                ? Appearance.colors.colError : Appearance.colors.colSubtext
        }

        StyledText {
            Layout.fillWidth: true
            // adb writes this, so it is never markup.
            textFormat: Text.PlainText
            text: statusLine.message
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: statusLine.glyph === "error"
                ? Appearance.colors.colError : Appearance.colors.colSubtext
            wrapMode: Text.WordWrap
        }
    }

    // A QR code drawn module by module, dark on white with at least the
    // four-module quiet zone scanners expect, whatever the shell's palette is.
    // The square never hides or resizes itself, and repaints whenever it is
    // shown again: a Canvas asked to repaint while hidden or being resized
    // drops the request, which left a blank code.
    component QrCode: Rectangle {
        id: qr

        property var matrix: []
        readonly property int modules: qr.matrix.length
        readonly property int quiet: 4
        readonly property real cell: qr.modules > 0 ? Math.floor(qr.width / (qr.modules + qr.quiet * 2)) : 0
        readonly property real inset: (qr.width - qr.cell * qr.modules) / 2

        implicitWidth: 200
        implicitHeight: 200
        radius: Appearance.rounding.small
        color: "white"

        onMatrixChanged: canvas.requestPaint()

        Canvas {
            id: canvas
            anchors.fill: parent
            onVisibleChanged: if (visible) requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "black";
                for (let y = 0; y < qr.modules; y++) {
                    const row = qr.matrix[y];
                    for (let x = 0; x < row.length; x++)
                        if (row.charAt(x) === "1")
                            ctx.fillRect(qr.inset + x * qr.cell, qr.inset + y * qr.cell, qr.cell, qr.cell);
                }
            }
        }
    }
}
