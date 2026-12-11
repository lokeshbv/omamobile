// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property string mode: ""
    property bool connected: false
    property string udcState: ""
    property bool adbd: false
    property string confirmMode: ""
    property string status: qsTr("Reading USB...")
    property string errorText: ""
    property bool busy: true
    property int reqId: -1
    // The mode tokens are the device package helper's (omamobile-usb-mode);
    // the labels mirror Android's "Use USB for" choices.
    function modeList() {
        return [
            { "token": "charging", "label": qsTr("No data transfer") },
            { "token": "ncm-acm", "label": qsTr("USB networking + serial console") },
            { "token": "ncm", "label": qsTr("USB networking only") },
            { "token": "tether", "label": qsTr("USB tethering") }
        ]
    }
    function descriptionFor(token) {
        for (var i = 0; i < modeList().length; i++)
            if (modeList()[i].token === token) return modeList()[i].label
        return token
    }
    function refreshStatus() {
        if (errorText !== "") { status = errorText; return }
        if (!available) { status = qsTr("USB is unavailable on this phone."); return }
        if (confirmMode !== "") {
            status = qsTr("Switching will end the current USB session (SSH over USB and the serial console). Tap %1 again to switch.").arg(descriptionFor(confirmMode))
            return
        }
        status = (connected ? qsTr("Connected") : qsTr("Not connected")) + " · USB 2.0 · " + descriptionFor(mode)
    }
    function apply(r) {
        busy = false
        confirmMode = ""
        if (r.error) { errorText = r.error; refreshStatus(); return }
        errorText = ""
        available = r.available === true
        mode = available && r.mode !== undefined ? String(r.mode) : ""
        connected = available && r.connected === true
        udcState = r.udc_state !== undefined ? String(r.udc_state) : ""
        adbd = r.adbd === true
        refreshStatus()
    }
    // Leaving ncm-acm rebinds (or unbinds) the gadget, which drops the
    // SSH-over-USB session, so it takes two taps; every other switch is one.
    function tapMode(token) {
        if (busy || !available || !token) return
        if (token === mode) { confirmMode = ""; return }
        if (mode === "ncm-acm" && confirmMode !== token) {
            confirmMode = token
            refreshStatus()
            return
        }
        confirmMode = ""
        busy = true
        errorText = ""
        reqId = actions.run("usb", ["set", "mode", token])
    }
    function toggleAdb() {
        if (busy || !available || !adbd) return
        busy = true
        errorText = ""
        reqId = actions.run("usb", ["set", "adb", "on"])
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "usb" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("usb", ["get"])
    SettingsLabel {
        visible: page.available
        text: page.status
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true; wrapMode: Text.Wrap
    }
    SettingsLabel {
        visible: page.available
        text: qsTr("Use USB for")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    Repeater {
        model: page.available ? page.modeList() : []
        delegate: SettingsItemDelegate {
            required property var modelData
            Layout.fillWidth: true
            highlighted: page.mode === modelData.token || page.confirmMode === modelData.token
            enabled: !page.busy
            onClicked: page.tapMode(modelData.token)
            contentItem: RowLayout {
                spacing: 12
                SettingsLabel {
                    text: page.mode === modelData.token ? "◉" : "○"
                    color: backend.foreground; font.pixelSize: SettingsStyle.fontPx(17)
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 3
                    SettingsLabel {
                        text: modelData.label
                        color: backend.foreground; font.pixelSize: SettingsStyle.fontPx(15)
                        font.weight: page.mode === modelData.token ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    SettingsLabel {
                        visible: page.confirmMode === modelData.token
                        text: qsTr("Tap again to switch — this ends the current USB session")
                        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13)
                        wrapMode: Text.Wrap; Layout.fillWidth: true
                    }
                }
            }
            background: Rectangle { radius: Math.min(backend.radius, width / 2, height / 2); color: parent.down ? SettingsStyle.fill("pressed") : parent.highlighted ? SettingsStyle.fill("selected") : SettingsStyle.fill("normal") }
        }
    }
    SettingsLabel {
        visible: page.available
        text: page.adbd ? qsTr("USB debugging (ADB): Off") : qsTr("USB debugging (ADB): unavailable on this phone")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true; wrapMode: Text.Wrap
    }
    SettingsButton {
        visible: page.available
        text: qsTr("USB debugging (ADB)")
        highlighted: false
        enabled: page.adbd && !page.busy
        onClicked: page.toggleAdb()
    }
    SettingsLabel {
        visible: page.available && !page.adbd
        text: qsTr("No adbd daemon is available here: android-tools ships the adb client only, and the kernel has no FunctionFS gadget. USB networking modes above still work.")
        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
    }
    SettingsLabel {
        visible: !page.available
        text: page.status
        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
    }
    Item { Layout.fillHeight: true }
}
