import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl
import QtQuick.Layouts
import MyDesktop.Backend 1.0

ApplicationWindow {
    id: shell
    property bool dimmed: false
    property bool blacked: false
    readonly property bool panelOn: !linuxMonitor || linuxMonitor.isScreenOn
    property int phase: 0
    readonly property var offsets: [[0,0],[1,0],[1,1],[0,1],[-1,1],[-1,0],[-1,-1],[0,-1],[1,-1]]
    Timer {
        interval: board.display.shift_interval * 1000
        running: board.display.oled_shift && shell.visible && shell.panelOn && !shell.blacked
        repeat: true
        onTriggered: if (!shell.editing && !shell.drawerVisible) shell.phase = (shell.phase+1)%shell.offsets.length
    }
    Rectangle {
        parent: Overlay.overlay
        anchors.fill: parent
        z: 100000
        readonly property bool blank: shell.blacked || (oledBlackout && !shell.panelOn)
        visible: shell.dimmed || blank
        color: "black"
        opacity: blank ? 1 : board.display.dim_percent / 100
    }
    width: 448
    height: Math.min(850, Screen.desktopAvailableHeight-70)
    visible: true
    title: "Pulsar"
    visibility: kiosk || board.display.fullscreen ? Window.FullScreen : Window.Windowed
    // The terminal uses the phone's natural portrait orientation. Never rewrite the board.
    readonly property bool inTerminal: !!stackView.currentItem?.terminalBackend
    readonly property int viewAngle: inTerminal && board.display.terminal_portrait && height > width
                                     ? (board.display.angle === 180 ? 180 : 0) : board.display.angle
    readonly property bool quarter: viewAngle % 180 !== 0
    readonly property real zoom: Math.min(board.display.scale, (quarter?height:width)/320, (quarter?width:height)/265)
    readonly property real cameraEdge: board.display.cutout_inset > 0 ?
        board.display.cutout_inset + (board.display.oled_shift ? board.display.shift_pixels : 0) : 0
    readonly property real outerEdge: stackView.currentItem === dashboard ? 0 : cameraEdge
    readonly property int depth: stackView.currentItem?.depth ?? stackView.depth
    readonly property bool drawerVisible: drawer.opened
    readonly property bool editing: stackView.currentItem?.editing ?? false
    readonly property int page: stackView.currentItem?.page ?? 1
    readonly property real ambientPhase: dashboard.ambientPhase
    readonly property int studioBattery: dashboard.hasBattery ? dashboard.batteryPercent : -1
    readonly property bool studioPowered: dashboard.powered
    readonly property bool studioPaused: dashboard.paused
    readonly property int visiblePage: dashboard.visiblePage
    function configureBoards() {
        stackView.pop(null, StackView.Immediate)
        dashboard.settings()
    }
    Shortcut { sequence: "Ctrl+,"; enabled: shell.depth === 1; onActivated: stackView.push(settingsPage) }
    Shortcut { sequence: "Ctrl+T"; enabled: shell.depth === 1 && board.terminal; onActivated: shell.openTerminal() }
    color:board.display.background
    MacMonitor { id: portable }
    readonly property var backend: linuxMonitor || portable
    function openTerminal() {
        if (board.terminal) stackView.push("qrc:/MyDesktop/Backend/qml/TerminalPage.qml", {terminalBackend:board.shell()})
    }
    Panel {
        id: dashboard
        deviceZoom: shell.zoom
        batteryPercent: backend.batPercent
        batteryState: backend.batState
        externalPower: backend.batDetails["External power"]
        canCycle: shell.visible && shell.panelOn && !shell.blacked && !shell.dimmed && !drawer.visible && !batPopup.visible && !powerDialog.visible && stackView.currentItem === dashboard && !stackView.busy
        onTerminalRequested: shell.openTerminal()
        onMenuRequested: drawer.open()
        onSettingsRequested: stackView.push(settingsPage)
        onStatsRequested: field => {
            const dialogs = {cpu:cpuDetailsPopup, memory:memDetailsPopup, disk:diskPopup,
                             battery:batPopup, rx:netPopup, tx:netPopup}
            dialogs[field]?.open()
        }
    }
    Dialog {
        id: powerDialog
        property string action
        title: action==="reboot"?"Reboot device?":"Shut down device?"
        anchors.centerIn:parent
        modal:true
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: backend.systemCmd(action)
    }

    property bool historyExpanded: true
    property string screenshotToastMessage: ""

    // Eagerly load each plugin's service.qml (if declared) so its exports
    // are available before any other plugin's Page.qml is opened. Loaders
    // are hidden — services are non-visual.
    Item {
        id: pluginServicesHost
        visible: false
        Repeater {
            model: backend.pluginManager ? backend.pluginManager.plugins : []
            Loader {
                visible: false
                Component.onCompleted: {
                    var url = modelData.serviceUrl
                    if (!url || url.toString() === "") return
                    setSource(url, {
                        "api": backend.apiFor(modelData.id),
                        "pluginId": modelData.id,
                        "pluginName": modelData.name,
                        "pluginDir": modelData.pluginDir
                    })
                }
            }
        }
    }

    // --- 1. CPU 配色 (经典性能监控色: 绿 -> 黄 -> 红) ---
    function cpuColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.4) return "#4CAF50"; // Green
        if (value < 0.7) return "#FFC107"; // Amber
        return "#FF5252"; // Red
    }

    // --- 2. 内存 配色 (科技冷色调: 蓝 -> 紫 -> 粉红) ---
    function memColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.5) return "#2196F3"; // Blue
        if (value < 0.8) return "#9C27B0"; // Purple
        return "#E91E63"; // Pink/Red
    }

    // --- 3. 硬盘 配色 (数据存储色: 青 -> 橙 -> 红) ---
    function diskColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.6) return "#00E5FF"; // Cyan
        if (value < 0.85) return "#FF9800"; // Orange
        return "#FF5252"; // Red
    }

    // --- 4. 电池 配色 (充电状态优先) ---
    function batteryColor(percent, state) {
        if (state === "Charging") return "#00E676"; // Bright Green
        var p = Math.max(0, Math.min(100, percent));
        if (p >= 80) return "#4CAF50"; 
        if (p >= 30) return "#FFC107"; 
        if (p >= 15) return "#FF9800"; 
        return "#FF5252"; 
    }

    // kB -> self-adaptive unit (for Memory Details popup)
    function fmtMem(kb) {
        var v = Number(kb) || 0
        if (v >= 1048576) return (v / 1048576).toFixed(1) + " GB"
        if (v >= 1024) return (v / 1024).toFixed(0) + " MB"
        return v.toFixed(0) + " KB"
    }

    function memFrac(kb) {
        var total = Number(backend.memDetails.total) || 0
        if (total <= 0) return 0
        return Math.max(0, Math.min(1, (Number(kb) || 0) / total))
    }

    function swapFrac() {
        var total = Number(backend.memDetails.swapTotal) || 0
        if (total <= 0) return 0
        var used = total - (Number(backend.memDetails.swapFree) || 0)
        return Math.max(0, Math.min(1, used / total))
    }

    function segFrac(kb) {
        var used = Number(backend.memDetails.used) || 0
        var bc = Number(backend.memDetails.buffCache) || 0
        var free = Number(backend.memDetails.free) || 0
        var sum = used + bc + free
        if (sum <= 0) return 0
        return Math.max(0, Math.min(1, (Number(kb) || 0) / sum))
    }

    function showScreenshotToast(message) {
        screenshotToastMessage = message
        screenshotToastTimer.restart()
    }

    function captureScreenshot() {
        var path = backend.nextScreenshotPath()
        if (!path) {
            showScreenshotToast("Screenshot path unavailable")
            return
        }

        screenshotToastTimer.stop()
        screenshotToastMessage = ""

        Qt.callLater(function() {
            var accepted = shell.contentItem.grabToImage(function(result) {
                if (result && result.saveToFile(path))
                    showScreenshotToast("Screenshot saved")
                else
                    showScreenshotToast("Screenshot save failed")
            })

            if (!accepted)
                showScreenshotToast("Screenshot unavailable")
        })
    }

    Connections {
        target: backend
        ignoreUnknownSignals:true

        function onScreenshotRequested() {
            shell.captureScreenshot()
        }

        function onPluginToastRequested(message) {
            shell.showScreenshotToast(message)
        }

        function onPluginPageRequested(url, props) {
            stackView.push(url, props)
        }

        function onPluginPopRequested() {
            stackView.pop()
        }
    }

    // ================= POPUPS =================

    // A Popup belongs to the physical overlay. Rotate its layout around its center,
    // keeping dimming, clipping and the outside-tap area in window coordinates.
    component RotatedBody: Item {
        id: host
        default property alias childrenOfLayout: layout.data
        property alias spacing: layout.spacing
        data: [
            ColumnLayout {
                id: layout
                anchors.centerIn: host
                width: shell.quarter ? host.height : host.width
                height: shell.quarter ? host.width : host.height
                rotation: shell.viewAngle
            }
        ]
    }
    Popup {
        id: cpuDetailsPopup
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: parent.width * 0.85
        height: parent.height * 0.6
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        
        Overlay.modal: Rectangle { color: "#aa000000" }
        
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 0.9; to: 1.0; duration: 200 }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 1.0; to: 0.9; duration: 200 }
        }

        background: Rectangle {
            color: board.display.surface
            radius: 15
            border.color: "#333333"
            border.width: 1
        }

        contentItem: RotatedBody {
            spacing: 20
            // 顶部留白，替代原来的 Layout.topMargin，布局更稳定
            Item { height: 10; Layout.fillWidth: true } 

            Text {
                text: "CPU Core Details"
                color: board.display.foreground
                font.pixelSize: 20
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            ListView {
                focus: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                // 左右留白，防止滚动条贴边
                Layout.leftMargin: 20
                Layout.rightMargin: 20 
                model: backend.cpuCores
                spacing: 15
                clip: true
                
                delegate: ColumnLayout {
                    width: ListView.view.width // 强制宽度与列表一致
                    spacing: 5
                    
                    RowLayout {
                        Layout.fillWidth: true
                        Text { 
                            text: "Core " + index
                            color: "#aaaaaa"
                            font.pixelSize: 14 
                        }
                        Item { Layout.fillWidth: true } // 弹簧占位
                        Text { 
                            text: (modelData * 100).toFixed(1) + "%"
                            color: board.display.foreground
                            font.family: "Monospace"
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 12
                        color: "#333333"
                        radius: 6
                        Rectangle {
                            width: parent.width * modelData
                            height: parent.height
                            color: cpuColor(modelData)
                            radius: 6
                            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutExpo } }
                        }
                    }
                }
            }
            // 底部留白
            Item { height: 10; Layout.fillWidth: true }
        }
    }

    // 2. 硬盘详情模态框 (Fixed Overflow)
    Popup {
        id: diskPopup
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: parent.width * 0.9 // 硬盘路径通常较长，给宽一点
        height: parent.height * 0.6
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        
        Overlay.modal: Rectangle { color: "#aa000000" }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 0.9; to: 1.0; duration: 200 }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 1.0; to: 0.9; duration: 200 }
        }

        background: Rectangle {
            color: board.display.surface
            radius: 15
            border.color: "#333333"
            border.width: 1
        }

        contentItem: RotatedBody {
            spacing: 20
            Item { height: 10; Layout.fillWidth: true }

            Text { 
                text: "Storage Partitions"
                color: board.display.foreground
                font.pixelSize: 20 
                font.bold: true 
                Layout.alignment: Qt.AlignHCenter 
            }
            
            ListView {
                focus: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 15
                Layout.rightMargin: 15
                id: partitionsView
                model: backend.diskPartitions
                spacing: 10
                clip: true // 防止溢出绘制到圆角外部
                
                delegate: Rectangle {
                    width: ListView.view.width
                    height: 75
                    color: "#2d2d2d"
                    radius: 8
                    
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 4
                        
                        // 第一行：挂载点 (左) + 容量 (右)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            
                            Text { 
                                text: modelData.mount
                                color: board.display.foreground
                                font.bold: true
                                font.pixelSize: 16
                                // 尽量完整展示挂载点，优先留更多宽度且使用中间省略
                                Layout.fillWidth: true 
                                elide: Text.ElideMiddle
                            }
                            
                            Text { 
                                text: modelData.used + " / " + modelData.size
                                color: "#aaaaaa"
                                font.pixelSize: 12
                                // 强制不换行，保持右侧对齐
                                Layout.preferredWidth: implicitWidth 
                            }
                        }
                        
                        // 第二行：设备名 (左) + 类型 (左)
                        RowLayout {
                            Layout.fillWidth: true
                            Text { 
                                text: modelData.device
                                color: "#666666"
                                font.pixelSize: 10
                                Layout.maximumWidth: Math.max(0, partitionsView.width - 24) * 0.8
                                elide: Text.ElideMiddle // 设备名如果太长，中间省略
                            }
                            Text { 
                                text: "[" + modelData.type + "]"
                                color: "#666666"
                                font.pixelSize: 10
                            }
                        }
                        
                        // 第三行：进度条
                        Rectangle {
                            Layout.fillWidth: true
                            height: 4
                            color: "#444"
                            radius: 2
                            Rectangle { 
                                width: parent.width * modelData.percent
                                height: parent.height
                                color: diskColor(modelData.percent)
                                radius: 2
                            }
                        }
                    }
                }
            }
            Item { height: 10; Layout.fillWidth: true }
        }
    }

    // 2.5 内存详情模态框 (free 口径)
    Popup {
        id: memDetailsPopup
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: parent.width * 0.85
        height: parent.height * (shell.quarter ? .57 : .5)
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: "#aa000000" }

        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 0.9; to: 1.0; duration: 200 }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 1.0; to: 0.9; duration: 200 }
        }

        background: Rectangle {
            color: board.display.surface
            radius: 15
            border.color: "#333333"
            border.width: 1
        }

        contentItem: RotatedBody {
            id: memContent
            spacing: 20
            Item { height: 10; Layout.fillWidth: true }

            Text {
                text: "Memory Details"
                color: board.display.foreground
                font.pixelSize: 20
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 25; Layout.rightMargin: 25
                contentWidth: width
                contentHeight: memBody.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: memBody
                    width: parent.width
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "RAM"; color: board.display.foreground; font.pixelSize: 15; font.bold: true; Layout.fillWidth: true }
                        Text { text: fmtMem(backend.memDetails.used) + " / " + fmtMem(backend.memDetails.total); color: board.display.muted; font.pixelSize: 13 }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 12; color: "#333"; radius: 6
                        clip: true
                        Rectangle {
                            width: parent.width * segFrac(backend.memDetails.used)
                            height: parent.height
                            color: "#FF9800"
                        }
                        Rectangle {
                            x: parent.width * segFrac(backend.memDetails.used)
                            width: parent.width * segFrac(backend.memDetails.buffCache)
                            height: parent.height
                            color: "#2196F3"
                        }
                        Rectangle {
                            x: parent.width * (segFrac(backend.memDetails.used) + segFrac(backend.memDetails.buffCache))
                            width: parent.width * segFrac(backend.memDetails.free)
                            height: parent.height
                            color: board.display.muted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            spacing: 2
                            RowLayout {
                                spacing: 6
                                Layout.alignment: Qt.AlignHCenter
                                Rectangle { width: 10; height: 10; radius: 5; color: "#FF9800"; Layout.alignment: Qt.AlignVCenter }
                                Text { text: "Used"; color: "#888888"; font.pixelSize: 12; Layout.alignment: Qt.AlignVCenter }
                            }
                            Text { text: fmtMem(backend.memDetails.used); color: board.display.foreground; font.pixelSize: 14; font.bold: true; Layout.alignment: Qt.AlignHCenter }
                        }
                        Item { Layout.fillWidth: true }
                        ColumnLayout {
                            spacing: 2
                            RowLayout {
                                spacing: 6
                                Layout.alignment: Qt.AlignHCenter
                                Rectangle { width: 10; height: 10; radius: 5; color: "#2196F3"; Layout.alignment: Qt.AlignVCenter }
                                Text { text: "Buff/Cache"; color: "#888888"; font.pixelSize: 12; Layout.alignment: Qt.AlignVCenter }
                            }
                            Text { text: fmtMem(backend.memDetails.buffCache); color: board.display.foreground; font.pixelSize: 14; font.bold: true; Layout.alignment: Qt.AlignHCenter }
                        }
                        Item { Layout.fillWidth: true }
                        ColumnLayout {
                            spacing: 2
                            RowLayout {
                                spacing: 6
                                Layout.alignment: Qt.AlignHCenter
                                Rectangle { width: 10; height: 10; radius: 5; color: "#888888"; Layout.alignment: Qt.AlignVCenter }
                                Text { text: "Free"; color: "#888888"; font.pixelSize: 12; Layout.alignment: Qt.AlignVCenter }
                            }
                            Text { text: fmtMem(backend.memDetails.free); color: board.display.foreground; font.pixelSize: 14; font.bold: true; Layout.alignment: Qt.AlignHCenter }
                        }
                    }

                    Item { height: 8; Layout.fillWidth: true }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "Shared"; color: "#888888"; font.pixelSize: 14; Layout.fillWidth: true }
                        Text { text: fmtMem(backend.memDetails.shared); color: board.display.foreground; font.pixelSize: 14; font.bold: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "Available"; color: "#888888"; font.pixelSize: 14; Layout.fillWidth: true }
                        Text { text: fmtMem(backend.memDetails.available); color: board.display.foreground; font.pixelSize: 14; font.bold: true }
                    }

                    Item { height: 8; Layout.fillWidth: true }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "SWAP"; color: board.display.foreground; font.pixelSize: 15; font.bold: true; Layout.fillWidth: true }
                        Text { text: fmtMem((Number(backend.memDetails.swapTotal) || 0) - (Number(backend.memDetails.swapFree) || 0)) + " / " + fmtMem(backend.memDetails.swapTotal); color: board.display.muted; font.pixelSize: 13 }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 12; color: "#333"; radius: 6
                        clip: true
                        Rectangle {
                            width: (backend.memDetails.swapTotal > 0) ? parent.width * swapFrac() : 0
                            height: parent.height
                            color: "#E91E63"
                        }
                        Rectangle {
                            x: (backend.memDetails.swapTotal > 0) ? parent.width * swapFrac() : 0
                            width: (backend.memDetails.swapTotal > 0) ? parent.width * (1 - swapFrac()) : 0
                            height: parent.height
                            color: board.display.muted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle { width: 10; height: 10; radius: 5; color: "#E91E63"; Layout.alignment: Qt.AlignVCenter }
                        Text { text: "Swap"; color: "#888888"; font.pixelSize: 14; Layout.fillWidth: true; Layout.leftMargin: 8 }
                        Text { text: fmtMem((Number(backend.memDetails.swapTotal) || 0) - (Number(backend.memDetails.swapFree) || 0)) + " / " + fmtMem(backend.memDetails.swapTotal); color: board.display.foreground; font.pixelSize: 14; font.bold: true }
                    }
                }
            }

            Item { height: 10; Layout.fillWidth: true }
        }
    }

    // 3. 电池详情模态框 (Fixed Overflow & Layout)
    Popup {
        id: batPopup
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: parent.width * 0.85
        height: parent.height * (shell.quarter ? .57 : .5)
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        
        Overlay.modal: Rectangle { color: "#aa000000" }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 0.9; to: 1.0; duration: 200 }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 200 }
            NumberAnimation { property: "scale"; from: 1.0; to: 0.9; duration: 200 }
        }

        background: Rectangle {
            color: board.display.surface
            radius: 15
            border.color: "#333333"
            border.width: 1
        }

        contentItem: RotatedBody {
            spacing: 20
            Item { height: 10; Layout.fillWidth: true }

            Text { 
                text: "Battery Status"
                color: board.display.foreground
                font.pixelSize: 20 
                font.bold: true 
                Layout.alignment: Qt.AlignHCenter 
            }
            
            // 使用 ListView 替代 GridLayout，处理长内容更灵活
            ListView {
                focus: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 25
                Layout.rightMargin: 25
                clip: true
                
                // 将 Map 的 Key 转换为数组模型
                model: Object.keys(backend.batDetails)
                spacing: 12
                
                delegate: RowLayout {
                    width: ListView.view.width
                    spacing: 10
                    
                    // Key (左侧，灰色)
                    Text { 
                        text: modelData
                        color: "#888888"
                        font.pixelSize: 14
                        // 限制 Key 的最大宽度，防止挤压 Value
                        Layout.preferredWidth: parent.width * 0.4 
                        elide: Text.ElideRight 
                    }
                    
                    // Value (右侧，白色，高亮)
                    Text { 
                        text: backend.batDetails[modelData]
                        color: board.display.foreground
                        font.pixelSize: 14
                        font.bold: true
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        
                        elide: Text.ElideMiddle 
                    }
                }
            }
            Item { height: 10; Layout.fillWidth: true }
        }
    }

    Popup {
        id: netPopup
        parent: Overlay.overlay
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: parent.width * 0.9
        height: parent.height * 0.7 // 网络信息可能比较长，给高一点
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        
        Overlay.modal: Rectangle { color: "#aa000000" }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 200 } }

        background: Rectangle {
            color: board.display.surface
            radius: 15
            border.color: "#333333"
            border.width: 1
        }

        contentItem: RotatedBody {
            spacing: 15
            Item { height: 10; Layout.fillWidth: true }

            Text { 
                text: "Network Interfaces"
                color: board.display.foreground
                font.pixelSize: 20
                font.bold: true
                Layout.alignment: Qt.AlignHCenter 
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 20; Layout.rightMargin: 20
                clip: true
                spacing: 15
                model: backend.netInterfaces

                delegate: Rectangle {
                    width: ListView.view.width
                    // 自适应高度：根据 IP 数量撑开
                    height: contentCol.implicitHeight + 30
                    color: "#252525"
                    radius: 8
                    
                    ColumnLayout {
                        id: contentCol
                        anchors.fill: parent
                        anchors.margins: 15
                        spacing: 8

                        // 1. 接口名 + 状态
                        RowLayout {
                            Layout.fillWidth: true
                            Text { 
                                text: modelData.name // wlan0
                                color: "#00E5FF" // 青色高亮
                                font.bold: true
                                font.pixelSize: 16
                            }
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                width: 40; height: 18; radius: 4
                                color: modelData.state === "UP" ? "#2E7D32" : "#C62828"
                                Text { 
                                    text: modelData.state
                                    anchors.centerIn: parent
                                    color: board.display.foreground
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        // 2. MAC 地址
                        Text {
                            visible: modelData.mac !== ""
                            text: "MAC: " + modelData.mac
                            color: board.display.muted
                            font.family: "Monospace"
                            font.pixelSize: 12
                        }
                        
                        // 分割线
                        Rectangle { Layout.fillWidth: true; height: 1; color: "#333" }

                        // 3. IP 地址列表
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Repeater {
                                model: modelData.ips // 这是一个 StringList
                                delegate: Text {
                                    text: modelData
                                    color: "#ddd"
                                    font.family: "Monospace"
                                    font.pixelSize: 13
                                    // 自动换行，防止 IPv6 太长
                                    wrapMode: Text.WrapAnywhere 
                                    Layout.fillWidth: true
                                }
                            }
                            // 如果没有 IP
                            Text {
                                visible: modelData.ips.length === 0
                                text: "No IP Address"
                                color: "#555"
                                font.italic: true
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
            Item { height: 10; Layout.fillWidth: true }
        }
    }

    // ================= 页面导航 (StackView) =================
    StackView {
        id: stackView
        anchors.horizontalCenterOffset: board.display.oled_shift ? shell.offsets[shell.phase][0] * board.display.shift_pixels : 0
        anchors.verticalCenterOffset: shell.outerEdge / 2 + (board.display.oled_shift ? shell.offsets[shell.phase][1] * board.display.shift_pixels : 0)
        anchors.centerIn: parent
        width: (shell.quarter?shell.height-shell.outerEdge:shell.width)/shell.zoom
        height: (shell.quarter?shell.width:shell.height-shell.outerEdge)/shell.zoom
        scale: shell.zoom
        rotation: shell.viewAngle
        initialItem: dashboard
        focus: true
        z: 0
        
        // 自定义页面切换动画 (推入/推出)
        pushEnter: Transition {
            PropertyAnimation { property: "x"; from: shell.width; to: 0; duration: 250; easing.type: Easing.OutCubic }
        }
        pushExit: Transition {
            PropertyAnimation { property: "x"; from: 0; to: -shell.width * 0.3; duration: 250; easing.type: Easing.OutCubic }
        }
        popEnter: Transition {
            PropertyAnimation { property: "x"; from: -shell.width * 0.3; to: 0; duration: 250; easing.type: Easing.OutCubic }
        }
        popExit: Transition {
            PropertyAnimation { property: "x"; from: 0; to: shell.width; duration: 250; easing.type: Easing.OutCubic }
        }
    }

    Drawer {
        id: drawer
        // Drawer lives in the physical window overlay, outside the rotated StackView.
        readonly property int angle: board.display.angle
        readonly property bool sideways: angle % 180 !== 0
        readonly property real extent: Math.min(sideways ? 320 : 380, (sideways ? shell.height : shell.width) * .72)
        width: sideways ? shell.width : extent
        height: sideways ? extent : shell.height
        z: position > 0 ? 999 : 1
        edge: [Qt.LeftEdge, Qt.TopEdge, Qt.RightEdge, Qt.BottomEdge][angle / 90]
        interactive: shell.depth === 1 && !dashboard.editing
        dragMargin: Math.min(32,shell.width * 0.08)

        background: Rectangle { color: board.display.background }
        contentItem: Item {
            id: drawerSurface
            clip: true
            // The drawer itself still owns the swipe-to-close gesture.
            // Only stretch the inside of the fully opened drawer.
            // Observe the full surface above the ListView, without taking
            // the exclusive grab from its rows or the native drawer.
            Item {
                anchors.fill: parent
                z: 1
                PointHandler {
                    id: finger
                    readonly property point delta: Qt.point(point.scenePosition.x - point.scenePressPosition.x,
                                                             point.scenePosition.y - point.scenePressPosition.y)
                    readonly property real along: [delta.x, delta.y, -delta.x, -delta.y][drawer.angle / 90]
                    property bool fromOpen: false
                    onActiveChanged: fromOpen = active && drawer.opened
                }
            }
            property real stretch: finger.fromOpen && !menuList.dragging && drawer.position >= .999
                                   ? dashboard.resistance(-Math.max(0, finger.along - 10), drawer.extent * .65) : 0
            Behavior on stretch {
                enabled: !finger.active
                NumberAnimation { duration: 235; easing.type: Easing.OutBack; easing.overshoot: .85 }
            }
            ColumnLayout {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: [1,0,-1,0][drawer.angle / 90] * drawerSurface.stretch
                anchors.verticalCenterOffset: [0,1,0,-1][drawer.angle / 90] * drawerSurface.stretch + (drawer.angle === 90 ? shell.cameraEdge/2 : 0)
                width: drawer.extent - (drawer.angle === 90 ? shell.cameraEdge : 0)
                height: drawer.sideways ? parent.width : parent.height
                rotation: drawer.angle
                spacing: 0
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: drawer.sideways ? 70 : parent.height * .45

                    // 渐变背景，提升质感
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#252525" }
                        GradientStop { position: 1.0; color: "#1a1a1a" }
                    }

                    Row {
                        visible: drawer.sideways
                        anchors.verticalCenter: parent.verticalCenter
                        x: 28
                        spacing: 14
                        IconImage {
                            source: "qrc:/MyDesktop/Backend/assets/logo.svg"
                            sourceSize: Qt.size(30,30)
                            color: board.display.foreground
                        }
                        Text {
                            text: appName
                            color: board.display.foreground
                            font.pixelSize: 20
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    ColumnLayout {
                        visible: !drawer.sideways
                        anchors.centerIn: parent
                        spacing: 20

                        // 大 Logo
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 96; height: 96
                            color: "transparent"

                            // 外部光晕效果 (可选)
                            Rectangle {
                                anchors.centerIn: parent
                                width: 80; height: 80
                                radius: 40
                                color: "#ffffff"
                                opacity: 0.05
                            }

                            IconImage {
                                anchors.centerIn: parent
                                source: "qrc:/MyDesktop/Backend/assets/logo.svg"
                                sourceSize: Qt.size(80, 80) // 放大图标
                                color: board.display.foreground
                            }
                        }

                        // 文字信息
                        ColumnLayout {
                            spacing: 5
                            Text {
                                text: appName
                                color: board.display.foreground
                                font.bold: true
                                font.pixelSize: 22
                                font.letterSpacing: 2
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                }

                // 分割线
                Rectangle { Layout.fillWidth: true; height: 1; color: "#333" }

                // ==========================================
                // 2. 底部功能按键区域 (剩余空间)
                // ==========================================
                ListView {
                    id: menuList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    objectName: "drawerList"
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.DragOverBounds
                    boundsMovement: Flickable.StopAtBounds
                    // Stop the invisible overshoot flick once the manual spring takes over.
                    onFlickStarted: if (atYBeginning && verticalVelocity < 0 ||
                                        atYEnd && verticalVelocity > 0) {
                        cancelFlick()
                        returnToBounds()
                    }
                    property real pull: dragging ? dashboard.resistance(verticalOvershoot, height) : 0
                    Behavior on pull {
                        enabled: !menuList.dragging
                        NumberAnimation { duration: 235; easing.type: Easing.OutBack; easing.overshoot: .85 }
                    }

                    // 顶部留白
                    header: Item { height: drawer.sideways ? 4 : 20 }

                    model: ListModel {
                        // Settings
                        ListElement {
                            name: "Settings";
                            icon: "settings.svg";
                            action: "settings";
                            itemColor: "white"
                        }
                        ListElement {
                            name: "Terminal";
                            icon: "terminal.svg";
                            action: "terminal";
                            itemColor: "#81A1C1"
                        }
                        ListElement {
                            name: "Edit widgets"
                            icon: "list.svg"
                            action: "boards"
                            itemColor: "white"
                        }
                        // Reset Desktop (Exit 42)
                        ListElement {
                            name: "Reset Desktop";
                            icon: "refresh.svg";
                            action: "reset";
                            itemColor: "#12E7FF"
                        }
                        // Reboot
                        ListElement {
                            name: "Reboot";
                            icon: "restart.svg";
                            action: "reboot";
                            itemColor: "#FF9800"
                        }
                        // Power Off
                        ListElement {
                            name: "Shut Down";
                            icon: "power.svg";
                            action: "shutdown";
                            itemColor: "#FF5252"
                        }
                    }

                    delegate: Rectangle {
                        width: parent.width
                        visible: model.action==="terminal"?board.terminal:
                                 ["reboot","shutdown"].includes(model.action)?standaloneDevice && !!linuxMonitor:true
                        height: visible ? Math.min(65,Math.max(46,(menuList.height-(drawer.sideways ? 4 : 20))/6)) : 0
                        transform: Translate { y: menuList.pull }
                        color: tapMenu.pressed ? "#2a2a2a" : "transparent"
                        Rectangle {
                            width: 4; height: parent.height
                            color: model.itemColor
                            visible: tapMenu.pressed
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 30
                            anchors.rightMargin: 30
                            spacing: 20
                            IconImage {
                                source: "qrc:/MyDesktop/Backend/assets/" + model.icon
                                sourceSize: Qt.size(24, 24)
                                color: model.itemColor
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: model.name
                                color: model.itemColor
                                font.pixelSize: 16
                                font.bold: true
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                        TapHandler {
                            id: tapMenu
                            gesturePolicy: TapHandler.DragThreshold
                            onTapped: {
                            // 稍微延迟关闭，让用户看到点击动画
                            drawer.close()

                            if (model.action === "settings") {
                                stackView.push(settingsPage)
                            }
                            else if (model.action === "terminal") shell.openTerminal()
                            else if (model.action === "boards") dashboard.editing=true
                            else if (model.action === "reset") {
                                if(standaloneDevice) Qt.exit(42)
                                else { board.reload(); dashboard.navigate(1) }
                            } else {
                                powerDialog.action=model.action
                                powerDialog.open()
                            }
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: screenshotToast
        z: 2000
        width: Math.min(shell.width - 40, screenshotToastText.implicitWidth + 36)
        height: screenshotToastText.implicitHeight + 18
        radius: 10
        color: "#202020"
        border.color: "#3a3a3a"
        border.width: 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        opacity: screenshotToastMessage !== "" ? 0.96 : 0
        visible: opacity > 0

        Text {
            id: screenshotToastText
            anchors.centerIn: parent
            width: screenshotToast.width - 28
            text: screenshotToastMessage
            color: board.display.foreground
            font.pixelSize: 12
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    Timer {
        id: screenshotToastTimer
        interval: 1800
        onTriggered: screenshotToastMessage = ""
    }

    Component {
        id: settingsPage
        
        // 引用外部文件
        SettingsPage {
            // 1. 传入后端实例 (Window里定义的 backend id)
            sysMon: shell.backend
            onBoardsRequested: shell.configureBoards()
            
            // 2. 响应返回信号
            onRequestBack: {
                stackView.pop()
            }
        }
    }
}
