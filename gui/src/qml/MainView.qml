import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Effects
import QtCore

import org.streetpea.chiaking

// Remote Play restyle (cfredrickson79-cmyk/chiaki-ng-remoteplay):
// violet "PS5 home" palette with a side menu, one card per console and quick stream tiles.
// All behaviour (keys, dialogs, connect/wake/hide/pin) is unchanged from upstream MainView.qml.
Pane {
    padding: 0
    id: consolePane

    readonly property color textMain: "#eef2fb"
    readonly property color textSoft: "#c9c2e6"
    readonly property color textDim: "#b3abd1"
    readonly property color accent: Chiaki.settings.currentProfile !== "" ? "#ff8cc6" : "#9b84ff"
    readonly property string altProfile: "Hannah"
    // which console each card shows (by MAC), remembered between runs
    Settings {
        id: cardPicks
        category: "RemotePlayCards"
        property string mine: ""
        property string hers: ""
        // last good PSN name/picture per account, so they still show when a sign-in has expired
        property string myName: ""
        property string myPic: ""
        property string herName: ""
        property string herPic: ""
    }
    readonly property int consoleCount: {
        let n = 0;
        for (let i = 0; i < Chiaki.hosts.length; i++) if (Chiaki.hosts[i].display) n++;
        return n;
    }
    function pick(view, i) {
        view.currentIndex = i;
        let mac = Chiaki.hosts[i] ? Chiaki.hosts[i].mac : "";
        if (view === hostsView) cardPicks.mine = mac; else cardPicks.hers = mac;
    }
    function restorePick(view) {
        let want = view === hostsView ? cardPicks.mine : cardPicks.hers;
        let first = -1;
        for (let i = 0; i < Chiaki.hosts.length; i++) {
            if (!Chiaki.hosts[i].display) continue;
            if (first < 0) first = i;
            if (want && Chiaki.hosts[i].mac === want) { view.currentIndex = i; return; }
        }
        if (first >= 0 && (!view.currentItem || !Chiaki.hosts[view.currentIndex] || !Chiaki.hosts[view.currentIndex].display)) view.currentIndex = first;
    }
    property var altInfo: ({})
    property string altOnlineId: cardPicks.herName
    property string altAvatarUrl: cardPicks.herPic
    readonly property string altPicture: altAvatarUrl
    property var altPending: []
    property bool altFetched: false
    function refreshAlt() {
        if (Chiaki.settings.currentProfile !== "")
            return;
        altInfo = Chiaki.profileInfo(altProfile);
        if (altInfo.psnAuthToken && !altFetched) {
            altFetched = true;
            let xhr = new XMLHttpRequest();
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status !== 200) consolePane.altFetched = false;
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200)
                    return;
                try {
                    let p = JSON.parse(xhr.responseText).profile;
                    consolePane.altOnlineId = p.onlineId || "";
                    if (p.avatarUrls && p.avatarUrls.length)
                        consolePane.altAvatarUrl = p.avatarUrls[p.avatarUrls.length - 1].avatarUrl.replace("http://", "https://");
                    cardPicks.herName = consolePane.altOnlineId; cardPicks.herPic = consolePane.altAvatarUrl;
                } catch (e) {}
            };
            xhr.open("GET", "https://us-prof.np.community.playstation.net/userProfile/v1/users/me/profile2?fields=onlineId,avatarUrls");
            xhr.setRequestHeader("Authorization", "Bearer " + altInfo.psnAuthToken);
            xhr.send();
        }
    }
    Timer {
        id: altWakeTimer
        interval: 15000
        onTriggered: Chiaki.launchProfile(consolePane.altProfile, consolePane.altPending)
    }
    Timer {
        interval: 15000; repeat: true; running: true
        onTriggered: consolePane.refreshAlt()
    }
    readonly property bool altMode: Chiaki.settings.currentProfile !== ""
    readonly property bool altLinkedHere: {
        if (!altMode) return false;
        for (let i = 0; i < Chiaki.hosts.length; i++)
            if (Chiaki.hosts[i].registered) return true;
        return false;
    }
    property string psnOnlineId: altMode ? "" : (cardPicks.myName || "cyphus64")
    property string psnAvatarUrl: altMode ? "" : (cardPicks.myPic || "qrc:/icons/rp_avatar.png")

    background: Image {
        source: "qrc:/icons/rp_bg.png"
        fillMode: Image.Stretch
    }

    function fetchPsnProfile() {
        if (!Chiaki.settings.psnAuthToken)
            return;
        let xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200)
                return;
            try {
                let p = JSON.parse(xhr.responseText).profile;
                consolePane.psnOnlineId = p.onlineId || "";
                if (p.avatarUrls && p.avatarUrls.length)
                    consolePane.psnAvatarUrl = p.avatarUrls[p.avatarUrls.length - 1].avatarUrl.replace("http://", "https://");
                if (!consolePane.altMode) { cardPicks.myName = consolePane.psnOnlineId; cardPicks.myPic = consolePane.psnAvatarUrl; } else { cardPicks.herName = consolePane.psnOnlineId; cardPicks.herPic = consolePane.psnAvatarUrl; }
            } catch (e) {}
        };
        xhr.open("GET", "https://us-prof.np.community.playstation.net/userProfile/v1/users/me/profile2?fields=onlineId,avatarUrls");
        xhr.setRequestHeader("Authorization", "Bearer " + Chiaki.settings.psnAuthToken);
        xhr.send();
    }

    Component.onCompleted: { fetchPsnProfile(); refreshAlt(); }
    Connections {
        target: Chiaki.settings
        function onPsnAuthTokenChanged() { consolePane.fetchPsnProfile(); }
    }

    StackView.onActivated: {
        forceActiveFocus(Qt.TabFocusReason);
        if(!Chiaki.autoConnect && !root.initialAsk && !Chiaki.window.directStream)
        {
            root.initialAsk = true;
            if(Chiaki.settings.addSteamShortcutAsk && (typeof Chiaki.createSteamShortcut === "function"))
                root.showRemindDialog(qsTr("Official Steam artwork + controller layout"), qsTr("Would you like to either create a new non-Steam game for chiaki-ng\nor update an existing non-Steam game with the official artwork and controller layout?") + "\n\n" + qsTr("(Note: If you select no now and want to do this later, click the button or press R3 from the main menu.)"), false, () => root.showSteamShortcutDialog(true));
            else if(Chiaki.settings.remotePlayAsk)
            {
                if(!Chiaki.settings.psnRefreshToken || !Chiaki.settings.psnAuthToken || !Chiaki.settings.psnAuthTokenExpiry || !Chiaki.settings.psnAccountId)
                    root.showRemindDialog(qsTr("Remote Play via PSN"), qsTr("Would you like to connect to PSN?\nThis enables:\n- Automatic registration\n- Playing outside of your home network without port forwarding?") + "\n\n" + qsTr("(Note: If you select no now and want to do this later, go to the Config section of the settings.)"), true, () => root.showPSNTokenDialog(false));
                else
                    Chiaki.settings.remotePlayAsk = false;
            }
        }
    }
    Keys.onUpPressed: {
        if(hostsView.currentItem && hostsView.currentItem.visible)
        {
            hostsView.decrementCurrentIndex()
            while(!hostsView.currentItem.visible)
                hostsView.decrementCurrentIndex()
        }
    }
    Keys.onDownPressed: {
        if(hostsView.currentItem && hostsView.currentItem.visible)
        {
            hostsView.incrementCurrentIndex()
            while(!hostsView.currentItem.visible)
                 hostsView.incrementCurrentIndex()
        }
    }
    Keys.onMenuPressed: root.showSettingsDialog()
    Keys.onReturnPressed: if (hostsView.currentItem) hostsView.currentItem.connectToHost()
    Keys.onYesPressed: if (hostsView.currentItem) hostsView.currentItem.wakeUpHost()
    Keys.onNoPressed: if (hostsView.currentItem) hostsView.currentItem.deleteHost()
    Keys.onEscapePressed: root.showConfirmDialog(qsTr("Quit"), qsTr("Are you sure you want to quit?"), () => Qt.quit())
    Keys.onPressed: (event) => {
        if (event.modifiers)
            return;
        switch (event.key) {
        case Qt.Key_PageUp:
            if (hostsView.currentItem) hostsView.currentItem.setConsolePin();
            event.accepted = true;
            break;
        case Qt.Key_PageDown:
            if (Chiaki.settings.psnAuthToken) Chiaki.refreshPsnToken();
            event.accepted = true;
            break;
        case Qt.Key_F1:
            if (typeof Chiaki.createSteamShortcut === "function") root.showSteamShortcutDialog(false);
            event.accepted = true;
            break;
        case Qt.Key_F2:
            root.showManualHostDialog();
            event.accepted = true;
            break;
        }
    }

    component NavItem: Rectangle {
        id: navItem
        property string label
        property bool active: false
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        radius: 12
        color: active ? "#24ffffff" : (navMouse.containsMouse ? "#12ffffff" : "transparent")
        Rectangle {
            visible: navItem.active
            width: 3; radius: 2
            height: parent.height - 16
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            color: consolePane.accent
        }
        Label {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            text: navItem.label
            font.pixelSize: 16
            font.weight: navItem.active ? Font.DemiBold : Font.Normal
            color: navItem.active ? consolePane.textMain : consolePane.textSoft
        }
        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navItem.clicked()
        }
    }

    component PillButton: Rectangle {
        id: pill
        property string label
        property bool primary: false
        property string hint: ""
        signal clicked()
        implicitHeight: 50
        implicitWidth: pillRow.implicitWidth + 56
        radius: height / 2
        color: primary ? (pillMouse.containsMouse ? "#e8e4ff" : "#ffffff") : (pillMouse.containsMouse ? "#2affffff" : "#1affffff")
        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 10
            Image {
                visible: pill.hint !== "" && status === Image.Ready
                source: pill.hint
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                sourceSize: Qt.size(24, 24)
            }
            Label {
                text: pill.label
                font.pixelSize: 17
                font.weight: pill.primary ? Font.DemiBold : Font.Normal
                color: pill.primary ? "#0b0f22" : consolePane.textMain
            }
        }
        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    component Tile: Rectangle {
        property string caption
        property string value
        Layout.fillWidth: true
        Layout.preferredHeight: 84
        radius: 16
        color: "#0dffffff"
        ColumnLayout {
            anchors { fill: parent; margins: 18 }
            spacing: 4
            Label { text: caption; font.pixelSize: 13; color: consolePane.textDim }
            Label { text: value; font.pixelSize: 20; font.weight: Font.DemiBold; color: consolePane.textMain }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---------- side menu ----------
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 270
            Layout.minimumWidth: 270
            Layout.maximumWidth: 270
            color: "#08ffffff"
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: "#14ffffff" }

            ColumnLayout {
                anchors { fill: parent; margins: 20; topMargin: 30 }
                spacing: 6

                Label {
                    text: "Remote Play"
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    color: consolePane.textMain
                    Layout.leftMargin: 14
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Layout.bottomMargin: consolePane.altMode ? 0 : 26
                }
                Label {
                    visible: consolePane.altMode
                    text: Chiaki.settings.currentProfile + qsTr("'s account setup")
                    font.pixelSize: 14
                    color: "#e7c2d9"
                    Layout.leftMargin: 14
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    Layout.bottomMargin: 22
                }
                NavItem { label: qsTr("Consoles"); active: true }
                NavItem { label: qsTr("Stream settings"); onClicked: root.showSettingsDialog() }
                NavItem { label: qsTr("Controllers"); onClicked: root.showControllerMappingDialog() }
                NavItem { label: qsTr("Add console"); onClicked: root.showManualHostDialog() }
                NavItem {
                    label: qsTr("Steam shortcut")
                    visible: typeof Chiaki.createSteamShortcut === "function"
                    onClicked: root.showSteamShortcutDialog(false)
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.leftMargin: 14
                    spacing: 10
                    Switch {
                        checked: Chiaki.discoveryEnabled
                        focusPolicy: Qt.NoFocus
                        onToggled: Chiaki.discoveryEnabled = checked
                    }
                    Label { text: qsTr("Find consoles"); font.pixelSize: 14; color: consolePane.textSoft }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    radius: 14
                    color: "#0dffffff"
                    RowLayout {
                        anchors { fill: parent; margins: 12 }
                        spacing: 12
                        Item {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            Rectangle {
                                anchors.fill: parent
                                radius: 22
                                color: "#f5a623"
                                visible: avatar.status !== Image.Ready
                                Label {
                                    anchors.centerIn: parent
                                    text: (consolePane.psnOnlineId || "P").charAt(0).toUpperCase()
                                    font.pixelSize: 18; font.weight: Font.Bold; color: "#161a3a"
                                }
                            }
                            Image {
                                id: avatar
                                anchors.fill: parent
                                source: consolePane.psnAvatarUrl
                                fillMode: Image.PreserveAspectCrop
                                smooth: true
                                mipmap: true
                                asynchronous: true
                                visible: false
                                onStatusChanged: if (!consolePane.altMode && status === Image.Error && source != "qrc:/icons/rp_avatar.png") source = "qrc:/icons/rp_avatar.png"
                            }
                            Item {
                                id: avatarMask
                                anchors.fill: parent
                                layer.enabled: true
                                visible: false
                                Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
                            }
                            MultiEffect {
                                anchors.fill: parent
                                source: avatar
                                visible: avatar.status === Image.Ready
                                maskEnabled: true
                                maskSource: avatarMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label {
                                text: consolePane.psnOnlineId || (Chiaki.settings.psnAuthToken ? qsTr("PSN account") : qsTr("Not signed in"))
                                font.pixelSize: 15; font.weight: Font.Medium; color: consolePane.textMain
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                            Label {
                                text: Chiaki.settings.psnAuthToken ? qsTr("PSN signed in") : qsTr("Sign in under Stream settings")
                                font.pixelSize: 12; color: consolePane.textDim
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (Chiaki.settings.psnAuthToken) Chiaki.refreshPsnToken(); else root.showSettingsDialog()
                    }
                }
                Rectangle {
                    visible: !consolePane.altMode
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    radius: 14
                    color: "#14ff8cc6"
                    RowLayout {
                        anchors { fill: parent; margins: 12 }
                        spacing: 12
                        Item {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            Rectangle {
                                anchors.fill: parent
                                radius: 22
                                color: "#ff8cc6"
                                visible: sideAltAvatar.status !== Image.Ready
                                Label { anchors.centerIn: parent; text: consolePane.altProfile.charAt(0); font.pixelSize: 18; font.weight: Font.Bold; color: "#3a1230" }
                            }
                            Image { id: sideAltAvatar; anchors.fill: parent; source: consolePane.altPicture; fillMode: Image.PreserveAspectCrop; visible: false; asynchronous: true }
                            Item { id: sideAltMask; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: width / 2; color: "black" } }
                            MultiEffect { anchors.fill: parent; source: sideAltAvatar; visible: sideAltAvatar.status === Image.Ready; maskEnabled: true; maskSource: sideAltMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label {
                                text: consolePane.altOnlineId ? consolePane.altOnlineId : consolePane.altProfile
                                font.pixelSize: 15; font.weight: Font.Medium; color: consolePane.textMain
                                elide: Text.ElideRight; Layout.fillWidth: true
                            }
                            Label {
                                text: consolePane.altInfo.psnSignedIn ? qsTr("PSN signed in") : qsTr("Click to set up")
                                font.pixelSize: 12; color: "#e7c2d9"
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Chiaki.launchProfile(consolePane.altProfile, [])
                    }
                }
                Label {
                    text: "v" + Qt.application.version
                    font.pixelSize: 11
                    color: "#7d77a0"
                    Layout.leftMargin: 14
                    Layout.topMargin: 4
                }
            }
        }

        // ---------- main area ----------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 44
            spacing: 26

            Rectangle {
                visible: consolePane.altMode
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                radius: 16
                color: "#1aff8cc6"
                border.width: 1; border.color: "#80ff8cc6"
                RowLayout {
                    anchors { fill: parent; leftMargin: 20; rightMargin: 12 }
                    Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font.pixelSize: 15; color: consolePane.textMain
                        text: consolePane.altLinkedHere
                              ? qsTr("All set. This window was only for setting up ") + Chiaki.settings.currentProfile + qsTr("'s account. Close it and use her card in your main Remote Play window.")
                              : qsTr("Setting up ") + Chiaki.settings.currentProfile + qsTr("'s account: click Link console below. Then close this window.")
                    }
                    PillButton { primary: true; label: qsTr("Done"); visible: consolePane.altLinkedHere; onClicked: Qt.quit() }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Label { text: qsTr("Consoles"); font.pixelSize: 34; font.weight: Font.DemiBold; color: consolePane.textMain }
                Item { Layout.fillWidth: true }
                Label {
                    visible: !!Chiaki.settings.psnAuthToken
                    text: qsTr("Refresh PSN")
                    font.pixelSize: 15; color: "#c4b5ff"
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Chiaki.refreshPsnToken() }
                }
                Item { Layout.preferredWidth: 24 }
                Label {
                    text: qsTr("+ Add console")
                    font.pixelSize: 15; color: "#c4b5ff"
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showManualHostDialog() }
                }
            }

            Label {
                visible: hostsView.count === 0
                Layout.alignment: Qt.AlignHCenter
                text: Chiaki.discoveryEnabled ? qsTr("Looking for consoles on your network…") : qsTr("Console search is off. Turn on Find consoles.")
                font.pixelSize: 17
                color: consolePane.textDim
            }

            ListView {
                id: hostsView
                Layout.fillWidth: true
                Layout.preferredHeight: 214
                visible: true
                keyNavigationWraps: true
                spacing: 0
                clip: true
                interactive: false
                model: Chiaki.hosts
                onCountChanged: consolePane.restorePick(hostsView)
                delegate: Item {
                    id: delegate
                    readonly property bool shown: modelData.display && ListView.isCurrentItem
                    visible: shown
                    width: ListView.view ? ListView.view.width : 0
                    height: shown ? 214 : 0
                    property bool highlighted: ListView.isCurrentItem

                    function connectToHost() {
                        if(modelData.discovered)
                            Chiaki.connectToHost(index, modelData.name);
                        else
                            Chiaki.connectToHost(index);
                    }
                    function wakeUpHost() {
                        if(!modelData.discovered && !modelData.duid)
                            Chiaki.wakeUpHost(index);
                    }
                    function deleteHost() {
                        if (modelData.manual)
                            root.showConfirmDialog(qsTr("Delete Console"), qsTr("Are you sure you want to delete this console?"), () => {Chiaki.deleteHost(index)});
                        else if (modelData.discovered && !modelData.registered)
                            root.showConfirmDialog(qsTr("Hide Console"), qsTr("Are you sure you want to hide this console?") + "\n\n" + qsTr("Note: You can unhide from the Consoles section of the Settings under Hidden Consoles"), () => Chiaki.hideHost(modelData.mac, modelData.name));
                    }
                    function setConsolePin() {
                        root.showConsolePinDialog(index);
                    }

                    // second account (Hannah) on this console
                    readonly property int altIdx: consolePane.altInfo.macs ? consolePane.altInfo.macs.indexOf(modelData.mac) : -1
                    readonly property bool altLinked: altIdx >= 0
                    function altConnect() {
                        let nick = consolePane.altInfo.nicknames[altIdx];
                        let args = ["--exit-app-on-stream-exit", "stream", nick, modelData.address];
                        if (modelData.state === "standby") {
                            Chiaki.wakeUpHost(index, modelData.name);
                            consolePane.altPending = args;
                            altWakeTimer.restart();
                        } else {
                            Chiaki.launchProfile(consolePane.altProfile, args);
                        }
                    }

                    readonly property string stateText: {
                        if (modelData.duid)
                            return modelData.discovered ? qsTr("Automatic registration available") : qsTr("Remote connection via PSN");
                        let s = modelData.state ? modelData.state.charAt(0).toUpperCase() + modelData.state.slice(1) : qsTr("Unknown");
                        let where = modelData.discovered ? qsTr("Home network") : qsTr("Manual");
                        let t = s + " · " + where;
                        if (modelData.address && !Chiaki.settings.streamerMode)
                            t += " · " + modelData.address;
                        return t;
                    }
                    readonly property color stateColor: {
                        if (modelData.duid) return "#c4b5ff";
                        if (modelData.state === "ready") return "#7ee2a8";
                        if (modelData.state === "standby") return "#f4c97a";
                        return consolePane.textDim;
                    }


                        // ---- Cameron's band ----
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 214
                            radius: 24
                            color: "#12ffffff"
                            border.width: 2
                            border.color: consolePane.altMode ? "#ff8cc6" : "#b09bff"
                            MouseArea { anchors.fill: parent; onDoubleClicked: delegate.connectToHost() }
                            RowLayout {
                                anchors { fill: parent; margins: 26 }
                                spacing: 34
                                Image {
                                    Layout.preferredWidth: 250
                                    Layout.minimumWidth: 250
                                    Layout.maximumWidth: 250
                                    Layout.preferredHeight: 166
                                    source: consolePane.altMode ? "qrc:/icons/rp_controller_pink.png" : "qrc:/icons/rp_controller.png"
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true; mipmap: true
                                    opacity: modelData.state === "standby" ? 0.75 : 1.0
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    RowLayout {
                                        spacing: 8
                                        Rectangle { width: 8; height: 8; radius: 4; color: delegate.stateColor }
                                        Label { text: delegate.stateText; font.pixelSize: 14; color: delegate.stateColor }
                                    }
                                    RowLayout {
                                        spacing: 10
                                        Label {
                                            text: modelData.name || qsTr("PlayStation")
                                            font.pixelSize: 32; font.weight: Font.DemiBold; color: consolePane.textMain
                                        }
                                        Label {
                                            visible: consolePane.consoleCount > 1
                                            text: "\u25BE"
                                            font.pixelSize: 26; color: consolePane.textSoft
                                        }
                                        TapHandler { enabled: consolePane.consoleCount > 1; onTapped: pickMenu.popup() }
                                        HoverHandler { enabled: consolePane.consoleCount > 1; cursorShape: Qt.PointingHandCursor }
                                        Menu {
                                            id: pickMenu
                                            Repeater {
                                                model: Chiaki.hosts
                                                MenuItem {
                                                    text: modelData.name || qsTr("Console")
                                                    visible: modelData.display
                                                    height: visible ? implicitHeight : 0
                                                    checkable: true
                                                    checked: hostsView.currentIndex === index
                                                    onTriggered: consolePane.pick(hostsView, index)
                                                }
                                            }
                                        }
                                    }
                                    Label {
                                        text: (consolePane.psnOnlineId ? consolePane.psnOnlineId + " · " : "") + (modelData.ps5 ? "PlayStation 5" : "PlayStation 4") + " · " + (modelData.registered ? qsTr("linked") : qsTr("not linked yet"))
                                            + (modelData.app ? " · " + modelData.app : "")
                                        font.pixelSize: 15; color: consolePane.textDim
                                    }
                                    RowLayout {
                                        Layout.topMargin: 10
                                        spacing: 12
                                        PillButton {
                                            primary: true
                                            label: modelData.registered ? qsTr("Connect") : qsTr("Link console")
                                            onClicked: delegate.connectToHost()
                                        }
                                        PillButton {
                                            label: qsTr("Wake")
                                            visible: modelData.registered && !modelData.duid && !modelData.discovered
                                            onClicked: delegate.wakeUpHost()
                                        }
                                        PillButton {
                                            label: modelData.manual ? qsTr("Delete") : qsTr("Hide")
                                            visible: modelData.manual || (modelData.discovered && !modelData.registered)
                                            onClicked: delegate.deleteHost()
                                        }
                                    }
                                }
                            }
                        }

                }
            }

            ListView {
                id: herView
                Layout.fillWidth: true
                Layout.preferredHeight: 214
                visible: !consolePane.altMode
                keyNavigationWraps: true
                spacing: 0
                clip: true
                interactive: false
                model: Chiaki.hosts
                onCountChanged: consolePane.restorePick(herView)
                delegate: Item {
                    id: herDelegate
                    readonly property bool shown: modelData.display && ListView.isCurrentItem
                    visible: shown
                    width: ListView.view ? ListView.view.width : 0
                    height: shown ? 214 : 0
                    property bool highlighted: ListView.isCurrentItem

                    function connectToHost() {
                        if(modelData.discovered)
                            Chiaki.connectToHost(index, modelData.name);
                        else
                            Chiaki.connectToHost(index);
                    }
                    function wakeUpHost() {
                        if(!modelData.discovered && !modelData.duid)
                            Chiaki.wakeUpHost(index);
                    }
                    function deleteHost() {
                        if (modelData.manual)
                            root.showConfirmDialog(qsTr("Delete Console"), qsTr("Are you sure you want to delete this console?"), () => {Chiaki.deleteHost(index)});
                        else if (modelData.discovered && !modelData.registered)
                            root.showConfirmDialog(qsTr("Hide Console"), qsTr("Are you sure you want to hide this console?") + "\n\n" + qsTr("Note: You can unhide from the Consoles section of the Settings under Hidden Consoles"), () => Chiaki.hideHost(modelData.mac, modelData.name));
                    }
                    function setConsolePin() {
                        root.showConsolePinDialog(index);
                    }

                    // second account (Hannah) on this console
                    readonly property int altIdx: consolePane.altInfo.macs ? consolePane.altInfo.macs.indexOf(modelData.mac) : -1
                    readonly property bool altLinked: altIdx >= 0
                    function altConnect() {
                        let nick = consolePane.altInfo.nicknames[altIdx];
                        let args = ["--exit-app-on-stream-exit", "stream", nick, modelData.address];
                        if (modelData.state === "standby") {
                            Chiaki.wakeUpHost(index, modelData.name);
                            consolePane.altPending = args;
                            altWakeTimer.restart();
                        } else {
                            Chiaki.launchProfile(consolePane.altProfile, args);
                        }
                    }

                    readonly property string stateText: {
                        if (modelData.duid)
                            return modelData.discovered ? qsTr("Automatic registration available") : qsTr("Remote connection via PSN");
                        let s = modelData.state ? modelData.state.charAt(0).toUpperCase() + modelData.state.slice(1) : qsTr("Unknown");
                        let where = modelData.discovered ? qsTr("Home network") : qsTr("Manual");
                        let t = s + " · " + where;
                        if (modelData.address && !Chiaki.settings.streamerMode)
                            t += " · " + modelData.address;
                        return t;
                    }
                    readonly property color stateColor: {
                        if (modelData.duid) return "#c4b5ff";
                        if (modelData.state === "ready") return "#7ee2a8";
                        if (modelData.state === "standby") return "#f4c97a";
                        return consolePane.textDim;
                    }


                        // ---- Hannah's band (pink), same size and layout as Cameron's ----
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 214
                            visible: true
                            radius: 24
                            color: "#1aff6fb5"
                            border.width: 2
                            border.color: "#ff8cc6"
                            MouseArea { anchors.fill: parent; onDoubleClicked: if (herDelegate.altLinked) herDelegate.altConnect() }
                            RowLayout {
                                anchors { fill: parent; margins: 26 }
                                spacing: 34
                                Image {
                                    Layout.preferredWidth: 250
                                    Layout.minimumWidth: 250
                                    Layout.maximumWidth: 250
                                    Layout.preferredHeight: 166
                                    source: "qrc:/icons/rp_controller_pink.png"
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true; mipmap: true
                                    opacity: modelData.state === "standby" ? 0.75 : 1.0
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    RowLayout {
                                        spacing: 8
                                        Rectangle { width: 8; height: 8; radius: 4; color: herDelegate.stateColor }
                                        Label { text: herDelegate.stateText; font.pixelSize: 14; color: herDelegate.stateColor }
                                    }
                                    RowLayout {
                                        spacing: 10
                                        Label {
                                            text: modelData.name || qsTr("PlayStation")
                                            font.pixelSize: 32; font.weight: Font.DemiBold; color: consolePane.textMain
                                        }
                                        Label {
                                            visible: consolePane.consoleCount > 1
                                            text: "\u25BE"
                                            font.pixelSize: 26; color: consolePane.textSoft
                                        }
                                        TapHandler { enabled: consolePane.consoleCount > 1; onTapped: pickMenu2.popup() }
                                        HoverHandler { enabled: consolePane.consoleCount > 1; cursorShape: Qt.PointingHandCursor }
                                        Menu {
                                            id: pickMenu2
                                            Repeater {
                                                model: Chiaki.hosts
                                                MenuItem {
                                                    text: modelData.name || qsTr("Console")
                                                    visible: modelData.display
                                                    height: visible ? implicitHeight : 0
                                                    checkable: true
                                                    checked: herView.currentIndex === index
                                                    onTriggered: consolePane.pick(herView, index)
                                                }
                                            }
                                        }
                                    }
                                    Label {
                                        text: (consolePane.altOnlineId ? consolePane.altOnlineId : consolePane.altProfile) + " · PlayStation 5 · "
                                              + (herDelegate.altLinked ? qsTr("linked") : (consolePane.altInfo.psnSignedIn ? qsTr("signed in, not linked yet") : qsTr("not set up yet")))
                                        font.pixelSize: 15; color: "#e7c2d9"
                                    }
                                    RowLayout {
                                        Layout.topMargin: 10
                                        spacing: 12
                                        PillButton {
                                            primary: true
                                            label: altWakeTimer.running ? qsTr("Waking…") : (herDelegate.altLinked ? qsTr("Connect") : qsTr("Set up"))
                                            onClicked: herDelegate.altLinked ? herDelegate.altConnect() : Chiaki.launchProfile(consolePane.altProfile, [])
                                        }
                                    }
                                }
                            }
                        }
                }
            }

            Item { Layout.fillHeight: true }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 16
                Tile {
                    caption: qsTr("Resolution")
                    value: ["360p", "540p", "720p", "1080p"][Math.max(0, Math.min(3, Chiaki.settings.resolutionLocalPS5 - 1))]
                }
                Tile {
                    caption: qsTr("Frame rate")
                    value: Chiaki.settings.fpsLocalPS5 + " fps"
                }
                Tile {
                    caption: qsTr("Bitrate")
                    value: Chiaki.settings.bitrateLocalPS5 ? Math.round(Chiaki.settings.bitrateLocalPS5 / 1000) + " Mbps" : qsTr("Auto")
                }
            }

            Label {
                text: qsTr("Leave a stream with L1 + R1 + L3 + R3 · Double-click the stream for fullscreen")
                font.pixelSize: 14
                color: "#a39cc4"
            }
        }
    }
}
