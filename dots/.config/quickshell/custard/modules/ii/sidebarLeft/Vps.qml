pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

/**
 * Oracle Cloud VPS panel: every account in ~/.oci/config, what each one's
 * instances are doing, and how much of each account's OWN Always Free
 * allowance the month has spent.
 *
 * One account section per profile, each holding that account's tenancy-wide
 * meters (never summed across accounts - two accounts are two independent
 * 3000-OCPU-hour grants) and a card per instance in it. Every figure comes
 * from the `OciVps` singleton, which reads Oracle's own metered quantities
 * rather than multiplying the current shape by elapsed time - the allowance
 * section leads with a graph for that reason: an instance resized mid-month
 * draws a step, and inferring usage from the shape running now would draw a
 * straight line at the wrong height.
 */
Item {
    id: root
    property real padding: 8

    /**
     * The palette for an allowance's four bands. Amber and red are the theme's
     * own error/tertiary roles rather than literal colours, so a light theme
     * gets a legible warning instead of a fixed dark-theme yellow.
     */
    function statusColor(status: string): color {
        switch (status) {
        case "over": return Appearance.colors.colError
        case "critical": return Appearance.colors.colError
        case "watch": return Appearance.colors.colTertiary
        default: return Appearance.colors.colPrimary
        }
    }

    function statusLabel(status: string): string {
        switch (status) {
        case "over": return Translation.tr("Over limit")
        case "critical": return Translation.tr("Watch closely")
        case "watch": return Translation.tr("Watch")
        default: return Translation.tr("Safe")
        }
    }

    function stateLabel(state: string): string {
        return state.length > 0 ? state : Translation.tr("Unknown")
    }

    // ---------- reusable pieces ----------

    // One allowance: what is spent, the bar, and where the month lands if
    // nothing changes. The projection is the number that actually decides
    // whether to shut something down, so it is never hidden behind a hover.
    component Meter: ColumnLayout {
        id: meterRoot
        required property string label
        required property var meter
        required property string formatted
        required property string formattedLimit
        required property string projected

        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                Layout.fillWidth: true
                text: meterRoot.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledText {
                text: `${meterRoot.formatted} / ${meterRoot.formattedLimit}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer2
            }
        }

        Rectangle {
            id: track
            Layout.fillWidth: true
            implicitHeight: 8
            radius: Appearance.rounding.full
            color: Appearance.colors.colSecondaryContainer

            Rectangle {
                width: Math.max(0, Math.min(1, (meterRoot.meter?.percent ?? 0) / 100)) * track.width
                height: parent.height
                radius: parent.radius
                color: root.statusColor(meterRoot.meter?.status ?? "safe")

                Behavior on width {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                text: `${(meterRoot.meter?.percent ?? 0).toFixed(1)}%`
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            Item { Layout.fillWidth: true }
            StyledText {
                text: Translation.tr("month-end ~%1 (%2%)")
                    .arg(meterRoot.projected)
                    .arg((meterRoot.meter?.projectedPercent ?? 0).toFixed(0))
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: root.statusColor(meterRoot.meter?.projectedStatus ?? "safe")
            }
        }
    }

    // A live reading from Monitoring. Absent is drawn as a dash, because a
    // reading of zero and an agent that stopped reporting are different facts.
    component StatTile: Rectangle {
        id: tileRoot
        required property string symbol
        required property string label
        required property real value
        required property string suffix

        Layout.fillWidth: true
        implicitHeight: 64
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer3

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 2

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: tileRoot.symbol
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: tileRoot.value < 0 ? "-" : tileRoot.value.toFixed(1) + tileRoot.suffix
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnLayer2
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: tileRoot.label
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
    }

    // One instance: identity, lifecycle actions, live utilisation, and what it
    // drew of its account's shared allowance. Collapsed to a summary row by
    // default - the account section above already states the account-wide
    // verdict, so a card's own detail is opt-in, the same call `Tailnet.qml`
    // made for its device list.
    component InstanceCard: RippleButton {
        id: card
        required property var instance
        required property string profile
        property bool expanded: false
        // Which destructive action is armed and waiting for its second tap.
        // Card-local: arming one instance must never touch a sibling's.
        property string armed: ""

        readonly property bool running: card.instance.state === "RUNNING"
        readonly property bool pending: OciVps.instanceIsPending(card.instance.id)

        Layout.fillWidth: true
        clip: true
        buttonRadius: Appearance.rounding.normal
        colBackground: card.expanded ? Appearance.colors.colLayer3 : Appearance.colors.colLayer2
        colBackgroundHover: card.expanded ? Appearance.colors.colLayer3Hover : Appearance.colors.colLayer2Hover
        colRipple: card.expanded ? Appearance.colors.colLayer3Active : Appearance.colors.colLayer2Active
        pointingHandCursor: true
        horizontalPadding: 12
        verticalPadding: 10

        implicitHeight: cardCol.implicitHeight + verticalPadding * 2
        Behavior on implicitHeight {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        onClicked: card.expanded = !card.expanded

        contentItem: ColumnLayout {
            id: cardCol
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: Appearance.rounding.full
                    color: card.running ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHighest

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "dns"
                        iconSize: Appearance.font.pixelSize.larger
                        color: card.running ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: card.instance.name.length > 0 ? card.instance.name : Translation.tr("Instance")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colOnLayer2
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: card.pending
                            ? Translation.tr("Sending %1...").arg(OciVps.pendingAction)
                            : `${card.instance.ocpus} OCPU · ${card.instance.memoryGb} GB`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    implicitWidth: stateText.implicitWidth + 12
                    implicitHeight: 22
                    radius: Appearance.rounding.full
                    color: card.running ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHighest

                    StyledText {
                        id: stateText
                        anchors.centerIn: parent
                        text: root.stateLabel(card.instance.state)
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: card.running ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                    }
                }

                MaterialSymbol {
                    text: "keyboard_arrow_down"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colSubtext
                    rotation: card.expanded ? 180 : 0
                    Behavior on rotation {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                }
            }

            // ---- expanded detail ----
            ColumnLayout {
                visible: card.expanded
                Layout.fillWidth: true
                Layout.topMargin: 10
                spacing: 8

                // ---- lifecycle actions: two taps for anything destructive ----
                RowLayout {
                    Layout.fillWidth: true
                    visible: card.armed.length === 0
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: card.pending ? Translation.tr("Working...")
                            : OciVps.inTransition(card.instance.state) ? card.instance.state
                            : Translation.tr("Power")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                    }
                    GroupButton {
                        baseWidth: 34
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        enabled: OciVps.canStart(card.instance)
                        onClicked: OciVps.performAction("start", card.profile, card.instance.id)
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "play_arrow"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colSubtext
                        }
                        StyledToolTip { text: Translation.tr("Start the instance") }
                    }
                    GroupButton {
                        baseWidth: 34
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        enabled: OciVps.canReboot(card.instance)
                        onClicked: card.armed = "reboot"
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "restart_alt"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colSubtext
                        }
                        StyledToolTip { text: Translation.tr("Reboot gracefully") }
                    }
                    GroupButton {
                        baseWidth: 34
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        enabled: OciVps.canStop(card.instance)
                        onClicked: card.armed = "stop"
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "power_settings_new"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colError
                        }
                        StyledToolTip { text: Translation.tr("Shut down gracefully") }
                    }
                }

                // ---- armed: the confirm row replaces the buttons in place ----
                RowLayout {
                    Layout.fillWidth: true
                    visible: card.armed.length > 0
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: card.armed === "stop"
                            ? Translation.tr("Shut down %1?").arg(card.instance.name)
                            : Translation.tr("Reboot %1?").arg(card.instance.name)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer2
                        elide: Text.ElideRight
                    }
                    GroupButton {
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        onClicked: card.armed = ""
                        contentItem: StyledText {
                            anchors.centerIn: parent
                            text: Translation.tr("Cancel")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                    GroupButton {
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        colBackground: Appearance.colors.colErrorContainer
                        onClicked: {
                            OciVps.performAction(card.armed, card.profile, card.instance.id)
                            card.armed = ""
                        }
                        contentItem: StyledText {
                            anchors.centerIn: parent
                            text: card.armed === "stop" ? Translation.tr("Shut down") : Translation.tr("Reboot")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnErrorContainer
                        }
                    }
                }

                // ---- live utilisation ----
                RowLayout {
                    Layout.fillWidth: true
                    visible: card.running
                    spacing: 6

                    StatTile {
                        symbol: "memory"
                        label: Translation.tr("CPU")
                        value: OciVps.liveValue(card.instance, "cpuPercent")
                        suffix: "%"
                    }
                    StatTile {
                        symbol: "memory_alt"
                        label: Translation.tr("Memory")
                        value: OciVps.liveValue(card.instance, "memoryPercent")
                        suffix: "%"
                    }
                    StatTile {
                        symbol: "speed"
                        label: Translation.tr("Load")
                        value: OciVps.liveValue(card.instance, "loadAverage")
                        suffix: ""
                    }
                }

                // ---- throughput: rates, not totals - the counters behind
                // these reset whenever the agent restarts, so only their
                // slope is meaningful ----
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: card.running && (OciVps.liveValue(card.instance, "netInRate") >= 0
                        || OciVps.liveValue(card.instance, "netOutRate") >= 0)
                    spacing: 2

                    Repeater {
                        model: [
                            {"symbol": "download", "label": Translation.tr("Network in"), "field": "netInRate"},
                            {"symbol": "upload", "label": Translation.tr("Network out"), "field": "netOutRate"},
                            {"symbol": "hard_drive", "label": Translation.tr("Disk read"), "field": "diskReadRate"},
                            {"symbol": "save", "label": Translation.tr("Disk write"), "field": "diskWriteRate"}
                        ]

                        RowLayout {
                            id: rateRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            MaterialSymbol {
                                text: rateRow.modelData.symbol
                                iconSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: rateRow.modelData.label
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                                elide: Text.ElideRight
                            }
                            StyledText {
                                text: OciVps.formatRate(OciVps.liveValue(card.instance, rateRow.modelData.field))
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }

                // ---- what this instance drew of the account's allowance ----
                StyledText {
                    visible: card.instance.usage?.attributed === true
                    Layout.fillWidth: true
                    text: Translation.tr("This month: %1 OCPU-h · %2 GB-h · %3 egress")
                        .arg(OciVps.formatHours(card.instance.usage?.ocpuHours ?? 0))
                        .arg(OciVps.formatHours(card.instance.usage?.memoryGbHours ?? 0))
                        .arg(OciVps.formatGb(card.instance.usage?.egressGb ?? 0))
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }

                // ---- footer ----
                StyledText {
                    Layout.fillWidth: true
                    // "created", not "up since": the API knows when the instance
                    // was provisioned, and nothing about when it last booted.
                    text: card.instance.processor.length > 0
                        ? `${card.instance.processor} · ${Translation.tr("created %1").arg(card.instance.created.slice(0, 10))}`
                        : ""
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    // One account: its tenancy-wide allowance, then a card per instance in it.
    // Never merged with a sibling account's numbers - each has its own grant.
    component AccountSection: Rectangle {
        id: section
        required property var account
        property bool graphEgress: false
        property bool skusExpanded: false

        readonly property bool ok: section.account.ok === true
        readonly property var tenancy: section.account.tenancy ?? ({})
        readonly property string status: ok ? OciVps.accountStatus(section.account) : "safe"
        readonly property var instances: section.account.instances ?? []

        Layout.fillWidth: true
        // The canvas one account's cards sit on - colLayer1 under their colLayer2,
        // the same step already used everywhere a card nests in a surface below
        // it. Two accounts back to back read as indistinguishable without this:
        // every block, from either account, was the same colLayer2 card at the
        // same gap, so an account's header card read as just one more card in a
        // single homogeneous stack rather than the start of its own account.
        color: Appearance.colors.colLayer1
        radius: Appearance.rounding.normal
        implicitHeight: sectionColumn.implicitHeight + root.padding * 2

        ColumnLayout {
            id: sectionColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: root.padding
            }
            // Tighter than the gap between accounts (root.padding, set by the
            // Repeater below): proximity should read as membership in the
            // account whose canvas holds it.
            spacing: 6

            // ---- account header ----
            Rectangle {
                Layout.fillWidth: true
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: acctHeaderRow.implicitHeight + 20

                RowLayout {
                    id: acctHeaderRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Rectangle {
                        implicitWidth: 38
                        implicitHeight: 38
                        radius: Appearance.rounding.full
                        // Same severity bands as the chip: "watch" is tertiary, only over/critical are errors.
                        color: !section.ok ? Appearance.colors.colSurfaceContainerHighest
                            : section.status === "safe" ? Appearance.colors.colPrimaryContainer
                            : section.status === "watch" ? Appearance.colors.colTertiaryContainer
                            : Appearance.colors.colErrorContainer

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: !section.ok ? "cloud_off" : section.status === "safe" ? "cloud_done" : "cloud_alert"
                            iconSize: Appearance.font.pixelSize.huge
                            color: !section.ok ? Appearance.colors.colSubtext
                                : section.status === "safe" ? Appearance.colors.colOnPrimaryContainer
                                : section.status === "watch" ? Appearance.colors.colOnTertiaryContainer
                                : Appearance.colors.colOnErrorContainer
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            text: section.account.profile ?? ""
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colOnLayer2
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: !section.ok ? (section.account.error ?? Translation.tr("Unreadable"))
                                : Translation.tr("%1 · %2 instance(s)").arg(section.account.region ?? "").arg(section.instances.length)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: section.ok
                        implicitWidth: acctVerdictText.implicitWidth + 12
                        implicitHeight: 22
                        radius: Appearance.rounding.full
                        color: ColorUtils.transparentize(root.statusColor(section.status), 0.85)

                        StyledText {
                            id: acctVerdictText
                            anchors.centerIn: parent
                            text: root.statusLabel(section.status)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: root.statusColor(section.status)
                        }
                    }
                }
            }

            // ---- always free allowance (this account's own) ----
            Rectangle {
                Layout.fillWidth: true
                visible: section.ok
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: allowanceColumn.implicitHeight + 24

                ColumnLayout {
                    id: allowanceColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Always Free this month")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer2
                    }

                    Meter {
                        label: Translation.tr("OCPU-hours")
                        meter: section.tenancy.freeTier?.ocpu ?? ({})
                        formatted: OciVps.formatHours(section.tenancy.freeTier?.ocpu?.used ?? 0)
                        formattedLimit: OciVps.formatHours(section.tenancy.freeTier?.ocpu?.limit ?? 0)
                        projected: OciVps.formatHours(section.tenancy.freeTier?.ocpu?.projected ?? 0)
                    }
                    Meter {
                        label: Translation.tr("Memory GB-hours")
                        meter: section.tenancy.freeTier?.memory ?? ({})
                        formatted: OciVps.formatHours(section.tenancy.freeTier?.memory?.used ?? 0)
                        formattedLimit: OciVps.formatHours(section.tenancy.freeTier?.memory?.limit ?? 0)
                        projected: OciVps.formatHours(section.tenancy.freeTier?.memory?.projected ?? 0)
                    }

                    // ---- daily usage, where a resize reads as a step ----
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: OciVps.normalize(section.tenancy.dailyOcpuHours, "hours").length > 1
                        spacing: 4

                        Rectangle {
                            id: graphWell
                            Layout.fillWidth: true
                            implicitHeight: 48
                            radius: Appearance.rounding.small
                            color: Appearance.colors.colSecondaryContainer
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: graphWell.width
                                    height: graphWell.height
                                    radius: graphWell.radius
                                }
                            }

                            Graph {
                                anchors.fill: parent
                                values: section.graphEgress
                                    ? OciVps.normalize(section.tenancy.dailyEgressGb, "gb")
                                    : OciVps.normalize(section.tenancy.dailyOcpuHours, "hours")
                                color: section.graphEgress
                                    ? root.statusColor(section.tenancy.egress?.status ?? "safe")
                                    : root.statusColor(section.tenancy.freeTier?.ocpu?.status ?? "safe")
                                alignment: Graph.Alignment.Left
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            StyledText {
                                Layout.fillWidth: true
                                text: section.graphEgress
                                    ? Translation.tr("Daily egress · peak %1").arg(
                                        OciVps.formatGb(OciVps.peakOf(section.tenancy.dailyEgressGb, "gb")))
                                    : Translation.tr("Daily OCPU-hours · peak %1").arg(
                                        OciVps.formatHours(OciVps.peakOf(section.tenancy.dailyOcpuHours, "hours")))
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                                elide: Text.ElideRight
                            }

                            // Two series share one well; the chips say which is drawn.
                            GroupButton {
                                baseHeight: 22
                                buttonRadius: Appearance.rounding.full
                                toggled: !section.graphEgress
                                onClicked: section.graphEgress = false
                                contentItem: StyledText {
                                    anchors.centerIn: parent
                                    text: Translation.tr("OCPU")
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: section.graphEgress ? Appearance.colors.colSubtext : Appearance.colors.colOnPrimary
                                }
                            }
                            GroupButton {
                                baseHeight: 22
                                buttonRadius: Appearance.rounding.full
                                toggled: section.graphEgress
                                onClicked: section.graphEgress = true
                                contentItem: StyledText {
                                    anchors.centerIn: parent
                                    text: Translation.tr("Egress")
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: section.graphEgress ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                                }
                            }
                        }
                    }
                }
            }

            // ---- egress ----
            Rectangle {
                Layout.fillWidth: true
                visible: section.ok
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: egressColumn.implicitHeight + 24

                ColumnLayout {
                    id: egressColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 8

                    Meter {
                        label: Translation.tr("Outbound data transfer")
                        meter: section.tenancy.egress ?? ({})
                        formatted: OciVps.formatGb(section.tenancy.egress?.used ?? 0)
                        formattedLimit: OciVps.formatGb(section.tenancy.egress?.limit ?? 0)
                        projected: OciVps.formatGb(section.tenancy.egress?.projected ?? 0)
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Metered by Oracle, so internal traffic is not counted")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                        wrapMode: Text.Wrap
                    }
                }
            }

            // ---- storage (shared by every instance in this account) ----
            Rectangle {
                Layout.fillWidth: true
                visible: section.ok && (section.tenancy.storage?.allocatedGb ?? 0) > 0
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: storageRow.implicitHeight + 20

                RowLayout {
                    id: storageRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    MaterialSymbol {
                        text: "storage"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            // The free 200 GB covers every instance's boot volume
                            // plus any block volumes in the account, so a full
                            // allocation means no new volume can be attached
                            // anywhere in it - a fact worth stating, not an error.
                            text: Translation.tr("%1 / %2 GB allocated")
                                .arg(section.tenancy.storage?.allocatedGb ?? 0)
                                .arg(section.tenancy.storage?.allocationLimitGb ?? 0)
                                + (section.tenancy.storage?.allocationFull ? " · " + Translation.tr("fully allocated") : "")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: section.tenancy.storage?.allocationFull ? Appearance.colors.colTertiary : Appearance.colors.colOnLayer2
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("%1 GB boot · %2 GB block")
                                .arg(section.tenancy.storage?.bootGb ?? 0)
                                .arg(section.tenancy.storage?.blockGb ?? 0)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }

            // ---- instances ----
            ColumnLayout {
                Layout.fillWidth: true
                visible: section.ok
                spacing: 6

                Repeater {
                    model: section.instances
                    delegate: InstanceCard {
                        required property var modelData
                        Layout.fillWidth: true
                        instance: modelData
                        profile: section.account.profile ?? ""
                    }
                }
            }

            // ---- what Oracle actually metered, folded away by default ----
            Rectangle {
                Layout.fillWidth: true
                visible: section.ok && (section.tenancy.skus?.length ?? 0) > 0
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: skuColumn.implicitHeight + 20

                ColumnLayout {
                    id: skuColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 4

                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: 28
                        buttonRadius: Appearance.rounding.small
                        onClicked: section.skusExpanded = !section.skusExpanded

                        contentItem: RowLayout {
                            spacing: 8

                            StyledText {
                                Layout.fillWidth: true
                                text: Translation.tr("Metered line items")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colOnLayer2
                            }
                            StyledText {
                                text: Translation.tr("%1 SKUs").arg(section.tenancy.skus.length)
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                            MaterialSymbol {
                                text: section.skusExpanded ? "expand_less" : "expand_more"
                                iconSize: Appearance.font.pixelSize.large
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }

                    Repeater {
                        model: section.skusExpanded ? section.tenancy.skus : []

                        RowLayout {
                            id: skuRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            StyledText {
                                Layout.fillWidth: true
                                text: skuRow.modelData.name
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                                elide: Text.ElideRight
                            }
                            StyledText {
                                text: skuRow.modelData.quantity.toFixed(2)
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: OciVps.refresh()

    // ============= UI =============
    StyledFlickable {
        anchors.fill: parent
        clip: true
        contentHeight: pageColumn.implicitHeight
        contentWidth: width

        ColumnLayout {
            id: pageColumn
            width: parent.width
            spacing: root.padding

            Item { implicitHeight: root.padding }

            // ---- page header: overall verdict + refresh ----
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: root.padding
                Layout.rightMargin: root.padding
                color: Appearance.colors.colLayer2
                radius: Appearance.rounding.normal
                implicitHeight: pageHeaderRow.implicitHeight + 20

                RowLayout {
                    id: pageHeaderRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    MaterialSymbol {
                        text: OciVps.materialSymbol
                        iconSize: Appearance.font.pixelSize.huge
                        color: OciVps.available && OciVps.worstStatus !== "safe"
                            ? Appearance.colors.colError : Appearance.colors.colSubtext
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Oracle Cloud")
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: !OciVps.configured ? Translation.tr("No API key in ~/.oci/config")
                                : OciVps.loading && !OciVps.available ? Translation.tr("Loading...")
                                : !OciVps.available ? (OciVps.lastError.length > 0 ? OciVps.lastError : Translation.tr("No readable account"))
                                : Translation.tr("%1 account(s) · %2 of %3 instance(s) running")
                                    .arg(OciVps.readableAccounts.length).arg(OciVps.runningCount).arg(OciVps.instanceCount)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                    }
                    GroupButton {
                        baseWidth: 30
                        baseHeight: 30
                        buttonRadius: Appearance.rounding.full
                        enabled: OciVps.configured && !OciVps.loading
                        onClicked: OciVps.refresh()
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: OciVps.loading ? "progress_activity" : "refresh"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colSubtext
                        }
                        StyledToolTip { text: Translation.tr("Refresh from Oracle") }
                    }
                }
            }

            // ---- one section per account ----
            Repeater {
                model: OciVps.accounts
                delegate: AccountSection {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.leftMargin: root.padding
                    Layout.rightMargin: root.padding
                    account: modelData
                }
            }

            // ---- empty state: nothing configured or nothing readable yet ----
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: root.padding
                Layout.rightMargin: root.padding
                Layout.topMargin: 16
                visible: !OciVps.available
                spacing: 8

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: OciVps.configured ? "cloud_sync" : "key_off"
                    iconSize: Appearance.font.pixelSize.title
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: !OciVps.configured
                        ? Translation.tr("Add an API key to ~/.oci/config to see your instances")
                        : OciVps.loading ? Translation.tr("Asking Oracle...")
                        : (OciVps.lastError.length > 0 ? OciVps.lastError : Translation.tr("No readable account"))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
            }

            Item { implicitHeight: root.padding }
        }
    }
}
