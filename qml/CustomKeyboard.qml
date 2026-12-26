import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl
import QtQuick.Layouts

Rectangle {
    id: keyboard
    width: parent ? parent.width : 720
    readonly property real preferredHeight: terminalMode ? 320 : 270
    height: Math.floor(Math.min(preferredHeight, parent ? parent.height * 0.52 : preferredHeight)
                       * (compact ? 0.84 : 1))
    color: "#1C1E26" // 深空灰背景
    radius: 0 // 贴底无需圆角，或仅上方圆角

    // 这是一个滑动弹出的面板，默认在屏幕底部下方
    y: visible ? parent.height - height : parent.height

    // --- 公共接口 ---
    property var target: null // 当前控制的输入框
    property var terminalTarget: null // 当前控制的终端后端
    property bool terminalMode: false // 切换 1:普通 / 2:终端 模式
    property bool compact: false
    property bool fastRepeat: false
    property bool showPreview: terminalMode // 是否显示按键气泡预览

    signal enterClicked() // 回车键被点击信号
    signal hideClicked()  // 收起键盘信号

    // --- 内部状态 ---
    property bool isUpper: false
    property bool isSym: false // 符号页
    property bool isSym2: false
    property bool isCtrl: false // Terminal Ctrl状态
    property bool isAlt: false  // Terminal Alt状态
    readonly property int layoutSpacing: height < 240 || width < 360 ? 2 : 4
    readonly property int layoutMargins: 4
    readonly property int extraRowCount: terminalMode ? 1 : 0
    readonly property real terminalRowHeight: terminalMode ? Math.min(44, Math.floor(height * 0.19)) : 0
    readonly property real mainRowHeight: Math.max(
        1,
        (height - (layoutMargins * 2) - (layoutSpacing * (3 + extraRowCount)) - terminalRowHeight) / 4
    )

    // 动画
    Behavior on y { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }

    // 防止点击穿透到下面
    MouseArea { 
        anchors.fill: parent
        preventStealing: true 
        onPressed: (mouse)=> mouse.accepted = true 
    }

    // =========================================================
    // 键盘布局数据定义
    // =========================================================
    
    // --- 字母模式 ---
    readonly property var row1: ["q","w","e","r","t","y","u","i","o","p"]
    readonly property var row2: ["a","s","d","f","g","h","j","k","l"]
    readonly property var row3: ["z","x","c","v","b","n","m"]

    // --- 符号模式 Page 1 (常用数字与标点) ---
    // 行1: 数字
    readonly property var sym1_row1: ["1","2","3","4","5","6","7","8","9","0"]
    // 行2: 常用符号
    readonly property var sym1_row2: ["-","/",":",";","(",")","$","&","@","\""]
    // 行3: 更多标点 (配合 Shift 位置)
    readonly property var sym1_row3: [".",",","?","!","'"]

    // --- 符号模式 Page 2 (更多符号 #+=) ---
    // 行1: 括号与数学
    readonly property var sym2_row1: ["[","]","{","}","#","%","^","*","+","="]
    // 行2: 特殊符号
    readonly property var sym2_row2: ["_","\\","|","~","<",">","€","£","¥","•"]
    // 行3: 其它
    readonly property var sym2_row3: [".",",","?","!","'"] // 保持常用标点方便输入

    // 终端专用行
    readonly property var termRow: ["Esc", "Tab", "Ctrl", "Alt", "←", "↑", "↓", "→"]

    ColumnLayout {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: keyboard.layoutMargins
        spacing: keyboard.layoutSpacing

        // ============================
        // 0. 终端功能键行 (仅 terminalMode 显示)
        // ============================
        RowLayout {
            visible: terminalMode
            Layout.fillWidth: true
            Layout.preferredHeight: keyboard.terminalRowHeight
            Layout.minimumHeight: keyboard.terminalRowHeight
            Layout.maximumHeight: keyboard.terminalRowHeight
            spacing: keyboard.layoutSpacing

            Repeater {
                model: termRow
                delegate: KeyButton {
                    text: modelData
                    repeat: index >= 4
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // 高亮 Ctrl/Alt 状态
                    highlighted: (text === "Ctrl" && isCtrl) || (text === "Alt" && isAlt)

                    onClicked: {
                        if (text === "Ctrl") isCtrl = !isCtrl
                        else if (text === "Alt") isAlt = !isAlt
                        else if (text === "Esc") handleSpecialKey(Qt.Key_Escape)
                        else if (text === "Tab") handleSpecialKey(Qt.Key_Tab)
                        else if (text === "←") handleSpecialKey(Qt.Key_Left)
                        else if (text === "→") handleSpecialKey(Qt.Key_Right)
                        else if (text === "↑") handleSpecialKey(Qt.Key_Up)
                        else if (text === "↓") handleSpecialKey(Qt.Key_Down)
                    }
                }
            }
        }

        // ============================
        // 1. 第一行 (数字/符号 或 QWERTY)
        // ============================
// ============================
        // 1. 第一行 (Row)
        // ============================
        Row {
            Layout.fillWidth: true
            Layout.preferredHeight: keyboard.mainRowHeight
            Layout.minimumHeight: keyboard.mainRowHeight
            Layout.maximumHeight: keyboard.mainRowHeight
            spacing: keyboard.layoutSpacing
            
            // 计算: (总宽 - 总间隙) / 数量
            property real keyWidth: (width - (spacing * (repeater1.count - 1))) / repeater1.count

            Repeater {
                id: repeater1
                model: isSym ? (isSym2 ? sym2_row1 : sym1_row1) : row1
                delegate: KeyButton { 
                    text: getKeyLabel(modelData) 
                    width: parent.keyWidth; height: parent.height
                    onClicked: insertText(text)
                }
            }
        }

        // ============================
        // 2. 第二行 (Row + Padding缩进)
        // ============================
        Row {
            Layout.fillWidth: true
            Layout.preferredHeight: keyboard.mainRowHeight
            Layout.minimumHeight: keyboard.mainRowHeight
            Layout.maximumHeight: keyboard.mainRowHeight
            spacing: keyboard.layoutSpacing
            
            // 使用 Padding 实现缩进，比 Item 占位更稳
            leftPadding: width * 0.03
            rightPadding: width * 0.03
            property real availableW: width - leftPadding - rightPadding
            property real keyWidth: (availableW - (spacing * (repeater2.count - 1))) / repeater2.count

            Repeater {
                id: repeater2
                model: isSym ? (isSym2 ? sym2_row2 : sym1_row2) : row2
                delegate: KeyButton { 
                    text: getKeyLabel(modelData) 
                    width: parent.keyWidth; height: parent.height
                    onClicked: insertText(text)
                }
            }
        }

        // ============================
        // 3. 第三行 (Row + 混合计算)
        // ============================
        Row {
            Layout.fillWidth: true
            Layout.preferredHeight: keyboard.mainRowHeight
            Layout.minimumHeight: keyboard.mainRowHeight
            Layout.maximumHeight: keyboard.mainRowHeight
            spacing: keyboard.layoutSpacing

            // 计算逻辑：
            // Shift(1.5) + 中间N个(1.0) + Backspace(1.5)
            // 总权重 = 1.5 + N + 1.5 = N + 3
            // 总间隙 = (N + 2个按键) - 1 = N + 1
            
            property int middleCount: repeater3.count
            property real totalWeight: 1.5 + middleCount + 1.5
            property real totalSpacing: spacing * (middleCount + 1)
            
            // 基础单位宽度 (权重为1的宽度)
            property real unitWidth: (width - totalSpacing) / totalWeight

            // 1. Shift 键 (宽 1.5)
            KeyButton {
                width: parent.unitWidth * 1.5
                height: parent.height
                
                iconSource: !isSym ? (isUpper ? "qrc:/MyDesktop/Backend/assets/shift-filled.svg" : "qrc:/MyDesktop/Backend/assets/shift.svg") : ""
                text: isSym ? (isSym2 ? "123" : "#+=") : "" 
                highlighted: !isSym && isUpper
                
                onClicked: {
                    if (isSym) isSym2 = !isSym2
                    else isUpper = !isUpper
                }
            }

            // 2. 中间字母 (宽 1.0)
            Repeater {
                id: repeater3
                model: isSym ? (isSym2 ? sym2_row3 : sym1_row3) : row3
                delegate: KeyButton { 
                    text: getKeyLabel(modelData) 
                    width: parent.unitWidth // * 1.0
                    height: parent.height
                    onClicked: insertText(text)
                }
            }

            // 3. Backspace 键 (宽 1.5)
            KeyButton {
                width: parent.unitWidth * 1.5
                height: parent.height
                iconSource: "qrc:/MyDesktop/Backend/assets/backspace.svg"
                text: "←"
                repeat: true 
                onClicked: {
                    if (terminalMode && terminalTarget) {
                        sendTerminalKey(Qt.Key_Backspace)
                    } else if (target && target.text.length > 0) {
                        var p = target.cursorPosition
                        if (target.selectionStart !== target.selectionEnd)
                            target.remove(target.selectionStart, target.selectionEnd)
                        else if (p > 0)
                            target.remove(p - 1, p)
                    }
                }
            }
        }

        // ============================
        // 4. 第四行 (Row + 混合计算)
        // ============================
        Row {
            Layout.fillWidth: true
            Layout.preferredHeight: keyboard.mainRowHeight
            Layout.minimumHeight: keyboard.mainRowHeight
            Layout.maximumHeight: keyboard.mainRowHeight
            spacing: keyboard.layoutSpacing

            // 布局：Switch(1.5) - Comma(1) - Space(4) - Dot(1) - Enter(1.5)
            // 总权重 = 1.5 + 1 + 4 + 1 + 1.5 = 9.0
            // 元素数量 = 5，间隙数量 = 4
            
            property real totalWeight: 9.0
            property real unitWidth: (width - (spacing * 4)) / totalWeight

            // 1. Switch
            KeyButton {
                width: parent.unitWidth * 1.5; height: parent.height
                text: isSym ? "ABC" : "?123"
                onClicked: { isSym = !isSym; isSym2 = false }
            }

            // 2. Comma
            KeyButton {
                width: parent.unitWidth * 1.0; height: parent.height
                text: ","
                onClicked: insertText(",")
            }

            // 3. Space
            KeyButton {
                width: parent.unitWidth * 4.0; height: parent.height
                text: "Space"
                onClicked: insertText(" ")
            }

            // 4. Dot
            KeyButton {
                width: parent.unitWidth * 1.0; height: parent.height
                text: "."
                onClicked: insertText(".")
            }

            // 5. Enter
            KeyButton {
                width: parent.unitWidth * 1.5; height: parent.height
                text: terminalMode ? "Enter" : "Done"
                primary: true
                onClicked: {
                    enterClicked()
                    if (!terminalMode) {
                        keyboard.visible = false
                        if (target) target.focus = false
                    } else {
                        sendTerminalKey(Qt.Key_Return)
                    }
                }
            }
        }
    }

    // Only one key may repeat. Fire once on contact, then pause before repeating.
    property Item repeatKey: null
    property Item previewKey: null
    property string previewText: ""
    property point previewPosition

    function dismissPreview() {
        previewHold.stop()
        previewKey = null
        previewText = ""
    }
    function previewPress(key) {
        if (!terminalMode || !showPreview || !visible)
            return
        previewHold.stop()
        previewKey = key
        // Take a snapshot. Switching symbol pages can destroy the pressed delegate.
        previewText = key.iconSource ? (key.repeat ? "⌫" : "⇧") : key.text
        previewPosition = key.mapToItem(keyboard, key.width / 2, 0)
    }
    onShowPreviewChanged: if (!showPreview) dismissPreview()
    onWidthChanged: dismissPreview()
    onHeightChanged: dismissPreview()
    Timer {
        id: previewHold
        // Keep quick taps visible without deferring text entry or queuing old previews.
        interval: 115
        onTriggered: keyboard.dismissPreview()
    }
    Timer {
        id: repeatTimer
        onTriggered: {
            if (keyboard.visible && keyboard.repeatKey && keyboard.repeatKey.down) {
                keyboard.repeatKey.triggerKey()
                interval = keyboard.fastRepeat ? 44 : 80
                restart()
            }
        }
    }
    Timer {
        id: focusRestorer
        interval: 1
        onTriggered: {
            if (keyboard.visible && keyboard.target)
                keyboard.target.forceActiveFocus()
        }
    }
    onVisibleChanged: {
        if (!visible) {
            repeatTimer.stop()
            repeatKey = null
            dismissPreview()
            clearTerminalModifiers()
        }
    }
    Rectangle {
        id: preview
        objectName: "keyPreview"
        // Use the page's local coordinate system, including its display rotation.
        parent: keyboard.parent
        z: keyboard.z + 4
        visible: keyboard.visible && keyboard.showPreview && keyboard.terminalMode && !!keyboard.previewText
        width: Math.min(parent.width - 8, keyboard.previewText.length > 1 ? 72 : 54)
        height: Math.min(58, Math.max(42, keyboard.mainRowHeight + 2))
        x: Math.max(4, Math.min(parent.width - width - 4, keyboard.x + keyboard.previewPosition.x - width / 2))
        y: Math.max(4, keyboard.y + keyboard.previewPosition.y - height - 8)
        radius: 12
        color: "#e4ecf6"
        border.color: "#ffffff"
        Text {
            anchors.fill: parent
            anchors.margins: 4
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: keyboard.previewText
            textFormat: Text.PlainText
            color: "#101820"
            font.weight: Font.DemiBold
            font.pixelSize: text.length > 1 ? 18 : 31
            fontSizeMode: Text.Fit
            minimumPixelSize: 12
        }
    }

    component KeyButton : Rectangle {
        id: keyBtnRoot

        property string text: ""
        property string iconSource: ""
        property bool highlighted: false
        property bool primary: false
        property bool repeat: false
        readonly property bool down: inputHandler.pressed
        implicitWidth: 40
        implicitHeight: 40

        signal clicked()

        color: down ? "#596D85" : primary ? "#2979FF" : highlighted ? "#315179" : "#2D2D2D"
        radius: 6

        Text {
            anchors.centerIn: parent
            width: Math.max(1, parent.width - 4)
            horizontalAlignment: Text.AlignHCenter
            text: keyBtnRoot.text
            textFormat: Text.PlainText
            color: "white"
            font.pixelSize: Math.max(11, Math.min(18, parent.height * 0.51))
            minimumPixelSize: 9
            fontSizeMode: Text.HorizontalFit
            visible: keyBtnRoot.iconSource === ""
        }
        IconImage {
            anchors.centerIn: parent
            source: keyBtnRoot.iconSource
            sourceSize: Qt.size(24, 24)
            width: Math.min(24, parent.height - 4)
            height: width
            color: "white"
            visible: keyBtnRoot.iconSource !== ""
        }
        TapHandler {
            id: inputHandler
            margin: keyboard.layoutSpacing / 2
            gesturePolicy: keyBtnRoot.repeat ? TapHandler.WithinBounds : TapHandler.ReleaseWithinBounds
            onTapped: {
                if (!keyBtnRoot.repeat)
                    keyBtnRoot.triggerKey()
            }
            onPressedChanged: {
                if (!pressed) {
                    if (keyboard.repeatKey === keyBtnRoot) {
                        repeatTimer.stop()
                        keyboard.repeatKey = null
                    }
                    if (keyboard.previewKey === keyBtnRoot)
                        previewHold.restart()
                } else {
                    keyboard.previewPress(keyBtnRoot)
                    if (keyBtnRoot.repeat) {
                        keyboard.repeatKey = keyBtnRoot
                        keyBtnRoot.triggerKey()
                        repeatTimer.interval = 390
                        repeatTimer.restart()
                    }
                }
            }
        }
        function triggerKey() {
            clicked()
            if (keyboard.target)
                focusRestorer.restart()
        }
    }

    // --- 逻辑函数 ---
    function getKeyLabel(charKey) {
        if (isSym) return charKey
        return isUpper ? charKey.toUpperCase() : charKey
    }

    function insertText(str) {
        if (terminalMode && terminalTarget) {
            var modifiers = terminalModifiers()
            if (modifiers !== 0) terminalTarget.sendCharacter(str, modifiers)
            else terminalTarget.sendText(str)
            clearTerminalModifiers()
            return
        }

        if (!target) return
        if (target.selectionStart !== target.selectionEnd)
            target.remove(target.selectionStart, target.selectionEnd)
        const p = target.cursorPosition
        target.insert(p, str)
        target.cursorPosition = p + str.length
    }

    function moveCursor(offset) {
        if (!target) return
        var newPos = target.cursorPosition + offset
        if (newPos >= 0 && newPos <= target.text.length) {
            target.cursorPosition = newPos
        }
    }

    function handleSpecialKey(key) {
        if (terminalMode && terminalTarget) {
            sendTerminalKey(key)
        } else {
            // 对于普通 TextField，很难模拟特殊键信号
            console.log("Special Key:", key)
        }
    }

    function terminalModifiers() {
        var modifiers = 0
        if (isCtrl) modifiers |= Qt.ControlModifier
        if (isAlt) modifiers |= Qt.AltModifier
        return modifiers
    }

    function clearTerminalModifiers() {
        isCtrl = false
        isAlt = false
    }

    function sendTerminalKey(key) {
        if (!terminalTarget) return
        terminalTarget.sendKey(key, terminalModifiers())
        clearTerminalModifiers()
    }
}
