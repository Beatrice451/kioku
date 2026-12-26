import QtQuick
import "Blocks.js" as Blocks

Item {
    id: graph
    required property string kana
    required property string pitch
    required property color ink
    required property color accent
    readonly property var pattern: Blocks.pitchPattern(kana, pitch.trim())
    readonly property int count: pattern.length
    readonly property real cell: Math.min(37, (width - 40) / Math.max(1, count))
    visible: count > 0 && cell >= 17
    implicitHeight: visible ? 53 : 0
    Row {
        anchors.centerIn: parent
        Repeater {
            model: graph.pattern
            Item {
                required property int index
                required property var modelData
                width: graph.cell
                height: 50
                readonly property bool last: index === graph.count - 1
                readonly property real level: modelData.high ? 5 : 21
                Rectangle {
                    visible: !parent.last
                    x: parent.width / 2
                    y: parent.level - 1
                    width: Math.hypot(parent.width, dy)
                    height: 2
                    readonly property real dy: parent.last ? 0 :
                        (graph.pattern[parent.index + 1]?.high ? 5 : 21) - parent.level
                    transformOrigin: Item.Left
                    rotation: Math.atan2(dy, parent.width) * 180 / Math.PI
                    color: graph.accent
                    opacity: parent.index === graph.count - 2 ? 0.45 : 1
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.level - 4
                    width: 8
                    height: 8
                    radius: 4
                    color: parent.last ? "transparent" : graph.accent
                    border.color: graph.accent
                }
                Text {
                    y: 27
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: parent.modelData.text
                    font.pixelSize: 16
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 8
                    color: graph.ink
                    opacity: parent.last ? 0.55 : 1
                }
            }
        }
        Text {
            width: 39
            height: 50
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: "[" + graph.pitch.trim() + "]"
            color: graph.accent
            font.pixelSize: 14
        }
    }
}
