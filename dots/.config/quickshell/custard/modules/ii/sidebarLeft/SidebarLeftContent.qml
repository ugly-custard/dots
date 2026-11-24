import qs
import qs.services
import qs.modules.common
import qs.modules.ii.sidebarLeft.phone
import QtQuick

Item {
    id: root
    required property var scopeRoot
    anchors.fill: parent
    property bool aiChatEnabled: Config.options.policies.ai !== 0
    property bool translatorEnabled: Config.options.sidebar.translator.enable
    property bool animeEnabled: Config.options.policies.weeb !== 0
    property bool animeCloset: Config.options.policies.weeb === 2
    property bool mediaEnabled: Config.options.sidebar.media.enable
    property bool footballEnabled: Config.options.sidebar.football.enable
    property bool tailnetEnabled: Config.options.sidebar.tailnet.enable && Tailscale.installed
    property bool phoneEnabled: Config.options.sidebar.phone.enable
    readonly property bool ociVpsEnabled: Config.options.sidebar.ociVps.enable && OciVps.configured

    // Every page, defined once; both layouts read the enabled ones.
    readonly property var featurePages: [
        {"key": "ai", "icon": "neurology", "name": Translation.tr("Intelligence"), "component": aiChat, "enabled": root.aiChatEnabled},
        {"key": "tailnet", "icon": Tailscale.materialSymbol, "name": Translation.tr("Tailnet"), "component": tailnet, "enabled": root.tailnetEnabled},
        {"key": "vps", "icon": OciVps.materialSymbol, "name": Translation.tr("VPS"), "component": vps, "enabled": root.ociVpsEnabled},
        {"key": "translator", "icon": "translate", "name": Translation.tr("Translator"), "component": translator, "enabled": root.translatorEnabled},
        {"key": "media", "icon": "music_note", "name": Translation.tr("Media"), "component": media, "enabled": root.mediaEnabled},
        {"key": "phone", "icon": "smartphone", "name": Translation.tr("Phone"), "component": phone, "enabled": root.phoneEnabled},
        {"key": "sports", "icon": "sports", "name": Translation.tr("Sports"), "component": football, "enabled": root.footballEnabled},
        {"key": "anime", "icon": "bookmark_heart", "name": Translation.tr("Anime"), "component": anime, "enabled": root.animeEnabled && !root.animeCloset}
    ]
    readonly property var enabledPages: root.featurePages.filter(page => page.enabled)

    function focusActiveItem() {
        layoutLoader.item?.focusActiveItem()
    }

    // A deep link is consumed, not merely read: leaving it set would send the
    // sidebar back to that page on every later open.
    function consumePageRequest() {
        if (GlobalStates.sidebarLeftTab === "" || !layoutLoader.item) return
        layoutLoader.item.goTo(GlobalStates.sidebarLeftTab)
        GlobalStates.sidebarLeftTab = ""
    }

    Connections {
        target: GlobalStates
        function onSidebarLeftTabChanged() {
            root.consumePageRequest()
        }
    }

    Loader {
        id: layoutLoader
        anchors.fill: parent
        sourceComponent: Config.options.sidebar.left.layout === "tabs" ? tabsLayout : homeLayout
        onLoaded: root.consumePageRequest()
    }

    Component {
        id: tabsLayout
        SidebarLeftTabs { pages: root.enabledPages }
    }
    Component {
        id: homeLayout
        SidebarLeftHome { pages: root.enabledPages }
    }

    Component {
        id: aiChat
        AiChat {}
    }
    Component {
        id: tailnet
        Tailnet {}
    }
    Component {
        id: vps
        Vps {}
    }
    Component {
        id: translator
        Translator {}
    }
    Component {
        id: media
        SidebarPlayerControl {}
    }
    Component {
        id: phone
        Phone {}
    }
    Component {
        id: football
        FootballPage {}
    }
    Component {
        id: anime
        Anime {}
    }
}
