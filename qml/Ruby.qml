import QtQuick

Column {
    id: ruby
    property string base: ""
    property string reading: ""
    property color ink: "#eeeaf5"
    property color accent: "#c7b9fc"
    property int size: 52
    property var groups: reading.split("|")
    property var characters: Array.from(base)
    property bool segmented: groups.length > 1 && groups.length === characters.length
    property int rubySize: Math.max(12, Math.round(size * .39))
    property bool fits: segmented && runs.implicitWidth <= width
    Row {
        id: runs
        visible: ruby.fits
        anchors.horizontalCenter: parent.horizontalCenter
        Repeater {
            model: ruby.segmented ? ruby.characters : []
            Column {
                required property int index
                required property string modelData
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: font.pixelSize * 1.45
                    text: ruby.groups[index] || "　"
                    textFormat: Text.PlainText
                    color: ruby.accent
                    font.family: "Noto Sans CJK JP"
                    font.pixelSize: ruby.rubySize
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData
                    textFormat: Text.PlainText
                    color: ruby.ink
                    font.family: "Noto Sans CJK JP"
                    font.pixelSize: ruby.size
                }
            }
        }
    }
    Repeater {
        model: ruby.fits ? [] : [ruby.reading.replace(/\|/g, ""), ruby.base]
        Text {
            required property string modelData
            required property int index
            width: ruby.width
            text: modelData
            visible: text.length > 0
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: index === 0 ? ruby.accent : ruby.ink
            font.family: "Noto Sans CJK JP"
            font.pixelSize: index === 0 ? ruby.rubySize : ruby.size
        }
    }
}
