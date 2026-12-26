import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Controls.impl

ApplicationWindow {
    id: app
    width: 448
    height: Math.min(850, Screen.desktopAvailableHeight - 70)
    minimumWidth: 320
    minimumHeight: 300
    visible: true
    visibility: kiosk || cfg.fullscreen ? Window.FullScreen : Window.Windowed
    title: "Pulsar"
    color: "#121212"
    readonly property var cfg: board.display
    readonly property color mint: "#ddd"
    readonly property color muted: "#999"
    readonly property bool quarter: cfg.angle % 180 !== 0
    readonly property real zoom: Math.min(cfg.scale, (quarter ? height : width) / 320, (quarter ? width : height) / 265)
    readonly property int depth: stackView.depth
    property bool editing: false
    property int page: 1
    property string dragId: ""
    property var chosen: ({})
    readonly property string paper: Math.round(scene.width) + "/" + Math.round(scene.height)
    function settings() {
        stackView.push(preferences);
    }
    function change(args) {
        board.edit("display", args);
    }
    function showPicker(n) {
        editing = false;
        stackView.push(picker, {
            dest: n
        });
    }
    function navigate(n) {
        page = Math.max(1, Math.min(n, cfg.pages));
        pages.positionViewAtIndex(page - 1, ListView.Beginning);
    }
    function launchTerminal() {
        if (board.terminal)
            stackView.push("qrc:/MyDesktop/Backend/qml/TerminalPage.qml", {
                terminalBackend: board.shell()
            });
    }
    Shortcut {
        sequence: "Ctrl+,"
        onActivated: app.settings()
    }
    Shortcut {
        sequence: "Ctrl+T"
        enabled: stackView.depth === 1
        onActivated: app.launchTerminal()
    }
    Shortcut {
        sequence: "Escape"
        enabled: stackView.depth === 1
        onActivated: app.editing = false
    }
    component LabelText: Text {
        color: "#fff"
        font.pixelSize: 15
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Chip: Button {
        id: btn
        property bool active: false
        implicitWidth: Math.max(42, label.implicitWidth + 26)
        implicitHeight: 42
        background: Rectangle {
            radius: 9
            color: btn.down ? "#383838" : btn.active ? app.mint : "#222"
            border.width: 1
            border.color: btn.active ? app.mint : "#333"
        }
        contentItem: LabelText {
            id: label
            text: btn.text
            color: btn.active ? "#121212" : "#eee"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
    }
    component Head: RowLayout {
        property string caption
        Layout.fillWidth: true
        spacing: 14
        Chip {
            text: "‹"
            onClicked: stackView.pop()
        }
        LabelText {
            text: parent.caption
            font.pixelSize: 22
            font.bold: true
            Layout.fillWidth: true
        }
    }
    component Sub: LabelText {
        font.pixelSize: 12
        color: app.muted
        font.letterSpacing: 1
        Layout.fillWidth: true
    }
    Item {
        id: scene
        anchors.centerIn: parent
        width: (app.quarter ? app.height : app.width) / app.zoom
        height: (app.quarter ? app.width : app.height) / app.zoom
        rotation: app.cfg.angle
        scale: app.zoom
        Image {
            anchors.fill: parent
            visible: app.cfg.wallpaper !== "" || app.cfg.theme !== "solid"
            source: !visible ? "" : "image://surface/paper/" + app.paper + "/0/0/0/0/" + app.cfg.key + "/0"
        }
        StackView {
            id: stackView
            anchors.fill: parent
            clip: true
            initialItem: home
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            width: parent.width - 28
            color: "#993c45"
            radius: 12
            visible: board.message.length > 0
            height: notice.implicitHeight + 18
            LabelText {
                id: notice
                anchors.centerIn: parent
                width: parent.width - 24
                text: board.message
                wrapMode: Text.Wrap
            }
            TapHandler {
                onTapped: board.reload()
            }
        }
    }
    Item {
        id: home
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            anchors.topMargin: 16
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                spacing: 0
                LabelText {
                    text: app.editing ? "Edit widgets" : app.page === 1 ? "Dashboard" : "Dashboard " + app.page
                    Layout.leftMargin: 5
                    font.pixelSize: 24
                    font.bold: true
                    Layout.fillWidth: true
                }
                Repeater {
                    model: app.editing ? [] : board.terminal ? ["terminal", "settings"] : ["settings"]
                    Item {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 40
                        IconImage {
                            anchors.centerIn: parent
                            source: "../assets/" + modelData + ".svg"
                            sourceSize: Qt.size(22, 22)
                            color: "#ccc"
                        }
                        TapHandler {
                            onTapped: modelData === "terminal" ? app.launchTerminal() : app.settings()
                        }
                    }
                }
                Chip {
                    visible: app.editing
                    text: "+"
                    onClicked: app.showPicker(app.page)
                }
                Chip {
                    visible: app.editing
                    text: "Done"
                    onClicked: app.editing = false
                }
            }
            ListView {
                id: pages
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                boundsBehavior: Flickable.StopAtBounds
                model: app.cfg.pages
                snapMode: ListView.SnapOneItem
                clip: true
                interactive: app.dragId === ""
                onMovementEnded: app.page = Math.round(contentX / width) + 1
                onWidthChanged: Qt.callLater(() => app.navigate(app.page))
                onCountChanged: Qt.callLater(() => app.navigate(app.page))
                delegate: Flickable {
                    id: sheet
                    required property int index
                    width: pages.width
                    height: pages.height
                    contentHeight: flow.height + 8
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: app.dragId === "" && contentHeight > height
                    flickableDirection: Flickable.VerticalFlick
                    clip: true
                    readonly property int columns: width >= 660 ? 4 : 2
                    readonly property var content: board.cards.filter(b => b.page === index + 1)
                    Flow {
                        id: flow
                        width: parent.width
                        spacing: 15
                        Repeater {
                            model: sheet.content
                            delegate: Item {
                                id: cell
                                required property var modelData
                                readonly property var b: modelData
                                readonly property var v: board.values[b.id] || ({})
                                readonly property string style: b.style || app.cfg.theme
                                readonly property bool lens: style === "liquid" || style === "frost"
                                readonly property bool moving: app.dragId === b.id
                                readonly property color ink: b.color
                                readonly property color base: b.css["background-color"] || "#1e1e1e"
                                width: Math.floor((flow.width + 15) / sheet.columns * b.span - 15)
                                height: b.type === "network" ? 80 : b.type === "history" ? 500 : b.type === "icon" ? 104 : 160
                                z: moving ? 20 : 0
                                Item {
                                    id: tile
                                    width: parent.width
                                    height: parent.height
                                    opacity: cell.moving ? .85 : 1
                                    scale: cell.moving ? .95 : 1
                                    Image {
                                        anchors.fill: parent
                                        visible: cell.lens
                                        source: visible ? "image://surface/" + cell.style + "/" + app.paper + "/" + Math.round(cell.x + 12) + "/" + Math.round(cell.y + 70) + "/" + Math.round(width) + "/" + Math.round(height) + "/" + app.cfg.key + "/" + face.radius : ""
                                    }
                                    Rectangle {
                                        id: face
                                        anchors.fill: parent
                                        radius: cell.b.css["border-radius"] ?? 12
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop {
                                                position: 0
                                                color: cell.lens ? "#650e1526" : cell.style === "solid" ? cell.base : Qt.tint(cell.base, Qt.rgba(cell.ink.r, cell.ink.g, cell.ink.b, .14))
                                            }
                                            GradientStop {
                                                position: 1
                                                color: cell.lens ? "#85152035" : cell.base
                                            }
                                        }
                                        border.color: app.editing ? cell.ink : cell.b.css["border-color"] || (cell.style === "liquid" ? "#99deefff" : "#29d9e7fa")
                                        border.width: app.editing ? 2 : cell.lens || !!cell.b.css["border-color"] ? 1 : 0
                                    }
                                    Widget {
                                        anchors.fill: parent
                                        b: cell.b
                                        v: cell.v
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    preventStealing: app.editing
                                    property point start
                                    property bool dragged: false
                                    onPressed: e => {
                                        start = Qt.point(e.x, e.y);
                                        dragged = false;
                                    }
                                    onPressAndHold: {
                                        app.editing = true;
                                        app.dragId = cell.b.id;
                                        dragged = true;
                                    }
                                    onPositionChanged: e => {
                                        if (!pressed || !app.editing)
                                            return;
                                        if (Math.hypot(e.x - start.x, e.y - start.y) > 6) {
                                            dragged = true;
                                            app.dragId = cell.b.id;
                                            tile.x = e.x - start.x;
                                            tile.y = e.y - start.y;
                                        }
                                    }
                                    onCanceled: {
                                        tile.x = 0;
                                        tile.y = 0;
                                        app.dragId = "";
                                    }
                                    onReleased: e => {
                                        tile.x = 0;
                                        tile.y = 0;
                                        app.dragId = "";
                                        if (!dragged)
                                            return;
                                        const p = mapToItem(flow, e.x, e.y);
                                        for (let child of flow.children) {
                                            if (child.b && child.b.id !== cell.b.id && child.contains(child.mapFromItem(flow, p.x, p.y))) {
                                                const args = {
                                                    id: cell.b.id,
                                                    target: child.b.id
                                                };
                                                Qt.callLater(() => board.edit("move", args));
                                                break;
                                            }
                                        }
                                    }
                                    onClicked: if (!dragged) {
                                        app.chosen = cell.b;
                                        if (app.editing)
                                            stackView.push(cardEdit);
                                        else if (cell.b.type !== "icon")
                                            stackView.push(detail);
                                        else if (cell.b.path === "terminal")
                                            app.launchTerminal();
                                        else
                                            app.settings();
                                    }
                                }
                            }
                        }
                    }
                    LabelText {
                        visible: sheet.content.length === 0
                        anchors.centerIn: parent
                        text: "轻点 + 添加小组件"
                    }
                }
            }
            Row {
                visible: app.cfg.pages > 1
                Layout.alignment: Qt.AlignHCenter
                spacing: 10
                Repeater {
                    model: app.cfg.pages
                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: app.page === index + 1 ? "white" : "#555"
                        TapHandler {
                            onTapped: app.navigate(index + 1)
                        }
                    }
                }
            }
            Chip {
                visible: app.editing
                text: "New page"
                enabled: app.cfg.pages < 12
                Layout.alignment: Qt.AlignHCenter
                onClicked: app.showPicker(app.cfg.pages + 1)
            }
        }
    }
    component ScreenPage: Page {
        default property alias contents: body.data
        background: Rectangle {
            color: "#121212"
        }
        Flickable {
            anchors.fill: parent
            anchors.margins: 18
            clip: true
            contentHeight: body.implicitHeight + 12
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: body
                width: parent.width
                spacing: 14
            }
        }
    }
    Component {
        id: detail
        ScreenPage {
            id: info
            property var row: board.values[app.chosen.id] || ({})
            property int secs: 300
            property var series: {
                const last = row.time;
                return board.history(app.chosen.id, secs);
            }
            Head {
                caption: app.chosen.title
            }
            LabelText {
                text: (info.row.text ?? "—") + " " + app.chosen.unit
                font.pixelSize: 39
                font.bold: true
                Layout.fillWidth: true
            }
            Sub {
                text: info.row.error || "更新于 " + Qt.formatTime(new Date((info.row.time || 0) * 1000), "HH:mm:ss")
            }
            RowLayout {
                Repeater {
                    model: [300, 3600, 86400]
                    Chip {
                        text: ["5 分钟", "1 小时", "24 小时"][index]
                        active: info.secs === modelData
                        onClicked: info.secs = modelData
                    }
                }
            }
            Trend {
                Layout.fillWidth: true
                Layout.preferredHeight: 185
                points: info.series
                ink: app.chosen.color
                large: true
            }
            LabelText {
                text: info.series.length ? "最低  " + Math.min(...info.series).toFixed(1) + "     最高  " + Math.max(...info.series).toFixed(1) : "暂无数值样本"
            }
            Sub {
                text: "来源     " + app.chosen.source + "  /  " + app.chosen.path
            }
            Sub {
                text: "采样间隔     " + app.chosen.interval + " 秒"
            }
            Chip {
                text: "编辑小组件"
                onClicked: stackView.replace(cardEdit)
            }
        }
    }
    Component {
        id: cardEdit
        ScreenPage {
            function apply(op, args) {
                args.id = app.chosen.id;
                board.edit(op, args);
                if (!board.message)
                    stackView.pop();
            }
            Head {
                caption: app.chosen.title
            }
            Chip {
                visible: !["network", "history"].includes(app.chosen.type)
                text: app.chosen.span === 1 ? "切换为宽卡片" : "切换为标准卡片"
                onClicked: apply("resize", {})
            }
            Sub {
                text: "移动到页面"
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: Math.min(12, app.cfg.pages + 1)
                    Chip {
                        text: index >= app.cfg.pages ? "+" : String(index + 1)
                        active: index + 1 === app.chosen.page
                        onClicked: {
                            const n = index + 1;
                            apply("page", {
                                page: n
                            });
                            Qt.callLater(() => app.navigate(n));
                        }
                    }
                }
            }
            Chip {
                text: "移除小组件"
                enabled: board.cards.length > 1
                onClicked: apply("remove", {})
            }
        }
    }
    Component {
        id: picker
        ScreenPage {
            id: pick
            required property int dest
            Head {
                caption: "添加到第 " + pick.dest + " 页"
            }
            Sub {
                text: "本机小组件"
            }
            Repeater {
                model: [["CPU", "cpu", "%"], ["内存", "memory", "%"], ["磁盘", "disk", "%"], ["下载", "rx", "KiB/s"], ["上传", "tx", "KiB/s"], ["负载", "load", ""], ["电池", "battery", "%"], ["终端快捷方式", "terminal", ""], ["设置快捷方式", "settings", ""]]
                Chip {
                    Layout.fillWidth: true
                    visible: modelData[1] !== "terminal" || board.terminal
                    text: modelData[0] + "   +"
                    onClicked: {
                        let n = pick.dest;
                        board.edit("add", {
                            id: "card_" + Date.now(),
                            type: index >= 7 ? "icon" : modelData[2] === "%" ? "ring" : "metric",
                            span: 1,
                            title: modelData[0],
                            path: modelData[1],
                            source: "device",
                            page: n,
                            unit: modelData[2],
                            color: ["#78e3c1", "#b5aaff", "#82bcff"][index % 3]
                        });
                        if (!board.message) {
                            stackView.pop();
                            Qt.callLater(() => app.navigate(n));
                        }
                    }
                }
            }
            Chip {
                text: "配置 API 和服务"
                onClicked: app.settings()
            }
        }
    }
    Component {
        id: preferences
        ScreenPage {
            Head {
                caption: "设置"
            }
            Chip {
                text: "编辑主屏和小组件"
                Layout.fillWidth: true
                onClicked: {
                    app.editing = true;
                    stackView.pop(null);
                }
            }
            Sub {
                text: "卡片外观"
            }
            Flow {
                Layout.fillWidth: true
                spacing: 7
                Repeater {
                    model: ["solid", "gradient", "frost", "liquid"]
                    Chip {
                        text: ["纯色", "渐变", "毛玻璃", "液态玻璃"][index]
                        active: app.cfg.theme === modelData
                        onClicked: app.change({
                            theme: modelData
                        })
                    }
                }
            }
            RowLayout {
                Chip {
                    text: "选择壁纸"
                    onClicked: wall.open()
                }
                Chip {
                    text: "默认背景"
                    onClicked: app.change({
                        wallpaper: ""
                    })
                }
                FileDialog {
                    id: wall
                    nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
                    onAccepted: app.change({
                        wallpaper: decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
                    })
                }
            }
            Sub {
                text: "顺时针旋转"
            }
            RowLayout {
                Repeater {
                    model: [0, 90, 180, 270]
                    Chip {
                        text: modelData + "°"
                        active: app.cfg.angle === modelData
                        onClicked: app.change({
                            rotation: modelData
                        })
                    }
                }
            }
            RowLayout {
                Chip {
                    text: "−"
                    enabled: app.cfg.scale > .5
                    onClicked: app.change({
                        scale: Math.round((app.cfg.scale - .1) * 10) / 10
                    })
                }
                LabelText {
                    text: Math.round(app.cfg.scale * 100) + "%"
                    horizontalAlignment: Text.AlignHCenter
                    Layout.preferredWidth: 54
                }
                Chip {
                    text: "+"
                    enabled: app.cfg.scale < 4
                    onClicked: app.change({
                        scale: Math.round((app.cfg.scale + .1) * 10) / 10
                    })
                }
                Chip {
                    text: "全屏"
                    active: app.cfg.fullscreen
                    enabled: !kiosk
                    onClicked: app.change({
                        fullscreen: !app.cfg.fullscreen
                    })
                }
            }
            Sub {
                text: "PULSAR STUDIO · 仅本机"
            }
            RowLayout {
                Chip {
                    text: board.web ? "停止 Web" : "开启 Web"
                    onClicked: board.studio(8787)
                }
                Chip {
                    visible: !!board.web
                    text: "打开编辑器"
                    onClicked: board.openWeb()
                }
            }
            TextArea {
                Layout.fillWidth: true
                visible: !!board.web
                text: board.web
                wrapMode: Text.WrapAnywhere
                color: app.mint
                readOnly: true
                selectByMouse: true
                font.pixelSize: 13
                background: Rectangle {
                    color: "#222"
                    radius: 10
                }
            }
            Sub {
                text: "配置文件"
            }
            LabelText {
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
                text: board.file
                elide: Text.ElideNone
                font.pixelSize: 13
            }
            RowLayout {
                Chip {
                    text: "重新加载"
                    onClicked: board.reload()
                }
                Chip {
                    text: "退出 Pulsar"
                    onClicked: Qt.quit()
                }
            }
            Sub {
                text: "Pulsar  0.1.0     ·     Based on Orbital"
            }
        }
    }
}
