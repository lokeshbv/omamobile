// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property bool swipeUp: false
    property bool confirmPending: false
    property string status: qsTr("Reading the lock screen...")
    property bool busy: true
    property int reqId: -1
    function toggleText() {
        if (confirmPending)
            return swipeUp ? qsTr("Tap again to ask for a PIN on the lock screen") : qsTr("Tap again to unlock by swiping up, with no PIN")
        return swipeUp ? qsTr("Ask for a PIN on the lock screen") : qsTr("Swipe up to unlock, no PIN")
    }
    function toggle() {
        if (busy || !available) return
        if (!confirmPending) { confirmPending = true; return }
        confirmPending = false
        busy = true
        reqId = actions.run("lock", ["set", "swipe", swipeUp ? "off" : "on"])
    }
    function apply(r) {
        busy = false
        confirmPending = false
        if (r.error) { status = r.error; return }
        available = r.available === true
        swipeUp = r.swipe_up === true
        if (!available) { status = qsTr("Lock settings are unavailable on this phone."); return }
        status = swipeUp ? qsTr("On: swiping up on the lock screen opens the desktop, with no PIN. The lock screen still shows, and still takes touches while the screen is dark. Your PIN or password still guards sudo, prompts and sign-in.")
                         : qsTr("Off: the lock screen asks for your PIN or password, or your fingerprint.")
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "lock" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("lock", ["get"])
    SettingsLabel {
        text: qsTr("Swipe up to unlock: %1").arg(page.swipeUp ? qsTr("On") : qsTr("Off"))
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
