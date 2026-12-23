import "Blocks.js" as Blocks
import QtQuick.Dialogs
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

ApplicationWindow {
    id: w
    visible: true
    width: 1140
    height: 760
    minimumWidth: 520
    minimumHeight: 520
    title: db.demo ? "Kioku — Demo" : "Kioku"
    readonly property var theme: JSON.parse(backend.schemeJson || "{}")
    component ThemeFade: ColorAnimation {
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.34, 0.88, 0.34, 1, 1, 1]
    }
    readonly property color targetSurface: theme.surface || "#121116"
    readonly property bool lightMode: targetSurface.hslLightness > 0.5
    property color surfaceColor: targetSurface
    Behavior on surfaceColor { ThemeFade {} }
    property color panel: theme.surfaceContainer || "#201f27"
    Behavior on panel { ThemeFade {} }
    property color railColor: theme.surfaceContainerLow || "#1a191f"
    Behavior on railColor { ThemeFade {} }
    property color inputColor: theme.surfaceContainerLowest || "#16151c"
    Behavior on inputColor { ThemeFade {} }
    property color raisedColor: theme.surfaceContainerHigh || "#302a40"
    Behavior on raisedColor { ThemeFade {} }
    property color controlColor: theme.surfaceContainerHighest || "#34303e"
    Behavior on controlColor { ThemeFade {} }
    property color fg: theme.onSurface || "#eeeaf5"
    Behavior on fg { ThemeFade {} }
    property color dim: theme.onSurfaceVariant || "#aaa5b8"
    Behavior on dim { ThemeFade {} }
    property color accentColor: theme.primary || "#c7b9fc"
    Behavior on accentColor { ThemeFade {} }
    property color onAccent: theme.onPrimary || "#271f3e"
    Behavior on onAccent { ThemeFade {} }
    property color selectionColor: theme.primaryContainer || "#403653"
    Behavior on selectionColor { ThemeFade {} }
    property color selectionInk: theme.onPrimaryContainer || "#eeeaf5"
    Behavior on selectionInk { ThemeFade {} }
    property color edgeColor: theme.outlineVariant || "#474052"
    Behavior on edgeColor { ThemeFade {} }

    function activityColor(n) {
        return Qt.tint(controlColor, Qt.alpha(accentColor, Math.min(1, n / 30)));
    }
    color: w.surfaceColor
    FontLoader {
        id: face
        source: "../fonts/Manrope.ttf"
    }
    font.family: face.name
    font.variableAxes: ({
            "wght": 530
        })
    palette.window: panel
    palette.text: fg
    palette.windowText: fg
    palette.base: w.inputColor
    palette.button: w.controlColor
    palette.buttonText: fg
    palette.highlight: w.selectionColor
    palette.highlightedText: w.selectionInk
    property color newTone: lightMode ? "#294d85" : "#aabffe"
    property color learnTone: lightMode ? "#86264c" : "#efb1c6"
    property color reviewTone: lightMode ? "#095946" : "#99d8c6"
    property color hardTone: lightMode ? "#79420b" : "#f6c593"
    property color easyTone: lightMode ? "#543988" : "#c7b9fc"
    Behavior on newTone { ThemeFade {} }
    Behavior on learnTone { ThemeFade {} }
    Behavior on reviewTone { ThemeFade {} }
    Behavior on hardTone { ThemeFade {} }
    Behavior on easyTone { ThemeFade {} }
    readonly property var tones: [newTone, learnTone, reviewTone]
    readonly property var ratingTones: [learnTone, hardTone, reviewTone, easyTone]
    function toneBackground(tone) {
        return Qt.tint(panel, Qt.alpha(tone, 0.14));
    }
    property var db: ({
            cards: [],
            decks: [],
            days: Array(91).fill(0),
            ratings: [],
            left: 0
        })
    property int page: 0
    property int statsDeck: 0
    property double shownAt: 0
    property bool zen: false
    property bool wide: width >= 900
    property bool expanded: !!db.expanded && wide
    property bool narrowMenu: false
    property int selected: 0
    property var queue: []
    property var card: queue[0] || ({})
    property bool revealed: false
    property var times: []
    property int done: 0
    readonly property var bindings: db.shortcuts || []
    property bool modal: keyDialog.visible || editor.opened || dialog.opened || jobs.visible || wizard.visible || restorePicker.visible || importPicker.visible
    property var today: db.days[90]
    property int requestId: 0
    property int offset: 0
    property bool loading: false
    property bool initialized: false
    property bool filtered: false
    property string tagFilter: ""
    readonly property var tagPaths: ["All tags"].concat(db.tags || [])
    readonly property int remaining: db.remaining || 0
    function payload(q) {
        q.view = page === 1 ? "browse" : page === 4 ? "review" : "summary";
        q.selected = selected;
        q.statsDeck = page === 2 ? statsDeck : 0;
        q.offset = offset;
        if (page === 1 || filtered) {
            q.tag = tagFilter;
            q.search = search.text;
        }
        return JSON.stringify(q);
    }
    function refresh() {
        debounce.stop();
        loading = true;
        backend.submit(++requestId, payload({
            op: "list"
        }));
    }
    function filterChanged() {
        if (page !== 1)
            return;
        offset = 0;
        requestId++;
        loading = true;
        debounce.restart();
    }
    onTagFilterChanged: filterChanged()
    onSelectedChanged: filterChanged()
    Timer {
        id: debounce
        interval: 165
        onTriggered: refresh()
    }
    Connections {
        target: backend
        function onCompleted(token, output) {
            if (token !== requestId)
                return;
            loading = false;
            if (!applyResult(JSON.parse(output)))
                return;
            if (page === 4)
                nextCard();
            if (page === 1)
                matchesList.positionViewAtBeginning();
            if (!initialized) {
                initialized = true;
                demoView();
            }
        }
    }
    function pending(id) {
        let row = id ? deckMap[id] : db;
        let counts = row && row.counts ? row.counts : [0, 0, 0];
        return counts[1] + Math.min(counts[2], db.reviewLeft || 0) + Math.min(counts[0], db.left);
    }
    property var labels: ["Home", "Browse", "Statistics", "Settings", "Review"]
    function call(q) {
        requestId++;
        loading = false;
        debounce.stop();
        return applyResult(JSON.parse(backend.request(payload(q))));
    }
    function applyResult(r) {
        if (r.error) {
            notice(r.error);
            return false;
        }

        if (r.times)
            times = r.times;
        else
            db = r;
        return true;
    }
    function notice(s) {
        msg.text = s;
        toast.open();
        delay.restart();
    }
    function deckName(id) {
        return (db.decks.find(d => d.id === id) || {
                name: "All decks"
            }).name;
    }
    property var folded: []
    readonly property var deckMap: {
        let map = {};
        for (let d of db.decks)
            map[d.id] = d;
        return map;
    }
    function containsDeck(id, child) {
        return !id || child === id || (deckMap[child] && deckMap[child].ancestors.includes(id));
    }
    function navigate(i) {
        audio.stop();
        page = i;
        zen = false;
        narrowMenu = false;
        selected = 0;
        filtered = false;
        offset = 0;
        tagFilter = "";
        search.clear();
        refresh();
    }
    function start(id, bySearch = false) {
        filtered = bySearch;
        page = 4;
        selected = id;
        done = 0;
        revealed = false;
        queue = [];
        if (db.demo && initialPage === "smoke") {
            call({
                op: "list"
            });
            nextCard();
        } else
            refresh();
    }
    function nextCard() {
        audio.stop();
        revealed = false;
        queue = db.cards;
        shownAt = Date.now();
        appear.restart();
        if (db.demo && initialPage === "review" && !reviewShot) {
            reviewShot = true;
            flip();
        }
    }
    property bool reviewShot: false
    readonly property bool keyboardTestReady: db.demo === true && initialPage === "keyboard" && page === 4 && queue.length > 0 && !loading
    function flip() {
        if (!revealed && queue.length && call({
            op: "preview",
            id: card.id
        })) {
            revealed = true;
            appear.restart();
            play();
        }
    }
    function play() {
        if (card.audio) {
            let local = card.audio.startsWith("media/") ? db.dataRoot + "/" + card.audio : card.audio;
            audio.source = fileUrl(local);
            audio.play();
        }
    }
    function rate(i) {
        if (revealed && call({
            op: "rate",
            id: card.id,
            revision: card.revision,
            elapsed: Math.max(0, Date.now() - shownAt),
            rating: i
        })) {
            done++;
            nextCard();
        }
    }
    function undo() {
        if (done && call({
            op: "undo",
            review: db.undo
        })) {
            done--;
            nextCard();
        }
    }
    function edit(c, id) {
        if (!db.decks.length) {
            deckDialog(0);
            return;
        }
        editor.note = c.note || 0;
        editor.stamp = c.stamp || "";
        deckBox.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === (c.deck || id)));
        typeBox.currentIndex = Math.max(0, typeBox.find(c.kind || "Vocabulary"));
        for (let i = 0; i < fields.count; i++)
            fields.itemAt(i).text = c[editor.keys[i]] || "";
        both.checked = false;
        editor.open();
        fields.itemAt(0).forceActiveFocus();
    }
    function deckDialog(id) {
        dialog.did = id;
        parentBox.currentIndex = Math.max(0, parentBox.model.findIndex(d => d.id === (id ? deckMap[id].parentId : 0)));
        deckTitle.text = id ? deckName(id) : "";
        dialog.open();
        deckTitle.forceActiveFocus();
    }
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: if (!modal && (page !== 4 || !queue.length)) {
            if (!loading)
                refresh();
        }
    }
    MediaPlayer {
        id: audio
        audioOutput: AudioOutput {}
        onErrorOccurred: notice(errorString)
    }
    component T: Text {
        color: fg
        font.family: face.name
        property int weight: 500
        font.variableAxes: ({
                "wght": weight
            })
        font.pixelSize: 15
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }
    component B: Rectangle {
        id: b
        property string label: ""
        property string icon: ""
        property color bg: "transparent"
        property color ink: fg
        property string tip: ""
        signal clicked
        activeFocusOnTab: true
        border.width: activeFocus ? 2 : 0
        border.color: activeFocus && bg === w.accentColor ? fg : w.accentColor
        Accessible.role: Accessible.Button
        Accessible.name: label || tip || icon
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: event => {
            if (!event.isAutoRepeat)
                clicked();
        }
        Keys.onEnterPressed: event => {
            if (!event.isAutoRepeat)
                clicked();
        }
        Keys.onSpacePressed: event => {
            if (!event.isAutoRepeat)
                clicked();
        }
        implicitHeight: 42
        implicitWidth: Math.max(40, content.width + (label ? 34 : 14))
        radius: height / 2
        color: mouse.containsMouse && enabled ? Qt.tint(bg.a ? bg : panel, Qt.alpha(ink, 0.08)) : bg
        opacity: enabled ? 1 : .4
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 9
            Glyph {
                visible: b.icon !== ""
                icon: b.icon
                ink: b.ink
                width: 19
                anchors.verticalCenter: parent.verticalCenter
            }
            T {
                visible: b.label !== ""
                text: b.label
                color: b.ink
                weight: 730
                font.pixelSize: 14
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
        ToolTip.visible: tip !== "" && mouse.containsMouse
        ToolTip.text: tip
    }
    component Field: TextField {
        color: fg
        placeholderTextColor: dim
        font.pixelSize: 15
        leftPadding: 14
        implicitHeight: 44
        selectByMouse: true
        background: Rectangle {
            radius: 12
            color: w.inputColor
            border.color: parent.activeFocus ? w.accentColor : w.edgeColor
        }
    }
    component Box: Rectangle {
        color: panel
        radius: 24
    }
    component Heading: T {
        font.pixelSize: 21
        weight: 730
    }
    component Nav: B {
        required property int index
        width: rail.width - 24
        height: 48
        bg: page === index ? w.selectionColor : "transparent"
        property bool full: rail.width > 170
        tip: full ? "" : labels[index]
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 16
            spacing: 16
            Glyph {
                icon: ["home", "browse", "stats", "settings"][index]
                ink: page === index ? w.selectionInk : dim
            }
            T {
                visible: full
                text: labels[index]
                color: page === index ? w.selectionInk : dim
                weight: 625
            }
        }
        onClicked: navigate(index)
    }
    function toggle() {
        if (wide)
            call({
                op: "settings",
                expanded: !expanded
            });
        else
            narrowMenu = !narrowMenu;
    }
    Rectangle {
        id: rail
        z: 5
        visible: !(page === 4 && zen)
        height: parent.height
        readonly property int expandedWidth: Math.max(208, Math.min(360, Math.round(w.width * 0.17)))
        width: expanded || (!wide && narrowMenu) ? expandedWidth : 78
        color: w.railColor
        Behavior on width {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
        B {
            x: 19
            y: 25
            icon: "menu"
            tip: "Toggle sidebar   Ctrl+B"
            onClicked: toggle()
        }
        Row {
            x: 72
            y: 29
            spacing: 10
            visible: rail.width > 170
            Glyph {
                icon: "cards"
                width: 28
                ink: w.accentColor
            }
            T {
                text: "Kioku"
                font.pixelSize: 22
                weight: 755
            }
        }
        Column {
            x: 12
            y: 106
            spacing: 8
            Repeater {
                model: 3
                Nav {}
            }
        }
        B {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - 150
            icon: "plus"
            label: rail.width > 170 ? "Add note" : ""
            tip: "Add note   Ctrl+N"
            width: rail.width - 32
            height: 46
            bg: w.accentColor
            ink: w.onAccent
            onClicked: edit({}, selected)
        }
        Nav {
            x: 12
            y: parent.height - 78
            index: 3
        }
    }
    Item {
        id: body
        anchors.fill: parent
        anchors.leftMargin: (rail.visible ? (wide ? rail.width : 78) : 0) + pad
        anchors.rightMargin: pad
        property int pad: widthDummy ? 34 : 18
        property bool widthDummy: w.width > 870
        Row {
            y: 27
            spacing: 12
            visible: !zen
            B {
                visible: page === 4
                icon: "back"
                onClicked: navigate(0)
            }
            T {
                text: page === 4 ? (filtered ? tagFilter || "Selection" : deckName(selected)) : labels[page]
                font.pixelSize: page === 4 ? 22 : 29
                weight: 755
                height: 42
                width: Math.min(implicitWidth, body.width - 188)
                elide: Text.ElideRight
            }
        }
        Row {
            anchors.right: parent.right
            y: 27
            spacing: 10
            visible: page !== 4
            Glyph {
                icon: "calendar"
                ink: dim
                width: 17
                anchors.verticalCenter: parent.verticalCenter
            }
            T {
                text: Qt.formatDate(new Date(), body.width > 570 ? "dddd, MMMM d" : "MMM d")
                color: dim
                height: 42
                font.pixelSize: 14
            }
        }
        ColumnLayout {
            visible: page === 0
            anchors.fill: parent
            anchors.topMargin: 94
            anchors.bottomMargin: 28
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.maximumHeight: Math.min(240, w.height * .31)
                Layout.preferredHeight: Math.min(240, Math.round(w.height * .31))
                spacing: 18
                Box {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Column {
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        T {
                            text: "Today’s review"
                            font.pixelSize: 16
                            color: w.accentColor
                            weight: 625
                        }
                        T {
                            text: pending(0) + (pending(0) === 1 ? " card" : " cards")
                            font.pixelSize: w.height < 650 ? 32 : 42
                            weight: 755
                        }
                        T {
                            text: today + " answers today"
                            color: dim
                            font.pixelSize: 14
                        }
                        Item {
                            width: 1
                            height: w.height < 650 ? 0 : 10
                        }
                        B {
                            label: db.total ? (pending(0) ? "Start review" : "All caught up") : "Add a note"
                            icon: "go"
                            bg: w.accentColor
                            ink: w.onAccent
                            enabled: !db.total || pending(0) > 0
                            onClicked: db.total ? start(0) : edit({}, 0)
                        }
                    }
                }
                Box {
                    visible: body.width >= 735
                    Layout.preferredWidth: body.width * .35
                    Layout.fillHeight: true
                    T {
                        x: 22
                        y: 19
                        text: "Activity"
                        font.pixelSize: 17
                        weight: 755
                    }
                    T {
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        y: 22
                        text: "Last 7 days"
                        color: dim
                        font.pixelSize: 13
                    }
                    Row {
                        anchors.fill: parent
                        anchors.margins: 18
                        anchors.topMargin: 60
                        Repeater {
                            model: 7
                            Item {
                                required property int index
                                width: parent.width / 7
                                height: parent.height
                                property int count: db.days[84 + index]
                                Rectangle {
                                    width: Math.min(24, parent.width * .56)
                                    height: Math.max(3, (parent.height - 52) * count / Math.max(1, ...db.days.slice(-7)))
                                    radius: 8
                                    color: index === 6 ? w.learnTone : w.accentColor
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: parent.height - height - 28
                                    T {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: -22
                                        text: count
                                        font.pixelSize: 12
                                        color: dim
                                    }
                                }
                                T {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    text: Qt.formatDate(new Date(Date.now() - (6 - index) * 86400000), "ddd")
                                    font.pixelSize: 12
                                    color: index === 6 ? fg : dim
                                }
                            }
                        }
                    }
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 76
                Heading {
                    text: "Decks"
                    anchors.verticalCenter: parent.verticalCenter
                }
                B {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "plus"
                    label: "New deck"
                    ink: w.accentColor
                    bg: w.raisedColor
                    height: 36
                    onClicked: deckDialog(0)
                }
            }
            Box {
                id: deckTable
                Layout.fillWidth: true
                Layout.fillHeight: true
                property int cell: Math.min(88, width * .16)
                T {
                    x: 24
                    y: 17
                    text: "Deck name"
                    font.pixelSize: 13
                    color: dim
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 54
                    y: 17
                    Repeater {
                        model: ["New", "Learn", "Review"]
                        T {
                            text: modelData
                            horizontalAlignment: Text.AlignHCenter
                            width: deckTable.cell
                            font.pixelSize: 13
                            color: dim
                        }
                    }
                }
                T {
                    visible: !db.decks.length
                    anchors.centerIn: parent
                    text: "Create a deck to get started"
                    color: dim
                }
                ListView {
                    anchors.fill: parent
                    anchors.topMargin: 48
                    anchors.bottomMargin: 10
                    clip: true
                    model: db.decks.filter(d => !d.ancestors.some(a => folded.includes(a)))
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        property var list: modelData.counts
                        property int inset: Math.min(modelData.ancestors.length * 24, Math.max(0, width - 216 - deckTable.cell * 3))
                        width: ListView.view.width
                        height: Math.min(76, Math.max(52, ListView.view.height / Math.min(5, Math.max(4, ListView.view.count))))
                        color: hover.containsMouse ? w.raisedColor : "transparent"
                        Rectangle {
                            height: 1
                            width: parent.width - 44
                            x: 22
                            color: w.raisedColor
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (pending(modelData.id))
                                start(modelData.id)
                            else {
                                navigate(1);
                                selected = modelData.id;
                            }
                        }
                        B {
                            visible: modelData.branch
                            x: 14 + inset
                            anchors.verticalCenter: parent.verticalCenter
                            label: folded.includes(modelData.id) ? "▶" : "▼"
                            width: 40
                            height: 40
                            bg: w.raisedColor
                            ink: w.accentColor
                            tip: "Toggle subdecks"
                            onClicked: folded = folded.includes(modelData.id) ? folded.filter(i => i !== modelData.id) : folded.concat([modelData.id])
                        }
                        Rectangle {
                            visible: !modelData.branch
                            x: 14 + inset
                            width: 40
                            height: 40
                            radius: 14
                            anchors.verticalCenter: parent.verticalCenter
                            color: w.toneBackground([w.accentColor, tones[0], tones[2], tones[1]][index % 4])
                            T {
                                anchors.centerIn: parent
                                text: ({
                                        "Vocabulary": "あ",
                                        "Kanji": "字",
                                        "Grammar": "文",
                                        "Sentences": "語"
                                    })[modelData.name] || modelData.name[0].toUpperCase()
                                font.family: "Noto Sans CJK JP"
                                font.pixelSize: 20
                                color: [w.accentColor, tones[0], tones[2], tones[1]][index % 4]
                            }
                        }
                        T {
                            x: 68 + inset
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            width: parent.width - 124 - deckTable.cell * 3 - inset
                            elide: Text.ElideRight
                            weight: 625
                            font.pixelSize: 16
                        }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: 54
                            Repeater {
                                model: 3
                                T {
                                    required property int index
                                    text: list[index]
                                    horizontalAlignment: Text.AlignHCenter
                                    width: deckTable.cell
                                    weight: 730
                                    color: tones[index]
                                }
                            }
                        }
                        B {
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "more"
                            tip: "Deck options"
                            ink: dim
                            onClicked: deckDialog(modelData.id)
                        }
                    }
                }
            }
        }
        ColumnLayout {
            visible: page === 1
            anchors.fill: parent
            anchors.topMargin: 96
            anchors.bottomMargin: 24
            spacing: 14
            RowLayout {
                Field {
                    id: search
                    onTextChanged: filterChanged()
                    placeholderText: "Search notes or tags"
                    Layout.fillWidth: true
                }
                Pick {
                    id: tagBox
                    model: tagPaths
                    currentIndex: Math.max(0, tagPaths.indexOf(tagFilter))
                    Layout.preferredWidth: Math.min(body.width * .3, 166)
                    onActivated: tagFilter = currentIndex > 0 ? currentText : ""
                }
                B {
                    label: selected ? deckName(selected).slice(0, 13) + "  ×" : "Add note"
                    bg: panel
                    onClicked: selected ? selected = 0 : edit({}, 0)
                }
            }
            RowLayout {
                visible: true
                T {
                    Layout.fillWidth: true
                    text: loading ? "Searching…" : (db.matches || 0) + " notes"
                    color: dim
                }
                Row {
                    visible: db.matches > db.pageSize
                    B {
                        icon: "back"
                        enabled: !loading && db.offset > 0
                        onClicked: {
                            offset = db.offset - db.pageSize;
                            refresh();
                        }
                    }
                    T {
                        height: 42
                        text: visible && db.pageSize ? (1 + db.offset / db.pageSize) + " / " + Math.ceil(db.matches / db.pageSize) : ""
                        color: dim
                    }
                    B {
                        icon: "go"
                        enabled: !loading && db.offset + db.pageSize < db.matches
                        onClicked: {
                            offset = db.offset + db.pageSize;
                            refresh();
                        }
                    }
                }
                B {
                    property int dueCount: remaining
                    label: "Review " + dueCount + " due"
                    icon: "go"
                    ink: w.accentColor
                    bg: w.raisedColor
                    enabled: !loading && dueCount > 0
                    onClicked: start(selected, true)
                }
            }
            ListView {
                id: matchesList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: page === 1 ? db.cards : []
                enabled: !loading
                ScrollBar.vertical: ScrollBar {}
                T {
                    visible: !loading && parent.count === 0
                    anchors.centerIn: parent
                    text: "No matching notes"
                    color: dim
                }
                delegate: Box {
                    required property var modelData
                    width: ListView.view.width
                    height: 76
                    radius: 16
                    MouseArea {
                        anchors.fill: parent
                        onClicked: edit(modelData, 0)
                        cursorShape: Qt.PointingHandCursor
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        T {
                            text: modelData.front
                            Layout.preferredWidth: parent.width * .28
                            font.pixelSize: 20
                            elide: Text.ElideRight
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            T {
                                text: modelData.meaning + (modelData.ru ? "  ·  " + modelData.ru : "")
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            T {
                                text: deckName(modelData.deck) + "   " + modelData.tags
                                color: dim
                                font.pixelSize: 12
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        B {
                            icon: "edit"
                            ink: w.accentColor
                            onClicked: edit(modelData, 0)
                        }
                    }
                }
            }
        }
        Flickable {
            visible: page === 2
            anchors.fill: parent
            anchors.topMargin: 94
            anchors.bottomMargin: 20
            clip: true
            contentHeight: statContent.implicitHeight
            ScrollBar.vertical: ScrollBar {}
            ColumnLayout {
                id: statContent
                width: parent.width
                spacing: 16
                readonly property int count: db.days.reduce((a, b) => a + b, 0)
                RowLayout {
                    Heading {
                        text: "Last 91 days"
                        Layout.fillWidth: true
                    }
                    Pick {
                        Layout.preferredWidth: Math.min(290, statContent.width * .52)
                        model: [
                            {
                                id: 0,
                                path: "All decks"
                            }
                        ].concat(db.decks)
                        textRole: "path"
                        valueRole: "id"
                        currentIndex: Math.max(0, model.findIndex(d => d.id === statsDeck))
                        onActivated: {
                            statsDeck = currentValue;
                            refresh();
                        }
                    }
                }
                RowLayout {
                    spacing: 12
                    Layout.fillWidth: true
                    Repeater {
                        model: 3
                        Box {
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 106
                            radius: 18
                            Column {
                                anchors.centerIn: parent
                                spacing: 5
                                T {
                                    text: ["Answers", "Study time", "Per answer"][index]
                                    color: dim
                                    font.pixelSize: 14
                                }
                                Heading {
                                    font.pixelSize: statContent.width > 580 ? 25 : 19
                                    color: [w.accentColor, tones[2], tones[1]][index]
                                    text: [statContent.count, db.timed ? Math.floor(db.elapsed / 60000) + "m " + Math.floor(db.elapsed / 1000 % 60) + "s" : "—", db.timed ? (db.elapsed / db.timed / 1000).toFixed(1) + " s" : "—"][index]
                                }
                            }
                        }
                    }
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: statContent.width > 730 ? 2 : 1
                    rowSpacing: 16
                    columnSpacing: 16
                    Box {
                        Layout.preferredWidth: statContent.width * .54
                        Layout.fillWidth: true
                        Layout.preferredHeight: 284
                        Heading {
                            x: 22
                            y: 18
                            text: "Activity"
                            font.pixelSize: 18
                        }
                        T {
                            anchors.right: parent.right
                            anchors.rightMargin: 22
                            y: 23
                            text: db.days.filter(n => n > 0).length + " active days"
                            color: dim
                            font.pixelSize: 13
                        }
                        Grid {
                            id: heatmap
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 6
                            columns: 13
                            rows: 7
                            spacing: 5
                            flow: Grid.TopToBottom
                            Repeater {
                                model: 91
                                Rectangle {
                                    required property int index
                                    property int n: db.days[index]
                                    width: Math.min(22, Math.floor((heatmap.parent.width - 108) / 13))
                                    height: width
                                    radius: 5
                                    color: w.activityColor(n)
                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        ToolTip.visible: containsMouse
                                        ToolTip.text: {
                                            let d = new Date((db.today || "2000-01-01") + "T12:00:00");
                                            d.setDate(d.getDate() + index - 90);
                                            return Qt.formatDate(d, "MMM d") + "  ·  " + parent.n;
                                        }
                                    }
                                }
                            }
                        }
                        Row {
                            spacing: 6
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 15
                            anchors.horizontalCenter: parent.horizontalCenter
                            T {
                                text: "Less"
                                color: dim
                                font.pixelSize: 12
                            }
                            Repeater {
                                model: [0, 5, 15, 30]
                                Rectangle {
                                    width: 14
                                    height: 14
                                    radius: 4
                                    color: w.activityColor(modelData)
                                }
                            }
                            T {
                                text: "More"
                                color: dim
                                font.pixelSize: 12
                            }
                        }
                    }
                    Box {
                        Layout.fillWidth: true
                        Layout.preferredWidth: statContent.width * .42
                        Layout.preferredHeight: 284
                        Column {
                            anchors.fill: parent
                            anchors.margins: 22
                            spacing: 15
                            Heading {
                                text: "Answer ratings"
                                font.pixelSize: 18
                            }
                            Repeater {
                                model: 4
                                Column {
                                    required property int index
                                    property int n: db.ratings[index] || 0
                                    property real portion: statContent.count ? n / statContent.count : 0
                                    width: parent.width
                                    spacing: 7
                                    RowLayout {
                                        width: parent.width
                                        T {
                                            text: ["Again", "Hard", "Good", "Easy"][index]
                                            Layout.fillWidth: true
                                        }
                                        T {
                                            text: n + "   ·   " + Math.round(portion * 100) + "%"
                                            color: dim
                                            font.pixelSize: 14
                                        }
                                    }
                                    Rectangle {
                                        width: parent.width
                                        height: 7
                                        radius: 4
                                        color: w.controlColor
                                        Rectangle {
                                            height: 7
                                            radius: 4
                                            width: parent.width * portion
                                            color: w.ratingTones[index]
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                T {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "Timing includes " + (db.timed || 0) + " answers, capped at 60 seconds each."
                    font.pixelSize: 13
                    color: dim
                }
            }
        }
        Flickable {
            id: preferences
            visible: page === 3
            anchors.fill: parent
            anchors.topMargin: 94
            anchors.bottomMargin: 16
            contentHeight: settingsContent.implicitHeight
            clip: true
            ScrollBar.vertical: ScrollBar {}
            ColumnLayout {
                id: settingsContent
                width: parent.width
                spacing: 16
                Box {
                    Layout.fillWidth: true
                    implicitHeight: study.implicitHeight + 44
                    ColumnLayout {
                        id: study
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 10
                        Row {
                            spacing: 12
                            Glyph {
                                icon: "clock"
                                ink: w.accentColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Heading {
                                text: "Study"
                            }
                            B {
                                label: "Review keys"
                                bg: w.controlColor
                                onClicked: keyDialog.open()
                            }
                        }
                        Setting {
                            keyName: "limit"
                            caption: "New cards per day"
                            low: 0
                            high: 999
                        }
                        Setting {
                            keyName: "reviewLimit"
                            caption: "Daily reviews · 0 unlimited"
                            low: 0
                            high: 9999
                        }
                        Setting {
                            keyName: "retention"
                            caption: "Desired retention"
                            low: 70
                            high: 99
                            suffix: "%"
                        }
                        Setting {
                            keyName: "again"
                            caption: "Again delay"
                            low: 1
                            high: 10
                            suffix: "min"
                        }
                        Setting {
                            keyName: "step"
                            caption: "Second step · 0 off"
                            low: 0
                            high: 120
                            suffix: "min"
                        }
                        CheckBox {
                            text: "Hide related cards until tomorrow"
                            checked: !!db.bury
                            onClicked: call({
                                op: "settings",
                                bury: checked
                            })
                        }
                        Setting {
                            keyName: "maximum"
                            caption: "Maximum interval"
                            low: 1
                            high: 36500
                            suffix: "days"
                        }
                    }
                }
                Box {
                    Layout.fillWidth: true
                    implicitHeight: collection.implicitHeight + 44
                    ColumnLayout {
                        id: collection
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 14
                        Row {
                            spacing: 12
                            Glyph {
                                icon: "cards"
                                ink: w.accentColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Heading {
                                text: "Collection"
                            }
                        }
                        Setting {
                            keyName: "keep"
                            caption: "Daily snapshots to keep"
                            low: 1
                            high: 365
                        }
                        T {
                            text: "Daily snapshots include the database. Full backups also include attached audio."
                            color: dim
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                            font.pixelSize: 14
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 10
                            B {
                                label: "Full backup"
                                bg: w.accentColor
                                ink: w.onAccent
                                onClicked: jobs.run({
                                    op: "backup"
                                }, "Creating backup")
                            }
                            B {
                                label: "Restore…"
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: {
                                    restorePicker.currentFolder = fileUrl(db.dataRoot + "/backups");
                                    restorePicker.open();
                                }
                            }
                            B {
                                label: "Check audio"
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: jobs.run({
                                    op: "audit"
                                }, "Checking audio")
                            }
                            B {
                                label: "Import…"
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: openImport()
                            }
                        }
                    }
                }
                T {
                    text: "Kioku  0.1.0 beta 1    ·    " + (db.demo ? "Demo collection" : "Local collection")
                    color: dim
                    font.pixelSize: 13
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
        Item {
            visible: page === 4
            anchors.fill: parent
            Row {
                anchors.right: parent.right
                y: 27
                spacing: 4
                B {
                    visible: !zen
                    icon: "edit"
                    enabled: queue.length > 0
                    tip: "Edit   " + (bindings[6] || "")
                    onClicked: edit(card, 0)
                }
                B {
                    visible: !zen
                    icon: "undo"
                    enabled: done > 0
                    tip: "Undo   " + (bindings[5] || "")
                    onClicked: undo()
                }
                B {
                    icon: "zen"
                    tip: "Zen   " + (bindings[8] || "")
                    onClicked: zen = !zen
                }
            }
            Column {
                visible: !loading && !queue.length
                anchors.centerIn: parent
                spacing: 20
                Heading {
                    text: "All caught up"
                }
                B {
                    label: "Back home"
                    bg: panel
                    onClicked: navigate(0)
                }
            }
            Box {
                visible: queue.length > 0
                anchors.fill: parent
                anchors.topMargin: 84
                anchors.bottomMargin: 112
                color: zen ? "transparent" : panel
                T {
                    visible: !zen
                    text: deckName(card.deck) + "    ·    " + remaining + " remaining"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 24
                    color: dim
                    font.pixelSize: 14
                }
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 26
                    anchors.topMargin: 60
                    clip: true
                    contentHeight: Math.max(height, answer.height)
                    Column {
                        id: answer
                        opacity: 1
                        NumberAnimation {
                            id: appear
                            target: answer
                            property: "opacity"
                            from: .35
                            to: 1
                            duration: 145
                        }
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Repeater {
                            model: Blocks.layout(card, revealed, db.templates)
                            Column {
                                required property string modelData
                                width: answer.width
                                visible: height > 0
                                Ruby {
                                    width: answer.width
                                    visible: modelData === "expression"
                                    ink: fg
                                    accent: w.accentColor
                                    size: base.length > 12 ? 30 : card.kind === "Kanji" ? 72 : 54
                                    base: card.front || ""
                                    reading: revealed ? card.reading || "" : ""
                                }
                                Rectangle {
                                    visible: modelData === "divider"
                                    width: 120
                                    height: 1
                                    color: w.edgeColor
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                Line {
                                    visible: ["extra", "meaning", "pitch", "ru", "translation", "onyomi", "kunyomi"].includes(modelData) && !!card[modelData]
                                    text: (({
                                                pitch: "Pitch  ",
                                                onyomi: "音  ",
                                                kunyomi: "訓  "
                                            })[modelData] || "") + (card[modelData] || "")
                                    color: modelData === "meaning" ? fg : ["pitch", "onyomi", "kunyomi"].includes(modelData) ? w.accentColor : dim
                                    font.pixelSize: modelData === "meaning" ? card.reverse ? 30 : 24 : 18
                                }
                            }
                        }
                        B {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: revealed && !!card.audio
                            label: "Replay   " + (bindings[7] || "")
                            onClicked: play()
                        }
                    }
                }
            }
            B {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 36
                visible: !revealed && queue.length > 0
                label: "Show answer    ·    " + (bindings[0] || "")
                bg: w.accentColor
                ink: w.onAccent
                onClicked: flip()
            }
            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                anchors.horizontalCenter: parent.horizontalCenter
                visible: revealed
                spacing: 10
                Repeater {
                    model: 4
                    Column {
                        required property int index
                        spacing: 6
                        B {
                            width: Math.min(158, (body.width - 30) / 4)
                            bg: w.toneBackground(w.ratingTones[index])
                            ink: w.ratingTones[index]
                            label: (body.width > 520 ? (bindings[index + 1] || "") + "   " : "") + ["Again", "Hard", "Good", "Easy"][index]
                            onClicked: rate(index + 1)
                        }
                        T {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: times[index] || ""
                            color: dim
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
    component Setting: RowLayout {
        id: setting
        required property string keyName
        required property string caption
        required property int low
        required property int high
        property int amount: db[keyName] || 0
        property string suffix: ""
        Layout.fillWidth: true
        spacing: 6
        function change(n) {
            let q = {
                op: "settings"
            };
            q[keyName] = Math.max(low, Math.min(high, n));
            call(q);
            valueBox.text = String(amount);
        }
        T {
            Layout.fillWidth: true
            text: setting.caption
            wrapMode: Text.Wrap
        }
        Rectangle {
            implicitWidth: setting.suffix ? 180 : 158
            implicitHeight: 38
            radius: 19
            color: w.raisedColor
            RowLayout {
                anchors.fill: parent
                spacing: 0
                B {
                    label: "−"
                    ink: w.accentColor
                    implicitWidth: 38
                    implicitHeight: 38
                    enabled: setting.amount > setting.low
                    onClicked: setting.change(setting.amount - 1)
                }
                TextInput {
                    id: valueBox
                    Layout.fillWidth: true
                    color: fg
                    selectByMouse: true
                    font.pixelSize: 15
                    horizontalAlignment: TextInput.AlignHCenter
                    text: String(setting.amount)
                    validator: IntValidator {
                        bottom: setting.low
                        top: setting.high
                    }
                    onEditingFinished: if (acceptableInput)
                        setting.change(Number(text))
                    onActiveFocusChanged: if (!activeFocus && !acceptableInput)
                        text = String(setting.amount)
                    Connections {
                        target: setting
                        function onAmountChanged() {
                            valueBox.text = String(setting.amount);
                        }
                    }
                }
                T {
                    text: setting.suffix
                    color: dim
                    font.pixelSize: 13
                }
                B {
                    icon: "plus"
                    ink: w.accentColor
                    implicitWidth: 38
                    implicitHeight: 38
                    enabled: setting.amount < setting.high
                    onClicked: setting.change(setting.amount + 1)
                }
            }
        }
    }
    component Line: T {
        width: answer.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
    Popup {
        id: keyDialog
        property var draft: []
        property int capture: -1
        anchors.centerIn: parent
        width: Math.min(540, w.width - 48)
        padding: 24
        height: keyPanel.implicitHeight + topPadding + bottomPadding
        modal: true
        focus: true
        onOpened: {
            draft = bindings.slice();
            capture = -1;
            keyPanel.forceActiveFocus();
        }
        background: Box {
            border.color: w.edgeColor
        }
        contentItem: ColumnLayout {
            id: keyPanel
            spacing: 16
            Keys.onPressed: event => {
                if (keyDialog.capture < 0)
                    return;
                let k = event.key;
                event.accepted = true;
                if (event.isAutoRepeat || (event.modifiers & ~Qt.ControlModifier))
                    return;
                let key = k === Qt.Key_Space ? "Space" : k === Qt.Key_Escape ? "Esc" : ((k >= Qt.Key_A && k <= Qt.Key_Z) || (k >= Qt.Key_0 && k <= Qt.Key_9)) ? String.fromCharCode(k) : "";
                if (!key)
                    return;
                let changed = keyDialog.draft.slice();
                changed[keyDialog.capture] = (event.modifiers & Qt.ControlModifier ? "Ctrl+" : "") + key;
                keyDialog.capture = -1;
                keyDialog.draft = changed;
            }
            Heading {
                text: "Review keys"
            }
            T {
                text: "Choose a key, then press A–Z, 0–9, Space or Esc. Ctrl is optional."
                font.pixelSize: 13
                color: dim
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            GridLayout {
                columns: 2
                Layout.fillWidth: true
                columnSpacing: 24
                Repeater {
                    model: ["Reveal", "Again", "Hard", "Good", "Easy", "Undo", "Edit", "Replay", "Zen", "Home"]
                    RowLayout {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        T {
                            text: modelData
                            Layout.fillWidth: true
                        }
                        B {
                            Layout.preferredWidth: 100
                            label: keyDialog.capture === index ? "…" : keyDialog.draft[index] || ""
                            ink: keyDialog.capture === index ? w.selectionInk : fg
                            bg: keyDialog.capture === index ? w.selectionColor : w.controlColor
                            onClicked: {
                                keyDialog.capture = index;
                                keyPanel.forceActiveFocus();
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                B {
                    label: "Defaults"
                    onClicked: {
                        keyDialog.capture = -1;
                        keyDialog.draft = db.defaultKeys.slice();
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                B {
                    label: "Cancel"
                    onClicked: keyDialog.close()
                }
                B {
                    label: "Save"
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: keyDialog.capture < 0
                    onClicked: if (call({
                        op: "settings",
                        shortcuts: keyDialog.draft
                    }))
                        keyDialog.close()
                }
            }
        }
    }
    Popup {
        id: dialog
        property int did: 0
        anchors.centerIn: parent
        modal: true
        focus: true
        width: 380
        height: 305
        padding: 4
        background: Box {
            border.color: w.edgeColor
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14
            Heading {
                text: dialog.did ? "Deck options" : "New deck"
            }
            Field {
                id: deckTitle
                Layout.fillWidth: true
                placeholderText: "Deck name"
                onAccepted: saveDeck.clicked()
            }
            Pick {
                id: parentBox
                Layout.fillWidth: true
                model: [
                    {
                        id: 0,
                        path: "Top level"
                    }
                ].concat(db.decks.filter(d => !dialog.did || !containsDeck(dialog.did, d.id)))
                textRole: "path"
                valueRole: "id"
                displayText: "Parent  ·  " + currentText
            }
            RowLayout {
                B {
                    visible: dialog.did !== 0
                    label: "Browse"
                    onClicked: {
                        navigate(1);
                        selected = dialog.did;
                        dialog.close();
                    }
                }
                B {
                    visible: dialog.did !== 0 && deckMap[dialog.did] && !deckMap[dialog.did].branch && !deckMap[dialog.did].total
                    label: "Delete"
                    ink: tones[1]
                    onClicked: if (call({
                        op: "removeDeck",
                        id: dialog.did
                    }))
                        dialog.close()
                }
                Item {
                    Layout.fillWidth: true
                }
                B {
                    id: saveDeck
                    label: "Save"
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: {
                        let first = !db.decks.length;
                        if (call({
                            op: "deck",
                            id: dialog.did,
                            parentId: parentBox.currentValue,
                            name: deckTitle.text
                        })) {
                            dialog.close();
                            if (first)
                                edit({}, db.decks[0].id);
                        }
                    }
                }
            }
        }
    }
    Popup {
        id: wizard
        property string path: ""
        property var report: ({})
        property var mapping: ({})
        property bool busy: false
        property int token: 1000000
        property string issue: ""
        readonly property int planned: report.mapped ? report.total - report.invalid - (skip.checked ? report.duplicates : 0) : 0
        anchors.centerIn: parent
        modal: true
        focus: true
        padding: 22
        width: Math.min(w.width - 42, 720)
        height: Math.min(w.height - 42, 712)
        background: Box {
            border.color: w.edgeColor
        }
        function begin(file, deck = 0) {
            path = file;
            mapping = {};
            report = {};
            issue = "";
            skip.checked = true;
            reversed.checked = false;
            dest.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === deck));
            open();
            inspect();
        }
        function inspect() {
            busy = true;
            issue = "";
            backend.submit(++token, JSON.stringify({
                op: "inspect",
                view: "summary",
                id: dest.currentValue,
                path: path,
                mapping: mapping
            }));
        }
        function commit() {
            if (busy || issue || planned <= 0 || report.invalid)
                return;
            let q = {
                op: "import",
                path: path,
                id: dest.currentValue,
                digest: report.digest,
                skip: skip.checked,
                mapping: report.mapping,
                both: reversed.checked,
                expectedDuplicates: report.duplicates
            };
            close();
            jobs.run(q, "Importing notes");
        }
        Connections {
            target: backend
            function onCompleted(id, output) {
                if (!wizard.visible || id !== wizard.token)
                    return;
                wizard.busy = false;
                let r = JSON.parse(output);
                if (r.error) {
                    wizard.issue = r.error;
                    return;
                }
                wizard.report = r;
                wizard.mapping = r.mapping;
                if (initialPage === "wizard" && db.demo) {
                    if (wizard.planned !== 2)
                        throw Error("Duplicate preview");
                    wizard.commit();
                }
            }
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 14
            RowLayout {
                Heading {
                    text: "Import notes"
                    Layout.fillWidth: true
                }
                T {
                    text: wizard.path.split("/").pop()
                    color: dim
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 200
                }
                B {
                    icon: "close"
                    onClicked: wizard.close()
                }
            }
            RowLayout {
                T {
                    text: "Deck"
                    Layout.preferredWidth: 94
                    color: dim
                }
                Pick {
                    id: dest
                    model: db.decks
                    textRole: "path"
                    valueRole: "id"
                    Layout.fillWidth: true
                    onActivated: wizard.inspect()
                }
            }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: contents.implicitHeight
                clip: true
                ScrollBar.vertical: ScrollBar {}
                ColumnLayout {
                    id: contents
                    width: parent.width
                    spacing: 14
                    GridLayout {
                        Layout.fillWidth: true
                        columns: wizard.width > 605 ? 2 : 1
                        columnSpacing: 25
                        rowSpacing: 8
                        Repeater {
                            model: ["front", "meaning", "reading", "ru", "extra", "translation", "tags", "pitch", "kind", "onyomi", "kunyomi"]
                            RowLayout {
                                id: slotRow
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true
                                T {
                                    text: ["Prompt *", "Meaning *", "Reading", "Russian", "Example", "Translation", "Tags", "Pitch", "Note type", "On’yomi", "Kun’yomi"][slotRow.index]
                                    color: dim
                                    Layout.preferredWidth: 94
                                }
                                Pick {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 200
                                    implicitHeight: 37
                                    enabled: !wizard.busy
                                    model: ["Ignore"].concat(wizard.report.headers || [])
                                    currentIndex: wizard.mapping[slotRow.modelData] === undefined ? 0 : wizard.mapping[slotRow.modelData] + 1
                                    onActivated: {
                                        let m = Object.assign({}, wizard.mapping);
                                        m[slotRow.modelData] = currentIndex - 1;
                                        wizard.mapping = m;
                                        wizard.inspect();
                                    }
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: sample.implicitHeight + 28
                        color: w.inputColor
                        radius: 16
                        ColumnLayout {
                            id: sample
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8
                            T {
                                color: wizard.issue || wizard.report.invalid ? tones[1] : w.accentColor
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: wizard.busy ? "Checking rows…" : wizard.issue ? wizard.issue : !wizard.report.mapped ? "Choose different columns for prompt and meaning." : wizard.report.invalid ? wizard.report.invalid + " incomplete rows. Fix the source file before importing." : wizard.report.total + " rows   ·   " + wizard.report.duplicates + (wizard.report.duplicates === 1 ? " duplicate prompt" : " duplicate prompts")
                            }
                            Repeater {
                                model: wizard.report.examples || []
                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    T {
                                        text: modelData.front
                                        Layout.preferredWidth: sample.width * .32
                                        elide: Text.ElideRight
                                    }
                                    T {
                                        text: modelData.meaning
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        color: dim
                                    }
                                    T {
                                        visible: modelData.duplicate
                                        text: "Duplicate"
                                        font.pixelSize: 13
                                        color: tones[1]
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 16
                CheckBox {
                    id: skip
                    text: "Skip duplicate prompts"
                    checked: true
                }
                CheckBox {
                    id: reversed
                    text: "Create reverse cards"
                }
            }
            RowLayout {
                T {
                    text: "Matches in this deck only"
                    color: dim
                    font.pixelSize: 13
                    Layout.fillWidth: true
                }
                B {
                    label: "Import " + wizard.planned + (wizard.planned === 1 ? " note" : " notes")
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: !wizard.busy && !wizard.issue && wizard.planned > 0 && !wizard.report.invalid
                    onClicked: wizard.commit()
                }
            }
        }
    }
    function openImport() {
        if (!db.decks.length) {
            notice("Create a deck first");
            return;
        }
        importPicker.open();
    }
    function fromFile(url) {
        return decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
    }
    FileDialog {
        id: restorePicker
        title: "Choose your Kioku backup"
        nameFilters: ["Kioku backups (*.kioku)"]
        onAccepted: jobs.askRestore(fromFile(selectedFile))
    }
    FileDialog {
        id: importPicker
        title: "Choose a table"
        nameFilters: ["Tables (*.csv *.tsv)"]
        onAccepted: wizard.begin(fromFile(selectedFile))
    }
    onClosing: close => {
        if (jobs.busy)
            close.accepted = false;
    }
    Popup {
        id: jobs
        property bool busy: false
        property string titleText: ""
        property string details: ""
        property string action: ""
        property string path: ""
        property int jobId: 0
        property string operation: ""
        property bool testing: false
        anchors.centerIn: parent
        width: Math.min(530, w.width - 48)
        height: Math.min(w.height - 48, actions.implicitHeight + 56)
        padding: 24
        modal: true
        focus: true
        closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape
        background: Box {
            border.color: w.edgeColor
        }
        function show(head, body, mode = "") {
            titleText = head;
            details = body;
            action = mode;
            open();
        }
        function askRestore(file) {
            path = file;
            show("Replace this collection?", "Restore only your own backups. Current notes and review history will be replaced. Kioku saves a safety copy first. Existing audio files stay in place.\n\n" + file, "restore");
        }
        function run(q, title) {
            if (busy)
                return;
            busy = true;
            operation = q.op;
            show(title, "Please keep Kioku open until this finishes.");
            q.view = "summary";
            backend.submit(--jobId, JSON.stringify(q));
        }
        Connections {
            target: backend
            function onCompleted(token, result) {
                if (token !== jobs.jobId)
                    return;
                jobs.busy = false;
                let r = JSON.parse(result);
                if (r.error) {
                    jobs.show("Could not finish", r.error);
                    return;
                }
                if (r.saved) {
                    if (jobs.testing) {
                        jobs.run({
                            op: "restore",
                            path: r.saved,
                            confirm: true
                        }, "Restoring");
                        return;
                    }
                    jobs.show("Full backup saved", "Copy this file to another device to transfer the collection and its audio.\n\n" + r.saved);
                } else if (r.previous) {
                    if (jobs.testing)
                        console.log("KIOKU_RESTORE_OK");
                    jobs.show("Collection restored", "Safety copy of the previous database\n\n" + r.previous);
                    refresh();
                } else if (r.missing) {
                    let problems = r.missing.concat(r.external);
                    let details = problems.length ? problems.slice(0, 6).join("\n") : "All referenced audio files are available.";
                    jobs.show("Audio check", r.references + " referenced   ·   " + r.missing.length + " missing   ·   " + r.external.length + " external\n\n" + details);
                } else {
                    jobs.show("Import complete", r.imported + " notes added. Open Browse to review them.");
                    if (initialPage === "wizard" && db.demo && r.total === 22 && r.imported === 2) {
                        console.log("KIOKU_IMPORT_OK");
                        Qt.quit();
                    }
                    refresh();
                }
            }
        }
        ColumnLayout {
            id: actions
            anchors.fill: parent
            spacing: 18
            Heading {
                text: jobs.titleText
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            T {
                Layout.fillWidth: true
                text: jobs.details
                wrapMode: Text.Wrap
                color: dim
                maximumLineCount: 10
                elide: Text.ElideMiddle
            }
            RowLayout {
                Item {
                    Layout.fillWidth: true
                }
                BusyIndicator {
                    visible: jobs.busy
                    running: visible
                }
                B {
                    visible: !jobs.busy
                    label: jobs.action ? "Cancel" : "Done"
                    ink: w.accentColor
                    bg: w.controlColor
                    onClicked: jobs.close()
                }
                B {
                    visible: !!jobs.action
                    label: "Restore"
                    bg: tones[1]
                    ink: w.onAccent
                    onClicked: jobs.run({
                        op: "restore",
                        path: jobs.path,
                        confirm: true
                    }, "Restoring collection")
                }
            }
        }
    }
    function fileUrl(path) {
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
    }
    FileDialog {
        id: picker
        title: "Import audio"
        nameFilters: ["Audio (*.wav *.ogg *.opus *.mp3 *.m4a *.flac *.aac)"]
        onAccepted: fields.itemAt(10).text = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
    }
    Drawer {
        id: editor
        edge: Qt.RightEdge
        width: Math.min(w.width, 486)
        height: w.height
        padding: 24
        dragMargin: 0
        property int note: 0
        property string stamp: ""
        property var keys: ["front", "reading", "meaning", "ru", "onyomi", "kunyomi", "extra", "translation", "tags", "pitch", "audio"]
        background: Rectangle {
            color: panel
        }
        onOpened: remove.label = "Delete"
        function save() {
            let q = {
                op: "save",
                deck: deckBox.currentValue,
                note: note,
                stamp: stamp,
                kind: typeBox.currentText,
                both: both.checked
            };
            for (let i = 0; i < fields.count; i++)
                q[keys[i]] = fields.itemAt(i).text;
            if (call(q)) {
                close();
                if (page === 4)
                    nextCard();
            }
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14
            RowLayout {
                Heading {
                    text: editor.note ? "Edit note" : "Add note"
                    Layout.fillWidth: true
                }
                B {
                    icon: "close"
                    onClicked: editor.close()
                }
            }
            RowLayout {
                Pick {
                    id: deckBox
                    Layout.fillWidth: true
                    model: db.decks
                    textRole: "path"
                    valueRole: "id"
                }
                Pick {
                    id: typeBox
                    model: ["Vocabulary", "Kanji", "Grammar", "Basic"]
                }
            }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: form.height
                Column {
                    id: form
                    width: parent.width
                    spacing: 10
                    Rectangle {
                        width: parent.width
                        height: Math.max(126, children[0].implicitHeight + 20)
                        radius: 18
                        color: w.raisedColor
                        Column {
                            width: parent.width - 30
                            anchors.centerIn: parent
                            spacing: 4
                            Ruby {
                                width: parent.width
                                ink: fg
                                accent: w.accentColor
                                size: base.length > 12 ? 17 : 27
                                base: fields.count === editor.keys.length ? fields.itemAt(0).text : ""
                                reading: fields.count === editor.keys.length ? fields.itemAt(1).text : ""
                            }
                            T {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: fields.count === editor.keys.length ? fields.itemAt(2).text : ""
                            }
                            T {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: dim
                                visible: !!text
                                font.pixelSize: 13
                                text: fields.count === editor.keys.length ? fields.itemAt(3).text : ""
                            }
                        }
                    }
                    Repeater {
                        id: fields
                        model: editor.keys.length
                        Field {
                            required property int index
                            width: form.width
                            leftPadding: 108
                            visible: ![4, 5].includes(index) || typeBox.currentText === "Kanji" || !!text
                            rightPadding: index === 10 ? 88 : 10
                            B {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: index === 10
                                label: "Choose"
                                ink: w.accentColor
                                onClicked: picker.open()
                            }
                            property string caption: ["Prompt *", "Reading", "Meaning *", "Russian", "On’yomi", "Kun’yomi", "Example", "Translation", "Tags", "Pitch", "Audio"][index]
                            T {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 14
                                text: parent.caption
                                color: w.accentColor
                                font.pixelSize: 13
                            }
                            placeholderText: ["日本語", "にほんご", "English or primary meaning", "Японский язык", "ニチ・ジツ", "ひ・か", "Sentence or explanation", "Example translation", "genki/01", "Accent number", "Absolute file path"][index]
                        }
                    }
                    T {
                        width: form.width
                        wrapMode: Text.Wrap
                        color: dim
                        font.pixelSize: 13
                        text: "Furigana · 食べる → た||     今日の → 2:きょう|"
                    }
                    Row {
                        spacing: 12
                        B {
                            label: "Audio library"
                            bg: w.controlColor
                            ink: w.accentColor
                            onClicked: {
                                picker.currentFolder = fileUrl(db.dataRoot + "/media");
                                picker.open();
                            }
                        }
                        B {
                            label: "Clear audio"
                            visible: fields.count === editor.keys.length && !!fields.itemAt(10).text
                            ink: dim
                            onClicked: fields.itemAt(10).clear()
                        }
                    }
                    CheckBox {
                        id: both
                        visible: !editor.note
                        text: "Also create a reverse card"
                        palette.windowText: fg
                    }
                }
            }
            RowLayout {
                B {
                    id: remove
                    visible: editor.note !== 0 && page !== 4
                    label: "Delete"
                    ink: tones[1]
                    onClicked: {
                        if (label === "Delete")
                            label = "Confirm deletion";
                        else if (call({
                            op: "delete",
                            id: editor.note,
                            stamp: editor.stamp
                        }))
                            editor.close();
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                B {
                    label: "Save note"
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: editor.save()
                }
            }
        }
    }
    component Pick: ComboBox {
        implicitHeight: 44
        background: Rectangle {
            color: w.controlColor
            radius: 12
        }
        contentItem: T {
            leftPadding: 10
            rightPadding: 26
            text: parent.displayText
            elide: Text.ElideRight
        }
        indicator: T {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "⌄"
            color: w.accentColor
        }
    }
    Popup {
        id: toast
        padding: 20
        anchors.centerIn: parent
        width: Math.min(420, w.width - 40)
        background: Box {
            color: w.selectionColor
        }
        contentItem: T {
            id: msg
            color: w.selectionInk
            wrapMode: Text.Wrap
        }
    }
    Timer {
        id: delay
        interval: 3300
        onTriggered: toast.close()
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !modal && page !== 4
        onActivated: {
            if (page !== 1)
                navigate(1);
            search.forceActiveFocus();
            search.selectAll();
        }
    }
    Shortcut {
        sequence: "Ctrl+R"
        enabled: !modal && (page === 0 || page === 1)
        onActivated: start(selected, page === 1)
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        enabled: !modal && page !== 4
        onActivated: deckDialog(0)
    }
    Shortcut {
        sequence: "Ctrl+B"
        enabled: !modal
        onActivated: toggle()
    }
    Shortcut {
        sequence: "Ctrl+N"
        enabled: !modal
        onActivated: edit({}, selected)
    }
    Shortcut {
        sequence: "Ctrl+Return"
        enabled: editor.opened
        onActivated: editor.save()
    }
    Repeater {
        model: bindings
        Item {
            required property int index
            required property string modelData
            Shortcut {
                sequence: modelData
                enabled: page === 4 && !modal
                autoRepeat: false
                onActivated: {
                    if (index === 0)
                        flip();
                    else if (index < 5)
                        rate(index);
                    else if (index === 5)
                        undo();
                    else if (index === 6 && queue.length)
                        edit(card, 0);
                    else if (index === 7 && revealed)
                        play();
                    else if (index === 8)
                        zen = !zen;
                    else if (index === 9)
                        navigate(0);
                }
            }
        }
    }
    Component.onCompleted: refresh()
    Loader {
        active: initialized && db.demo === true && initialPage === "loadtest"
        source: "qrc:/tests/LoadTest.qml"
    }
    function demoView() {
        if (!db.demo)
            return;
        if (initialPage === "palette-test") {
            surfaceColorChanged.connect(() => console.log("KIOKU_FRAME", String(surfaceColor)));
            console.log("KIOKU_PALETTE_READY", String(surfaceColor));
        }
        if (initialPage === "sidebar") {
            width = 2560;
            height = 1440;
            toggle();
        }
        if (initialPage === "ruby") {
            edit({}, 1);
            fields.itemAt(0).text = "今日の天気";
            fields.itemAt(1).text = "2:きょう||てん|き";
            fields.itemAt(2).text = "Today’s weather";
            fields.itemAt(3).text = "Сегодняшняя погода";
        }
        if (initialPage === "keyboard") {
            let custom = bindings.slice();
            custom[3] = "G";
            if (call({
                op: "settings",
                shortcuts: custom
            }))
                start(1);
        }
        if (initialPage === "review") {
            start(1);
        }
        if (initialPage === "editor") {
            let first = JSON.parse(backend.request(JSON.stringify({
                op: "list",
                view: "review",
                selected: 1
            })));
            edit(first.cards[0], 1);
        }
        if (initialPage === "small") {
            width = 640;
            height = 660;
        }
        if (initialPage === "import" || initialPage === "wizard") {
            page = 3;
            wizard.begin(db.dataRoot + "/lesson-03.tsv", 1);
        }
        if (initialPage === "backup") {
            page = 3;
            jobs.testing = true;
            jobs.run({
                op: "backup"
            }, "Creating backup");
        }
        if (initialPage === "keys-small") {
            width = minimumWidth;
            height = minimumHeight;
        }
        if (initialPage === "keys" || initialPage === "keys-small") {
            page = 3;
            keyDialog.open();
        }
        if (initialPage === "settings")
            page = 3;
        if (initialPage === "tags") {
            page = 1;
            tagFilter = "genki/02";
        }
        if (initialPage === "stats")
            page = 2;
        if (initialPage === "browse")
            navigate(1);
        if (initialPage === "smoke")
            Qt.callLater(function () {
                let custom = bindings.slice();
                custom[3] = "G";
                if (!call({
                    op: "settings",
                    shortcuts: custom
                }) || bindings[3] !== "G")
                    throw Error("update shortcut");
                if (pending(5) !== 20)
                    throw Error("nested deck count");
                tagFilter = "genki";
                if (JSON.parse(backend.request(JSON.stringify({
                    op: "list",
                    view: "browse",
                    selected: 5,
                    tag: tagFilter
                }))).remaining !== 20)
                    throw Error("parent tag");
                tagFilter = "genki/02";
                if (JSON.parse(backend.request(JSON.stringify({
                    op: "list",
                    view: "browse",
                    selected: 5,
                    tag: tagFilter
                }))).remaining !== 10)
                    throw Error("lesson filter");
                tagFilter = "";
                deckDialog(0);
                parentBox.currentIndex = parentBox.model.findIndex(d => d.id === 5);
                deckTitle.text = "Test deck";
                saveDeck.clicked();
                let d = db.decks.find(d => d.name === "Test deck");
                if (d.parentId !== 5)
                    throw Error("parent selection");
                edit({}, d.id);
                fields.itemAt(0).text = "雪";
                fields.itemAt(2).text = "Snow";
                editor.save();
                start(d.id);
                if (card.front !== "雪" || bindings[3] !== "G")
                    throw Error("editor");
                flip();
                rate(3);
                if (queue.length || done !== 1)
                    throw Error("rating");
                undo();
                if (card.front !== "雪" || done !== 0)
                    throw Error("undo");
                console.log("KIOKU_SMOKE_OK");
            });
    }
}
