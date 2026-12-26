import QtQuick

// Keep Orbital's QML running on desktop development hosts without Linux sysfs.
QtObject {
    readonly property var data: board.values["@device"] || ({})
    readonly property var info: data.info || ({})
    readonly property real cpuTotal: (info.cpu || 0)/100
    readonly property var cpuCores: info.cores || []
    readonly property var cpuHistory: data.cpu || []
    readonly property var memHistory: data.memory || []
    readonly property var netRxHistory: data.rx || []
    readonly property var netTxHistory: data.tx || []
    readonly property real memPercent: (info.memory || 0)/100
    readonly property string memDetail: info.memoryNote || "—"
    readonly property var memDetails: info.memoryDetails || ({})
    readonly property real diskPercent: (info.disk || 0)/100
    readonly property string diskRootUsage: info.diskNote || "—"
    readonly property var diskPartitions: [{mount:"/", device:"Mac", type:"",size:diskRootUsage,used:"",percent:diskPercent}]
    readonly property int batPercent: info.battery || 0
    readonly property string batState: info.batteryNote || "—"
    readonly property var batDetails: ({"Status":batState})
    readonly property var netInterfaces: []
    readonly property string netRxSpeed: (info.rx || 0).toFixed(1)+" KB/s"
    readonly property string netTxSpeed: (info.tx || 0).toFixed(1)+" KB/s"
    readonly property var pluginManager: null
    readonly property var ledBackend: null
    readonly property var systemDetailsBackend: null
    readonly property bool wifiEnabled: false
    readonly property int brightness: 0
    readonly property string screenOffMethod: "backlight"
    readonly property int screenOffTimeoutSec: 0
    readonly property string osVersion: "macOS"
    readonly property string kernelVersion: "Darwin"
    readonly property string loadAverage: (info.load || 0).toFixed(2)
}
