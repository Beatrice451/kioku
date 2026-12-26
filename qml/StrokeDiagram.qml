import QtQuick

Canvas {
    id: board

    required property var strokes
    required property color ink
    required property color accent
    property real speed: 1
    property real progress: 0
    property bool playing: false
    readonly property int count: strokes.length
    readonly property int current: Math.ceil(progress)
    property var lines: []
    property Path sampler: Path {
        PathSvg { id: curve }
    }

    // Sample the original KanjiVG Béziers once, then reveal a stroke at a time.
    function prepare() {
        playing = false;
        progress = 0;
        const result = [];
        for (const d of strokes) {
            curve.path = d;
            const points = [];
            for (let i = 0; i <= 96; i++)
                points.push(sampler.pointAtPercent(i / 96));
            result.push(points);
        }
        lines = result;
        requestPaint();
    }
    function toggle() {
        if (progress >= count)
            progress = 0;
        playing = !playing;
    }
    function step(delta) {
        playing = false;
        progress = Math.max(0, Math.min(count, delta > 0 ? Math.floor(progress) + 1 : Math.ceil(progress) - 1));
    }
    function reset() {
        playing = false;
        progress = 0;
    }
    Component.onCompleted: prepare()
    onStrokesChanged: Qt.callLater(prepare)
    onVisibleChanged: if (!visible) playing = false
    onProgressChanged: requestPaint()
    onInkChanged: requestPaint()
    onAccentChanged: requestPaint()
    FrameAnimation {
        running: board.visible && board.playing
        onTriggered: {
            board.progress = Math.min(board.count, board.progress + Math.min(frameTime, 0.06) * board.speed / 0.72);
            if (board.progress >= board.count)
                board.playing = false;
        }
    }
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.scale(width / 109, height / 109);
        ctx.strokeStyle = Qt.alpha(ink, 0.12);
        ctx.lineWidth = 0.55;
        ctx.beginPath();
        ctx.moveTo(54.5, 0);
        ctx.lineTo(54.5, 109);
        ctx.moveTo(0, 54.5);
        ctx.lineTo(109, 54.5);
        ctx.stroke();
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        ctx.lineWidth = 3.5;
        for (let i = 0; i < lines.length; i++) {
            const points = lines[i];
            const amount = Math.max(0, Math.min(1, (progress - i) * 1.24));
            for (let pass = 0; pass < 2; pass++) {
                if (pass && !amount)
                    break;
                ctx.strokeStyle = !pass ? Qt.alpha(ink, 0.16) : i === current - 1 ? accent : ink;
                ctx.beginPath();
                ctx.moveTo(points[0].x, points[0].y);
                const end = Math.round((points.length - 1) * (pass ? amount : 1));
                for (let j = 1; j <= end; j++)
                    ctx.lineTo(points[j].x, points[j].y);
                ctx.stroke();
            }
        }
    }
}
