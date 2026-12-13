// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property int limit: -1
    property bool available: false
    property bool batteryAvailable: false
    property int percent: -1
    property string batteryStatus: ""
    property var voltageV: undefined
    property var tempC: undefined
    property var currentMa: undefined
    property var powerW: undefined
    property var designMah: undefined
    property string status: qsTr("Reading the battery...")
    property string errorText: ""
    property bool busy: true
    property bool chargeDone: false
    property bool batteryDone: false
    property int reqId: -1
    property int batteryReqId: -1
    readonly property var levels: [80, 85, 90, 95, 100]
    function batteryText() {
        if (!batteryAvailable) return ""
        var parts = []
        if (percent >= 0) parts.push(qsTr("%1 %").arg(percent))
        if (batteryStatus !== "") parts.push(batteryStatus)
        if (voltageV !== undefined) parts.push(Number(voltageV).toFixed(3) + " V")
        if (tempC !== undefined) parts.push(Number(tempC).toFixed(1) + " °C")
        if (powerW !== undefined) parts.push(Number(powerW).toFixed(2) + " W")
        if (currentMa !== undefined) parts.push(Number(currentMa) + " mA")
        return parts.join(" — ")
    }
    function refreshStatus() {
        busy = !(chargeDone && batteryDone)
        if (errorText !== "") { status = errorText; return }
        if (!chargeDone || !batteryDone) { status = qsTr("Reading the battery..."); return }
        if (!batteryAvailable) { status = qsTr("No battery driver detected — charge level unavailable"); return }
        if (!available) { status = qsTr("Settings cannot set a charge limit on this phone."); return }
        status = qsTr("Stops charging at this level; it resumes 5 % lower. 100 % charges fully.")
    }
    function apply(r) {
        chargeDone = true
        if (r.error) { errorText = r.error; refreshStatus(); return }
        errorText = ""
        available = r.available === true
        if (available && r.limit !== undefined) limit = r.limit
        refreshStatus()
    }
    function applyBattery(r) {
        batteryDone = true
        if (r.error) { errorText = r.error; refreshStatus(); return }
        errorText = ""
        batteryAvailable = r.available === true
        percent = batteryAvailable && r.percent !== undefined ? r.percent : -1
        batteryStatus = batteryAvailable && r.status !== undefined ? String(r.status) : ""
        voltageV = batteryAvailable ? r.voltage_v : undefined
        tempC = batteryAvailable ? r.temp_c : undefined
        currentMa = batteryAvailable ? r.current_ma : undefined
        powerW = batteryAvailable ? r.power_w : undefined
        designMah = batteryAvailable ? r.design_mah : undefined
        refreshStatus()
    }
    Connections { target: actions; function onFinished(tool, r, id) { if (tool === "charge" && id === page.reqId) page.apply(r); else if (tool === "battery" && id === page.batteryReqId) page.applyBattery(r) } }
    Component.onCompleted: { batteryReqId = actions.run("battery", ["get"]); reqId = actions.run("charge", ["get"]) }
    SettingsLabel {
        visible: page.batteryAvailable
        text: page.batteryText()
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true; wrapMode: Text.Wrap
    }
    SettingsLabel {
        visible: page.batteryAvailable && page.designMah !== undefined
        text: qsTr("Design capacity: %1 mAh").arg(Math.round(Number(page.designMah)))
        color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); Layout.fillWidth: true
    }
    SettingsLabel {
        visible: page.available
        text: page.limit > 0 ? qsTr("Charge limit: %1 %").arg(page.limit) : qsTr("Charge limit")
        font.weight: Font.DemiBold; color: backend.foreground; Layout.fillWidth: true
    }
    Flow {
        visible: page.available
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: page.levels
            delegate: SettingsButton {
                required property int modelData
                text: modelData + "%"; highlighted: page.limit === modelData; enabled: !page.busy
                onClicked: { page.busy = true; page.reqId = actions.run("charge", ["set", "limit", String(modelData)]) }
            }
        }
    }
    SettingsLabel { text: page.status; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
    Item { Layout.fillHeight: true }
}
