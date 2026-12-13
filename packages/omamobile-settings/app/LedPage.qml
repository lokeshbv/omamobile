// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property int brightness: -1
    property int maxBrightness: 255
    property string status: qsTr("Reading the notification light...")
    property bool busy: true
    property int reqId: -1
    readonly property var levels: [{ "label": qsTr("Off"), "value": 0 }, { "label": qsTr("Low"), "value": 64 }, { "label": qsTr("Medium"), "value": 128 }, { "label": qsTr("High"), "value": 192 }, { "label": qsTr("Full"), "value": 255 }]
    function levelValue(m) { return Math.round((m.value / 255) * page.maxBrightness) }
    function apply(r) {
        busy = false
        if (r.error) { status = r.error; return }
        available = r.available === true
        brightness = available && r.brightness !== undefined ? r.brightness : -1
        maxBrightness = available && r.max !== undefined ? r.max : 255
        status = !available ? qsTr("No notification light was detected on this phone.")
                             : qsTr("Tap a level; it applies at once. Breathing and charging patterns follow the kernel trigger and are not set here yet.")
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "led" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("led", ["get"])
    SettingsLabel {
        visible: page.available
        text: page.brightness === 0 ? qsTr("Indicator light: off") : qsTr("Indicator light: %1 / %2").arg(Math.max(0, page.brightness)).arg(page.maxBrightness)
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    Flow {
        visible: page.available
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: page.levels
            delegate: SettingsButton {
                required property var modelData
                text: modelData.label; highlighted: page.brightness === page.levelValue(modelData); enabled: !page.busy
                onClicked: { page.busy = true; page.reqId = actions.run("led", ["set", "brightness", String(page.levelValue(modelData))]) }
            }
        }
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { Layout.fillHeight: true }
}
