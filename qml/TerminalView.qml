import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    required property var terminalBackend
    focus: true
    activeFocusOnTab: true

    property string fontFamily: Qt.platform.os === "osx" ? "Menlo" : "monospace"
    property int fontPixelSize: terminalBackend ? terminalBackend.fontPixelSize : 15
    property int leftPadding: 10
    property bool selectionMode: false
    property bool followOutput: true

    property int selectionStartRow: -1
    property int selectionStartCol: -1
    property int selectionEndRow: -1
    property int selectionEndCol: -1

    readonly property bool selectionActive: selectionStartRow >= 0 && selectionStartCol >= 0 && selectionEndRow >= 0 && selectionEndCol >= 0
    readonly property int columnCount: terminalBackend ? terminalBackend.columns : 0
    readonly property int computedColumns: Math.max(20, Math.floor((lineList.width - leftPadding - 4) / charWidth))
    readonly property int computedRows: Math.max(3, Math.floor(lineList.height / lineHeight))

    FontMetrics {
        id: terminalMetrics
        font.family: root.fontFamily
        font.pixelSize: root.fontPixelSize
    }

    readonly property real charWidth: Math.max(7, terminalMetrics.averageCharacterWidth)
    readonly property real lineHeight: Math.max(Math.ceil(terminalMetrics.height) + 4, 20)

    onTerminalBackendChanged: clearSelection()

    function clearSelection() {
        if (selectionMode && lineList.atYEnd)
            followOutput = true
        dragging = 0
        selectionStartRow = -1
        selectionStartCol = -1
        selectionEndRow = -1
        selectionEndCol = -1
        selectionMode = false
    }

    function scrollToBottom() {
        Qt.callLater(positionAtEnd)
    }

    function positionAtEnd() {
        if (followOutput && !lineList.moving && lineList.count > 0)
            lineList.positionViewAtEnd()
    }

    function selectionStartForRow(row) {
        return selectionActive && row === selectionStartRow ? selectionStartCol : 0
    }

    function selectionWidthForRow(row) {
        if (!selectionActive || row < selectionStartRow || row > selectionEndRow)
            return 0
        const end = row === selectionEndRow ? selectionEndCol : columnCount
        return Math.max(0, end - selectionStartForRow(row))
    }

    readonly property real scrollOffset: lineList.contentY - lineList.originY
    readonly property real startY: lineList.y + selectionStartRow * lineHeight - scrollOffset
    readonly property real endY: lineList.y + (selectionEndRow + 1) * lineHeight - scrollOffset
    property int dragging: 0 // -1 start handle, 1 end handle, 0 idle
    property point dragPoint

    function rowFromPoint(y) {
        return Math.max(0, Math.min(lineList.count - 1, Math.floor((y + scrollOffset) / lineHeight)))
    }

    function colFromPoint(x) {
        return Math.max(0, Math.min(columnCount - 1, Math.floor((x - leftPadding) / charWidth)))
    }

    function choose(row1, col1, row2, col2) {
        followOutput = false
        selectionMode = true
        selectionStartRow = row1
        selectionStartCol = col1
        selectionEndRow = row2
        selectionEndCol = col2
    }

    function selectWord(x, y) {
        if (!terminalBackend || !lineList.count || !columnCount)
            return
        lineList.cancelFlick()
        const row = rowFromPoint(y)
        const col = colFromPoint(x)
        const chars = Array.from(terminalBackend.selectionText(row, 0, row, columnCount))
        let start = col
        let end = col + 1
        // Keep paths, options and host names intact. Empty cells stay individually selectable.
        const word = /[^\s"'(){}\[\],;|<>`]+/
        if (col < chars.length && word.test(chars[col])) {
            while (start > 0 && word.test(chars[start - 1]))
                --start
            while (end < chars.length && word.test(chars[end]))
                ++end
        }
        choose(row, start, row, Math.min(columnCount, end))
    }

    function selectAll() {
        if (terminalBackend && lineList.count && columnCount)
            choose(0, 0, lineList.count - 1, columnCount)
    }

    // Both handles refer to cell boundaries. Keep at least one cell selected.
    function extend() {
        if (!selectionActive || !dragging || !columnCount || !lineList.count)
            return
        const row = rowFromPoint(dragPoint.y)
        const col = Math.max(0, Math.min(columnCount, Math.round((dragPoint.x - leftPadding) / charWidth)))
        const offset = row * columnCount + col
        if (dragging < 0) {
            const from = Math.min(offset, selectionEndRow * columnCount + selectionEndCol - 1)
            selectionStartRow = Math.floor(from / columnCount)
            selectionStartCol = from % columnCount
        } else {
            const to = Math.max(offset, selectionStartRow * columnCount + selectionStartCol + 1)
            selectionEndRow = Math.floor((to - 1) / columnCount)
            selectionEndCol = (to - 1) % columnCount + 1
        }
    }

    Timer {
        interval: 48
        repeat: true
        running: root.dragging !== 0 && root.selectionActive && root.visible
        onTriggered: {
            const edge = Math.min(root.lineHeight, lineList.height / 4)
            const direction = root.dragPoint.y < edge ? -1 : root.dragPoint.y > lineList.height - edge ? 1 : 0
            if (!direction)
                return
            const limit = Math.max(0, lineList.contentHeight - lineList.height)
            lineList.contentY = lineList.originY + Math.max(0, Math.min(limit, root.scrollOffset + direction * root.lineHeight))
            root.extend()
        }
    }

    function copySelection() {
        if (!selectionActive || !terminalBackend)
            return

        terminalBackend.copySelection(selectionStartRow, selectionStartCol, selectionEndRow, selectionEndCol)
    }

    function syncTerminalSize() {
        if (!terminalBackend)
            return
        terminalBackend.resizeTerminal(computedColumns, computedRows)
    }

    function isModifierOnlyKey(key) {
        return key === Qt.Key_Shift
            || key === Qt.Key_Control
            || key === Qt.Key_Alt
            || key === Qt.Key_Meta
    }

    function hasControlLikeModifier(modifiers) {
        return (modifiers & Qt.ControlModifier)
            || (modifiers & Qt.AltModifier)
            || (modifiers & Qt.MetaModifier)
    }

    Rectangle {
        anchors.fill: parent
        color: terminalBackend ? terminalBackend.backgroundColor : "#0f1117"
        border.color: "#242833"
        border.width: 1
        radius: 12
    }

    ListView {
        id: lineList
        anchors.fill: parent
        anchors.margins: 8
        clip: true
        model: terminalBackend ? terminalBackend.lineModel : null
        spacing: 0
        interactive: !root.dragging && (!root.selectionMode || root.selectionActive)
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true

        delegate: Item {
            required property int index
            width: lineList.width
            height: root.lineHeight
            clip: true

            required property string html

            Rectangle {
                visible: root.selectionWidthForRow(index) > 0
                x: root.leftPadding + root.selectionStartForRow(index) * root.charWidth
                width: Math.max(2, root.selectionWidthForRow(index) * root.charWidth)
                height: parent.height - 2
                y: 1
                radius: 4
                color: "#2A71D0"
                opacity: 0.45
            }

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: root.leftPadding
                anchors.verticalCenter: parent.verticalCenter
                text: html
                textFormat: Text.RichText
                color: terminalBackend ? terminalBackend.foregroundColor : "#ECEFF4"
                font.family: root.fontFamily
                font.pixelSize: root.fontPixelSize
                wrapMode: Text.NoWrap
                elide: Text.ElideNone
                clip: true
            }
        }

        onMovementEnded: root.followOutput = !root.selectionMode && lineList.atYEnd
        onMovementStarted: root.followOutput = false

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            contentItem: Rectangle {
                implicitWidth: 6
                radius: 3
                color: "#4C566A"
            }
        }
    }

    Item {
        anchors.fill: lineList
        TapHandler {
            gesturePolicy: TapHandler.DragThreshold
            longPressThreshold: .42
            property bool held: false
            onPressedChanged: if (pressed) held = false
            onLongPressed: {
                held = true
                root.selectWord(point.position.x, point.position.y)
            }
            onTapped: if (!held && root.selectionActive) root.clearSelection()
        }
    }

    // Preserve the toolbar's explicit drag-to-select mode. Once selected, ordinary flicks
    // scroll the terminal and only the two handles edit the endpoints.
    MouseArea {
        anchors.fill: lineList
        enabled: root.selectionMode && (!root.selectionActive || selecting)
        preventStealing: true
        property bool selecting: false
        property int firstRow
        property int firstCol
        onPressed: mouse => {
            if (!lineList.count || !root.columnCount)
                return
            selecting = true
            firstRow = root.rowFromPoint(mouse.y)
            firstCol = root.colFromPoint(mouse.x)
            root.choose(firstRow, firstCol, firstRow, firstCol + 1)
        }
        onPositionChanged: mouse => {
            if (!selecting)
                return
            const row = root.rowFromPoint(mouse.y)
            const col = root.colFromPoint(mouse.x)
            if (row < firstRow || (row === firstRow && col < firstCol))
                root.choose(row, col, firstRow, firstCol + 1)
            else
                root.choose(firstRow, firstCol, row, col + 1)
        }
        onReleased: selecting = false
        onCanceled: selecting = false
    }

    component Handle: Item {
        id: grip
        required property bool first
        readonly property real anchorX: lineList.x + root.leftPadding + (first ? root.selectionStartCol : root.selectionEndCol) * root.charWidth
        readonly property real anchorY: first ? root.startY : root.endY
        readonly property int side: first ? -1 : 1
        readonly property real dotX: Math.max(9, Math.min(root.width - 9, anchorX + side * 6))
        readonly property real dotY: Math.max(9, Math.min(root.height - 9, anchorY + side * 8))
        width: 38
        height: 38
        x: Math.max(0, Math.min(root.width - width, dotX - width / 2))
        y: Math.max(0, Math.min(root.height - height, dotY - height / 2))
        visible: root.selectionActive && (touch.pressed || (anchorY >= -1 && anchorY <= root.height + 1))

        Rectangle {
            x: grip.anchorX - grip.x - 1
            y: (grip.first ? root.startY : root.endY - root.lineHeight) - grip.y
            width: 2
            height: root.lineHeight
            color: "#80b6ff"
        }
        Rectangle {
            x: grip.dotX - grip.x - width / 2
            y: grip.dotY - grip.y - height / 2
            width: 17
            height: width
            radius: width / 2
            color: "#80b6ff"
            scale: touch.pressed ? 1.12 : 1
        }
        MouseArea {
            id: touch
            anchors.fill: parent
            preventStealing: true
            property point delta
            onPressed: mouse => {
                lineList.cancelFlick()
                const pos = mapToItem(root, mouse.x, mouse.y)
                delta = Qt.point(grip.anchorX - pos.x, grip.anchorY - grip.side * root.lineHeight / 2 - pos.y)
                root.dragPoint = Qt.point(grip.anchorX - lineList.x, grip.anchorY - grip.side * root.lineHeight / 2 - lineList.y)
                root.dragging = grip.side
            }
            onPositionChanged: mouse => {
                if (!pressed || root.dragging !== grip.side)
                    return
                const pos = mapToItem(lineList, mouse.x, mouse.y)
                root.dragPoint = Qt.point(pos.x + delta.x, pos.y + delta.y)
                root.extend()
            }
            onReleased: root.dragging = 0
            onCanceled: root.dragging = 0
        }
    }
    Handle { first: true; objectName: "selectionStart" }
    Handle { first: false; objectName: "selectionEnd" }

    Rectangle {
        id: actions
        objectName: "selectionActions"
        visible: root.selectionActive && !root.dragging && !lineList.moving
                 && root.endY > 0 && root.startY < root.height
        width: Math.max(0, Math.min(218, root.width - 6))
        height: Math.min(42, Math.max(30, root.height * .25))
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property real above: root.startY - height - 22
        readonly property real below: root.endY + 22
        y: {
            if (above >= 2)
                return above
            if (below + height <= root.height - 2)
                return below
            // A selection covering the viewport should leave both handles exposed.
            if (root.endY - root.startY >= height + 2 * root.lineHeight)
                return Math.max(2, Math.min(root.height - height - 2,
                    (root.startY + root.endY - height) / 2))
            return root.startY > root.height - root.endY ? 2 : root.height - height - 2
        }
        radius: 12
        color: "#e4ecf6"
        Row {
            anchors.fill: parent
            Repeater {
                model: [qsTr("Copy"), qsTr("Paste"), qsTr("Select all")]
                delegate: Rectangle {
                    required property int index
                    required property string modelData
                    width: actions.width / 3
                    height: actions.height
                    radius: 12
                    color: press.pressed ? "#bdd3ee" : "transparent"
                    Text {
                        anchors.fill: parent
                        anchors.margins: 3
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: parent.modelData
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        fontSizeMode: Text.Fit
                        minimumPixelSize: 8
                        color: "#172131"
                    }
                    TapHandler {
                        id: press
                        gesturePolicy: TapHandler.WithinBounds
                        onTapped: {
                            if (!root.terminalBackend)
                                return
                            if (index === 2) {
                                root.selectAll()
                                return
                            }
                            if (index === 0)
                                root.copySelection()
                            else
                                root.terminalBackend.pasteFromClipboard()
                            root.clearSelection()
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: terminalBackend
        function onScreenChanged() {
            if (root.selectionActive && root.selectionEndRow >= lineList.count)
                root.clearSelection()
            if (root.selectionMode)
                return
            if (root.followOutput)
                root.scrollToBottom()
        }
        function onUserInputSent() {
            root.clearSelection()
            root.followOutput = true
        }
    }

    Keys.onPressed: function(event) {
        if (!root.terminalBackend || !root.terminalBackend.running)
            return

        if (root.isModifierOnlyKey(event.key))
            return

        if (event.modifiers & Qt.ControlModifier) {
            root.terminalBackend.sendKey(event.key, event.modifiers)
            event.accepted = true
            return
        }

        if (event.text.length > 0) {
            if (root.hasControlLikeModifier(event.modifiers))
                root.terminalBackend.sendCharacter(event.text, event.modifiers)
            else
                root.terminalBackend.sendText(event.text)

            event.accepted = true
            return
        }

        root.terminalBackend.sendKey(event.key, event.modifiers)
        event.accepted = true
    }

    onComputedColumnsChanged: Qt.callLater(syncTerminalSize)
    onComputedRowsChanged: Qt.callLater(syncTerminalSize)

    Component.onCompleted: {
        Qt.callLater(syncTerminalSize)
        scrollToBottom()
        forceActiveFocus()
    }
}
