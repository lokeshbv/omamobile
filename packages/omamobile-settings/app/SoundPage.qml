// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property bool available: false
    property int volume: -1
    property bool muted: false
    property int micVolume: -1
    property var apps: []
    property string status: qsTr("Reading sound...")
    property bool busy: true
    property int reqId: -1
    readonly property var levels: [10, 25, 50, 75, 100]
    function apply(r) {
        busy = false
        if (r.error) { status = r.error; return }
        available = r.available === true
        volume = available && r.volume !== undefined ? r.volume : -1
        muted = available && r.muted === true
        micVolume = available && r.mic_volume !== undefined ? r.mic_volume : -1
        apps = available && r.apps !== undefined ? r.apps : []
        status = !available ? qsTr("Sound is unavailable here — the audio server did not answer.")
                             : qsTr("Tap a value; it applies at once.")
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "sound" && id === page.reqId) page.apply(r) } }
    Component.onCompleted: reqId = actions.run("sound", ["get"])
    SettingsLabel {
        visible: page.available
        text: page.muted ? qsTr("Output: muted") : qsTr("Output volume: %1 %").arg(Math.max(0, page.volume))
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    Flow {
        visible: page.available
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: page.levels
            delegate: SettingsButton {
                required property int modelData
                text: modelData + "%"; highlighted: page.volume === modelData && !page.muted; enabled: !page.busy
                onClicked: { page.busy = true; page.reqId = actions.run("sound", ["set", "volume", String(modelData)]) }
            }
        }
        SettingsButton {
            text: page.muted ? qsTr("Unmute") : qsTr("Mute")
            highlighted: page.muted; enabled: !page.busy
            onClicked: { page.busy = true; page.reqId = actions.run("sound", ["set", "mute", page.muted ? "off" : "on"]) }
        }
    }
    SettingsLabel {
        visible: page.available && page.micVolume >= 0
        text: qsTr("Microphone: %1 %").arg(page.micVolume)
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true; Layout.topMargin: 8
    }
    Flow {
        visible: page.available && page.micVolume >= 0
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: page.levels
            delegate: SettingsButton {
                required property int modelData
                text: modelData + "%"; highlighted: page.micVolume === modelData; enabled: !page.busy
                onClicked: { page.busy = true; page.reqId = actions.run("sound", ["set", "mic-volume", String(modelData)]) }
            }
        }
    }
    SettingsLabel {
        visible: page.available && page.apps.length > 0
        text: qsTr("Per-app volume")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true; Layout.topMargin: 8
    }
    Repeater {
        model: page.apps
        delegate: ColumnLayout {
            id: appCol
            required property var modelData
            Layout.fillWidth: true; spacing: 6
            SettingsLabel {
                text: qsTr("%1 — %2 %").arg(String(modelData.name)).arg(modelData.volume)
                color: backend.foreground; Layout.fillWidth: true; wrapMode: Text.Wrap
            }
            Flow {
                Layout.fillWidth: true; spacing: 8
                Repeater {
                    model: [25, 50, 100]
                    delegate: SettingsButton {
                        required property int modelData
                        text: modelData + "%"; highlighted: appCol.modelData.volume === modelData; enabled: !page.busy
                        onClicked: { page.busy = true; page.reqId = actions.run("sound", ["set", "app-volume", String(appCol.modelData.id), String(modelData)]) }
                    }
                }
            }
        }
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { Layout.fillHeight: true }
}
