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
    readonly property var theme: db.theme || ({})
    color: theme.surface || "#121116"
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
    palette.base: "#17151f"
    palette.button: "#34303e"
    palette.buttonText: fg
    palette.highlight: "#51436a"
    palette.highlightedText: fg
    readonly property color fg: theme.onSurface || "#eeeaf5"
    readonly property color dim: theme.onSurfaceVariant || "#aaa5b8"
    readonly property color lilac: theme.primary || "#c7b9fc"
    readonly property color panel: theme.surfaceContainer || "#201f27"
    readonly property var tones: ["#aabffe", "#efb1c6", "#99d8c6"]
    property var db: ({
            cards: [],
            decks: [],
            days: Array(91).fill(0),
            ratings: [],
            left: 0
        })
    property int page: 0
    property bool zen: false
    property bool wide: width >= 900
    property bool expanded: db.expanded && wide
    property bool narrowMenu: false
    property int selected: 0
    property var queue: []
    property var card: queue[0] || ({})
    property bool revealed: false
    property var times: []
    property int done: 0
    property bool modal: editor.opened || dialog.opened
    property var today: db.days[90]
    property var due: db.cards.filter(c => c.ready)
    property var labels: ["Home", "Browse", "Statistics", "Settings", "Review"]
    function call(q) {
        let r = JSON.parse(backend.request(JSON.stringify(q)));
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
    function pending(id) {
        let n = db.left;
        return due.filter(c => (!id || c.deck === id) && (c.state !== 0 || n-- > 0));
    }
    function navigate(i) {
        audio.stop();
        page = i;
        zen = false;
        narrowMenu = false;
        selected = 0;
        call({
            op: "list"
        });
    }
    function start(id) {
        call({
            op: "list"
        });
        selected = id;
        page = 4;
        done = 0;
        nextCard();
    }
    function nextCard() {
        audio.stop();
        revealed = false;
        let list = pending(selected);
        let p = list.findIndex(c => c.id === db.focus);
        if (p > 0)
            list.unshift(list.splice(p, 1)[0]);
        queue = list;
    }
    function flip() {
        if (!revealed && queue.length && call({
            op: "preview",
            id: card.id
        })) {
            revealed = true;
            play();
        }
    }
    function play() {
        if (card.audio) {
            audio.source = "file://" + card.audio;
            audio.play();
        }
    }
    function rate(i) {
        if (revealed && call({
            op: "rate",
            id: card.id,
            revision: card.revision,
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
        deckTitle.text = id ? deckName(id) : "";
        dialog.open();
        deckTitle.forceActiveFocus();
    }
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: if (!modal && (page !== 4 || !queue.length)) {
            call({
                op: "list"
            });
            if (page === 4)
                nextCard();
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
        implicitHeight: 42
        implicitWidth: Math.max(40, content.width + (label ? 34 : 14))
        radius: height / 2
        color: mouse.containsMouse && enabled ? Qt.lighter(bg.a ? bg : panel, 1.23) : bg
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
            color: "#16151c"
            border.color: parent.activeFocus ? lilac : "#38353f"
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
        bg: page === index ? "#403653" : "transparent"
        property bool full: rail.width > 170
        tip: full ? "" : labels[index]
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 16
            spacing: 16
            Glyph {
                icon: ["home", "browse", "stats", "settings"][index]
                ink: page === index ? lilac : dim
            }
            T {
                visible: full
                text: labels[index]
                color: page === index ? lilac : dim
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
        width: expanded || (!wide && narrowMenu) ? 208 : 78
        color: theme.surfaceContainerLow || "#1a191f"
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
                ink: lilac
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
            bg: lilac
            ink: "#2b2043"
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
                text: page === 4 ? deckName(selected) : labels[page]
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
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Scene {
                        anchors.fill: parent
                    }
                    Column {
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        T {
                            text: "Today’s review"
                            font.pixelSize: 16
                            color: "#e2dbfc"
                            weight: 625
                        }
                        T {
                            text: pending(0).length + (pending(0).length === 1 ? " card" : " cards")
                            font.pixelSize: w.height < 650 ? 32 : 42
                            weight: 755
                        }
                        T {
                            text: today + " answers today"
                            color: "#cec5df"
                            font.pixelSize: 14
                        }
                        Item {
                            width: 1
                            height: w.height < 650 ? 0 : 10
                        }
                        B {
                            label: db.cards.length ? (pending(0).length ? "Start review" : "All caught up") : "Add a note"
                            icon: "go"
                            bg: lilac
                            ink: "#271f3e"
                            enabled: !db.cards.length || pending(0).length > 0
                            onClicked: db.cards.length ? start(0) : edit({}, 0)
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
                                    color: index === 6 ? "#edb3ca" : "#afa0e4"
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
                    ink: lilac
                    bg: "#302a40"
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
                    model: db.decks
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        property var list: due.filter(c => c.deck === modelData.id)
                        width: ListView.view.width
                        height: Math.min(76, Math.max(52, ListView.view.height / 4))
                        color: hover.containsMouse ? "#2a2833" : "transparent"
                        Rectangle {
                            height: 1
                            width: parent.width - 44
                            x: 22
                            color: "#302e38"
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (pending(modelData.id).length)
                                start(modelData.id)
                            else {
                                navigate(1);
                                selected = modelData.id;
                            }
                        }
                        Rectangle {
                            x: 19
                            width: 40
                            height: 40
                            radius: 14
                            anchors.verticalCenter: parent.verticalCenter
                            color: ["#41354e", "#2d3b51", "#29413e", "#483340"][index % 4]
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
                                color: [lilac, tones[0], tones[2], tones[1]][index % 4]
                            }
                        }
                        T {
                            x: 73
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            width: parent.width - 130 - deckTable.cell * 3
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
                                    text: list.filter(c => c.state === index).length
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
                    placeholderText: "Search notes or tags"
                    Layout.fillWidth: true
                }
                B {
                    label: selected ? deckName(selected).slice(0, 13) + "  ×" : "Add note"
                    bg: panel
                    onClicked: selected ? selected = 0 : edit({}, 0)
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: db.cards.filter(c => !c.reverse && (!selected || selected === c.deck) && [c.front, c.reading, c.meaning, c.tags, c.extra, deckName(c.deck)].join(" ").toLowerCase().includes(search.text.toLowerCase()))
                ScrollBar.vertical: ScrollBar {}
                T {
                    visible: parent.count === 0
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
                                text: modelData.meaning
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
                            ink: lilac
                            onClicked: edit(modelData, 0)
                        }
                    }
                }
            }
        }
        ColumnLayout {
            visible: page === 2
            anchors.fill: parent
            anchors.topMargin: 96
            anchors.bottomMargin: 24
            spacing: 16
            Heading {
                text: db.days.reduce((a, b) => a + b, 0) + " answers in 91 days"
            }
            Box {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(255, w.height * .34)
                Grid {
                    anchors.centerIn: parent
                    rows: 7
                    columns: 13
                    flow: Grid.TopToBottom
                    spacing: 4
                    Repeater {
                        model: 91
                        Rectangle {
                            required property int index
                            property int n: db.days[index]
                            width: Math.min(26, (parent.parent.height - 55) / 7)
                            height: width
                            radius: 5
                            color: n ? Qt.tint("#403652", Qt.rgba(.78, .7, 1, Math.min(1, n / 30))) : "#33313d"
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                ToolTip.visible: containsMouse
                                ToolTip.text: Qt.formatDate(new Date(Date.now() - (90 - index) * 86400000), "MMM d") + " · " + parent.n
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Repeater {
                    model: 4
                    Box {
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        radius: 18
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            T {
                                text: ["Again", "Hard", "Good", "Easy"][index]
                                color: dim
                            }
                            Heading {
                                text: db.ratings[index] || 0
                                color: lilac
                            }
                        }
                    }
                }
            }
            Item {
                Layout.fillHeight: true
            }
        }
        ColumnLayout {
            visible: page === 3
            anchors.fill: parent
            anchors.topMargin: 100
            spacing: 22
            Heading {
                text: "Study"
            }
            RowLayout {
                T {
                    text: "New cards per day"
                    Layout.fillWidth: true
                }
                SpinBox {
                    from: 0
                    to: 999
                    value: db.limit || 0
                    onValueModified: call({
                        op: "settings",
                        limit: value
                    })
                }
            }
            RowLayout {
                T {
                    text: "Desired retention (%)"
                    Layout.fillWidth: true
                }
                SpinBox {
                    from: 70
                    to: 99
                    value: db.retention || 90
                    onValueModified: call({
                        op: "settings",
                        retention: value
                    })
                }
            }
            Heading {
                text: "Collection"
            }
            B {
                label: "Back up now"
                bg: panel
                onClicked: if (call({
                    op: "backup"
                }))
                    notice("Backup saved")
            }
            T {
                text: "Kioku  0.1.0 alpha    ·    " + (db.demo ? "Demo collection" : "Local collection")
                color: dim
            }
            Item {
                Layout.fillHeight: true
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
                    tip: "Edit   E"
                    onClicked: edit(card, 0)
                }
                B {
                    visible: !zen
                    icon: "undo"
                    enabled: done > 0
                    tip: "Undo   Ctrl+Z"
                    onClicked: undo()
                }
                B {
                    icon: "zen"
                    tip: "Zen   Z"
                    onClicked: zen = !zen
                }
            }
            Column {
                visible: !queue.length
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
                    text: deckName(card.deck) + "    ·    " + queue.length + " remaining"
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
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Line {
                            visible: revealed && card.reading !== ""
                            text: card.reading || ""
                            color: lilac
                            font.pixelSize: 22
                            font.family: "Noto Sans CJK JP"
                        }
                        Line {
                            text: card.reverse ? card.meaning : card.front || ""
                            font.pixelSize: text.length > 12 ? 32 : 58
                            font.family: "Noto Sans CJK JP"
                        }
                        Rectangle {
                            visible: revealed
                            width: 120
                            height: 1
                            color: "#504a5c"
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                        Line {
                            visible: revealed
                            text: card.reverse ? card.front : card.meaning || ""
                            font.pixelSize: 24
                        }
                        Line {
                            visible: revealed
                            text: card.extra || ""
                            color: dim
                            font.pixelSize: 17
                        }
                        Line {
                            visible: revealed && !!card.pitch
                            text: "Pitch   " + card.pitch
                            color: lilac
                        }
                        B {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: revealed && !!card.audio
                            label: "Replay   R"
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
                label: "Show answer    ·    Space"
                bg: lilac
                ink: "#221e30"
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
                            bg: ["#482d3b", "#473833", "#25413e", "#3d3454"][index]
                            ink: [tones[1], "#f6c593", tones[2], lilac][index]
                            label: (body.width > 520 ? (index + 1) + "   " : "") + ["Again", "Hard", "Good", "Easy"][index]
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
    component Line: T {
        width: answer.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
    Popup {
        id: dialog
        property int did: 0
        anchors.centerIn: parent
        modal: true
        focus: true
        width: 380
        height: 240
        padding: 4
        background: Box {
            border.color: "#474052"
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
                    visible: dialog.did !== 0 && !db.cards.some(c => c.deck === dialog.did)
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
                    bg: lilac
                    ink: "#251b32"
                    onClicked: {
                        let first = !db.decks.length;
                        if (call({
                            op: "deck",
                            id: dialog.did,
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
    Drawer {
        id: editor
        edge: Qt.RightEdge
        width: Math.min(w.width, 486)
        height: w.height
        padding: 24
        dragMargin: 0
        property int note: 0
        property var keys: ["front", "reading", "meaning", "extra", "tags", "pitch", "audio"]
        background: Rectangle {
            color: panel
        }
        onOpened: remove.label = "Delete"
        function save() {
            let q = {
                op: "save",
                deck: deckBox.currentValue,
                note: note,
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
                    textRole: "name"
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
                        height: 126
                        radius: 18
                        color: "#302a40"
                        Column {
                            width: parent.width - 30
                            anchors.centerIn: parent
                            spacing: 4
                            Repeater {
                                model: [1, 0, 2]
                                T {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: fields.count === 7 ? fields.itemAt(modelData).text : ""
                                    color: modelData === 1 ? lilac : fg
                                    font.pixelSize: [27, 15, 16][modelData]
                                }
                            }
                        }
                    }
                    Repeater {
                        id: fields
                        model: 7
                        Field {
                            required property int index
                            width: form.width
                            leftPadding: 108
                            property string caption: ["Prompt *", "Reading", "Meaning *", "Example", "Tags", "Pitch", "Audio"][index]
                            T {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 14
                                text: parent.caption
                                color: lilac
                                font.pixelSize: 13
                            }
                            placeholderText: ["日本語", "にほんご", "Japanese language", "Sentence or explanation", "genki/01", "Accent number", "Absolute file path"][index]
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
                            id: editor.note
                        }))
                            editor.close();
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                B {
                    label: "Save note"
                    bg: lilac
                    ink: "#241d31"
                    onClicked: editor.save()
                }
            }
        }
    }
    component Pick: ComboBox {
        implicitHeight: 44
        background: Rectangle {
            color: "#34303e"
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
            color: lilac
        }
    }
    Popup {
        id: toast
        anchors.centerIn: parent
        width: Math.min(420, w.width - 40)
        background: Box {
            color: "#55435b"
        }
        contentItem: T {
            id: msg
            wrapMode: Text.Wrap
        }
    }
    Timer {
        id: delay
        interval: 3300
        onTriggered: toast.close()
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
        model: ["Space", "1", "2", "3", "4", "Ctrl+Z", "E", "R", "Z", "Esc"]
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
    Component.onCompleted: {
        call({
            op: "list"
        });
        if (!db.demo)
            return;
        if (initialPage === "review") {
            start(1);
            flip();
        }
        if (initialPage === "editor")
            edit(db.cards[0], 1);
        if (initialPage === "small") {
            width = 640;
            height = 660;
        }
        if (initialPage === "stats")
            page = 2;
        if (initialPage === "browse")
            page = 1;
        if (initialPage === "smoke")
            Qt.callLater(function () {
                deckDialog(0);
                deckTitle.text = "Test deck";
                saveDeck.clicked();
                let d = db.decks.find(d => d.name === "Test deck");
                edit({}, d.id);
                fields.itemAt(0).text = "雪";
                fields.itemAt(2).text = "Snow";
                editor.save();
                start(d.id);
                if (card.front !== "雪")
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
