// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property bool usb: false
    property bool wifi: false
    property string sshd: ""
    property bool confirmPending: false
    property string status: qsTr("Reading SSH...")
    property bool busy: true
    property int reqId: -1
    function toggleText() {
        if (confirmPending)
            return wifi ? qsTr("Tap again to turn off SSH over Wi-Fi") : qsTr("Tap again to allow anyone on this Wi-Fi to attempt key-only SSH login")
        return wifi ? qsTr("Turn off SSH over Wi-Fi") : qsTr("Allow SSH over Wi-Fi")
    }
    function toggle() {
        if (busy || !available) return
        if (!confirmPending) { confirmPending = true; return }
        confirmPending = false
        busy = true
        reqId = actions.run("ssh", ["set", "wifi", wifi ? "off" : "on"])
    }
    function apply(r) {
        busy = false
        confirmPending = false
        if (r.error) { status = r.error; return }
        available = r.available === true
        usb = r.usb === true
        wifi = r.wifi === true
        sshd = r.sshd !== undefined ? String(r.sshd) : ""
        if (!available) { status = qsTr("SSH is unavailable on this phone."); return }
        status = sshd === "active" ? qsTr("SSH answers on the interfaces shown as On. Anyone who can reach the phone on Wi-Fi and has a key can try to log in while Wi-Fi SSH is on.")
                                    : qsTr("sshd is not running, so SSH will not answer until it starts.")
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "ssh" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("ssh", ["get"])
    SettingsLabel {
        text: qsTr("SSH over USB (usb0): %1").arg(page.usb ? qsTr("On") : qsTr("Off"))
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    SettingsLabel {
        text: qsTr("SSH over Wi-Fi: %1").arg(page.wifi ? qsTr("On") : qsTr("Off"))
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    SettingsButton {
        text: page.toggleText()
        highlighted: page.confirmPending
        enabled: page.available && !page.busy
        onClicked: page.toggle()
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { Layout.fillHeight: true }
}
