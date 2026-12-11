// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property bool radioOn: false
    property string connectedSsid: ""
    property var networks: []
    property string confirmToken: ""
    property string status: qsTr("Reading Wi-Fi...")
    property string errorText: ""
    property bool busy: true
    property int reqId: -1
    function detailFor(net) {
        if (net.connected)
            return confirmToken === net.token ? qsTr("Tap again to disconnect") : qsTr("Connected — tap to disconnect")
        if (net.secure)
            return net.known === true ? qsTr("Saved network") : qsTr("Secured")
        return qsTr("Open")
    }
    function refreshStatus() {
        if (errorText !== "") { status = errorText; return }
        if (!available) { status = qsTr("Wi-Fi is unavailable on this phone."); return }
        if (!radioOn) { status = qsTr("Wi-Fi is off."); return }
        if (connectedSsid !== "") { status = qsTr("Connected to %1.").arg(connectedSsid); return }
        status = networks.length > 0 ? qsTr("Tap a network to connect. A new secured network asks for its password in the quick-settings Wi-Fi panel.")
                                    : qsTr("No networks found. Tap Refresh to scan again.")
    }
    function apply(r) {
        busy = false
        confirmToken = ""
        if (r.error) { errorText = r.error; refreshStatus(); return }
        errorText = ""
        available = r.available === true
        radioOn = r.radio_on === true
        connectedSsid = r.connected && r.connected.ssid !== undefined ? String(r.connected.ssid) : ""
        networks = available && radioOn && r.networks !== undefined ? r.networks : []
        refreshStatus()
    }
    function refresh() {
        if (busy) return
        busy = true
        errorText = ""
        reqId = actions.run("wifi", ["refresh"])
    }
    function toggleRadio() {
        if (busy || !available) return
        busy = true
        errorText = ""
        confirmToken = ""
        reqId = actions.run("wifi", ["set", "radio", radioOn ? "off" : "on"])
    }
    // Networks are acted on by the token the backend gave them ("n0", ...): QML never
    // sends an SSID. Disconnecting the connected network takes two taps.
    function tapNetwork(net) {
        if (busy || !available || !radioOn || !net || net.token === undefined) return
        if (net.connected) {
            if (confirmToken !== net.token) { confirmToken = net.token; return }
            confirmToken = ""
            busy = true
            errorText = ""
            reqId = actions.run("wifi", ["set", "disconnect"])
        } else {
            confirmToken = ""
            busy = true
            errorText = ""
            reqId = actions.run("wifi", ["set", "connect", String(net.token)])
        }
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "wifi" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("wifi", ["get"])
    SettingsLabel {
        text: page.radioOn ? qsTr("Wi-Fi: On") : qsTr("Wi-Fi: Off")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    SettingsButton {
        text: page.radioOn ? qsTr("Turn off Wi-Fi") : qsTr("Turn on Wi-Fi")
        highlighted: page.radioOn
        enabled: page.available && !page.busy
        onClicked: page.toggleRadio()
    }
    SettingsButton {
        visible: page.available && page.radioOn
        text: qsTr("Refresh")
        enabled: !page.busy
        onClicked: page.refresh()
    }
    SettingsLabel {
        visible: page.available && page.radioOn && page.networks.length === 0 && !page.busy
        text: qsTr("No networks found")
        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); Layout.fillWidth: true
    }
    ListView {
        id: netList
        visible: page.available && page.radioOn
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; model: page.networks
        delegate: SettingsItemDelegate {
            required property var modelData
            width: netList.width; implicitHeight: Math.max(56, copy.implicitHeight + 24)
            highlighted: modelData.connected === true || page.confirmToken === modelData.token
            enabled: !page.busy
            onClicked: page.tapNetwork(modelData)
            contentItem: RowLayout {
                spacing: 12
                SettingsLabel {
                    text: modelData.signal !== undefined ? qsTr("%1 %").arg(modelData.signal) : ""
                    color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13)
                }
                ColumnLayout {
                    id: copy
                    Layout.fillWidth: true; spacing: 3
                    SettingsLabel {
                        text: modelData.ssid !== undefined ? String(modelData.ssid) : ""
                        color: backend.foreground; font.pixelSize: SettingsStyle.fontPx(15)
                        font.weight: modelData.connected === true ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    SettingsLabel {
                        text: page.detailFor(modelData)
                        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13)
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
                SettingsLabel {
                    visible: modelData.secure === true
                    text: qsTr("Secured")
                    color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13)
                }
            }
            background: Rectangle { radius: Math.min(backend.radius, width / 2, height / 2); color: parent.down ? SettingsStyle.fill("pressed") : parent.highlighted ? SettingsStyle.fill("selected") : SettingsStyle.fill("normal") }
        }
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { visible: !page.available || !page.radioOn; Layout.fillHeight: true }
}
