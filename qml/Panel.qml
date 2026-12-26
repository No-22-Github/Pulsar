import QtQuick
import "../web/src/health.mjs" as Health
import "../web/src/grid.mjs" as Geometry
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import MyDesktop.Backend 1.0

Item {
    id: app
    signal menuRequested()
    signal settingsRequested()
    signal statsRequested(string field)
    readonly property var cfg: board.display
    property real deviceZoom: 1
    readonly property var safe: Geometry.cutoutArea(width, cfg.angle, cfg.cutout_inset, deviceZoom,
        cfg.oled_shift ? cfg.shift_pixels : 0, stackView.depth === 1 && !editing)
    readonly property color mint: cfg.accent
    readonly property color muted: cfg.muted
    readonly property int depth: stackView.depth + (peek.active ? 1 : 0)
    property int batteryPercent: 0
    property string batteryState: "Unknown"
    readonly property bool hasBattery: !["Unknown","No Battery","—",""].includes(batteryState) &&
                                       batteryPercent >= 0 && batteryPercent <= 100
    property var externalPower
    readonly property bool powered: externalPower !== undefined ? externalPower === "Online"
                                                               : batteryState === "Charging"
    property bool canCycle: false
    readonly property real ambientPhase: sky.item?.phaseValue ?? 0
    property bool paused: false
    readonly property var issues: {
        const values = board.values
        return board.cards.filter(b => Health.status(b, values[b.id]))
    }
    function pageName(n) {
        return cfg.page_titles[n-1] || (n === 1 ? "Dashboard" : "Dashboard " + n)
    }
    Timer {
        id: cycle
        running: app.canCycle && app.cfg.cycle_seconds > 0 && app.cfg.pages > 1 &&
                 !app.paused && !app.editing && !pages.sliding && !touch.active && app.depth === 1
        interval: Math.max(5, app.cfg.cycle_seconds) * 1000
        repeat: true
        onTriggered: {
            for (let i=1; i<app.cfg.pages; ++i) {
                const next = (app.page - 1 + i) % app.cfg.pages + 1
                if (board.cards.some(b => b.page === next)) {
                    if (Math.abs(next - app.page) === 1) {
                        pages.targetPage = next
                        pages.finishDrag()
                    } else app.navigate(next)
                    return
                }
            }
        }
    }
    PointHandler { id: touch }
    property bool editing: false
    property int page: 1
    readonly property int visiblePage: pages.width > 0 ? 1 + Math.round((pages.contentX - pages.originX)/pages.width) : 1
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
    // At the edge, move the artwork, never the logical scroll position.
    function resistance(distance, extent) {
        const limit = Math.min(74, extent * .16)
        return limit > 0 ? -distance * limit / (limit * 1.5 + Math.abs(distance)) : 0
    }
    component EdgeReturn: NumberAnimation {
        duration: 235
        easing.type: Easing.OutBack
        easing.overshoot: .85
    }
    function navigate(n) {
        settle.stop()
        page = Math.max(1, Math.min(n, cfg.pages));
        pages.currentIndex = page - 1;
        pages.forceLayout();
        pages.positionViewAtIndex(page - 1, ListView.Beginning);
    }
    signal terminalRequested()
    function launchTerminal() {
        if (board.terminal) app.terminalRequested()
    }
    Shortcut {
        sequence: "Escape"
        enabled: stackView.depth === 1
        onActivated: if (peek.active) peek.active = false; else app.editing = false
    }
    component LabelText: Text {
        color: app.cfg.foreground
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
            color: btn.active ? app.cfg.background : "#eee"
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
        anchors.fill:parent
        Rectangle {anchors.fill:parent; color:app.cfg.background; visible: !sky.active && !paperImage.visible}
        Image {
            anchors.fill: parent
            id: paperImage
            visible: !sky.active && (app.cfg.wallpaper !== "" || app.cfg.theme !== "solid")
            source: !visible ? "" : "image://surface/paper/" + app.paper + "/0/0/0/0/" + app.cfg.key + "/0"
        }
        Loader {
            id: sky
            anchors.fill: parent
            active: movie.accelerated && app.cfg.ambient !== "off"
            sourceComponent: ShaderEffectSource {
                readonly property real phaseValue: field.phase
                live: false
                hideSource: true
                smooth: true
                textureSize: width > height ? Qt.size(384,216) : Qt.size(216,384)
                sourceItem: ShaderEffect {
                    id: field
                    width: sky.width
                    height: sky.height
                    property real phase: 0
                    property real variant: ["off","aurora","dusk","tide"].indexOf(app.cfg.ambient)
                    property real aspect: width / Math.max(1,height)
                    fragmentShader: "qrc:/shaders/ambient.frag.qsb"
                }
                onTextureSizeChanged: scheduleUpdate()
                Connections {
                    target: field
                    function onVariantChanged() { sky.item?.scheduleUpdate() }
                }
                Timer {
                    running: app.canCycle && app.depth === 1 && !app.editing && !pages.sliding && !touch.active
                    repeat: true
                    interval: Math.round(1000/app.cfg.ambient_fps)
                    onTriggered: {
                        field.phase = (field.phase + interval * Math.PI / 18000) % (2*Math.PI)
                        parent.scheduleUpdate()
                    }
                }
            }
        }
        VideoPaper {
            id: movie
            anchors.fill: parent
            path: app.cfg.video_wallpaper
            active: app.cfg.ambient === "off" && app.canCycle && app.depth === 1 && !app.editing
        }
        StackView {
            id: stackView
            anchors.fill: parent
            anchors.leftMargin: depth > 1 ? app.safe.left : 0
            anchors.rightMargin: depth > 1 ? app.safe.right : 0
            anchors.topMargin: app.safe.top
            anchors.bottomMargin: app.safe.bottom
            clip: true
            initialItem: home
        }
        Loader {
            id: peek
            anchors.fill: parent
            active: false
            sourceComponent: CardPeek {
                card: app.chosen
                onDismiss: peek.active = false
                onOpenDetail: (metric, period) => {
                    const type = app.chosen.type
                    if (type === "service") stackView.push(serviceDetail)
                    else if (type === "journal") stackView.push(logDetail)
                    else if (type === "clock") stackView.push(cardEdit)
                    else stackView.push(detail, {field:metric, seconds:period})
                    peek.active = false
                }
                onInspect: field => app.statsRequested(field)
            }
        }
        Connections {
            target: board
            function onLayoutChanged() { peek.active = false }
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
        // Move the safe gutters with each sheet. Only the physical display
        // edges should clip a card while it is crossing the camera area.
        readonly property real gutterLeft: 12 + app.safe.left
        readonly property real gutterRight: 12 + app.safe.right
        ColumnLayout {
            anchors.fill: parent
            anchors.bottomMargin: 12
            anchors.topMargin: 16
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: home.gutterLeft
                Layout.rightMargin: home.gutterRight
                spacing: 0
                ToolButton {
                    visible: !app.editing
                    implicitWidth:40; implicitHeight:40
                    background: Item {}
                    contentItem: Column {
                        spacing:5; topPadding:8
                        Repeater {
                            model:3
                            Rectangle {width:19;height:2;radius:1;color:"white";anchors.horizontalCenter:parent.horizontalCenter}
                        }
                    }
                    onClicked:app.menuRequested()
                }
                Item {
                    id: statusArea
                    Layout.fillWidth: app.editing
                    Layout.preferredWidth: app.editing ? 160 : Math.min(app.width * .55, contentWidth)
                    Layout.minimumWidth: timeLabel.visible ? 52 : 0
                    clip: !app.editing && app.safe.center > 0
                    Layout.maximumWidth: app.editing ? Infinity : app.safe.center ?
                        Math.min(contentWidth, app.width / 2 - 56 - app.safe.center) : contentWidth
                    readonly property real contentWidth: (timeLabel.visible ? timeLabel.implicitWidth : 0) +
                        (dateLabel.text ? dateLabel.implicitWidth + (app.safe.center ? 6 : 12) : 0)
                    Layout.preferredHeight: 40
                    Layout.leftMargin: 4
                    property date now: new Date()
                    readonly property string name: app.cfg.show_page_title ? app.cfg.page_titles[app.page-1] || "" : ""
                    Timer {
                        interval: 1000
                        running: statusArea.visible
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: {
                            const d = new Date()
                            if (Math.floor(d.getTime()/60000) !== Math.floor(statusArea.now.getTime()/60000))
                                statusArea.now = d
                        }
                    }
                    LabelText {
                        id: timeLabel
                        visible: app.editing || app.cfg.show_time
                        anchors.verticalCenter: parent.verticalCenter
                        text: app.editing ? "Edit widgets" : Qt.formatTime(statusArea.now, "HH:mm")
                        font.pixelSize: app.width < 360 ? 17 : app.safe.center ? 19 : 21
                        font.weight: Font.DemiBold
                    }
                    LabelText {
                        id: dateLabel
                        x: timeLabel.visible ? timeLabel.width + (app.safe.center ? 6 : 12) : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - x)
                        visible: !app.editing && width > 36
                        color: app.muted
                        font.pixelSize: app.safe.center ? 12 : 14
                        minimumPixelSize: 10
                        fontSizeMode: app.safe.center ? Text.HorizontalFit : Text.FixedSize
                        readonly property string dateText: Qt.formatDate(statusArea.now, "M月d日") + "  " +
                            ["周日","周一","周二","周三","周四","周五","周六"][statusArea.now.getDay()]
                        text: [app.cfg.show_date && (!statusArea.name || app.width > 520) ? dateText : "",
                               statusArea.name].filter(Boolean).join("     ")
                    }
                }
                Item { Layout.fillWidth: true; visible: app.safe.center > 0 }
                Item {
                    visible: app.hasBattery && app.cfg.show_battery && !app.editing
                    Layout.leftMargin: 10
                    Layout.preferredWidth: 57
                    Layout.preferredHeight: 40
                    Accessible.name: app.batteryPercent + "% " + app.batteryState
                    Rectangle {
                        anchors.centerIn: parent
                        width: 37
                        height: 19
                        radius: 5
                        color: "transparent"
                        border.color: app.powered ? app.mint : app.batteryPercent <= 15 ? "#ff796f" : app.muted
                        Rectangle {
                            anchors.left: parent.right
                            anchors.leftMargin: 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2; height: 7; radius: 1
                            color: parent.border.color
                        }
                        Rectangle {
                            x: 2; y: 2; height: 15; radius: 3
                            width: 33 * app.batteryPercent / 100
                            color: parent.border.color
                            opacity: .26
                        }
                        LabelText {
                            anchors.centerIn: parent
                            text: app.batteryPercent
                            font.pixelSize: 12
                            font.bold: true
                        }
                    }
                    Item {
                        visible: app.powered
                        width: 8; height: 12
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle { x: 1; width: 2; height: 5; color: app.mint }
                        Rectangle { x: 5; width: 2; height: 5; color: app.mint }
                        Rectangle { y: 4; width: 8; height: 5; radius: 2; color: app.mint }
                        Rectangle { x: 3; y: 8; width: 2; height: 4; color: app.mint }
                    }
                    TapHandler { onTapped: app.statsRequested("battery") }
                }
                ToolButton {
                    background: Item {}
                    Accessible.name: "需要关注 " + app.issues.length
                    visible: app.issues.length > 0 && !app.editing
                    implicitWidth: app.width < 380 ? 36 : 52
                    implicitHeight: 40
                    contentItem: LabelText {
                        text: "● " + app.issues.length
                        color: "#ffb362"
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: stackView.push(issueList)
                }
                ToolButton {
                    background: Item {}
                    Accessible.name: app.paused ? "恢复轮播" : "暂停轮播"
                    visible: app.cfg.cycle_seconds > 0 && app.cfg.pages > 1 && !app.editing
                    implicitWidth: app.width < 380 ? 32 : 40
                    implicitHeight: 40
                    contentItem: LabelText {
                        text: app.paused ? "▶" : "Ⅱ"
                        color: app.mint
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: app.paused = !app.paused
                }
                Item { Layout.fillWidth: true; visible: !app.editing && !app.safe.center }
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
                cacheBuffer: Math.ceil(width)
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                flickableDirection: Flickable.HorizontalFlick
                objectName: "dashboardPages"
                boundsBehavior: Flickable.DragOverBounds
                boundsMovement: Flickable.StopAtBounds
                model: app.cfg.pages
                clip: true
                interactive: app.dragId === ""
                property real pull: dragging ? app.resistance(horizontalOvershoot, width) : 0
                Behavior on pull {
                    enabled: !pages.dragging
                    EdgeReturn {}
                }
                readonly property bool sliding: moving || settle.running || pull !== 0
                property real startX
                property int targetPage
                // Qt may reset horizontalVelocity before draggingChanged on touch release.
                property real startTime
                property real lastMotion
                onContentXChanged: if (dragging) lastMotion = Date.now()
                onDraggingChanged: {
                    if (dragging) {
                        settle.stop()
                        startX = contentX
                        startTime = Date.now()
                        lastMotion = startTime
                        return
                    }
                    if (!width || !count || restorePage.running) return
                    const offset = (contentX - originX) / width
                    const travel = contentX - startX
                    // A deliberate quick swipe can advance without crossing halfway.
                    const now = Date.now()
                    const elapsed = Math.max(1, now - startTime)
                    const quick = now - lastMotion < 95 &&
                        Math.abs(travel) > width * Math.max(.10, .8 * elapsed / 1000)
                    const nearest = quick ? (travel > 0 ? Math.ceil(offset) : Math.floor(offset)) : Math.round(offset)
                    targetPage = Math.max(1, Math.min(count, app.page + 1, Math.max(app.page - 1, nearest + 1)))
                    // Let Flickable finish releasing the pointer before replacing its inertia.
                    Qt.callLater(finishDrag)
                }
                function finishDrag() {
                    if (dragging || restorePage.running || !count) return
                    cancelFlick()
                    const end = originX + (targetPage - 1) * width
                    const remaining = Math.abs(end - contentX)
                    if (remaining < 1) {
                        app.navigate(targetPage)
                        return
                    }
                    settle.duration = Math.round(105 + 110 * Math.min(1, remaining / width))
                    settle.to = end
                    settle.start()
                }
                NumberAnimation {
                    id: settle
                    target: pages
                    property: "contentX"
                    easing.type: Easing.OutCubic
                    onFinished: app.navigate(pages.targetPage)
                }
                // A rotation changes both the viewport and the delegate sizes.
                // Wait for the layout pass before snapping back to the active page.
                onWidthChanged: restorePage.restart()
                onCountChanged: restorePage.restart()
                Timer {
                    id: restorePage
                    interval: 50
                    onTriggered: if (!pages.dragging) app.navigate(app.page)
                }
                delegate: Flickable {
                    id: sheet
                    // Keep the viewport texture stable during horizontal motion.
                    layer.enabled: cachePages && pages.count > 1
                    layer.live: !pages.sliding
                    transform: Translate { x: pages.pull }
                    required property int index
                    width: pages.width
                    height: pages.height
                    // A vertical recognizer can take the first few jittery pixels
                    // and keep the grab for the whole horizontal swipe.
                    contentHeight: wide ? height : flow.height + 8
                    onWideChanged: if (wide) {
                        cancelFlick()
                        contentY = 0
                    }
                    boundsBehavior: Flickable.DragOverBounds
                    boundsMovement: Flickable.StopAtBounds
                    interactive: !wide && app.dragId === ""
                    flickableDirection: Flickable.VerticalFlick
                    clip: true
                    readonly property bool wide: app.width > app.height
                    readonly property int columns: app.cfg.columns * (wide ? 2 : 1)
                    readonly property real gridWidth: Math.max(1, width - home.gutterLeft - home.gutterRight)
                    readonly property real gap: Geometry.gridGap(gridWidth,height,columns,wide,app.cfg.grid_rows,rows)
                    readonly property real step: (gridWidth + gap) / columns
                    readonly property var cells: Geometry.place(content, app.cfg.columns, wide)
                    readonly property int rows: cells.reduce((n,c) => Math.max(n,c.row-1+c.span_row),0)
                    readonly property real rowStep: Geometry.rowPitch(gridWidth,height,columns,rows,wide,app.cfg.grid_rows,gap)
                    readonly property var content: board.cards.filter(b => b.page === index + 1)
                    Item {
                        id: flow
                        transform: Translate {
                            y: !sheet.wide && sheet.dragging ? app.resistance(sheet.verticalOvershoot, sheet.height) : 0
                            Behavior on y {
                                enabled: !sheet.dragging
                                EdgeReturn {}
                            }
                        }
                        x: home.gutterLeft
                        width: sheet.gridWidth
                        height: Math.max(0,sheet.rows * sheet.rowStep-sheet.gap)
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
                                readonly property bool warning: Health.status(b,v) !== ""
                                readonly property color base: b.css["background-color"] || app.cfg.surface
                                required property int index
                                readonly property var rect: sheet.cells[index] || {row:1,col:1,span_col:1,span_row:1}
                                x: Math.round((rect.col - 1) * sheet.step)
                                y: Math.round((rect.row - 1) * sheet.rowStep)
                                width: Math.round(rect.span_col * sheet.step - sheet.gap)
                                height: Math.round(rect.span_row * sheet.rowStep - sheet.gap)
                                z: moving ? 20 : 0
                                Item {
                                    id: tile
                                    width: parent.width
                                    height: parent.height
                                    opacity: cell.moving ? .85 : 1
                                    scale: cell.moving ? .95 : 1
                                    Image {
                                        anchors.fill: parent
                                        visible: cell.lens && !sky.active
                                        source: visible ? "image://surface/" + cell.style + "/" + app.paper + "/" + Math.round(cell.x + home.gutterLeft) + "/" + Math.round(cell.y + 70 + app.safe.top) + "/" + Math.round(width) + "/" + Math.round(height) + "/" + app.cfg.key + "/" + face.radius : ""
                                    }
                                    Rectangle {
                                        id: face
                                        anchors.fill: parent
                                        radius: cell.b.css["border-radius"] ?? app.cfg.radius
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
                                        border.color: app.editing ? cell.ink : cell.warning ? "#ffb362" : cell.b.css["border-color"] || (cell.style === "liquid" ? "#99deefff" : "#29d9e7fa")
                                        border.width: app.editing || cell.warning ? 2 : cell.lens || !!cell.b.css["border-color"] ? 1 : 0
                                    }
                                    Widget {
                                        anchors.centerIn: parent
                                        readonly property bool horizontal: tile.width > tile.height * 1.65
                                        readonly property bool responsive: ["ring","icon","metric","clock","sparkline"].includes(b.type)
                                        readonly property real minW: responsive ? 48 : b.type === "history" ? 65 : b.type === "network" ? 72 : 88
                                        readonly property real minH: responsive ? 34 : b.type === "history" ? 54 : b.type === "network" ? 36 : 68
                                        scale: Math.max(0.01, Math.min(1, tile.width/minW, tile.height/minH))
                                        width: tile.width/scale
                                        height: tile.height/scale
                                        clip: true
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
                                                return;
                                            }
                                        }
                                        if (!sheet.wide && p.x>=0 && p.x<flow.width && p.y>=0) {
                                            const args = {id:cell.b.id,
                                                col: Math.max(1,Math.min(sheet.columns-cell.b.span_col+1,1+Math.round((p.x-start.x)/sheet.step))),
                                                row: Math.max(1,1+Math.round((p.y-start.y)/sheet.rowStep))}
                                            Qt.callLater(() => board.edit("place",args))
                                        }
                                    }
                                    onClicked: if (!dragged) {
                                        app.chosen = cell.b;
                                        if (app.editing)
                                            stackView.push(cardEdit);
                                        else if (cell.b.type === "toggle")
                                            app.change({[cell.b.path]: !app.cfg[cell.b.path]});
                                        else if (cell.b.type === "http_switch") {
                                            if (cell.v.error || cell.v.actionError || cell.v.on === undefined)
                                                stackView.push(controlDetail);
                                            else if (!cell.v.pending)
                                                board.control(cell.b.id, cell.v.on ? "off" : "on");
                                        }
                                        else if (cell.b.type !== "icon")
                                            peek.active = true;
                                        else if (cell.b.path === "terminal")
                                            app.launchTerminal();
                                        else
                                            app.settingsRequested();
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
                Layout.leftMargin: home.gutterLeft
                Layout.rightMargin: home.gutterRight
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
                            onTapped: {
                                if (!pages.dragging && !pages.sliding && app.page !== index+1) {
                                    pages.targetPage = index+1
                                    pages.finishDrag()
                                }
                            }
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
            color: app.cfg.background
        }
        Flickable {
            anchors.fill: parent
            anchors.margins: 18
            clip: true
            contentHeight: body.implicitHeight + 12
            boundsBehavior: Flickable.DragOverBounds
            flickableDirection: Flickable.VerticalFlick
            rebound: Transition { EdgeReturn { properties: "y" } }
            ColumnLayout {
                id: body
                width: parent.width
                spacing: 14
            }
        }
    }
    Component {
        id: issueList
        ScreenPage {
            Head { caption: "需要关注" }
            Sub { visible: app.issues.length === 0; text: "所有卡片均已恢复" }
            Repeater {
                model: app.issues
                Chip {
                    required property var modelData
                    Layout.fillWidth: true
                    text: app.pageName(modelData.page) + "   /   " + modelData.title + "   ·   " +
                          Health.status(modelData, board.values[modelData.id])
                    onClicked: {
                        app.chosen = modelData
                        stackView.push(modelData.type === "journal" ? logDetail : modelData.type === "service" ? serviceDetail : modelData.type === "http_switch" ? controlDetail : detail)
                    }
                }
            }
        }
    }
    Component {
        id: serviceDetail
        ServicePage {
            card: app.chosen
            onDismiss: stackView.pop()
        }
    }
    Component {
        id: controlDetail
        ScreenPage {
            id: controls
            readonly property var entry: board.values[app.chosen.id] || ({})
            property string problem: ""
            Head { caption: app.chosen.title }
            Sub { text: app.chosen.path }
            LabelText {
                text: controls.entry.pending ? "执行中…" : controls.entry.text || "—"
                font.pixelSize: 26
            }
            Sub {
                text: controls.problem || controls.entry.actionError || controls.entry.error || ""
                visible: !!text
                color: "#ffb362"
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [["on","开启"],["off","关闭"]]
                    Chip {
                        required property var modelData
                        text: modelData[1]
                        enabled: !controls.entry.pending && (
                            (controls.entry.on !== undefined && controls.entry.on !== (modelData[0] === "on")))
                        onClicked: controls.problem = board.control(app.chosen.id, modelData[0])
                    }
                }
                Chip {
                    text: "刷新"
                    enabled: !controls.entry.pending && !controls.entry.refreshing
                    onClicked: board.refresh(app.chosen.id)
                }
            }
        }
    }
    Component {
        id: logDetail
        ScreenPage {
            readonly property var entry: board.values[app.chosen.id] || ({})
            id: logs
            Head { caption: app.chosen.title }
            RowLayout {
                Layout.fillWidth: true
                Sub { text: (logs.entry.unit || "") + "   " + (logs.entry.state || "") }
                Chip {
                    text: logs.entry.refreshing ? "刷新中" : "刷新"
                    enabled: !logs.entry.refreshing
                    onClicked: board.refresh(app.chosen.id)
                }
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: logs.entry.error || (logs.entry.log ? logs.entry.log.split("\n").reverse().join("\n\n") : "暂无日志")
                wrapMode: Text.WrapAnywhere
                color: app.cfg.foreground
                font.family: "monospace"
                font.pixelSize: 14
            }
        }
    }
    Component {
        id: detail
        CardPeek {
            expanded: true
            card: app.chosen
            onDismiss: stackView.pop()
            onEdit: stackView.replace(cardEdit)
            onInspect: field => app.statsRequested(field)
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
            RowLayout {
                Sub { text: "宽度" }
                SpinBox { id: cols; from: 1; to: app.cfg.columns; value: app.chosen.span_col }
            }
            RowLayout {
                Sub { text: "高度" }
                SpinBox { id: rows; from: 1; to: 32; value: app.chosen.span_row }
            }
            RowLayout {
                Chip {
                    text: "应用尺寸"
                    onClicked: apply("resize", {span_col:cols.value, span_row:rows.value})
                }
                Chip {
                    text: "自动排列"
                    visible: !!app.chosen.row
                    onClicked: apply("auto", {})
                }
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
                model: [["CPU", "cpu", "%"], ["内存", "memory", "%"], ["磁盘", "disk", "%"], ["下载", "rx", "KiB/s"], ["上传", "tx", "KiB/s"], ["负载", "load", ""], ["电池", "battery", "%"], ["终端快捷方式", "terminal", ""], ["设置快捷方式", "settings", ""], ["本地时钟", "clock", "", "clock"], ["CPU 趋势", "cpu", "%", "sparkline"], ["下载趋势", "rx", "KiB/s", "sparkline"]].concat(
                    Object.keys(board.plugins).map(k => [board.plugins[k].title,board.plugins[k].path,board.plugins[k].unit,k]))
                Chip {
                    Layout.fillWidth: true
                    visible: modelData[1] !== "terminal" || board.terminal
                    text: modelData[0] + "   +"
                    onClicked: {
                        let n = pick.dest;
                        board.edit("add", {
                            id: "card_" + Date.now(),
                            type: modelData[3] || (index >= 7 ? "icon" : modelData[2] === "%" ? "ring" : "metric"),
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
                caption: "Boards & Display"
            }
            Chip {
                text: "编辑主屏和小组件"
                Layout.fillWidth: true
                onClicked: {
                    app.editing = true;
                    stackView.pop(null);
                }
            }
            Sub { text: "居中挖孔安全区   ·   " + app.cfg.cutout_inset + " px" }
            Flow {
                Layout.fillWidth: true
                spacing: 7
                Repeater {
                    model: [0,32,40,44,48,56]
                    Chip {
                        text: modelData ? modelData + "" : "关闭"
                        active: app.cfg.cutout_inset === modelData
                        onClicked: app.change({cutout_inset:modelData})
                    }
                }
            }
            Sub { text: "自动轮播   ·   操作时暂停" }
            Flow {
                Layout.fillWidth: true
                spacing: 7
                Repeater {
                    model: [0, 10, 30, 60]
                    Chip {
                        text: modelData ? modelData + " 秒" : "关闭"
                        active: app.cfg.cycle_seconds === modelData
                        onClicked: {
                            app.paused = false
                            app.change({cycle_seconds: modelData})
                        }
                    }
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
            Sub { text: movie.accelerated ? "动态背景  ·  GPU" : "动态背景  ·  未检测到 GPU 合成" }
            Flow {
                Layout.fillWidth: true
                spacing: 7
                Repeater {
                    model: ["off","aurora","dusk","tide"]
                    Chip {
                        text: ["关闭","极光","暮色","潮汐"][index]
                        enabled: movie.accelerated || index === 0
                        active: app.cfg.ambient === modelData
                        onClicked: app.change({ambient:modelData})
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                visible: sky.active
                spacing: 7
                Repeater {
                    model: [5,10,15,20,30]
                    Chip {
                        text: modelData + " fps"
                        active: app.cfg.ambient_fps === modelData
                        onClicked: app.change({ambient_fps:modelData})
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
                        wallpaper: "", video_wallpaper: "", ambient: "off"
                    })
                }
                FileDialog {
                    id: wall
                    nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
                    onAccepted: app.change({
                        ambient:"off", video_wallpaper: "", wallpaper: decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
                    })
                }
            }
            LabelText {
                text: movie.status
                font.pixelSize: 13
                color: app.muted
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            RowLayout {
                visible: movie.supported || !!app.cfg.video_wallpaper
                Chip { visible: movie.supported; text: "视频壁纸"; onClicked: clipPicker.open() }
                Chip { visible: !!app.cfg.video_wallpaper; text: "停用视频"; onClicked: app.change({video_wallpaper:""}) }
                FileDialog {
                    id: clipPicker
                    nameFilters: ["H.264 (*.mp4)"]
                    onAccepted: app.change({ambient:"off", video_wallpaper:decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))})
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
