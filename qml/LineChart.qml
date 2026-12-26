import QtQuick
import QtQuick.Layouts

Item {
    id: root
    
    property string chartTitle: "" 
    property var datasets: []      
    property double fixedMax: -1   
    property string suffix: ""     
    property bool showLegend: true
    required property var appearance
    readonly property color gridColor: appearance.track
    onGridColorChanged: canvas.requestPaint()
    required property var plan
    required property string reading
    readonly property bool compact: plan.compact

    property double _currentMaxY: 100 

    Behavior on _currentMaxY {
        enabled: GraphicsInfo.api !== GraphicsInfo.Software
        NumberAnimation { 
            duration: 300 
            easing.type: Easing.OutCubic 
        }
    }

    onDatasetsChanged: {
        calculateMax();
        canvas.requestPaint(); 
    }

    on_CurrentMaxYChanged: canvas.requestPaint()

    function calculateMax() {
        if (!root.datasets || root.datasets.length === 0) return;

        var globalMax = 0;
        if (root.fixedMax > 0) {
            globalMax = root.fixedMax;
        } else {
            for (var d = 0; d < root.datasets.length; d++) {
                var vals = root.datasets[d].values;
                if (!vals) continue;
                for (var i = 0; i < vals.length; i++) {
                    if (vals[i] > globalMax) globalMax = vals[i];
                }
            }
            if (globalMax === 0) globalMax = 10;
            globalMax = globalMax * 1.1; 
        }
        
        // 更新目标值，如果值变了，Behavior 会自动开启动画
        root._currentMaxY = globalMax;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            
            Canvas {
                id: canvas
                visible: !root.plan.summary
                anchors.fill: parent
                anchors.topMargin: root.plan.summary ? 0 : (root.compact ? 18 : 38) * root.appearance.fontScale
                anchors.bottomMargin: root.compact ? 2 : 14 * root.appearance.fontScale
                
                onVisibleChanged: if (visible) requestPaint()
                onWidthChanged: if (visible) requestPaint()
                onHeightChanged: if (visible) requestPaint()
                renderTarget: Canvas.Image
                renderStrategy: Canvas.Threaded

                onPaint: {
                    var ctx = getContext("2d");
                    var w = width;
                    var h = height;
                    
                    ctx.clearRect(0, 0, w, h);

                    if (!root.datasets || root.datasets.length === 0) return;

                    // 使用 _currentMaxY 进行绘图
                    var drawMax = root._currentMaxY;

                    // --- 绘制网格 ---
                    ctx.strokeStyle = root.gridColor;
                    ctx.lineWidth = 1;
                    ctx.beginPath();
                    
                    ctx.moveTo(0, 0); ctx.lineTo(w, 0);
                    ctx.moveTo(0, h * 0.33); ctx.lineTo(w, h * 0.33);
                    ctx.moveTo(0, h * 0.66); ctx.lineTo(w, h * 0.66);
                    ctx.moveTo(0, h); ctx.lineTo(w, h);
                    ctx.stroke();

                    // --- 绘制曲线 ---
                    function getY(val) { return h - 2 - Math.max(0, Math.min(1,val/drawMax))*Math.max(0,h-4); }

                    for (var k = 0; k < root.datasets.length; k++) {
                        var series = root.datasets[k];
                        var data = series.values;
                        var color = series.color;

                        if (!data || !data.length) continue;
                        if (data.length === 1) {
                            ctx.beginPath();
                            ctx.arc(w - 3, getY(data[0]), 2, 0, Math.PI * 2);
                            ctx.fillStyle = color;
                            ctx.fill();
                            continue;
                        }

                        var stepX = w / (data.length - 1);

                        // 填充
                        ctx.save(); 
                        ctx.beginPath();
                        ctx.moveTo(0, getY(data[0]));
                        for (var i = 1; i < data.length; i++) {
                            ctx.lineTo(i * stepX, getY(data[i]));
                        }
                        ctx.lineTo((data.length - 1) * stepX, h);
                        ctx.lineTo(0, h);
                        ctx.closePath();
                        ctx.globalAlpha = 0.2; 
                        ctx.fillStyle = color;
                        ctx.fill();
                        ctx.restore();

                        // 描边
                        ctx.beginPath();
                        ctx.moveTo(0, getY(data[0]));
                        for (var i = 1; i < data.length; i++) {
                            ctx.lineTo(i * stepX, getY(data[i]));
                        }
                        ctx.lineJoin = "round";
                        ctx.lineCap = "round";
                        ctx.strokeStyle = color;
                        ctx.lineWidth = 2;
                        ctx.stroke();
                    }
                }
            }

            // --- 覆盖层信息 ---
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                y: root.plan.summary ? (parent.height-height)/2 : 0
                height: root.plan.summary ? parent.height : 16 * root.appearance.fontScale
                spacing: 4
                Text {
                    visible: root.plan.labels
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: root.chartTitle
                    color: root.appearance.muted
                    font.family: root.appearance.fontFamily
                    font.pixelSize: 12 * root.appearance.fontScale
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 7
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    visible: root.plan.values
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: root.width * (root.plan.labels ? .66 : 1)
                    elide: Text.ElideRight
                    text: root.reading
                    color: root.datasets[0]?.color ?? "white"
                    font.family: root.appearance.fontFamily
                    font.pixelSize: 12 * root.appearance.fontScale
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 6
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Text {
                anchors.left: parent.left
                anchors.bottom: canvas.top 
                anchors.bottomMargin: 2 
                visible: !root.compact
                width: parent.width
                elide: Text.ElideRight
                text: "Max: " + (root.fixedMax > 0 ? root.fixedMax : root._currentMaxY.toFixed(1)) + root.suffix
                color: root.appearance.muted
                opacity: .65
                font.family: root.appearance.fontFamily
                font.pixelSize: 10 * root.appearance.fontScale
            }
            
            Text {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                visible: !root.compact
                text: "0"
                color: root.appearance.muted
                opacity: .65
                font.family: root.appearance.fontFamily
                font.pixelSize: 10 * root.appearance.fontScale
            }
        }

        Row {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 5
            Layout.topMargin: 0
            spacing: 20
            visible: !root.compact && root.showLegend && root.datasets.length > 1
            Repeater {
                model: root.datasets
                Row {
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle { width: 10; height: 10; radius: 2; color: modelData.color; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: modelData.label
                        color: root.appearance.muted
                        font.family: root.appearance.fontFamily
                        font.pixelSize: 11 * root.appearance.fontScale
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}