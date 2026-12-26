import "Blocks.js" as Blocks
import QtQuick

Column {
    id: ruby
    property string base: ""
    property string reading: ""
    property color ink: "#eeeaf5"
    property color accent: "#c7b9fc"
    property string family: "Noto Sans CJK JP"
    property int weight: 400
    property int alignment: Text.AlignHCenter
    property int size: 52
    property var groups: reading.includes("|") || /^\d+:/.test(reading) ? Blocks.groupRuby(base, reading) : []
    property bool segmented: groups.length > 0
    property int rubySize: Math.max(12, Math.round(size * .39))
    property bool fits: segmented && runs.implicitWidth <= width
    Row {
        id: runs
        visible: ruby.fits
        x: ruby.alignment === Text.AlignLeft ? 0 : (ruby.width - width) / (ruby.alignment === Text.AlignRight ? 1 : 2)
        Repeater {
            model: ruby.groups
            Column {
                required property int index
                required property var modelData
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: font.pixelSize * 1.45
                    text: modelData.reading || "　"
                    textFormat: Text.PlainText
                    color: ruby.accent
                    font.family: ruby.family
                    font.weight: ruby.weight
                    font.pixelSize: ruby.rubySize
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.base
                    textFormat: Text.PlainText
                    color: ruby.ink
                    font.family: ruby.family
                    font.weight: ruby.weight
                    font.pixelSize: ruby.size
                }
            }
        }
    }
    Repeater {
        model: ruby.fits ? [] : [ruby.reading.split("|").map(p => p.replace(/^\d+:/, "")).join(""), ruby.base]
        Text {
            required property string modelData
            required property int index
            width: ruby.width
            text: modelData
            visible: text.length > 0
            textFormat: Text.PlainText
            horizontalAlignment: ruby.alignment
            wrapMode: Text.Wrap
            color: index === 0 ? ruby.accent : ruby.ink
            font.family: ruby.family
            font.weight: ruby.weight
            font.pixelSize: index === 0 ? ruby.rubySize : ruby.size
        }
    }
}
