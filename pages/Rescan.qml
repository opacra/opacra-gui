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
import QtQuick.Dialogs 1.2
import QtQuick.Layouts 1.1
import FontAwesome 1.0

import "../components" as MoneroComponents

Rectangle {
    id: root
    color: "transparent"
    property alias rescanHeight: mainLayout.height
    // "" when idle, "spent" or "full" while a rescan is running
    property string running: ""
    readonly property bool ready: running === "" && !appWindow.disconnected && appWindow.daemonSynced && leftPanel.progressBar.fillLevel == 100

    function clearFields() {
        running = "";
    }

    function refreshBalance() {
        if (!appWindow.isTrustedDaemon()) {
            informationPopup.title = qsTr("Use the full rescan instead") + translationManager.emptyString;
            informationPopup.text = qsTr("The quick refresh asks the node which of your coins are spent, so it only works with your own node or a remote node you've marked as trusted. The full rescan works with any node.") + translationManager.emptyString;
            informationPopup.icon = StandardIcon.Information;
            informationPopup.onCloseCallback = null;
            informationPopup.open();
            return;
        }
        running = "spent";
        if (!currentWallet.rescanSpentAsync())
            running = "";
    }

    function fullRescan() {
        confirmationDialog.title = qsTr("Full rescan") + translationManager.emptyString;
        confirmationDialog.text = qsTr("The wallet reads the whole blockchain again to rebuild your balance and history. It can take a few minutes, longer with a remote node. You can't send until it's finished.\n\nYour coins are safe. Notes and transaction keys are kept; recipient addresses in your history are not.\n\nIf coins from before your wallet's restore height are missing, change that height first in Settings, Info.\n\nStart now?") + translationManager.emptyString;
        if (appWindow.viewOnly)
            confirmationDialog.text += "\n\n" + qsTr("A view-only wallet needs its key images again afterwards.");
        confirmationDialog.icon = StandardIcon.Question;
        confirmationDialog.okText = qsTr("Start rescan") + translationManager.emptyString;
        confirmationDialog.cancelText = qsTr("Cancel") + translationManager.emptyString;
        confirmationDialog.onAcceptedCallback = function() {
            appWindow.startFullRescan();
        }
        confirmationDialog.onRejectedCallback = null;
        confirmationDialog.open();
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
            text: qsTr("Rescan") + translationManager.emptyString
        }

        MoneroComponents.TextPlain {
            text: qsTr("If your balance or history looks wrong, start with the quick refresh. If that doesn't fix it, run a full rescan.") + translationManager.emptyString
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            font.family: MoneroComponents.Style.fontRegular.name
            font.pixelSize: 14
            color: MoneroComponents.Style.defaultFontColor
        }

        MoneroComponents.WarningBox {
            text: {
                if (root.running === "spent")
                    return qsTr("Checking your coins. This usually takes a few seconds.") + translationManager.emptyString;
                if (root.running === "full")
                    return qsTr("Full rescan running. Keep the wallet open.") + translationManager.emptyString;
                return qsTr("Available once the wallet is connected and synchronized.") + translationManager.emptyString;
            }
            visible: !root.ready
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            MoneroComponents.SettingsListItem {
                enabled: root.ready
                tabStop: true
                iconText: FontAwesome.repeat
                title: qsTr("Refresh my balance") + translationManager.emptyString
                description: qsTr("Quick. Checks again which of your coins are spent.") + translationManager.emptyString
                onClicked: root.refreshBalance()
            }

            MoneroComponents.SettingsListItem {
                enabled: root.ready
                tabStop: true
                isLast: true
                iconText: FontAwesome.magnifyingGlass
                title: qsTr("Full rescan") + translationManager.emptyString
                description: qsTr("Slower. Reads the whole blockchain again and rebuilds your balance and history.") + translationManager.emptyString
                onClicked: root.fullRescan()
            }
        }
    }
}
