import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl
import QtQuick.Layouts

Page {
    id: terminalPage
    background: Rectangle { color: "#121212" }

    required property var terminalBackend
    readonly property var manager: typeof board === "undefined" ? null : board
    property var pendingClose: null

    function selectCurrentShell() {
        terminalKeyboard.repeatKey = null
        terminalKeyboard.dismissPreview()
        terminalKeyboard.clearTerminalModifiers()
        terminalView.clearSelection()
        terminalView.followOutput = true
        terminalBackend = manager.currentShell
        if (!terminalBackend) {
            stackView.pop(StackView.Immediate)
            return
        }
        terminalView.syncTerminalSize()
        terminalView.scrollToBottom()
        focusTerminalView()
        Qt.callLater(tabs.reveal)
    }

    Connections {
        target: terminalPage.manager
        function onCurrentShellChanged() { terminalPage.selectCurrentShell() }
        function onTerminalSessionsChanged() { Qt.callLater(tabs.reveal) }
    }
    Shortcut {
        sequence: "Ctrl+Shift+T"
        enabled: terminalPage.visible && !pendingClose && !!manager
        onActivated: manager.newShell()
    }
    Shortcut {
        sequence: "Ctrl+Shift+W"
        enabled: terminalPage.visible && !pendingClose && !!manager
        onActivated: pendingClose = terminalBackend
    }

    property bool keyboardVisible: Qt.platform.os !== "osx"
    readonly property bool shortScreen: height < 540
    property string toastMessage: ""

    function showToast(message) {
        toastMessage = message
        toastTimer.restart()
    }

    function focusTerminalView() {
        Qt.callLater(function() {
            terminalView.forceActiveFocus()
        })
    }

    component TerminalPillButton : Rectangle {
        id: control

        property string text: ""
        property color accentColor: "#88C0D0"
        property bool active: false
        property bool prominent: false
        property bool compact: true
        property bool enabled: true
        readonly property bool pressed: buttonArea.pressed

        signal clicked()

        implicitHeight: compact ? (terminalPage.shortScreen ? 32 : 38) : 42
        implicitWidth: Math.max(compact ? 58 : 86, label.implicitWidth + (compact ? 22 : 28))
        radius: control.compact ? 10 : 12
        border.width: 1
        border.color: !control.enabled ? "#262D38"
                                       : control.prominent ? control.accentColor
                                                           : control.active ? Qt.lighter(control.accentColor, 1.1)
                                                                            : control.pressed ? "#455266"
                                                                                              : "#2F3847"
        color: !control.enabled ? "#151920"
                                : control.prominent ? "#233547"
                                                    : control.active ? "#203546"
                                                                     : control.pressed ? "#222B36"
                                                                                       : "#181D25"

        Text {
            id: label
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            anchors.fill: parent
            text: control.text
            color: !control.enabled ? "#5B6576" : (control.prominent || control.active ? "#F4F8FB" : "#D8DEE9")
            font.pixelSize: control.compact ? 12 : 13
            font.bold: true
        }

        TapHandler {
            id: buttonArea
            margin: 2
            enabled: control.enabled
            gesturePolicy: TapHandler.DragThreshold
            onTapped: control.clicked()
        }
    }

    ColumnLayout {
        enabled: !pendingClose && !!terminalBackend
        anchors.fill: parent
        anchors.bottomMargin: keyboardVisible ? terminalKeyboard.height : 0
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: shortScreen ? 40 : 58
            color: "#1a1f29"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 12
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 52
                    Layout.fillHeight: true
                    radius: 10
                    color: backButtonArea.pressed ? "#2B3340" : "transparent"

                    IconImage {
                        anchors.centerIn: parent
                        source: "qrc:/MyDesktop/Backend/assets/back.svg"
                        sourceSize: shortScreen ? Qt.size(32, 32) : Qt.size(48, 48)
                        color: "white"
                    }

                    TapHandler {
                        id: backButtonArea
                        gesturePolicy: TapHandler.DragThreshold
                        onTapped: stackView.pop()
                    }
                }

                Item {
                    id: compactTabs
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: shortScreen && !!manager
                }
                ColumnLayout {
                    visible: !compactTabs.visible
                    spacing: 2
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        text: "Terminal"
                        Layout.fillWidth: true
                        color: "white"
                        font.bold: true
                        font.pixelSize: 21
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: !shortScreen
                        text: manager ? manager.terminalSessions.length + " / " + manager.shellLimit + " sessions"
                                      : terminalPage.terminalBackend?.title || "Shell"
                        textFormat: Text.PlainText
                        color: "#93A1B3"
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                }

                TerminalPillButton {
                    text: keyboardVisible ? "Hide KB" : "Keyboard"
                    compact: true
                    active: keyboardVisible
                    accentColor: "#81A1C1"
                    onClicked: keyboardVisible = !keyboardVisible
                }
            }
        }

        Item {
            id: portraitTabs
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            visible: !shortScreen && !!manager
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: shortScreen ? 38 : 48
            color: "#141821"

            Flickable {
                id: toolbar
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                contentWidth: actionRow.implicitWidth
                contentHeight: height
                flickableDirection: Flickable.HorizontalFlick
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: actionRow
                    spacing: 8
                    anchors.verticalCenter: parent.verticalCenter

                    TerminalPillButton { text: "Ctrl+C"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_C, Qt.ControlModifier) }
                    TerminalPillButton { text: "Ctrl+D"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_D, Qt.ControlModifier) }
                    TerminalPillButton { text: "Ctrl+L"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_L, Qt.ControlModifier) }
                    TerminalPillButton { text: "Home"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_Home) }
                    TerminalPillButton { text: "End"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_End) }
                    TerminalPillButton { text: "PgUp"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_PageUp) }
                    TerminalPillButton { text: "PgDn"; onClicked: terminalPage.terminalBackend.sendKey(Qt.Key_PageDown) }
                    TerminalPillButton { text: "Paste"; accentColor: "#81A1C1"; onClicked: terminalPage.terminalBackend.pasteFromClipboard() }

                    TerminalPillButton {
                        text: terminalView.selectionMode ? "Done" : "Select"
                        active: terminalView.selectionMode
                        accentColor: "#81A1C1"
                        onClicked: {
                            if (terminalView.selectionMode) terminalView.clearSelection()
                            else terminalView.selectionMode = true
                        }
                    }

                    TerminalPillButton {
                        text: "Copy"
                        enabled: terminalView.selectionActive
                        accentColor: "#8FBCBB"
                        onClicked: {
                            terminalView.copySelection()
                            terminalView.clearSelection()
                            terminalPage.showToast("Copied to clipboard")
                        }
                    }

                    TerminalPillButton {
                        text: "Bottom"
                        accentColor: "#81A1C1"
                        onClicked: {
                            terminalView.followOutput = true
                            terminalView.scrollToBottom()
                        }
                    }

                    TerminalPillButton { text: "Clear"; accentColor: "#4C566A"; onClicked: terminalPage.terminalBackend.clearTerminal() }
                    TerminalPillButton { text: "Reset"; prominent: true; accentColor: "#81A1C1"; onClicked: terminalPage.terminalBackend.resetTerminal() }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TerminalView {
                id: terminalView
                anchors.fill: parent
                anchors.margins: shortScreen ? 3 : 7
                leftPadding: 4
                terminalBackend: terminalPage.terminalBackend
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width * 0.82, 304)
                height: stoppedContent.implicitHeight + 36
                radius: 14
                color: "#161B24"
                border.color: "#2F3847"
                border.width: 1
                visible: !!terminalBackend && !terminalPage.terminalBackend.running

                ColumnLayout {
                    id: stoppedContent
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 14

                    Text {
                        text: "Terminal session stopped"
                        color: "white"
                        font.pixelSize: 18
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: terminalPage.terminalBackend?.statusText ?? ""
                        color: "#9DA9B8"
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                    }

                    TerminalPillButton {
                        text: "Restart Shell"
                        compact: false
                        prominent: true
                        accentColor: "#81A1C1"
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        onClicked: terminalPage.terminalBackend.resetTerminal()
                    }
                }
            }
        }
    }

    // Place the same scrolling strip in the header on short displays.
    Rectangle {
        parent: shortScreen ? compactTabs : portraitTabs
        anchors.fill: parent
        color: "#141821"

        Flickable {
            id: tabs
            objectName: "terminalTabs"
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: addTab.width + 4
            contentWidth: tabRow.implicitWidth
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            function reveal() {
                tabRow.forceLayout()
                cancelFlick()
                for (let i = 0; i < tabRepeater.count; ++i) {
                    const tab = tabRepeater.itemAt(i)
                    if (!tab || !tab.selected)
                        continue
                    if (tab.x < contentX)
                        contentX = tab.x
                    else if (tab.x + tab.width > contentX + width)
                        contentX = tab.x + tab.width - width
                    break
                }
                contentX = Math.max(0, Math.min(contentX, contentWidth - width))
            }
            onContentWidthChanged: Qt.callLater(reveal)
            onWidthChanged: Qt.callLater(reveal)
            Component.onCompleted: Qt.callLater(reveal)

            Row {
                id: tabRow
                spacing: 4
                Repeater {
                    id: tabRepeater
                    model: terminalPage.manager?.terminalSessions ?? []
                    delegate: Rectangle {
                        id: tab
                        required property var modelData
                        required property int index
                        readonly property bool selected: modelData === terminalPage.terminalBackend
                        objectName: "shellTab" + index
                        // Selection must not reflow neighbouring titles or change elision.
                        width: Math.max(96, Math.min(tabs.width, 148))
                        height: tabs.height - 4
                        y: 2
                        radius: 8
                        color: selected ? "#25374b" : tabTap.pressed ? "#262f3d" : "transparent"

                        Item {
                            anchors.fill: parent
                            anchors.rightMargin: exitTab.width
                            Rectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                width: 7
                                height: width
                                radius: width / 2
                                color: tab.modelData?.running ? "#94ceac" : "#e8a282"
                            }
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 22
                                anchors.rightMargin: 4
                                text: (tab.modelData?.sessionNumber ?? "") + "  " +
                                      (tab.modelData?.running ? tab.modelData.title : "Stopped")
                                color: tab.selected ? "#f5f9ff" : "#aebdce"
                                textFormat: Text.PlainText
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                font.pixelSize: 13
                            }
                        }
                        TapHandler {
                            id: tabTap
                            enabled: !tab.selected
                            gesturePolicy: TapHandler.DragThreshold
                            onTapped: terminalPage.manager.switchShell(tab.modelData)
                        }
                        Rectangle {
                            id: exitTab
                            objectName: tab.selected ? "closeShell" : ""
                            visible: tab.selected
                            anchors.right: parent.right
                            width: 38
                            height: parent.height
                            radius: 8
                            color: exitTap.pressed ? "#5b3941" : "transparent"
                            Text { anchors.centerIn: parent; text: "×"; color: "#c5d3e1"; font.pixelSize: 21 }
                            TapHandler {
                                id: exitTap
                                gesturePolicy: TapHandler.DragThreshold
                                onTapped: terminalPage.pendingClose = tab.modelData
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: addTab
            objectName: "newShell"
            anchors.right: parent.right
            width: 44
            height: parent.height
            enabled: !!manager && manager.terminalSessions.length < manager.shellLimit
            radius: 8
            color: addTap.pressed ? "#25374b" : "transparent"
            Text {
                anchors.centerIn: parent
                text: "+"
                color: addTab.enabled ? "#dfedff" : "#566477"
                font.pixelSize: 23
            }
            TapHandler {
                id: addTap
                gesturePolicy: TapHandler.DragThreshold
                onTapped: manager.newShell()
            }
        }
    }

    Rectangle {
        parent: terminalPage
        anchors.fill: parent
        visible: !!pendingClose
        z: 1100
        color: "#aa080b11"
        onVisibleChanged: {
            if (visible) forceActiveFocus()
            else terminalPage.focusTerminalView()
        }
        Keys.onEscapePressed: pendingClose = null
        MouseArea { anchors.fill: parent; onClicked: pendingClose = null }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 320)
            height: prompt.implicitHeight + 36
            radius: 14
            color: "#1a212e"
            border.color: "#3a4658"
            MouseArea { anchors.fill: parent }
            Column {
                id: prompt
                anchors.centerIn: parent
                width: parent.width - 36
                spacing: 14
                Text {
                    width: parent.width
                    text: "Close session " + (pendingClose?.sessionNumber ?? "") + "?"
                    color: "white"
                    font.pixelSize: 18
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: pendingClose?.running ? "This ends the shell and clears its scrollback. Running commands may be interrupted."
                                                : "This clears the session’s scrollback."
                    wrapMode: Text.WordWrap
                    color: "#b1bdcc"
                    font.pixelSize: 14
                }
                Row {
                    anchors.right: parent.right
                    spacing: 12
                    TerminalPillButton {
                        objectName: "cancelCloseShell"
                        text: "Cancel"
                        compact: false
                        onClicked: pendingClose = null
                    }
                    TerminalPillButton {
                        objectName: "confirmCloseShell"
                        text: "Close"
                        compact: false
                        color: pressed ? "#ad4850" : "#823640"
                        onClicked: {
                            const target = pendingClose
                            pendingClose = null
                            manager.closeShell(target)
                        }
                    }
                }
            }
        }
    }

    CustomKeyboard {
        id: terminalKeyboard
        parent: terminalPage
        width: parent.width
        z: 999
        visible: keyboardVisible && !pendingClose && !!terminalBackend
        terminalMode: true
        showPreview: terminalPage.terminalBackend?.keyPreviews ?? true
        compact: !!terminalPage.terminalBackend?.compactKeyboard
        fastRepeat: !!terminalPage.terminalBackend?.fastRepeat
        terminalTarget: terminalPage.terminalBackend
    }

    Rectangle {
        id: toastBubble
        parent: terminalPage
        z: 1001
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(12, (terminalKeyboard.visible ? terminalKeyboard.y : terminalPage.height) - height - 12)
        implicitWidth: toastText.implicitWidth + 28
        implicitHeight: toastText.implicitHeight + 14
        radius: 18
        color: "#2A71D0"
        opacity: toastMessage !== "" ? 0.95 : 0
        visible: opacity > 0

        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on y { NumberAnimation { duration: 180 } }

        Text {
            id: toastText
            anchors.margins: 14
            anchors.centerIn: parent
            text: toastMessage
            color: "white"
            font.pixelSize: 12
            font.bold: true
        }
    }

    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: toastMessage = ""
    }

    Component.onCompleted: focusTerminalView()
    onVisibleChanged: {
        if (visible)
            focusTerminalView()
    }
    onKeyboardVisibleChanged: focusTerminalView()
}
