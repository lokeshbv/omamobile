// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property bool powered: false
    property bool discovering: false
    property var devices: []
    property string confirmToken: ""
    property string status: qsTr("Reading Bluetooth...")
    property string errorText: ""
    property bool busy: true
    property int reqId: -1
    function detailFor(dev) {
        if (dev.connected)
            return confirmToken === dev.token ? qsTr("Tap again to disconnect") : qsTr("Connected — tap to disconnect")
        if (dev.paired) return qsTr("Paired — tap to connect")
        return qsTr("Available — tap to pair")
    }
    function refreshStatus() {
        if (errorText !== "") { status = errorText; return }
        if (!available) { status = qsTr("Bluetooth is unavailable on this phone."); return }
        if (!powered) { status = qsTr("Bluetooth is off."); return }
        status = discovering ? qsTr("Scanning for devices…")
                             : qsTr("Tap a paired device to connect, or an available one to pair. Pairing that asks for a code is confirmed in the quick-settings Bluetooth panel.")
    }
    function apply(r) {
        busy = false
        confirmToken = ""
        if (r.error) { errorText = r.error; refreshStatus(); return }
        errorText = ""
        available = r.available === true
        powered = r.powered === true
        discovering = r.discovering === true
        devices = available && r.devices !== undefined ? r.devices : []
        refreshStatus()
    }
    function togglePower() {
        if (busy || !available) return
        busy = true
        errorText = ""
        confirmToken = ""
        reqId = actions.run("bluetooth", ["set", "power", powered ? "off" : "on"])
    }
    function toggleScan() {
        if (busy || !available || !powered) return
        busy = true
        errorText = ""
        reqId = actions.run("bluetooth", ["set", "scan", discovering ? "off" : "on"])
    }
    // Devices are acted on by the token the backend gave them ("d0", ...): QML never
    // sends a MAC address or a device name. Disconnecting takes two taps.
    function tapDevice(dev) {
        if (busy || !available || !powered || !dev || dev.token === undefined) return
        if (dev.connected) {
            if (confirmToken !== dev.token) { confirmToken = dev.token; return }
            confirmToken = ""
            busy = true
            errorText = ""
            reqId = actions.run("bluetooth", ["set", "disconnect", String(dev.token)])
        } else {
            confirmToken = ""
            busy = true
            errorText = ""
            reqId = actions.run("bluetooth", ["set", dev.paired === true ? "connect" : "pair", String(dev.token)])
        }
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "bluetooth" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("bluetooth", ["get"])
    SettingsLabel {
        text: page.powered ? qsTr("Bluetooth: On") : qsTr("Bluetooth: Off")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    SettingsButton {
        text: page.powered ? qsTr("Turn off Bluetooth") : qsTr("Turn on Bluetooth")
        highlighted: page.powered
        enabled: page.available && !page.busy
        onClicked: page.togglePower()
    }
    SettingsButton {
        visible: page.available && page.powered
        text: page.discovering ? qsTr("Stop scanning") : qsTr("Scan for devices")
        enabled: !page.busy
        onClicked: page.toggleScan()
    }
    SettingsLabel {
        visible: page.available && page.powered && page.devices.length === 0 && !page.busy
        text: qsTr("No devices found")
        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); Layout.fillWidth: true
    }
    ListView {
        id: devList
        visible: page.available && page.powered
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; model: page.devices
        delegate: SettingsItemDelegate {
            required property var modelData
            width: devList.width; implicitHeight: Math.max(56, copy.implicitHeight + 24)
            highlighted: modelData.connected === true || page.confirmToken === modelData.token
            enabled: !page.busy
            onClicked: page.tapDevice(modelData)
            contentItem: RowLayout {
                spacing: 12
                ColumnLayout {
                    id: copy
                    Layout.fillWidth: true; spacing: 3
                    SettingsLabel {
                        text: modelData.name !== undefined ? String(modelData.name) : ""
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
            }
            background: Rectangle { radius: Math.min(backend.radius, width / 2, height / 2); color: parent.down ? SettingsStyle.fill("pressed") : parent.highlighted ? SettingsStyle.fill("selected") : SettingsStyle.fill("normal") }
        }
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { visible: !page.available || !page.powered; Layout.fillHeight: true }
}
