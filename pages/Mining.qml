// Copyright (c) 2014-2024, The Monero Project
// 
// All rights reserved.
// 
// Redistribution and use in source and binary forms, with or without modification, are
// permitted provided that the following conditions are met:
// 
// 1. Redistributions of source code must retain the above copyright notice, this list of
//    conditions and the following disclaimer.
// 
// 2. Redistributions in binary form must reproduce the above copyright notice, this list
//    of conditions and the following disclaimer in the documentation and/or other
//    materials provided with the distribution.
// 
// 3. Neither the name of the copyright holder nor the names of its contributors may be
//    used to endorse or promote products derived from this software without specific
//    prior written permission.
// 
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY
// EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
// MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL
// THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
// INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
// STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF
// THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

import QtQuick 2.9
import QtQuick.Layouts 1.1
import QtQuick.Dialogs 1.2
import FontAwesome 1.0

import "../components" as MoneroComponents
import "../components/effects" as MoneroEffects

// Opacra: solo mining with one button. The node does the mining; the reward goes to the wallet's main address.
Rectangle {
    id: root
    color: "transparent"
    property alias miningHeight: mainLayout.height
    // the node is stopping or starting its miner right now
    property bool changing: false
    // what the person asked for last; settled once the node has done it
    property bool wanted: false
    property bool changeAgain: false
    // the node mines, but to the address of a wallet that was open before
    property bool otherWallet: false
    // the node is known to mine to the wallet that is open now
    property bool ownWallet: false
    property string jobAddress: ""
    // only the answer to the newest question counts
    property int statusId: 0
    property bool statusPending: false
    readonly property bool active: changing ? wanted : appWindow.isMining
    readonly property bool stopMiningEnabled: active
    readonly property bool localNode: !persistentSettings.useRemoteNode
    readonly property bool ready: localNode && !appWindow.disconnected && appWindow.daemonSynced
    // the person pressed Start while the node was still catching up
    property bool startWhenReady: false
    property double hashrate: 0
    property double difficulty: 0
    readonly property int maxThreads: Math.max(1, idealThreadCount)
    readonly property int power: persistentSettings.miningPower
    readonly property int threads: {
        if (power === 0) return Math.max(1, Math.round(maxThreads / 4));
        if (power === 2) return maxThreads;
        if (power === 3) return Math.min(maxThreads, Math.max(1, persistentSettings.miningThreads));
        return Math.max(1, Math.floor(maxThreads / 2));
    }

    function threadsText(count) {
        return count === 1 ? qsTr("1 thread") : qsTr("%1 threads").arg(count);
    }

    function hashrateText() {
        if (changing && !wanted)
            return qsTr("Stopping");
        if (!active)
            return "-";
        if (!(hashrate > 0))
            return persistentSettings.allow_background_mining ? qsTr("Waiting") : qsTr("Starting");
        return hashrate >= 1000 ? qsTr("%1 kH/s").arg((hashrate / 1000).toFixed(2)) : qsTr("%1 H/s").arg(Math.round(hashrate));
    }

    // average time between your blocks = difficulty / your hashrate
    function blockTimeText() {
        if (!active || !(hashrate > 0) || !(difficulty > 0))
            return "-";
        var minutes = difficulty / hashrate / 60;
        if (minutes < 1.5) return qsTr("minute");
        if (minutes < 90) return qsTr("%1 minutes").arg(Math.round(minutes));
        if (minutes < 2880) return qsTr("%1 hours").arg(Math.round(minutes / 60));
        if (minutes < 1051200) return qsTr("%1 days").arg(Math.round(minutes / 1440));
        return qsTr("%1 years").arg(Math.round(minutes / 525600));
    }

    function start() {
        if (!ready) {
            startWhenReady = localNode;
            return;
        }
        startWhenReady = false;
        wanted = true;
        change();
    }

    function stop() {
        startWhenReady = false;
        wanted = false;
        change();
    }

    // Mining only ever talks to the person's own node, so the wallet's address never goes to a remote one.
    // One change at a time. A click during a change is kept and done right after it.
    function change() {
        hashrate = 0;
        dropStatus();
        if (changing) {
            changeAgain = true;
            return;
        }
        changeAgain = false;
        changing = true;
        jobAddress = mainAddress();
        walletManager.setMiningAsync(appWindow.localDaemonAddress, jobAddress, wanted ? threads : 0, persistentSettings.allow_background_mining, persistentSettings.miningIgnoreBattery);
    }

    function onMiningChanged(success) {
        changing = false;
        // a Stop still counts when the wallet has been closed in the meantime
        if (changeAgain && (currentWallet || !wanted)) {
            change();
            return;
        }
        changeAgain = false;
        if (success) {
            appWindow.isMining = wanted;
            ownWallet = wanted && !!currentWallet && jobAddress === mainAddress();
            otherWallet = wanted && !!currentWallet && !ownWallet;
        } else if (currentWallet && (wanted || (localNode && !appWindow.disconnected))) {
            miningError();
        }
        if (currentWallet)
            update();
    }

    function mainAddress() {
        return currentWallet ? currentWallet.address(0, 0) : "";
    }

    function setPower(value) {
        if (persistentSettings.miningPower === value)
            return;
        persistentSettings.miningPower = value;
        restart();
    }

    // A changed setting restarts the miner, but never moves it from another wallet to this one:
    // that takes Stop and Start.
    function restart() {
        if (changing ? wanted && jobAddress === mainAddress() : active && ownWallet) {
            wanted = true;
            change();
        }
    }

    // Without its own node the page can't show or stop the miner, so it doesn't leave it running
    onLocalNodeChanged: {
        if (!localNode && currentWallet)
            stop();
    }

    function clearFields() {
        startWhenReady = false;
        if (wanted) // a waiting Stop is still sent
            changeAgain = false;
        otherWallet = false;
        ownWallet = false;
        dropStatus();
        hashrate = 0;
        difficulty = 0;
    }

    function update() {
        if (changing || statusPending)
            return;
        statusPending = true;
        walletManager.miningStatusAsync(appWindow.localDaemonAddress, ++statusId);
    }

    function dropStatus() {
        ++statusId;
        statusPending = false;
    }

    function onMiningStatus(id, known, isMining, nodeHashrate, nodeDifficulty, address) {
        if (id !== statusId)
            return;
        statusPending = false;
        if (!known) {
            // no answer doesn't mean the miner stopped, unless the node is gone
            if (appWindow.disconnected)
                appWindow.isMining = false;
            return;
        }
        appWindow.isMining = isMining;
        hashrate = nodeHashrate;
        difficulty = nodeDifficulty;
        ownWallet = isMining && !!currentWallet && address === mainAddress();
        otherWallet = isMining && !!currentWallet && !ownWallet;
        if (startWhenReady && ready) {
            if (isMining)
                startWhenReady = false;
            else
                start();
        }
    }

    function miningError() {
        errorPopup.title = (wanted ? qsTr("Mining didn't start") : qsTr("Mining may still be running")) + translationManager.emptyString;
        errorPopup.text = (wanted
            ? qsTr("Your node couldn't start mining. Wait until the wallet is connected and synchronized, then try again.")
            : qsTr("Your node didn't confirm that it stopped. Press Stop again in a moment.")) + translationManager.emptyString;
        errorPopup.icon = StandardIcon.Critical;
        errorPopup.open();
    }

    MoneroComponents.StandardDialog {
        id: errorPopup
        cancelVisible: false
    }

    Timer {
        // slower on the other pages, only to keep the "Mining" sign in the side menu true
        interval: middlePanel.state === "Mining" || root.startWhenReady ? 2000 : 15000
        running: (middlePanel.state === "Mining" || root.startWhenReady || root.active) && currentWallet !== undefined && root.localNode
        triggeredOnStart: true
        repeat: true
        onTriggered: root.update()
    }

    ColumnLayout {
        id: mainLayout
        anchors.margins: 20
        anchors.topMargin: 40
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.right: parent.right
        spacing: 20

        MoneroComponents.Label {
            fontSize: 24
            text: qsTr("Mining") + translationManager.emptyString
        }

        MoneroComponents.TextPlain {
            text: qsTr("Earn OPCA with your own computer and help keep the network safe. When your PC finds a block, the whole miner reward is yours. Blocks come at random, so some days bring more than others.") + translationManager.emptyString
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            font.family: MoneroComponents.Style.fontRegular.name
            font.pixelSize: 14
            color: MoneroComponents.Style.defaultFontColor
        }

        MoneroComponents.WarningBox {
            visible: !root.localNode
            text: qsTr("Mining needs your own node. Open Settings, then Node, and select \"Local node\".") + translationManager.emptyString
        }

        MoneroComponents.WarningBox {
            visible: root.localNode && !root.ready
            text: (appWindow.disconnected
                ? (root.startWhenReady
                    ? qsTr("Your node isn't connected yet. Mining starts by itself once it is. Keep the wallet open.")
                    : qsTr("Your node isn't connected yet. You can press Start now, and mining begins once it's ready."))
                : (root.startWhenReady
                    ? qsTr("Your wallet is still catching up with the network. Mining starts by itself when it's done. Keep the wallet open.")
                    : qsTr("Your wallet is still catching up with the network. You can press Start now, and mining begins when it's done."))) + translationManager.emptyString
        }

        MoneroComponents.WarningBox {
            visible: root.otherWallet && root.active && !root.changing
            text: qsTr("Your node is mining to another wallet you had open before. Press Stop, then Start, to mine to this one.") + translationManager.emptyString
        }

        GridLayout {
            Layout.fillWidth: true
            columns: mainLayout.width < 560 ? 1 : 3
            columnSpacing: 12
            rowSpacing: 12

            Repeater {
                model: 3

                Rectangle {
                    id: card
                    readonly property bool selected: root.power === index
                    readonly property int cardThreads: index === 0 ? Math.max(1, Math.round(root.maxThreads / 4)) : index === 1 ? Math.max(1, Math.floor(root.maxThreads / 2)) : root.maxThreads
                    objectName: "miningPower" + index
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: cardColumn.height + 28
                    radius: 4
                    color: cardArea.containsMouse && !selected ? MoneroComponents.Style.titleBarButtonHoverColor : "transparent"
                    border.width: selected || activeFocus ? 2 : 1
                    border.color: selected ? MoneroComponents.Style.buttonBackgroundColor : MoneroComponents.Style.inputBorderColorInActive
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: cardTitle.text + ". " + cardText.text
                    Accessible.checked: selected
                    Keys.onSpacePressed: root.setPower(index)
                    Keys.onReturnPressed: root.setPower(index)
                    Keys.onEnterPressed: root.setPower(index)
                    Accessible.onPressAction: root.setPower(index)

                    Column {
                        id: cardColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 6

                        MoneroComponents.TextPlain {
                            id: cardTitle
                            width: parent.width
                            font.family: MoneroComponents.Style.fontMedium.name
                            font.pixelSize: 17
                            color: MoneroComponents.Style.defaultFontColor
                            text: (index === 0 ? qsTr("Light") : index === 1 ? qsTr("Normal") : qsTr("Full")) + translationManager.emptyString
                        }

                        MoneroComponents.TextPlain {
                            id: cardText
                            width: parent.width
                            wrapMode: Text.Wrap
                            font.family: MoneroComponents.Style.fontRegular.name
                            font.pixelSize: 14
                            color: MoneroComponents.Style.dimmedFontColor
                            text: (index === 0 ? qsTr("Quiet and cool. Good for laptops.") : index === 1 ? qsTr("Uses half of your processor.") : qsTr("Uses all of it. Your PC gets slower and warmer.")) + translationManager.emptyString
                        }

                        MoneroComponents.TextPlain {
                            width: parent.width
                            font.family: MoneroComponents.Style.fontRegular.name
                            font.pixelSize: 13
                            color: MoneroComponents.Style.dimmedFontColor
                            text: root.threadsText(card.cardThreads) + translationManager.emptyString
                        }
                    }

                    MouseArea {
                        id: cardArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setPower(index)
                    }
                }
            }
        }

        MoneroComponents.StandardButton {
            id: mainButton
            objectName: "miningMainButton"
            Layout.fillWidth: true
            height: 52
            fontSize: 18
            activeFocusOnTab: enabled
            enabled: root.localNode
            primary: !root.active && !root.startWhenReady
            text: (root.active ? qsTr("Stop mining") : root.startWhenReady ? qsTr("Waiting to start. Cancel") : qsTr("Start mining")) + translationManager.emptyString
            onClicked: {
                if (root.active)
                    root.stop();
                else if (root.startWhenReady)
                    root.startWhenReady = false; // nothing was sent to the node yet
                else
                    root.start();
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: mainLayout.width < 560 ? 1 : 3
            columnSpacing: 12
            rowSpacing: 16

            Repeater {
                model: 3

                Column {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 4

                    MoneroComponents.TextPlain {
                        width: parent.width
                        font.family: MoneroComponents.Style.fontRegular.name
                        font.pixelSize: 13
                        color: MoneroComponents.Style.dimmedFontColor
                        text: (index === 0 ? qsTr("Your speed") : index === 1 ? qsTr("You'd find a block about every") : qsTr("Blocks found so far")) + translationManager.emptyString
                    }

                    MoneroComponents.TextPlain {
                        width: parent.width
                        wrapMode: Text.Wrap
                        font.family: MoneroComponents.Style.fontRegular.name
                        font.pixelSize: 20
                        color: MoneroComponents.Style.defaultFontColor
                        text: (index === 0 ? root.hashrateText() : index === 1 ? root.blockTimeText() : (currentWallet && currentWallet.history ? currentWallet.history.minedBlocks : 0)) + translationManager.emptyString
                    }
                }
            }
        }

        MoneroComponents.TextPlain {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.family: MoneroComponents.Style.fontRegular.name
            font.pixelSize: 13
            color: MoneroComponents.Style.dimmedFontColor
            text: qsTr("The time is an average, not a promise. It changes with luck and with the size of the network. New coins can be spent after 60 blocks, about 30 minutes.") + translationManager.emptyString
        }

        MoneroComponents.CheckBox2 {
            id: moreOptions
            objectName: "miningMoreOptions"
            tabStop: true
            text: qsTr("More options") + translationManager.emptyString
            checked: false
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: moreOptions.checked
            spacing: 16

            RowLayout {
                spacing: 10

                MoneroComponents.TextPlain {
                    font.family: MoneroComponents.Style.fontRegular.name
                    font.pixelSize: 14
                    color: MoneroComponents.Style.defaultFontColor
                    text: qsTr("Processor threads") + translationManager.emptyString
                }

                MoneroComponents.StandardButton {
                    small: true
                    primary: false
                    text: "−"
                    activeFocusOnTab: enabled
                    Accessible.name: qsTr("Fewer threads") + translationManager.emptyString
                    enabled: root.threads > 1
                    onClicked: root.setThreads(root.threads - 1)
                }

                MoneroComponents.TextPlain {
                    Layout.minimumWidth: 60
                    horizontalAlignment: Text.AlignHCenter
                    font.family: MoneroComponents.Style.fontRegular.name
                    font.pixelSize: 16
                    color: MoneroComponents.Style.defaultFontColor
                    text: qsTr("%1 of %2").arg(root.threads).arg(root.maxThreads) + translationManager.emptyString
                }

                MoneroComponents.StandardButton {
                    objectName: "miningMoreThreads"
                    small: true
                    primary: false
                    text: "+"
                    activeFocusOnTab: enabled
                    Accessible.name: qsTr("More threads") + translationManager.emptyString
                    enabled: root.threads < root.maxThreads
                    onClicked: root.setThreads(root.threads + 1)
                }
            }

            MoneroComponents.CheckBox {
                checked: persistentSettings.allow_background_mining
                onClicked: {
                    persistentSettings.allow_background_mining = checked;
                    root.restart();
                }
                activeFocusOnTab: true
                text: qsTr("Only mine when the processor isn't busy (experimental)") + translationManager.emptyString
            }

            MoneroComponents.CheckBox {
                visible: persistentSettings.allow_background_mining
                checked: persistentSettings.miningIgnoreBattery
                onClicked: {
                    persistentSettings.miningIgnoreBattery = checked;
                    root.restart();
                }
                activeFocusOnTab: true
                text: qsTr("Also mine on battery") + translationManager.emptyString
            }

            MoneroComponents.TextPlain {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.family: MoneroComponents.Style.fontRegular.name
                font.pixelSize: 14
                color: MoneroComponents.Style.dimmedFontColor
                text: qsTr("Prefer smaller, steadier payments? You can mine on a pool with a separate miner. All pools are listed at opacra.org/mining.html.") + translationManager.emptyString
            }
        }
    }

    function setThreads(count) {
        persistentSettings.miningThreads = count;
        persistentSettings.miningPower = 3;
        restart();
    }

    Component.onCompleted: {
        // never carried over from an older build
        persistentSettings.allow_p2pool_mining = false;
        walletManager.miningStatus.connect(onMiningStatus);
        walletManager.miningChanged.connect(onMiningChanged);
    }
}
