import QtQuick

Item {
    id: view
    property alias source: picture.source
    property var masks: []
    property bool editing: false
    property bool hideOthers: false
    property bool revealed: false
    property int target: 0
    property int selected: -1
    property int tool: 0
    property color accent
    property color cover
    property var draft: []
    signal drawn(var points)
    signal picked(int index)
    signal enlarge()
    function clear() { draft = [] }
    function finish() {
        if (draft.length >= 3) drawn(draft)
        clear()
    }
    Image {
        id: picture
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    // Normalized coordinates are relative to the image, never its letterbox.
    Canvas {
        id: paint
        width: picture.paintedWidth
        height: picture.paintedHeight
        anchors.centerIn: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: view
            function onMasksChanged() { paint.requestPaint() }
            function onDraftChanged() { paint.requestPaint() }
            function onSelectedChanged() { paint.requestPaint() }
            function onTargetChanged() { paint.requestPaint() }
            function onRevealedChanged() { paint.requestPaint() }
            function onHideOthersChanged() { paint.requestPaint() }
            function onAccentChanged() { paint.requestPaint() }
            function onCoverChanged() { paint.requestPaint() }
        }
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0,0,width,height)
            function path(points,stroke,fill,close) {
                if (!points.length) return
                ctx.beginPath()
                for (let i=0;i<points.length;i++) {
                    const x=points[i].x*width,y=points[i].y*height
                    if (!i) ctx.moveTo(x,y)
                    else ctx.lineTo(x,y)
                }
                if (close) ctx.closePath()
                if (fill) {ctx.fillStyle=fill;ctx.fill()}
                ctx.lineWidth=2
                ctx.strokeStyle=stroke
                ctx.stroke()
            }
            for (let i=0;i<view.masks.length;i++) {
                const m=view.masks[i]
                const current=view.editing ? view.selected===i : view.target===m.group
                if (!view.editing && (!view.target || (!current && !view.hideOthers))) continue
                const color=current ? view.accent : view.cover
                path(m.points,color,view.editing ? Qt.alpha(color,.36) : current && view.revealed ? null : color,true)
                if (view.editing || (current && !view.revealed)) {
                    ctx.fillStyle=Qt.hsla(color.hslHue,0,color.hslLightness>.5 ? .08 : .96,1)
                    ctx.font="bold 13px sans-serif"
                    ctx.fillText(view.editing ? String(m.group) : "?",m.points[0].x*width+4,m.points[0].y*height+14)
                }
            }
            path(view.draft,view.accent,Qt.alpha(view.accent,.25),view.tool!==1)
            for (const p of view.draft) {
                ctx.fillStyle=view.accent
                ctx.fillRect(p.x*width-3,p.y*height-3,6,6)
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: view.editing ? Qt.CrossCursor : Qt.PointingHandCursor
            property var start
            function point(mouse) {
                return {x:Math.min(1,Math.max(0,mouse.x/width)), y:Math.min(1,Math.max(0,mouse.y/height))}
            }
            onPressed: mouse => {
                start=point(mouse)
                if (view.editing && view.tool===1 && view.draft.length<128)
                    view.draft=view.draft.concat([start])
            }
            onPositionChanged: mouse => {
                if (!pressed || !view.editing || view.tool===1) return
                const end=point(mouse)
                view.draft=[start,{x:end.x,y:start.y},end,{x:start.x,y:end.y}]
            }
            onCanceled: if (view.tool!==1) view.clear()
            onReleased: mouse => {
                if (!view.editing) { view.enlarge(); return }
                if (view.tool===1) return
                const end=point(mouse)
                if (Math.abs(end.x-start.x)*width>=5 && Math.abs(end.y-start.y)*height>=5)
                    view.finish()
                else {
                    view.clear()
                    for (let i=view.masks.length-1;i>=0;i--) {
                        const pts=view.masks[i].points
                        let inside=false
                        for (let j=0,k=pts.length-1;j<pts.length;k=j++) {
                            const a=pts[j],b=pts[k]
                            if ((a.y>end.y)!==(b.y>end.y) && end.x<(b.x-a.x)*(end.y-a.y)/(b.y-a.y)+a.x)
                                inside=!inside
                        }
                        if (inside) { view.picked(i); break }
                    }
                }
            }
        }
    }
}
