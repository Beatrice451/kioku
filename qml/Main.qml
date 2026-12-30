import "Blocks.js" as Blocks
import "Study.js" as Study
import "Russian.js" as Russian
import QtQuick.Dialogs
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia

ApplicationWindow {
    id: w
    readonly property string japaneseFont: Qt.platform.os === "windows" ? "Yu Gothic UI" : "Noto Sans CJK JP"
    readonly property bool russian: db.language === "ru"
    readonly property var calendarLocale: Qt.locale(russian ? "ru_RU" : "en_US")

    function t(source) {
        return russian ? Russian.translate(source) : source;
    }
    function quantity(n, unit) {
        return Russian.quantity(n, unit, russian);
    }
    function strokeSummary(count) {
        return russian ? "Черт — " + (count || 0) + "   ·   Ключ " : (count || 0) + " strokes   ·   Radical ";
    }
    function reviewCount(n) {
        return russian ? "Повторить · " + n : "Review " + n + " due";
    }
    function typeName(type) {
        return type.id === type.base && type.name === type.base ? t(type.name) : type.name;
    }
    function displayTypes(types) {
        return types.map(type => ({id:type.id, name:typeName(type)}));
    }
    function fieldText(field, key = "label") {
        return russian ? Russian.fieldText(field, key) : field[key];
    }
    function blockName(type, key) {
        const f = type?.fields?.find(item => item.key === key);
        return f ? fieldText(f) : t(Blocks.label(type,key));
    }
    visible: true
    width: 1140
    height: 760
    minimumWidth: 520
    minimumHeight: 520
    title: db.demo ? w.t("Meguri — Demo") : "Meguri"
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
    readonly property bool wide: width >= 900
    readonly property bool shortWindow: height < 650
    readonly property int headerY: shortWindow ? 14 : 26
    readonly property int headerHeight: headerY * 2 + 42
    readonly property int railWidth: width < 720 ? 62 : 78
    onWideChanged: narrowMenu = false
    property bool expanded: !!db.expanded && wide
    property bool narrowMenu: false
    property int selected: 0
    property var queue: []
    property var card: queue[0] || ({})
    readonly property var studyType: db.templates?.types?.find(t => t.id === card.kind)
    readonly property var studyVariant: studyType?.variants?.find(v => v.slot === card.reverse && card.reverse >= 2)
    property bool revealed: false
    property var times: []
    property int done: 0
    readonly property var bindings: db.shortcuts || []
    property bool modal: studio.visible || imagePicker.visible || anki.visible || batch.visible || draftPreview.visible || designer.visible || library.visible || kanjiPanel.visible || keyDialog.visible || editor.opened || dialog.opened || jobs.visible || wizard.visible || restorePicker.visible || importPicker.visible
    property var today: db.days[90]
    property int requestId: 0
    property int offset: 0
    property bool loading: false
    property bool initialized: false
    property bool filtered: false
    property string tagFilter: ""
    readonly property var tagPaths: [w.t("All tags")].concat(db.tags || [])
    readonly property int remaining: db.remaining || 0
    function payload(q) {
        q.view = page === 1 ? "browse" : page === 4 ? "review" : "summary";
        q.selected = selected;
        q.statsDeck = page === 2 ? statsDeck : 0;
        q.offset = offset;
        if (page === 1 || filtered) {
            q.scope = browse.scope;
            q.tag = tagFilter;
            q.search = search.text;
        }
        return JSON.stringify(q);
    }
    property real restoreScroll: -1
    function refresh(keepPosition = false) {
        restoreScroll = keepPosition && page === 1 ? matchesList.contentY - matchesList.originY : -1;
        debounce.stop();
        loading = true;
        backend.submit(++requestId, payload({
            op: "list"
        }));
    }
    function filterChanged() {
        if (page !== 1)
            return;
        browse.clear();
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
            if (batch.busy && token === batch.token) {
                batch.finish(JSON.parse(output));
                return;
            }
            if (token !== requestId)
                return;
            loading = false;
            if (!applyResult(JSON.parse(output)))
                return;
            if (page === 4)
                nextCard();
            if (page === 1) {
                matchesList.forceLayout();
                if (restoreScroll >= 0)
                    matchesList.contentY = matchesList.originY + Math.max(0, Math.min(restoreScroll,matchesList.contentHeight-matchesList.height));
                else matchesList.positionViewAtBeginning();
            }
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
    property var labels: [w.t("Home"), w.t("Browse"), w.t("Statistics"), w.t("Settings"), w.t("Review")]
    function call(q, onError) {
        requestId++;
        loading = false;
        debounce.stop();
        const result = JSON.parse(backend.request(payload(q)));
        if (result.error && onError) {
            onError(w.t(result.error));
            return false;
        }
        return applyResult(result);
    }
    function applyResult(r) {
        if (r.error) {
            notice(w.t(r.error));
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
                name: w.t("All decks")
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
        browse.scope = "";
        browse.clear();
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
        reviewResponse.clear();
        Qt.callLater(reviewResponse.focusInput);
        queue = db.cards;
        reviewScroll.contentY = 0;
        shownAt = Date.now();
        if (queue.length && answer.autoplay) play();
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
            reviewScroll.contentY = 0;
            appear.restart();
            play();
        }
    }
    function play() {
        if (answer.autoplay) playFile(card.audio);
    }
    function playFile(path) {
        if (path) {
            audio.stop();
            let local = path.startsWith("media/") ? db.dataRoot + "/" + path : path;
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
        narrowMenu = false;
        if (!db.decks.length) {
            deckDialog(0);
            return;
        }
        editor.matches = [];
        editor.examples = [];
        editor.exampleIndex = -1;
        editor.note = c.note || 0;
        editor.attachments = c.attachments || [];
        editor.stamp = c.stamp || "";
        deckBox.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === (c.deck || id)));
        editor.activate(c.kind || db.templates.defaults[deckBox.currentValue] || "Vocabulary", c);
        if (editor.japanese && editor.note && c.front && c.reading && c.meaning) {
            const kana = Blocks.kanaFor(c.front, c.reading);
            const gloss = editor.currentType.base === "Kanji" ? editor.character.exampleMeaning : c.meaning;
            editor.loadExamples(c.front, kana, gloss || c.meaning, false);
        }
        editorScroll.contentY = 0;
        both.checked = !!c.both;
        editor.open();
        fields.field(0).forceActiveFocus();
    }
    function deckDialog(id) {
        dialog.issue = "";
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
            if (!loading && !browse.selecting && !matchesList.moving && !search.inputMethodComposing)
                refresh(true);
        }
    }
    MediaPlayer {
        id: audio
        audioOutput: AudioOutput {}
        onErrorOccurred: notice(errorString)
    }
    component MeguriLogo: Image {
        source: "qrc:/packaging/meguri-srs.png"
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(width, height)
        smooth: true
        width: 30
        height: 30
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
        property real labelLimit: 10000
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
                textFormat: Text.PlainText
                width: Math.min(implicitWidth, b.labelLimit)
                elide: Text.ElideRight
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
        ToolTip.delay: 450
        ToolTip.visible: tip !== "" && mouse.containsMouse
        ToolTip.text: tip
    }
    component Field: TextField {
        color: fg
        placeholderTextColor: dim
        font.pixelSize: 15
        leftPadding: 14
        implicitHeight: 44
        rightPadding: 14
        selectByMouse: true
        background: Rectangle {
            radius: 12
            color: w.inputColor
            border.color: parent.activeFocus ? w.accentColor : w.edgeColor
        }
    }
    component Scrim: Rectangle {
        color: Qt.rgba(0, 0, 0, w.lightMode ? .20 : .42)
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
        width: rail.width - 2*rail.inset
        height: 48
        bg: page === index ? w.selectionColor : "transparent"
        property bool full: rail.width > 170
        tip: full ? "" : labels[index]
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: full ? 16 : Math.round((parent.width - width)/2)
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
        readonly property int inset: w.railWidth === 62 ? 8 : 12
        width: expanded || (!wide && narrowMenu) ? expandedWidth : w.railWidth
        color: w.railColor
        Behavior on width {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
        B {
            x: Math.round((w.railWidth - width)/2)
            y: w.headerY
            icon: "menu"
            tip: w.t("Toggle sidebar   Ctrl+B")
            onClicked: toggle()
        }
        Row {
            x: w.railWidth - 4
            y: w.headerY + 6
            spacing: 10
            visible: rail.width > 170
            MeguriLogo {}
            T {
                text: "Meguri"
                font.pixelSize: 22
                weight: 755
            }
        }
        Column {
            x: rail.inset
            y: w.headerHeight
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
            label: rail.width > 170 ? w.t("Add note") : ""
            tip: w.t("Add note   Ctrl+N")
            width: rail.width - (w.railWidth - 46)
            height: 46
            bg: w.accentColor
            ink: w.onAccent
            onClicked: edit({}, selected)
        }
        Nav {
            x: rail.inset
            y: parent.height - 78
            index: 3
        }
    }
    Rectangle {
        anchors.fill: parent
        z: 4
        color: "#66000000"
        visible: narrowMenu && !wide && rail.visible
        MouseArea { anchors.fill: parent; onClicked: narrowMenu = false }
        Shortcut { sequence: "Esc"; enabled: narrowMenu && !modal; onActivated: narrowMenu = false }
    }
    Item {
        id: body
        anchors.fill: parent
        readonly property int navWidth: rail.visible ? (wide ? rail.width : w.railWidth) : 0
        readonly property int maxWidth: page === 3 ? 1120 : page === 2 ? 1160 : page === 4 ? 1120 : 1350
        readonly property int pad: Math.max(Math.round(Math.min(36, w.width * .032)), Math.floor((w.width-navWidth-maxWidth)/2))
        anchors.leftMargin: navWidth + pad
        anchors.rightMargin: pad
        Row {
            y: w.headerY
            spacing: 12
            visible: !zen
            B {
                visible: page === 4
                icon: "back"
                onClicked: navigate(0)
            }
            T {
                text: page === 4 ? (filtered ? tagFilter || w.t("Selection") : deckName(selected)) : labels[page]
                font.pixelSize: page === 4 ? 22 : 29
                weight: 755
                height: 42
                width: Math.min(implicitWidth, body.width - 188)
                elide: Text.ElideRight
            }
        }
        Row {
            anchors.right: parent.right
            y: w.headerY
            spacing: 10
            visible: page !== 4 && page !== 3
            Glyph {
                icon: "calendar"
                ink: dim
                width: 17
                anchors.verticalCenter: parent.verticalCenter
            }
            T {
                text: new Date().toLocaleDateString(w.calendarLocale, w.russian ? (body.width > 570 ? "dddd, d MMMM" : "d MMM") : (body.width > 570 ? "dddd, MMMM d" : "MMM d"))
                color: dim
                height: 42
                font.pixelSize: 14
            }
        }
        RowLayout {
            anchors.right: parent.right
            y: w.headerY
            visible: page === 3
            spacing: 10
            T { text: w.t("Language"); color: dim; visible: body.width > 450 }
            Pick {
                id: languagePicker
                Layout.preferredWidth: 140
                Layout.preferredHeight: 42
                Accessible.name: w.t("Language")
                model: ["English", "Русский"]
                currentIndex: w.russian ? 1 : 0
                onActivated: index => {
                    if (!call({op:"settings",language:index ? "ru" : "en"}))
                        currentIndex = Qt.binding(() => w.russian ? 1 : 0);
                }
            }
        }
        ColumnLayout {
            visible: page === 0
            y: w.headerHeight
            width: parent.width
            height: Math.min(parent.height - y - (w.shortWindow ? 16 : 28), implicitHeight)
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(w.shortWindow ? 176 : 210, Math.min(240,Math.round(w.height * .31)))
                Layout.minimumHeight: Layout.preferredHeight
                Layout.maximumHeight: Layout.preferredHeight
                spacing: 18
                Box {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Column {
                        x: body.width < 600 ? 20 : 26
                        width: parent.width - 2*x
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        T {
                            text: !db.decks.length ? w.t("Welcome to Meguri") : w.t("Today’s review")
                            font.pixelSize: 16
                            color: w.accentColor
                            weight: 625
                        }
                        T {
                            width: parent.width
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 21
                            text: !db.decks.length ? w.t("Your first deck") : w.quantity(pending(0), "card")
                            font.pixelSize: w.height < 650 ? 32 : 42
                            weight: 755
                        }
                        T {
                            text: !db.decks.length ? w.t("Create a deck to add your first note.") : w.quantity(today, "answer")
                            color: dim
                            font.pixelSize: 14
                        }
                        Item {
                            width: 1
                            height: w.height < 650 ? 0 : 10
                        }
                        B {
                            label: !db.decks.length ? w.t("Create deck") : db.total ? (pending(0) ? w.t("Start review") : w.t("All caught up")) : w.t("Add a note")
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
                        text: w.t("Activity")
                        font.pixelSize: 17
                        weight: 755
                    }
                    T {
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        y: 22
                        text: w.t("Last 7 days")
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
                                    text: new Date(Date.now() - (6 - index) * 86400000).toLocaleDateString(w.calendarLocale, "ddd")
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
                Layout.preferredHeight: w.shortWindow ? 60 : 76
                Layout.minimumHeight: Layout.preferredHeight
                Heading {
                    text: w.t("Decks")
                    anchors.verticalCenter: parent.verticalCenter
                }
                B {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "plus"
                    label: w.t("New deck")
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
                property int cell: Math.min(88, Math.max(56, width * .135))
                Layout.preferredHeight: db.decks.length ? Math.max(340, 58+76*deckRows.count) : 184
                Layout.alignment: Qt.AlignTop
                T {
                    visible: db.decks.length > 0
                    x: 24
                    y: 17
                    text: w.t("Deck name")
                    font.pixelSize: 13
                    color: dim
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 54
                    visible: db.decks.length > 0
                    y: 17
                    Repeater {
                        model: [w.t("New"), w.t("Learn"), w.russian ? "Повт." : "Review"]
                        T {
                            text: modelData
                            horizontalAlignment: Text.AlignHCenter
                            width: deckTable.cell
                            font.pixelSize: 13
                            color: dim
                        }
                    }
                }
                Column {
                    visible: !db.decks.length
                    anchors.centerIn: parent
                    spacing: 6
                    T { text: w.t("Already have cards?"); color: dim; anchors.horizontalCenter: parent.horizontalCenter }
                    B {
                        label: w.t("Import from Anki")
                        bg: w.raisedColor
                        ink: w.accentColor
                        anchors.horizontalCenter: parent.horizontalCenter
                        onClicked: openImport()
                    }
                }
                ListView {
                    id: deckRows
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
                            tip: w.t("Toggle subdecks")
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
                                font.family: w.japaneseFont
                                font.pixelSize: 20
                                color: [w.accentColor, tones[0], tones[2], tones[1]][index % 4]
                            }
                        }
                        T {
                            x: 68 + inset
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            ToolTip.visible: truncated && hover.containsMouse
                            ToolTip.delay: 550
                            ToolTip.text: modelData.name.slice(0,160)
                            width: parent.width - 130 - deckTable.cell * 3 - inset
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
                                    fontSizeMode: Text.HorizontalFit
                                    minimumPixelSize: 10
                                    weight: 730
                                    color: tones[index]
                                }
                            }
                        }
                        B {
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            id: deckOptions
                            tip: w.t("Deck options")
                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Repeater {
                                    model: 3
                                    Rectangle {
                                        width: 3
                                        height: 3
                                        radius: 1.5
                                        color: deckOptions.ink
                                    }
                                }
                            }
                            ink: dim
                            onClicked: deckDialog(modelData.id)
                        }
                    }
                }
            }
        }
        ColumnLayout {
            id: browse
            property string scope: ""
            property bool selecting: false
            property bool all: false
            property var ids: []
            readonly property int count: all ? (db.matches || 0)-ids.length : ids.length
            readonly property bool compact: width < 670
            function clear() {
                all = false;
                ids = [];
                selecting = false;
            }
            function toggle(id) {
                selecting = true;
                ids = ids.includes(id) ? ids.filter(n => n !== id) : ids.concat([id]);
            }
            onScopeChanged: filterChanged()
            visible: page === 1
            anchors.fill: parent
            anchors.topMargin: w.headerHeight
            anchors.bottomMargin: w.shortWindow ? 14 : 24
            spacing: w.shortWindow ? 8 : 12
            RowLayout {
                spacing: 8
                Field {
                    id: search
                    onTextChanged: filterChanged()
                    placeholderText: browse.compact ? w.t("Search notes") : w.t("Search notes or tags")
                    Layout.fillWidth: true
                }
                Pick {
                    id: tagBox
                    model: tagPaths
                    currentIndex: Math.max(0, tagPaths.indexOf(tagFilter, 1))
                    Layout.preferredWidth: Math.min(body.width * .3, 166)
                    onActivated: tagFilter = currentIndex > 0 ? currentText : ""
                }
                B {
                    label: w.t("Add note")
                    bg: panel
                    onClicked: edit({}, selected)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Pick {
                    Layout.preferredWidth: browse.compact ? (w.russian ? 158 : 134) : 180
                    model: [w.t("All notes"),w.t("Duplicates"),w.t("Suspended")]
                    readonly property var scopes: ["","duplicates","paused"]
                    currentIndex: scopes.indexOf(browse.scope)
                    onActivated: i => browse.scope = scopes[i]
                }
                Pick {
                    visible: !browse.compact
                    Layout.preferredWidth: Math.min(196,browse.width*.22)
                    model: [{id:0,path:w.t("All decks")}].concat(db.decks)
                    textRole: "path"
                    currentIndex: Math.max(0,model.findIndex(d => d.id === selected))
                    onActivated: i => selected = model[i].id
                }
                T {
                    Layout.fillWidth: true
                    text: loading ? w.t("Searching…") : browse.selecting ? browse.count+w.t(" selected") : w.quantity(db.matches || 0, "note")
                    elide: Text.ElideRight
                    color: dim
                }
                B {
                    label: browse.selecting ? w.t("Cancel") : w.t("Select")
                    ink: w.accentColor
                    enabled: !loading && (browse.selecting || db.matches > 0)
                    onClicked: {
                        if (browse.selecting) browse.clear();
                        else browse.selecting = true;
                    }
                }
                B {
                    visible: !browse.compact && !browse.selecting
                    label: w.reviewCount(remaining)
                    icon: "go"
                    ink: w.accentColor
                    bg: w.raisedColor
                    enabled: !loading && remaining > 0
                    onClicked: start(selected,true)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: browse.selecting || browse.compact || db.matches > db.pageSize
                Pick {
                    visible: browse.compact && !browse.selecting
                    Layout.preferredWidth: w.russian ? 144 : Math.min(140,browse.width*.31)
                    model: [{id:0,path:w.t("All decks")}].concat(db.decks)
                    textRole: "path"
                    currentIndex: Math.max(0,model.findIndex(d => d.id === selected))
                    onActivated: i => selected = model[i].id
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
                Item { Layout.fillWidth: true }
                B {
                    visible: browse.selecting
                    label: browse.all && !browse.ids.length ? w.t("Clear") : w.t("All ")+(db.matches || 0)
                    ink: w.accentColor
                    enabled: !loading
                    onClicked: {
                        browse.all = !browse.all || !!browse.ids.length;
                        browse.ids = [];
                    }
                }
                B {
                    visible: browse.selecting
                    label: browse.compact ? w.t("Edit") : w.t("Edit selected")
                    enabled: !loading && browse.count > 0
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: batch.show(null)
                }
                B {
                    visible: browse.compact && !browse.selecting
                    property int dueCount: remaining
                    label: db.matches > db.pageSize ? w.t("Review") : w.reviewCount(dueCount)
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
                Column {
                    visible: !loading && !matchesList.count
                    anchors.centerIn: parent
                    spacing: 10
                    T {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: browse.scope === "duplicates" ? w.t("No duplicate prompts") : browse.scope === "paused" ? w.t("No suspended cards") : db.total ? w.t("No matching notes") : w.t("No notes yet")
                        color: dim
                    }
                    B {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !!(selected || browse.scope || search.text || tagFilter)
                        label: w.t("Clear filters")
                        ink: w.accentColor
                        bg: w.raisedColor
                        onClicked: navigate(1)
                    }
                }
                delegate: Box {
                    id: noteRow
                    required property var modelData
                    readonly property bool chosen: browse.all !== browse.ids.includes(modelData.note)
                    readonly property int paused: (modelData.siblings || []).filter(c => c.paused).length
                    color: chosen ? w.selectionColor : w.panel
                    width: ListView.view.width
                    height: w.shortWindow ? 64 : 76
                    radius: 16
                    MouseArea {
                        anchors.fill: parent
                        onClicked: mouse => {
                            if (browse.selecting || (mouse.modifiers & Qt.ControlModifier)) browse.toggle(noteRow.modelData.note);
                            else edit(noteRow.modelData,0);
                        }
                        cursorShape: Qt.PointingHandCursor
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: w.shortWindow ? 10 : 16
                        spacing: browse.compact ? 6 : 12
                        CheckBox {
                            visible: browse.selecting
                            checked: noteRow.chosen
                            onClicked: browse.toggle(noteRow.modelData.note)
                        }
                        T {
                            text: modelData.front
                            Layout.preferredWidth: Math.min(288,parent.width * .28)
                            maximumLineCount: 1
                            font.pixelSize: browse.compact ? 17 : 20
                            elide: Text.ElideRight
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            T {
                                text: modelData.meaning + (modelData.ru ? "  ·  " + modelData.ru : "")
                                maximumLineCount: 1
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            T {
                                text: (noteRow.paused ? noteRow.paused+w.t(" suspended   ·   ") : "") + deckName(modelData.deck) + "   " + modelData.tags
                                color: dim
                                font.pixelSize: 12
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        B {
                            visible: !browse.selecting
                            icon: "cards"
                            tip: w.t("Suspend or resume individual cards")
                            ink: noteRow.paused ? w.learnTone : dim
                            onClicked: batch.show(noteRow.modelData)
                        }
                        B {
                            visible: !browse.selecting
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
            anchors.topMargin: w.headerHeight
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
                        text: w.t("Last 91 days")
                        Layout.fillWidth: true
                    }
                    Pick {
                        Layout.preferredWidth: Math.min(290, statContent.width * .52)
                        model: [
                            {
                                id: 0,
                                path: w.t("All decks")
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
                                    text: [w.t("Answers"), w.t("Study time"), w.t("Per answer")][index]
                                    color: dim
                                    font.pixelSize: 14
                                }
                                Heading {
                                    font.pixelSize: statContent.width > 580 ? 25 : 19
                                    color: [w.accentColor, tones[2], tones[1]][index]
                                    text: [statContent.count, db.timed ? Math.floor(db.elapsed / 60000) + w.t("m ") + Math.floor(db.elapsed / 1000 % 60) + w.t("s") : "—", db.timed ? (db.elapsed / db.timed / 1000).toLocaleString(w.calendarLocale, "f", 1) + w.t(" s") : "—"][index]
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
                            text: w.t("Activity")
                            font.pixelSize: 18
                        }
                        T {
                            anchors.right: parent.right
                            anchors.rightMargin: 22
                            y: 23
                            text: (w.russian ? "Дней занятий — " : "") + db.days.filter(n => n > 0).length + (w.russian ? "" : " active days")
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
                                            return d.toLocaleDateString(w.calendarLocale, w.russian ? "d MMM" : "MMM d") + "  ·  " + parent.n;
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
                                text: w.t("Less")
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
                                text: w.t("More")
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
                                text: w.t("Answer ratings")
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
                                            text: [w.t("Again"), w.t("Hard"), w.t("Good"), w.t("Easy")][index]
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
                    text: w.t("Timing includes ") + (db.timed || 0) + w.t(" answers, capped at 60 seconds each.")
                    font.pixelSize: 13
                    color: dim
                }
            }
        }
        Flickable {
            id: preferences
            visible: page === 3
            anchors.fill: parent
            anchors.topMargin: w.headerHeight
            anchors.bottomMargin: 16
            contentHeight: settingsContent.implicitHeight
            function showDemoSection() {
                const end = Math.max(0, contentHeight-height);
                contentY = initialPage === "collection" ? end : Math.min(profilePanel.y, end);
            }
            onContentHeightChanged: if (db.demo && ["fsrs-view","collection"].includes(initialPage))
                Qt.callLater(showDemoSection)
            onHeightChanged: if (db.demo && ["fsrs-view","collection"].includes(initialPage))
                Qt.callLater(showDemoSection)
            clip: true
            ScrollBar.vertical: ScrollBar {}
            boundsBehavior: Flickable.StopAtBounds
            GridLayout {
                id: settingsContent
                width: preferences.width - 10
                columns: width >= 905 ? 2 : 1
                uniformCellWidths: true
                rowSpacing: 16
                columnSpacing: 16
                Box {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    opacity: y + height <= preferences.contentY ? 0 : 1
                    implicitHeight: templatesRow.implicitHeight + 40
                    RowLayout {
                        id: templatesRow
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12
                        Glyph { icon: "cards"; ink: w.accentColor }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Heading {
                                Layout.fillWidth: true
                                text: w.t("Card templates")
                                wrapMode: Text.Wrap
                            }
                            T {
                                Layout.fillWidth: true
                                text: w.t("Note fields and deck defaults")
                                font.pixelSize: 13
                                color: dim
                                wrapMode: Text.Wrap
                            }
                        }
                        B {
                            label: w.t("Manage")
                            bg: w.accentColor
                            ink: w.onAccent
                            onClicked: designer.show()
                        }
                    }
                }
                Box {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    opacity: y + height <= preferences.contentY ? 0 : 1
                    implicitHeight: resourcesRow.implicitHeight + 40
                    RowLayout {
                        id: resourcesRow
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12
                        Glyph { icon: "browse"; ink: w.accentColor }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Heading {
                                Layout.fillWidth: true
                                text: w.t("Offline resources")
                                wrapMode: Text.Wrap
                            }
                            T {
                                Layout.fillWidth: true
                                text: w.t("Dictionaries, examples, kanji, pitch and audio")
                                font.pixelSize: 13
                                color: dim
                                wrapMode: Text.Wrap
                            }
                        }
                        B {
                            label: w.t("Manage")
                            bg: w.accentColor
                            ink: w.onAccent
                            onClicked: library.open()
                        }
                    }
                }
                Box {
                    Layout.fillWidth: true
                    implicitHeight: study.implicitHeight + 44
                    ColumnLayout {
                        id: study
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Glyph {
                                icon: "clock"
                                ink: w.accentColor
                            }
                            Heading {
                                Layout.fillWidth: true
                                text: w.t("Study")
                            }
                            B {
                                label: w.t("Review keys")
                                bg: w.controlColor
                                onClicked: keyDialog.open()
                            }
                        }
                        Setting {
                            keyName: "limit"
                            caption: w.t("New cards per day")
                            low: 0
                            high: 999
                        }
                        Setting {
                            keyName: "reviewLimit"
                            caption: w.t("Daily reviews · 0 unlimited")
                            low: 0
                            high: 9999
                        }
                        RowLayout {
                            T { Layout.fillWidth: true; text: w.t("Queue order") }
                            Pick {
                                Layout.preferredWidth: study.width < 400 ? 168 : 188
                                model: [w.t("Due first"),w.t("New first"),w.t("Learning first")]
                                currentIndex: db.order || 0
                                onActivated: i => call({op:"settings",order:i})
                            }
                        }
                        Setting {
                            keyName: "again"
                            caption: w.t("Again delay")
                            low: 1
                            high: 10
                            suffix: w.t("min")
                        }
                        Setting {
                            keyName: "step"
                            caption: w.t("Second step · 0 off")
                            low: 0
                            high: 120
                            suffix: w.t("min")
                        }
                        CheckBox {
                            text: w.t("Hide related cards until tomorrow")
                            checked: !!db.bury
                            onClicked: call({
                                op: "settings",
                                bury: checked
                            })
                        }
                        Setting {
                            keyName: "relearn"
                            caption: w.t("Relearn delay · 0 uses Again delay")
                            low: 0
                            high: 120
                            suffix: w.t("min")
                        }
                    }
                }
                Box {
                    id: profilePanel
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: profileForm.implicitHeight + 44
                    ColumnLayout {
                        id: profileForm
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 22
                        spacing: 14
                        Heading { text: "FSRS"; Layout.preferredHeight: 42; verticalAlignment: Text.AlignVCenter }
                        Pick {
                            id: profilePicker
                            property int deckId: 0
                            Layout.fillWidth: true
                            model: [{id:0,path:w.t("Global defaults")}].concat(db.decks || [])
                            textRole: "path"
                            currentIndex: Math.max(0,model.findIndex(d => d.id === deckId))
                            onActivated: i => deckId = model[i].id
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: (profilePicker.deckId ? db.profiles?.[profilePicker.deckId] ? w.t("Custom settings for this deck only.") : w.t("Using global settings. Editing creates a deck override.") : w.t("Used by decks without overrides.")) + w.t(" Changes apply on the next rating.")
                        }
                        Setting {
                            profile: profilePicker.model[profilePicker.currentIndex]?.id || 0
                            keyName: "retention"
                            caption: w.t("Desired retention")
                            low: 70
                            high: 99
                            suffix: "%"
                        }
                        Setting {
                            profile: profilePicker.model[profilePicker.currentIndex]?.id || 0
                            keyName: "maximum"
                            caption: w.t("Maximum interval")
                            low: 1
                            high: 36500
                            suffix: w.t("days")
                        }
                        B {
                            visible: !!db.profiles?.[profilePicker.deckId]
                            label: w.t("Use global settings")
                            ink: w.accentColor
                            onClicked: call({op:"profile",deck:profilePicker.deckId,reset:true})
                        }
                    }
                }
                Box {
                    Layout.fillWidth: true
                    Layout.columnSpan: settingsContent.columns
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
                                text: w.t("Collection")
                            }
                        }
                        Setting {
                            keyName: "keep"
                            caption: w.t("Daily snapshots to keep")
                            low: 1
                            high: 365
                        }
                        T {
                            text: w.t("Daily snapshots include the database. Full backups also include attached media.")
                            color: dim
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                            font.pixelSize: 14
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 10
                            B {
                                label: w.t("Full backup")
                                bg: w.accentColor
                                ink: w.onAccent
                                onClicked: jobs.run({
                                    op: "backup"
                                }, w.t("Creating backup"))
                            }
                            B {
                                label: w.t("Restore…")
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: {
                                    restorePicker.currentFolder = fileUrl(db.dataRoot + "/backups");
                                    restorePicker.open();
                                }
                            }
                            B {
                                label: w.t("Check media")
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: jobs.run({
                                    op: "audit"
                                }, w.t("Checking audio"))
                            }
                            B {
                                label: w.t("Import…")
                                ink: w.accentColor
                                bg: w.controlColor
                                onClicked: openImport()
                            }
                        }
                    }
                }
                MeguriLogo {
                    Layout.columnSpan: settingsContent.columns
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                }
                T {
                    Layout.columnSpan: settingsContent.columns
                    text: "Meguri  0.1.0 beta 1    ·    " + (db.demo ? w.t("Demo collection") : w.t("Local collection"))
                        + w.t("\nPitch: Uros O. (Kanjium)   ·   Audio: Tofugu & WaniKani   ·   CC BY-SA 4.0")
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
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
                y: w.headerY
                spacing: 4
                B {
                    visible: !zen
                    icon: "edit"
                    enabled: queue.length > 0
                    tip: w.t("Edit   ") + (bindings[6] || "")
                    onClicked: edit(card, 0)
                }
                B {
                    visible: !zen
                    icon: "undo"
                    enabled: done > 0
                    tip: w.t("Undo   ") + (bindings[5] || "")
                    onClicked: undo()
                }
                B {
                    icon: "zen"
                    tip: w.t("Zen   ") + (bindings[8] || "")
                    onClicked: zen = !zen
                }
            }
            Column {
                visible: !loading && !queue.length
                anchors.centerIn: parent
                spacing: 20
                Heading {
                    text: w.t("All caught up")
                }
                B {
                    label: w.t("Back home")
                    bg: panel
                    onClicked: navigate(0)
                }
            }
            Box {
                visible: queue.length > 0
                anchors.fill: parent
                anchors.topMargin: w.shortWindow ? 66 : 88
                anchors.bottomMargin: w.shortWindow ? 88 : 108
                color: zen ? "transparent" : panel
                T {
                    visible: !zen
                    width: parent.width - 30
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: deckName(card.deck) + (w.studyVariant ? "   ·   "+w.studyVariant.name : "") + "    ·    " + (w.russian ? "Осталось " + remaining : remaining + " remaining")
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: w.shortWindow ? 12 : 22
                    color: dim
                    font.pixelSize: 14
                }
                Response {
                    id: reviewResponse
                    width: Math.min(540,parent.width-48)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    expected: Study.expected(w.studyType,w.card,w.card.reverse || 0)
                    back: w.revealed
                    onSubmit: w.flip()
                }
                Flickable {
                    anchors.fill: parent
                    anchors.bottomMargin: reviewResponse.visible ? reviewResponse.height+22 : w.shortWindow ? 14 : 22
                    anchors.margins: w.shortWindow ? 14 : 22
                    anchors.topMargin: zen ? 14 : w.shortWindow ? 42 : 60
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    id: reviewScroll
                    ScrollBar.vertical: ScrollBar {
                        policy: reviewScroll.contentHeight > reviewScroll.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                    }
                    contentHeight: Math.max(height, answer.implicitHeight)
                    CardFace {
                        id: answer
                        width: Math.min(820,parent.width-22)
                        anchors.centerIn: parent
                        schema: Blocks.cardType(w.studyType,w.studyVariant)
                        note: w.card
                        side: Blocks.side(card.reverse === 1, revealed)
                        NumberAnimation {
                            id: appear
                            target: answer
                            property: "opacity"
                            from: .35
                            to: 1
                            duration: 145
                        }
                    }
                }
            }
            B {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: w.shortWindow ? 22 : 34
                visible: !revealed && queue.length > 0
                label: w.t("Show answer    ·    ") + (bindings[0] || "")
                bg: w.accentColor
                ink: w.onAccent
                onClicked: flip()
            }
            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: w.shortWindow ? 12 : 22
                anchors.horizontalCenter: parent.horizontalCenter
                visible: revealed && queue.length > 0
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
                            readonly property string shortcut: bindings[index + 1] || ""
                            label: (width >= 132 && shortcut.length <= 6 ? shortcut + "   " : "") + [w.t("Again"), w.t("Hard"), w.t("Good"), w.t("Easy")][index]
                            tip: shortcut
                            onClicked: rate(index + 1)
                        }
                        T {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: w.russian ? (times[index] || "").replace(/m$/, " мин").replace(/d$/, " дн.") : times[index] || ""
                            color: dim
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
    Shortcut {
        sequence: "PgDown"
        enabled: page === 4 && !modal && !narrowMenu && !reviewResponse.typing
        onActivated: reviewScroll.contentY = Math.max(0,Math.min(reviewScroll.contentHeight-reviewScroll.height,reviewScroll.contentY+reviewScroll.height*.85))
    }
    Shortcut {
        sequence: "PgUp"
        enabled: page === 4 && !modal && !narrowMenu && !reviewResponse.typing
        onActivated: reviewScroll.contentY = Math.max(0,reviewScroll.contentY-reviewScroll.height*.85)
    }
    component Setting: RowLayout {
        id: setting
        required property string keyName
        required property string caption
        required property int low
        required property int high
        property int profile: 0
        readonly property var config: db.profiles?.[profile] || db
        property int amount: config[keyName] || 0
        property string suffix: ""
        Layout.fillWidth: true
        spacing: 6
        function change(n) {
            let q = profile ? {op:"profile",deck:profile,retention:config.retention,maximum:config.maximum} : {op:"settings"};
            q[keyName] = Math.max(low, Math.min(high, n));
            call(q);
            valueBox.text = String(amount);
        }
        T {
            Layout.fillWidth: true
            text: setting.caption
            font.pixelSize: setting.width < 400 ? 14 : 15
            wrapMode: Text.Wrap
        }
        Rectangle {
            implicitWidth: setting.width < 400 ? 168 : 188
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
                    label: "+"
                    ink: w.accentColor
                    implicitWidth: 38
                    implicitHeight: 38
                    enabled: setting.amount < setting.high
                    onClicked: setting.change(setting.amount + 1)
                }
            }
        }
    }
    // Only paths returned by the native picker in this process can be staged.
    property var imageDrafts: ({})
    function imageUrl(src) {
        if (typeof src !== "string") return "";
        if (/^media\/pic-[a-f0-9]{64}\.png$/.test(src)) return fileUrl(db.dataRoot + "/" + src);
        return Object.prototype.hasOwnProperty.call(imageDrafts,src) ? fileUrl(imageDrafts[src]) : "";
    }
    function taskName(slot) {
        return (slot < -10001 ? w.t("Mask") : w.t("Cloze")) + " " + Study.number(slot);
    }
    FileDialog {
        id: imagePicker
        title: w.t("Image")
        nameFilters: ["PNG, JPEG, BMP, WebP (*.png *.jpg *.jpeg *.bmp *.webp)"]
        onAccepted: studio.load(selectedFile.toString(),"")
    }
    Popup {
        id: studio
        onClosed: input=null
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: w.width
        height: w.height
        modal: true
        focus: true
        padding: w.width < 700 ? 14 : 26
        closePolicy: Popup.CloseOnEscape
        background: Rectangle { color: w.panel }
        property var input: null
        property bool masked: false
        property var photoData: ({src:"",masks:[]})
        property int target: 0
        property bool shown: false
        property int pos: -1
        property string error: ""
        readonly property var current: photoData.masks[pos]
        function begin(field,mask,content,group,back) {
            input=field;
            masked=mask;
            photoData=content;
            target=group;
            studio.shown=back;
            error="";
            tools.currentIndex=mask ? 0 : 2;
            canvas.clear();
            scaleBox.value=1;
            select(photoData.masks.length-1);
            open();
        }
        function select(index) {
            pos=index;
            maskLabel.text=current?.label || "";
            groupBox.value=current?.group || 1;
        }
        function load(url,rect) {
            const file=backend.stageImage(url,rect);
            if (!file) { error=w.t("Cannot load this image."); return; }
            useFile(file);
        }
        function useFile(file) {
            const token="draft-"+file.split("/").pop();
            w.imageDrafts[token]=file;
            photoData={src:token,masks:[],all:!!photoData.all};
            error="";
            select(-1);
            canvas.clear();
            scaleBox.value=1;
        }
        function patch(update) {
            const copy=photoData.masks.slice();
            if (update) copy[pos]=Object.assign({},current,update);
            else copy.splice(pos,1);
            photoData=Object.assign({},photoData,{masks:copy});
            select(Math.min(pos,copy.length-1));
        }
        function draw(points) {
            if (tools.currentIndex===2) {
                if (photoData.masks.length) {error=w.t("Crop before drawing masks.");return;}
                const a=points[0], b=points[2];
                load(w.imageUrl(photoData.src),[Math.min(a.x,b.x),Math.min(a.y,b.y),Math.abs(a.x-b.x),Math.abs(a.y-b.y)].join(","));
                return;
            }
            const group=Math.max(photoData.last || 0,...photoData.masks.map(m=>m.group))+1;
            if (photoData.masks.length>=256 || group>9999) {error=w.t("Too many groups.");return;}
            photoData=Object.assign({},photoData,{last:group,masks:photoData.masks.concat([{points:points,group:group,label:""}])});
            select(photoData.masks.length-1);
            error="";
        }
        Shortcut {
            sequence: "Escape"
            enabled: studio.opened && canvas.draft.length>0
            onActivated: canvas.clear()
        }
        Shortcut {
            sequence: "Ctrl+V"
            enabled: studio.opened && !!studio.input && !maskLabel.activeFocus && !imagePicker.visible
            onActivated: studio.load("","")
        }
        contentItem: ColumnLayout {
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Heading {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: studio.masked ? w.t("Occlusion") : w.t("Image")
                }
                B { visible: !!studio.input; label: w.t("Choose"); bg: w.controlColor; onClicked: imagePicker.open() }
                B { visible: !!studio.input; label: w.t("Paste"); bg: w.controlColor; onClicked: studio.load("","") }
                B { icon: "close"; tip: w.t("Close"); onClicked: studio.close() }
            }
            RowLayout {
                visible: !!studio.photoData.src
                Pick {
                    id: tools
                    visible: !!studio.input && studio.masked
                    Layout.preferredWidth: 162
                    model: [w.t("Rectangle"),w.t("Polygon"),w.t("Crop")]
                    onActivated: canvas.clear()
                }
                B {
                    visible: !!studio.input && tools.currentIndex===1
                    label: w.t("Finish")
                    enabled: canvas.draft.length>=3
                    bg: w.controlColor
                    onClicked: canvas.finish()
                }
                Slider { id: scaleBox; Layout.fillWidth: true; from: 1; to: 5; stepSize: .1 }
                T { text: Math.round(scaleBox.value*100)+"%" }
            }
            Rectangle {
                Layout.fillHeight: true
                Layout.fillWidth: true
                color: w.inputColor
                radius: 16
                T {
                    anchors.centerIn: parent
                    visible: !studio.photoData.src
                    text: w.t("Drop an image or press Ctrl+V")
                    color: dim
                }
                Flickable {
                    id: zoom
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: !studio.input
                    contentWidth: width*scaleBox.value
                    contentHeight: height*scaleBox.value
                    ScrollBar.vertical: ScrollBar {}
                    ScrollBar.horizontal: ScrollBar {}
                    Diagram {
                        id: canvas
                        width: zoom.contentWidth
                        height: zoom.contentHeight
                        source: w.imageUrl(studio.photoData.src)
                        masks: studio.photoData.masks
                        hideOthers: !!studio.photoData.all
                        selected: studio.pos
                        editing: !!studio.input
                        tool: tools.currentIndex
                        accent: w.accentColor
                        cover: w.dim
                        target: studio.target
                        revealed: studio.shown
                        onDrawn: points => studio.draw(points)
                        onPicked: index => studio.select(index)
                    }
                }
                DropArea {
                    anchors.fill: parent
                    enabled: !!studio.input
                    onDropped: drop => {if (drop.hasUrls) studio.load(drop.urls[0].toString(),"")}
                }
            }
            RowLayout {
                visible: !!studio.input && studio.masked && !!studio.current
                Pick {
                    Layout.preferredWidth: 76
                    model: studio.photoData.masks.map((m,i)=>"#"+(i+1))
                    currentIndex: studio.pos
                    onActivated: i=>studio.select(i)
                }
                T { text: w.t("Group") }
                SpinBox {
                    id: groupBox
                    Layout.preferredWidth: 112
                    editable: true
                    from: 1
                    to: 9999
                    onValueModified: studio.patch({group:value})
                }
                Field {
                    id: maskLabel
                    Layout.minimumWidth: 60
                    Layout.fillWidth: true
                    placeholderText: w.t("Answer")
                    onTextEdited: {
                        const masks=studio.photoData.masks.slice();
                        masks[studio.pos]=Object.assign({},studio.current,{label:text});
                        studio.photoData=Object.assign({},studio.photoData,{masks:masks});
                    }
                }
                B { label: "−"; tip:w.t("Remove"); bg:w.controlColor; onClicked:studio.patch(null) }
            }
            T {
                Layout.fillWidth: true
                visible: !!studio.error || (!!studio.input && !!studio.photoData.src)
                color: studio.error ? w.learnTone : dim
                font.pixelSize: 13
                wrapMode: Text.Wrap
                text: studio.error || (tools.currentIndex===2 ? w.t("Drag to crop.") : tools.currentIndex===1 ? w.t("Click corners, then Finish.") : w.t("Drag to hide a label. Equal group numbers form one card."))
            }
            RowLayout {
                visible: !!studio.input
                CheckBox {
                    visible: studio.masked
                    text: w.t("Hide other groups")
                    palette.windowText: w.fg
                    checked: !!studio.photoData.all
                    onClicked: studio.photoData=Object.assign({},studio.photoData,{all:checked})
                }
                Item { Layout.fillWidth:true }
                B {
                    label:w.t("Apply")
                    bg:w.accentColor
                    ink:w.onAccent
                    enabled: !!studio.photoData.src && (!studio.masked || studio.photoData.masks.length>0) && !canvas.draft.length
                    onClicked: {
                        studio.input.text=JSON.stringify(studio.photoData);
                        studio.close();
                    }
                }
            }
        }
    }

    component Response: Column {
        id: response
        required property string expected
        required property bool back
        signal submit()
        readonly property bool typing: input.activeFocus && input.visible
        function clear() { input.clear(); input.focus=false }
        function focusInput() { if (visible && !back && !studio.visible) input.forceActiveFocus() }
        function enter(value) { input.text=value; input.accepted() }
        visible: !!expected
        spacing: 4
        Field {
            id: input
            width: parent.width
            objectName: "typedResponse"
            visible: !response.back
            placeholderText: w.t("Type an answer · Enter")
            onAccepted: if (!inputMethodComposing) { focus=false; response.submit(); }
        }
        T {
            width: parent.width
            maximumLineCount: 3
            elide: Text.ElideRight
            visible: response.back
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            readonly property bool correct: !!input.text && Study.same(input.text,response.expected)
            color: correct ? w.reviewTone : input.text ? w.learnTone : w.fg
            text: (correct ? "✓ " : input.text ? "✗ "+input.text+"   →   " : "")+response.expected
        }
    }

    component CardFace: Column {
        id: faceView
        required property var note
        required property var schema
        required property string side
        property bool preview: false
        property int slot: note.reverse || 0
        readonly property bool back: side==="back" || side==="reverseBack"
        readonly property var parts: Study.parts(schema,note,slot,Blocks.layout(schema,side,db.templates))
        readonly property var details: Array.from(note.front || "").length === 1 &&
            parts.some(b => b.key === "kanji" || b.key === "strokes")
            ? JSON.parse(backend.kanji(note.front, true)) : ({})
        readonly property string fallback: ["front","reverseBack"].includes(side) ? "front" : "meaning"
        readonly property var rendered: Blocks.render(parts, note, details, parts.length ? fallback : "")
        readonly property bool autoplay: rendered.some(b => b.mode !== "hint" &&
            ((b.key === "audio" && b.value) || (note.attachments || []).some(a => a.key === b.key && a.kind === "audio" && a.path === note.audio)))
        spacing: 12
        Repeater {
            model: Blocks.rows(faceView.rendered)
            Row {
                id: pairRow
                required property var modelData
                spacing: 16
                Repeater {
                    model: pairRow.modelData
                    Item {
                        id: part
                        required property var modelData
                        readonly property string key: modelData.key
                        readonly property string caption: w.blockName(faceView.schema, key)
                        readonly property string format: faceView.schema?.fields?.find(f=>f.key===key)?.format || ""
                        readonly property bool rich: ["Markdown","Formula","Cloze"].includes(format)
                        readonly property bool special: rich || Study.visual(format) || format==="Code" || (key==="front" && ["Text","Multiline"].includes(format))
                        readonly property var assets: (faceView.note.attachments || []).filter(a => a.key === key && /^media\/anki-[a-f0-9]{64}\.[a-z0-9]+$/.test(a.path))
                        readonly property string value: modelData.value === "[Media]" && assets.length ? "" : modelData.value
                        property bool openHint: false
                        readonly property bool show: modelData.mode !== "hint" || openHint
                        width: (faceView.width - (pairRow.modelData.length - 1)*pairRow.spacing)/pairRow.modelData.length
                        readonly property var look: modelData.style || ({})
                        readonly property int alignment: look.align === "Left" ? Text.AlignLeft : look.align === "Right" ? Text.AlignRight : Text.AlignHCenter
                        readonly property var tone: ({Primary:fg, Muted:dim, Accent:w.accentColor})[look.ink] || look.ink
                        readonly property real outer: Math.min(width/5, look.margin || 0)
                        readonly property real inset: outer + Math.min(width/5, look.padding || 0)
                        height: inside.implicitHeight + 2*inset
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: part.outer
                            radius: part.look.radius || 0
                            color: ({Surface:w.raisedColor, Accent:w.selectionColor})[part.look.background] || part.look.background || "transparent"
                        }
                        Column {
                            id: inside
                            x: part.inset
                            y: part.inset
                            width: Math.max(0,part.width - 2*part.inset)
                            spacing: 5
                            B {
                                visible: !part.show
                                anchors.horizontalCenter: parent.horizontalCenter
                                label: w.t("Show ") + part.caption
                                labelLimit: Math.max(50, inside.width - 42)
                                bg: w.controlColor
                                ink: w.accentColor
                                onClicked: part.openHint = true
                            }
                            T {
                                visible: part.show && !!part.modelData.label
                                text: part.caption
                                textFormat: Text.PlainText
                                width: parent.width
                                horizontalAlignment: part.alignment
                                wrapMode: Text.Wrap
                                font.pixelSize: 13
                                color: w.accentColor
                            }
                            Loader {
                                active: part.show && Study.visual(part.format) && !!part.value
                                visible: active
                                width: parent.width
                                sourceComponent: Diagram {
                                    readonly property var info: Study.image(part.value)
                                    source: w.imageUrl(info.src)
                                    masks: info.masks
                                    target: faceView.slot < -10001 ? Study.number(faceView.slot) : 0
                                    hideOthers: !!info.all
                                    revealed: faceView.back
                                    height: Math.max(140,Math.min(width*.65,w.height*.48))
                                    accent: w.accentColor
                                    cover: w.dim
                                    onEnlarge: studio.begin(null,part.format==="Occlusion",info,target,revealed)
                                }
                            }
                            T {
                                width: parent.width
                                visible: part.show && part.special && !Study.visual(part.format)
                                textFormat: part.rich ? Text.RichText : Text.PlainText
                                text: !visible ? "" : part.rich ? Study.rich(part.format,part.value,faceView.slot,faceView.back) : part.value
                                font.family: part.look.font || (part.format==="Code" ? "monospace" : face.name)
                                font.pixelSize: part.look.size || (part.format==="Formula" ? 30 : part.format==="Code" ? 17 : part.key==="front" ? 26 : 20)
                                horizontalAlignment: part.look.align ? part.alignment : ["Markdown","Code"].includes(part.format) ? Text.AlignLeft : Text.AlignHCenter
                                wrapMode: Text.Wrap
                                weight: part.look.weight || 500
                                color: part.tone || fg
                            }

                            Ruby {
                                visible: part.show && !part.special && part.key === "front" && !!part.value
                                width: parent.width
                                ink: part.tone || fg
                                accent: w.accentColor
                                family: part.look.font || w.japaneseFont
                                weight: part.look.weight || 400
                                alignment: part.alignment
                                size: part.look.size || (base.length > 12 ? 30 : faceView.schema?.base === "Kanji" ? 72 : 54)
                                base: part.key === "front" ? part.value : ""
                                reading: part.modelData.ruby && Blocks.enabled(faceView.schema,"reading") ? faceView.note.reading || "" : ""
                            }
                            Rectangle {
                                visible: part.key === "divider" || part.key === "spacer"
                                width: Math.min(120, parent.width)
                                height: part.key === "divider" ? 1 : 16
                                color: part.key === "divider" ? w.edgeColor : "transparent"
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                            Pitch {
                                id: graph
                                width: parent.width
                                kana: part.show && part.key === "pitch" ? Blocks.kanaFor(faceView.note.front || "", faceView.note.reading || "") : ""
                                pitch: part.key === "pitch" ? part.value : ""
                                ink: part.tone || fg
                                accent: w.accentColor
                            }
                            T {
                                width: parent.width
                                visible: part.show && !part.special && (part.value || !part.assets.length) && !graph.visible && !["divider","spacer"].includes(part.key)
                                    && (!part.value || !["front","audio","kanji","strokes"].includes(part.key))
                                textFormat: Text.PlainText
                                horizontalAlignment: part.alignment
                                wrapMode: Text.Wrap
                                text: part.key === "title" ? part.modelData.text || "" : !part.value ? "-"
                                    : (part.modelData.label ? "" : ({pitch:w.t("Pitch  "),onyomi:"音  ",kunyomi:"訓  "})[part.key] || "") + part.value
                                color: part.tone || (part.key === "meaning" ? fg : ["pitch","onyomi","kunyomi","title"].includes(part.key) ? w.accentColor : dim)
                                font.family: part.look.font || face.name
                                font.weight: weight
                                font.pixelSize: part.look.size || (part.key === "meaning" ? faceView.side.startsWith("reverse") ? 30 : 24 : 18)
                                weight: part.look.weight || (part.key === "title" ? 700 : 500)
                            }
                            Repeater {
                                model: part.show ? part.assets : []
                                Loader {
                                    id: asset
                                    required property var modelData
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    sourceComponent: modelData.kind === "image" ? picture : clipButton
                                    Component {
                                        id: picture
                                        Image {
                                            asynchronous: true
                                            source: fileUrl(db.dataRoot + "/" + asset.modelData.path)
                                            sourceSize.width: 1200
                                            sourceSize.height: 900
                                            width: Math.min(inside.width,implicitWidth || 320)
                                            height: Math.min(340,implicitHeight || 120)
                                            fillMode: Image.PreserveAspectFit
                                        }
                                    }
                                    Component {
                                        id: clipButton
                                        B {
                                            label: w.t("Listen")
                                            onClicked: playFile(asset.modelData.path)
                                        }
                                    }
                                }
                            }
                            Loader {
                                anchors.horizontalCenter: parent.horizontalCenter
                                active: part.show && part.key === "strokes" && !!part.value
                                visible: active
                                sourceComponent: Column {
                                    spacing: 6
                                    StrokeDiagram {
                                        id: glyph
                                        width: Math.min(174,inside.width)
                                        height: width
                                        strokes: faceView.details.paths || []
                                        accent: w.accentColor
                                        ink: part.tone || fg
                                    }
                                    B {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        label: glyph.playing ? w.t("Pause") : glyph.progress >= glyph.count ? w.t("Replay") : w.t("Play strokes")
                                        bg: w.controlColor
                                        onClicked: glyph.toggle()
                                    }
                                }
                            }
                            B {
                                visible: part.show && part.key === "kanji" && !!part.value
                                anchors.horizontalCenter: parent.horizontalCenter
                                label: faceView.details.paths?.length ? w.t("Stroke order & vocabulary") : w.t("Kanji details")
                                labelLimit: Math.max(50, inside.width - 40)
                                bg: w.raisedColor
                                ink: w.accentColor
                                onClicked: kanjiPanel.show(faceView.details, faceView.note.deck)
                            }
                            B {
                                visible: part.show && part.key === "audio" && !!part.value
                                anchors.horizontalCenter: parent.horizontalCenter
                                label: faceView.preview || part.modelData.mode === "hint" ? w.t("Listen") : w.t("Replay   ") + (bindings[7] || "")
                                onClicked: playFile(part.value)
                            }
                        }
                    }
                }
            }
        }
    }
    Popup {
        id: kanjiPanel
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(w.width - 36, 596)
        height: Math.min(w.height - 36, sheet.implicitHeight + 44)
        padding: 22
        modal: true
        Overlay.modal: Scrim {}
        focus: true
        z: 40
        property var info: ({})
        property string status: ""
        property bool changed: false
        property int selectedWord: 0
        readonly property var words: info.related || []
        readonly property var word: words[selectedWord] || ({})
        function show(data, deck) {
            info = data;
            selectedWord = 0;
            targetDeck.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === deck));
            status = "";
            sheetScroll.contentY = 0;
            diagram.reset();
            open();
        }
        function addWord() {
            const sound = JSON.parse(backend.pronunciation(word.word, Blocks.kanaFor(word.word, word.reading)));
            const result = JSON.parse(backend.request(JSON.stringify({
                op: "save", view: "summary", uniquePrompt: true,
                pitch: String(sound.pitches?.[0] ?? ""), audio: sound.audio || "",
                deck: targetDeck.currentValue, kind: "Vocabulary",
                front: word.word, reading: word.reading, meaning: word.meaning, ru: word.ru
            })));
            status = w.t(result.error) || w.t("Added to ") + targetDeck.currentText;
            if (!result.error)
                changed = true;
        }
        onClosed: {
            diagram.reset();
            if (changed && page !== 4)
                refresh();
            changed = false;
        }
        background: Box { border.color: w.edgeColor }
        contentItem: Flickable {
            id: sheetScroll
            clip: true
            contentHeight: sheet.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            ColumnLayout {
                id: sheet
                width: sheetScroll.width
                spacing: 12
                RowLayout {
                    Heading {
                        text: w.t("Kanji  ·  ") + (kanjiPanel.info.word || "")
                        Layout.fillWidth: true
                    }
                    B { icon: "close"; tip: w.t("Close"); onClicked: kanjiPanel.close() }
                }
                RowLayout {
                    spacing: 18
                    Rectangle {
                        Layout.preferredWidth: Math.min(196, sheet.width * 0.39)
                        Layout.preferredHeight: width
                        radius: 20
                        color: w.inputColor
                        StrokeDiagram {
                            id: diagram
                            anchors.fill: parent
                            anchors.margins: 6
                            ink: w.fg
                            accent: w.accentColor
                            strokes: kanjiPanel.info.paths || []
                            visible: count > 0
                        }
                        T {
                            visible: !diagram.count
                            anchors.centerIn: parent
                            font.pixelSize: 85
                            text: kanjiPanel.info.word || ""
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        T {
                            Layout.fillWidth: true
                            font.pixelSize: 19
                            weight: 720
                            wrapMode: Text.Wrap
                            text: kanjiPanel.info.meaning || ""
                        }
                        T {
                            Layout.fillWidth: true
                            color: w.dim
                            wrapMode: Text.Wrap
                            visible: !!text
                            text: kanjiPanel.info.ru || ""
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: w.accentColor
                            text: "音  " + (kanjiPanel.info.onyomi || "-")
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: "訓  " + (kanjiPanel.info.kunyomi || "-")
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            font.pixelSize: 13
                            color: w.dim
                            text: w.strokeSummary(kanjiPanel.info.strokes) +
                                (kanjiPanel.info.radical || "-") + " (" + (kanjiPanel.info.number || 0) + ")" +
                                (kanjiPanel.info.jlpt ? "   ·   JLPT ≈ N" + kanjiPanel.info.jlpt : "")
                        }
                    }
                }
                RowLayout {
                    visible: diagram.count > 0
                    spacing: 8
                    B {
                        icon: "undo"
                        tip: w.t("Reset")
                        onClicked: diagram.reset()
                    }
                    B {
                        icon: "back"
                        tip: w.t("Previous stroke")
                        enabled: diagram.progress > 0
                        onClicked: diagram.step(-1)
                    }
                    B {
                        label: diagram.playing ? w.t("Pause") : diagram.progress >= diagram.count ? w.t("Replay") : w.t("Play")
                        bg: w.accentColor
                        ink: w.onAccent
                        Layout.preferredWidth: 96
                        onClicked: diagram.toggle()
                    }
                    B {
                        icon: "go"
                        tip: w.t("Next stroke")
                        enabled: diagram.progress < diagram.count
                        onClicked: diagram.step(1)
                    }
                    T {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: diagram.current + " / " + diagram.count
                        color: w.dim
                    }
                    B {
                        label: diagram.speed + "×"
                        tip: w.t("Playback speed")
                        bg: w.controlColor
                        Layout.preferredWidth: 72
                        onClicked: diagram.speed = diagram.speed === 2 ? 0.5 : diagram.speed + 0.5
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: kanjiPanel.words.length > 0
                    spacing: 10
                    T {
                        text: w.t("Related vocabulary")
                        weight: 700
                    }
                    GridLayout {
                        columns: 3
                        columnSpacing: 8
                        rowSpacing: 7
                        Layout.fillWidth: true
                        Repeater {
                            model: kanjiPanel.words
                            Rectangle {
                                required property int index
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 55
                                radius: 13
                                readonly property bool chosen: kanjiPanel.selectedWord === index
                                color: chosen ? w.selectionColor : w.raisedColor
                                activeFocusOnTab: true
                                border.width: activeFocus ? 2 : 0
                                border.color: w.accentColor
                                function selectWord() {
                                    kanjiPanel.selectedWord = index;
                                    kanjiPanel.status = "";
                                }
                                Keys.onReturnPressed: selectWord()
                                Keys.onSpacePressed: selectWord()
                                Column {
                                    anchors.centerIn: parent
                                    T {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.word
                                        color: chosen ? w.selectionInk : w.fg
                                        font.pixelSize: 17
                                    }
                                    T {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.kana
                                        color: chosen ? w.selectionInk : w.dim
                                        font.pixelSize: 12
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: parent.selectWord()
                                }
                            }
                        }
                    }
                    T {
                        Layout.fillWidth: true
                        color: w.dim
                        wrapMode: Text.Wrap
                        text: (kanjiPanel.word.meaning || "") + (kanjiPanel.word.ru ? "  ·  " + kanjiPanel.word.ru : "")
                    }
                    RowLayout {
                        visible: !designer.visible
                        Pick {
                            id: targetDeck
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            model: db.decks
                            textRole: "path"
                            valueRole: "id"
                            onActivated: kanjiPanel.status = ""
                        }
                        B {
                            icon: "plus"
                            label: w.t("Add vocabulary")
                            bg: w.accentColor
                            ink: w.onAccent
                            onClicked: kanjiPanel.addWord()
                        }
                    }
                    T {
                        Layout.fillWidth: true
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        color: w.accentColor
                        visible: !!text
                        text: kanjiPanel.status
                    }
                }
            }
        }
    }

    Popup {
        id: keyDialog
        property var draft: []
        property int capture: -1
        property string issue: ""
        onDraftChanged: issue = ""
        closePolicy: capture >= 0 ? Popup.CloseOnPressOutside : Popup.CloseOnPressOutside | Popup.CloseOnEscape
        anchors.centerIn: parent
        width: Math.min(540, w.width - 48)
        padding: 24
        height: keyPanel.implicitHeight + topPadding + bottomPadding
        modal: true
        Overlay.modal: Scrim {}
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
                text: w.t("Review keys")
            }
            T {
                text: keyDialog.issue || w.t("Choose a key, then press A–Z, 0–9, Space or Esc. Ctrl is optional.")
                font.pixelSize: 13
                color: keyDialog.issue ? w.learnTone : dim
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            GridLayout {
                columns: 2
                Layout.fillWidth: true
                columnSpacing: 24
                Repeater {
                    model: [w.t("Reveal"), w.t("Again"), w.t("Hard"), w.t("Good"), w.t("Easy"), w.t("Undo"), w.t("Edit"), w.t("Replay"), w.t("Zen"), w.t("Home")]
                    RowLayout {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        T {
                            text: modelData
                            Layout.fillWidth: true
                        }
                        B {
                            Layout.preferredWidth: 116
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
                    label: w.t("Defaults")
                    onClicked: {
                        keyDialog.capture = -1;
                        keyDialog.draft = db.defaultKeys.slice();
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                B {
                    label: w.t("Cancel")
                    onClicked: keyDialog.close()
                }
                B {
                    label: w.t("Save")
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: keyDialog.capture < 0
                    onClicked: if (call({
                        op: "settings",
                        shortcuts: keyDialog.draft
                    }, message => keyDialog.issue = message))
                        keyDialog.close()
                }
            }
        }
    }
    Popup {
        id: dialog
        property int did: 0
        property string issue: ""
        anchors.centerIn: parent
        modal: true
        Overlay.modal: Scrim {}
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
                text: dialog.did ? w.t("Deck options") : w.t("New deck")
            }
            Field {
                id: deckTitle
                Layout.fillWidth: true
                placeholderText: w.t("Deck name")
                onTextChanged: dialog.issue = ""
                onAccepted: saveDeck.clicked()
            }
            T {
                Layout.fillWidth: true
                visible: dialog.issue.length > 0
                text: dialog.issue
                wrapMode: Text.Wrap
                font.pixelSize: 13
                color: w.learnTone
            }
            Pick {
                id: parentBox
                Layout.fillWidth: true
                model: [
                    {
                        id: 0,
                        path: w.t("Top level")
                    }
                ].concat(db.decks.filter(d => !dialog.did || !containsDeck(dialog.did, d.id)))
                textRole: "path"
                valueRole: "id"
                displayText: w.t("Parent  ·  ") + currentText
            }
            RowLayout {
                B {
                    visible: dialog.did !== 0
                    label: w.t("Browse")
                    onClicked: {
                        navigate(1);
                        selected = dialog.did;
                        dialog.close();
                    }
                }
                B {
                    visible: dialog.did !== 0 && deckMap[dialog.did] && !deckMap[dialog.did].branch && !deckMap[dialog.did].total
                    label: w.t("Delete")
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
                    label: w.t("Save")
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: {
                        let first = !db.decks.length;
                        if (call({
                            op: "deck",
                            id: dialog.did,
                            parentId: parentBox.currentValue,
                            name: deckTitle.text
                        }, message => {
                            dialog.issue = message;
                            deckTitle.forceActiveFocus();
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
        Overlay.modal: Scrim {}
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
            jobs.run(q, w.t("Importing notes"));
        }
        Connections {
            target: backend
            function onCompleted(id, output) {
                if (!wizard.visible || id !== wizard.token)
                    return;
                wizard.busy = false;
                let r = JSON.parse(output);
                if (r.error) {
                    wizard.issue = w.t(r.error);
                    return;
                }
                wizard.report = r;
                wizard.mapping = r.mapping;
                if (initialPage === "wizard" && db.demo) {
                    if (wizard.planned !== 2)
                        throw Error(w.t("Duplicate preview"));
                    wizard.commit();
                }
            }
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 14
            RowLayout {
                Heading {
                    text: w.t("Import notes")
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
                    text: w.t("Deck")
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
                                    text: [w.t("Prompt *"), w.t("Meaning *"), w.t("Reading"), w.t("Russian"), w.t("Example"), w.t("Translation"), w.t("Tags"), w.t("Pitch"), w.t("Note type"), w.t("On’yomi"), w.t("Kun’yomi")][slotRow.index]
                                    color: dim
                                    Layout.preferredWidth: 94
                                }
                                Pick {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 200
                                    implicitHeight: 37
                                    enabled: !wizard.busy
                                    model: [w.t("Ignore")].concat(wizard.report.headers || [])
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
                                text: wizard.busy ? w.t("Checking rows…") : wizard.issue ? wizard.issue : !wizard.report.mapped ? w.t("Choose different columns for prompt and meaning.") : wizard.report.invalid ? wizard.report.invalid + w.t(" incomplete rows. Fix the source file before importing.") : wizard.report.total + w.t(" rows   ·   ") + w.quantity(wizard.report.duplicates, "duplicate")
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
                                        text: w.t("Duplicate")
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
                    text: w.t("Skip duplicate prompts")
                    checked: true
                }
                CheckBox {
                    id: reversed
                    text: w.t("Create reverse cards")
                }
            }
            RowLayout {
                T {
                    text: w.t("Matches in this deck only")
                    color: dim
                    font.pixelSize: 13
                    Layout.fillWidth: true
                }
                B {
                    label: w.t("Import ") + w.quantity(wizard.planned, "note")
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: !wizard.busy && !wizard.issue && wizard.planned > 0 && !wizard.report.invalid
                    onClicked: wizard.commit()
                }
            }
        }
    }
    function openImport() {
        importPicker.open();
    }
    Popup {
        id: anki
        anchors.centerIn: parent
        width: Math.min(w.width-36,680)
        height: Math.min(w.height-36,636)
        padding: 22
        modal: true
        Overlay.modal: Scrim {}
        focus: true
        background: Box { border.color: w.edgeColor }
        property int token: 3000000
        property string path: ""
        property var report: ({})
        property bool busy: false
        property string issue: ""
        function begin(file) {
            path = file;
            history.checked = true;
            open();
            inspect();
        }
        function inspect() {
            busy = true;
            issue = "";
            report = {};
            backend.submit(++token,JSON.stringify({op:"ankiInspect",path:path,history:history.checked}));
        }
        function commit() {
            if (busy || !report.imported) return;
            close();
            jobs.run({op:"ankiImport",path:path,digest:report.digest,history:history.checked},w.t("Importing Anki package"));
        }
        Connections {
            target: backend
            function onCompleted(id, output) {
                if (id !== anki.token || !anki.visible) return;
                anki.busy = false;
                const r = JSON.parse(output);
                anki.issue = w.t(r.error) || "";
                anki.report = r;
                if (["anki-test","anki-card"].includes(initialPage) && db.demo) {
                    if (r.error || !r.imported) throw Error(r.error || w.t("Empty preview"));
                    anki.commit();
                }
            }
        }
        contentItem: ColumnLayout {
            spacing: 12
            RowLayout {
                Heading { text: w.t("Import from Anki"); Layout.fillWidth: true }
                B { icon: "close"; onClicked: anki.close() }
            }
            T {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: anki.path.split("/").pop()
                color: dim
            }
            CheckBox {
                id: history
                text: w.t("Keep reviews, due dates and suspension")
                enabled: !anki.busy
                onClicked: anki.inspect()
            }
            Flickable {
                id: ankiScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: ankiForm.implicitHeight
                clip: true
                ScrollBar.vertical: ScrollBar {}
                ColumnLayout {
                    id: ankiForm
                    width: ankiScroll.width-12
                    spacing: 12
                    T {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: anki.issue ? w.learnTone : w.accentColor
                        text: anki.busy ? w.t("Checking package…") : anki.issue || (!anki.report.digest ? "" :
                            w.t("Decks ")+anki.report.decks+w.t("   ·   Templates ")+anki.report.types+w.t("   ·   Notes ")+anki.report.imported+
                            w.t("   ·   Cards ")+anki.report.cards+w.t("   ·   Reviews ")+anki.report.reviews+w.t("   ·   Media ")+anki.report.media)
                    }
                    T {
                        Layout.fillWidth: true
                        visible: !!anki.report.digest
                        wrapMode: Text.Wrap
                        color: dim
                        text: (anki.report.duplicates || 0)+w.t(" already imported. ")+(anki.report.missing || 0)+w.t(" missing or unsupported media references. Templates use plain text and blocks. Scripts and CSS are omitted. Cloze cards become separate notes.")
                    }
                    Repeater {
                        model: anki.report.examples || []
                        Box {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 88
                            Column {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 2
                                T { width: parent.width; text: parent.parent.modelData.deck; elide: Text.ElideRight; color: dim; font.pixelSize: 12 }
                                T { width: parent.width; text: parent.parent.modelData.front; elide: Text.ElideRight; maximumLineCount: 1; weight: 700 }
                                T { width: parent.width; text: parent.parent.modelData.meaning; elide: Text.ElideRight; maximumLineCount: 1 }
                            }
                        }
                    }
                }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                B { label: w.t("Cancel"); onClicked: anki.close() }
                B {
                    label: w.t("Import")
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: !anki.busy && !!anki.report.imported
                    onClicked: anki.commit()
                }
            }
        }
    }
    function fromFile(url) {
        return backend.localPath(url.toString());
    }
    FileDialog {
        id: restorePicker
        title: w.t("Choose your Meguri backup")
        nameFilters: [w.t("Meguri backups (*.meguri *.kioku)")]
        onAccepted: jobs.askRestore(fromFile(selectedFile))
    }
    FileDialog {
        id: importPicker
        title: w.t("Import notes")
        nameFilters: [w.t("Notes (*.apkg *.csv *.tsv)"), w.t("Anki packages (*.apkg)"), w.t("Tables (*.csv *.tsv)")]
        onAccepted: {
            const file = fromFile(selectedFile);
            if (file.toLowerCase().endsWith(".apkg")) anki.begin(file);
            else if (!db.decks.length) notice(w.t("Create a deck first"));
            else wizard.begin(file);
        }
    }
    onClosing: close => {
        if (jobs.busy || library.busy || batch.busy)
            close.accepted = false;
    }
    FileDialog {
        id: readTemplate
        title: w.t("Import a template")
        nameFilters: [w.t("Meguri template (*.json)")]
        onAccepted: designer.transfer("import",selectedFile)
    }
    FileDialog {
        id: writeTemplate
        property string templateId
        title: w.t("Export to a new file")
        nameFilters: [w.t("Meguri template (*.json)")]
        defaultSuffix: "json"
        fileMode: FileDialog.SaveFile
        onAccepted: designer.transfer("export",selectedFile)
    }
    Popup {
        id: designer
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(w.width - 32, 920)
        height: Math.min(w.height - 32, 724)
        padding: width < 600 ? 16 : 26
        focus: true
        modal: true
        Overlay.modal: Scrim {}
        z: 30
        closePolicy: Popup.NoAutoClose
        background: Box { border.color: w.edgeColor }
        property bool browsing: false
        property bool cardSettings: false
        property int variantIndex: -1
        readonly property var variants: draft?.variants || []
        readonly property var variant: variants[variantIndex]
        readonly property var viewType: Blocks.cardType(draft,variant)
        property var statistics: ({})
        readonly property var counts: statistics[variant?.slot] || ({})
        function loadCounts() {
            statistics = JSON.parse(backend.request(JSON.stringify({op:"cardCounts"})));
            if (statistics.error) problem = w.t(statistics.error);
        }
        function transfer(action,url) {
            const r = JSON.parse(backend.request(JSON.stringify({op:"templateFile",action:action,path:fromFile(url),id:writeTemplate.templateId})));
            problem = w.t(r.error) || "";
            if (r.draft) begin(r.draft);
            if (r.saved) notice(w.t("Template exported"));
        }
        function updateVariant(patch) {
            if (!variant) return;
            const items = variants.slice();
            items[variantIndex] = Object.assign({},variant,patch);
            draft = Object.assign({},draft,{variants:items});
            problem = "";
        }
        function addVariant(i) {
            const item = Blocks.preset(i);
            item.name = w.t(item.name);
            const base = item.name;
            let number = 2;
            while (variants.some(v => v.name === item.name)) item.name = base+" "+number++;
            if (item.requires && !Blocks.enabled(draft,item.requires)) {
                problem = w.t("Enable ")+w.blockName(draft,item.requires)+w.t(" in Fields first.");
                return;
            }
            draft = Object.assign({},draft,{variants:variants.concat([item])});
            pickCard(variants.length+1);
        }
        function pickCard(index) {
            variantIndex = index-2;
            switchSide(index === 1,false);
        }
        function removeVariant() {
            const items = variants.slice();
            items.splice(variantIndex,1);
            variantIndex = -1;
            draft = Object.assign({},draft,{variants:items});
            pickCard(items.length ? 2 : 0);
        }
        property bool arranging: false
        property bool styling: false
        property bool automation: false
        readonly property var look: block.style || ({})
        function styleValue(key,value) {
            const next = Object.assign({},look);
            if (value === undefined) delete next[key];
            else next[key] = value;
            changeBlock({style:next});
        }
        function tab(i) {
            audio.stop();
            cardSettings = i === 4;
            if (cardSettings) {
                loadCounts();
                if (variants.length && !variant) pickCard(2);
            }
            automation = i === 3;
            styling = i === 2;
            arranging = i === 1 || styling;
            previewOnly = false;
        }
        property bool reverse: false
        property bool backSide: false
        property bool previewOnly: false
        property bool useNote: false
        property int chosen: 0
        property var noteData: ({})
        readonly property string side: Blocks.side(reverse, backSide)
        readonly property var parts: draft ? Blocks.layout(viewType,side,db.templates) : []
        readonly property var block: parts[chosen] || ({})
        readonly property var options: specs.filter(f => f.enabled).map(f => ({key:f.key,name:w.fieldText(f)}))
            .concat((japanese ? ["title","divider","spacer","strokes","kanji"] : ["title","divider","spacer"]).map(k => ({key:k,name:w.blockName(draft,k)})))
        readonly property bool sampleKanji: draft?.base === "Kanji" || parts.some(b => ["kanji","strokes"].includes(b.key))
        readonly property var sampleSound: arranging && visible && !useNote
            ? JSON.parse(backend.pronunciation(sampleKanji ? "水" : "日本", sampleKanji ? "みず" : "にほん")) : ({})
        readonly property var sample: {
            if (!draft || !arranging || !visible)
                return {};
            if (useNote)
                return noteData;
            const symbol = sampleKanji;
            const front = symbol ? "水" : "日本";
            const sound = sampleSound;
            const example = {front:front, reading:symbol ? "みず" : "に|ほん", meaning:symbol ? "Water" : "Japan",
                ru:symbol ? "Вода" : "Япония", pitch:symbol ? "0" : "2", audio:sound.audio || "",
                extra:symbol ? "水を飲みます。" : "日本に住んでいます。",
                translation:symbol ? "I drink water." : "I live in Japan.", tags:"lesson/01",
                onyomi:symbol ? "スイ" : "ニチ・ホン", kunyomi:symbol ? "みず" : "ひ・もと", custom:{}};
            for (const f of specs)
                if (f.key.startsWith("x_"))
                    example.custom[f.key] = f.initial || f.hint || w.t("Sample text");
            return example;
        }
        function switchSide(rev, back) {
            audio.stop();
            reverse = rev;
            backSide = back;
            chosen = 0;
            problem = "";
            blockScroll.contentY = 0;
            previewScroll.contentY = 0;
        }
        function selectBlock(i) {
            chosen = i;
            if (blockScroll.height <= 0) return;
            const top = i * 50;
            blockScroll.contentY = Math.max(0, Math.min(top,Math.max(blockScroll.contentY,top + 50 - blockScroll.height)));
        }
        function replaceParts(items, index) {
            const layout = Object.assign({},viewType.layout || {});
            if (items === null)
                delete layout[side];
            else
                layout[side] = items;
            if (variant) updateVariant({layout:layout});
            else draft = Object.assign({},draft,{layout:layout});
            problem = "";
            selectBlock(Math.max(0,Math.min(index,parts.length - 1)));
        }
        function addBlock(key) {
            if (!key || parts.length >= 96) return;
            const item = {key:key};
            if (key === "title") item.text = w.t("Heading");
            if (key === "front") item.ruby = backSide;
            if (key.startsWith("x_")) item.label = true;
            replaceParts(parts.concat([item]),parts.length);
        }
        function changeBlock(patch) {
            if (!block.key) return;
            const items = parts.slice();
            items[chosen] = Object.assign({},block,patch);
            replaceParts(items,chosen);
        }
        function reorder(from,to) {
            if (from < 0 || from >= parts.length || to < 0 || to >= parts.length || from === to) return;
            const items = parts.slice();
            // Detach a moved block rather than binding it to an unrelated neighbour.
            const item = Object.assign({},items[from],{pair:false});
            items.splice(from,1);
            for (const i of [from,to])
                if (items[i]?.pair)
                    items[i] = Object.assign({},items[i],{pair:false});
            items.splice(to,0,item);
            replaceParts(items,to);
        }
        function discardBlock(i) {
            const items = Blocks.filterBlocks(parts,(_,index) => index !== i);
            replaceParts(items,i);
        }
        function pruneField(key) {
            const layout = Object.assign({},draft.layout || {});
            for (const k of Object.keys(layout))
                layout[k] = Blocks.filterBlocks(layout[k],b => b.key !== key);
            const items = variants.map(v => {
                const sides = Object.assign({},v.layout);
                for (const k of Object.keys(sides))
                    sides[k] = Blocks.filterBlocks(sides[k],b => b.key !== key);
                return Object.assign({},v,{layout:sides});
            });
            draft = Object.assign({},draft,{layout:layout,variants:items});
        }
        onClosed: {
            if (arranging) audio.stop();
        }
        Shortcut {
            sequence: "Ctrl+Up"
            enabled: designer.visible && designer.arranging && !designer.pending && !kanjiPanel.visible
            onActivated: designer.reorder(designer.chosen,designer.chosen - 1)
        }
        Shortcut {
            sequence: "Ctrl+Down"
            enabled: designer.visible && designer.arranging && !designer.pending && !kanjiPanel.visible
            onActivated: designer.reorder(designer.chosen,designer.chosen + 1)
        }
        property var draft: null
        property int pos: 0
        property string problem: ""
        property string warning: ""
        property var pending: null
        property int originalDeck: 0
        readonly property bool compact: width < (w.russian ? 820 : 700)
        readonly property var types: db.templates?.types || []
        readonly property var specs: draft?.fields || []
        readonly property var spec: specs[pos] || ({})
        readonly property bool fixed: ["front", "meaning"].includes(spec.key)
        readonly property bool japanese: specs.find(f=>f.key==="front")?.japanese ?? draft?.base !== "Basic"
        readonly property bool custom: !!spec.key?.startsWith("x_")
        readonly property var formats: custom ? Study.formats.concat(["Image","Occlusion"])
            : fixed ? [spec.key==="front" ? (draft?.base==="Kanji" ? "Kanji" : "Expression") : "Meaning"].concat(Study.formats)
            : [spec.format || "Text"]
        function show(id = "") {
            browsing = false;
            originalDeck = id ? deckBox.currentValue : 0;
            draft = null;
            problem = "";
            pending = null;
            open();
            if (id)
                begin(types.find(t => t.id === id));
        }
        function begin(type, mode = "edit") {
            const next = JSON.parse(JSON.stringify(type));
            if (mode !== "edit") {
                next.id = "";
                next.name = mode === "new" ? "" : type.name + w.t(" copy");
                if (mode === "new")
                    next.fields = db.templates.blank;
            }
            if (mode === "new") { next.layout = {}; next.variants = []; }
            variantIndex = -1;
            cardSettings = false;
            browsing = false;
            arranging = false;
            styling = automation = false;
            previewOnly = false;
            useNote = !!originalDeck && !!editor.promptText;
            noteData = {deck:originalDeck,custom:{}};
            if (originalDeck) {
                const snapshot = {deck:originalDeck,custom:{}};
                for (let i=0; i<editor.schema.length; i++) {
                    const key = editor.schema[i].key;
                    (key.startsWith("x_") ? snapshot.custom : snapshot)[key] = fields.itemAt(i).input.text;
                }
                noteData = snapshot;
            }
            draft = next;
            switchSide(false,false);
            titleInput.text = w.typeName(next);
            pos = 0;
            problem = "";
            pending = null;
            select(0);
            if (mode !== "edit")
                titleInput.forceActiveFocus();
        }
        function select(index) {
            pos = index;
            fieldName.text = w.fieldText(spec) || "";
            hintInput.text = w.fieldText(spec,"hint") || "";
            initialInput.text = spec.initial || "";
            fieldList.currentIndex = index;
            fieldList.forceLayout();
            fieldList.positionViewAtIndex(index, ListView.Contain);
            detailsScroll.contentY = 0;
        }
        function setValue(k,v) {
            if (!spec.key)
                return;
            const copy = specs.slice();
            copy[pos] = Object.assign({}, spec, {[k]:v});
            const y = fieldList.contentY;
            draft = Object.assign({}, draft, {fields:copy});
            fieldList.forceLayout();
            fieldList.contentY = y;
            problem = "";
        }
        function move(step) {
            const copy = specs.slice();
            const target = pos + step;
            copy.splice(target, 0, copy.splice(pos, 1)[0]);
            draft = Object.assign({}, draft, {fields:copy});
            select(target);
        }
        function add() {
            const f = {key:"x_" + Date.now() + "_" + specs.length, label:w.t("New field"),
                format:"Text", hint:"", initial:"", enabled:true, mandatory:false};
            draft = Object.assign({}, draft, {fields:specs.concat([f])});
            select(specs.length - 1);
            fieldName.forceActiveFocus();
            fieldName.selectAll();
        }
        function removeField() {
            pruneField(spec.key);
            const copy = specs.slice();
            copy.splice(pos, 1);
            draft = Object.assign({}, draft, {fields:copy});
            select(Math.min(pos, specs.length - 1));
        }
        function ask(message, q) {
            warning = message;
            pending = q;
        }
        function submit(q) {
            pending = null;
            problem = "";
            const selectedDeck = defaultDeck.currentValue;
            if (!call(Object.assign({op:"template",editing:originalDeck ? editor.note : 0,stamp:editor.stamp},q), e => problem = e))
                return;
            defaultDeck.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === selectedDeck));
            if (originalDeck)
                deckBox.currentIndex = Math.max(0, db.decks.findIndex(d => d.id === originalDeck));
            const result = db.templateResult;
            if (result.changes) {
                const [add,pause,resume] = result.changes;
                ask(w.t("Existing notes: ")+add+w.t(" new, ")+pause+w.t(" paused, ")+resume+w.t(" resumed. History is kept."),
                    Object.assign({},q,{confirmCards:result.changes}));
                return;
            }
            if (result.affected) {
                ask(w.t("Remove stored field values from ") + result.affected + w.t(" notes? This cannot be undone."),
                    Object.assign({}, q, {confirmCount:result.affected}));
                return;
            }
            if (q.action === "default")
                return;
            if (originalDeck) {
                if (result.stamp)
                    editor.stamp = result.stamp;
                editor.activate(result.id);
                close();
            } else {
                if (arranging) audio.stop();
                arranging = false;
                draft = null;
            }
        }
        function back() {
            if (arranging) audio.stop();
            if (pending)
                pending = null;
            else if (draft && !originalDeck) {
                arranging = false;
                draft = null;
                problem = "";
            } else
                close();
        }
        contentItem: ColumnLayout {
            spacing: 12
            Keys.onEscapePressed: designer.back()
            RowLayout {
                Layout.fillWidth: true
                Heading {
                    Layout.fillWidth: true
                    text: !designer.draft ? w.t("Card templates") : designer.draft.id ? w.t("Edit template") : w.t("New template")
                }
                B {
                    visible: !designer.draft
                    label: w.russian ? "Создать" : "New"
                    icon: "plus"
                    bg: w.accentColor
                    ink: w.onAccent
                    enabled: !designer.pending
                    onClicked: designer.begin(designer.types.find(t => t.id === "Basic"), "new")
                }
                B { icon: "close"; tip: w.t("Close"); onClicked: designer.back() }
            }
            ColumnLayout {
                visible: !designer.draft
                enabled: !designer.pending
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12
                RowLayout {
                    B {
                        label: w.t("My templates")
                        bg: !designer.browsing ? w.selectionColor : "transparent"
                        ink: !designer.browsing ? w.selectionInk : dim
                        onClicked: designer.browsing = false
                    }
                    B {
                        label: w.t("Library")
                        bg: designer.browsing ? w.selectionColor : "transparent"
                        ink: designer.browsing ? w.selectionInk : dim
                        onClicked: designer.browsing = true
                    }
                    Item { Layout.fillWidth: true }
                    B { label: w.t("Import"); ink: w.accentColor; onClicked: readTemplate.open() }
                }
                ListView {
                    id: templateList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: designer.browsing ? Study.library(db.templates.blank,w.russian).concat(Blocks.collection(db.templates.library)) : designer.types
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        id: templateRow
                        required property var modelData
                        width: templateList.width - 10
                        height: 74
                        radius: 16
                        color: w.raisedColor
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 6
                            ColumnLayout {
                                Layout.fillWidth: true
                                T {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: designer.browsing ? w.t(templateRow.modelData.name) : w.typeName(templateRow.modelData)
                                    weight: 680
                                }
                                T {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    font.pixelSize: 13
                                    color: dim
                                    text: !designer.browsing && designer.compact && w.russian ? w.quantity(templateRow.modelData.fields.filter(f => f.enabled).length, "field")
                                        : designer.browsing ? (templateRow.modelData.variants.map(v => w.t(v.name)).join(" · ") || w.t("Built-in layout"))
                                        : (templateRow.modelData.id === templateRow.modelData.base ? w.t("Built-in") : w.t("Custom"))
                                        + "  ·  " + w.quantity(templateRow.modelData.fields.filter(f => f.enabled).length, "field")
                                }
                            }
                            B {
                                visible: !designer.browsing
                                label: w.t("Export")
                                ink: w.accentColor
                                onClicked: {
                                    writeTemplate.templateId = templateRow.modelData.id;
                                    writeTemplate.open();
                                }
                            }
                            B {
                                visible: !designer.browsing
                                label: designer.compact || w.russian ? w.t("Copy") : w.t("Duplicate")
                                ink: w.accentColor
                                onClicked: designer.begin(templateRow.modelData, "copy")
                            }
                            B {
                                label: designer.browsing ? w.t("Use") : w.t("Edit")
                                bg: w.controlColor
                                onClicked: designer.begin(templateRow.modelData)
                            }
                        }
                    }
                }
                T {
                    visible: !designer.browsing && db.decks.length > 0
                    text: w.t("Default for new notes")
                    color: dim
                    font.pixelSize: 14
                }
                RowLayout {
                    visible: !designer.browsing && db.decks.length > 0
                    Layout.fillWidth: true
                    Pick {
                        id: defaultDeck
                        Layout.fillWidth: true
                        Layout.preferredWidth: 200
                        model: db.decks
                        textRole: "path"
                        valueRole: "id"
                    }
                    Pick {
                        id: defaultType
                        Layout.fillWidth: true
                        Layout.preferredWidth: 170
                        model: w.displayTypes(designer.types)
                        textRole: "name"
                        valueRole: "id"
                        currentIndex: Math.max(0, designer.types.findIndex(t => t.id === (db.templates?.defaults?.[defaultDeck.currentValue] || "Vocabulary")))
                        onActivated: designer.submit({action:"default",deck:defaultDeck.currentValue,id:currentValue})
                    }
                }
            }
            ColumnLayout {
                visible: !!designer.draft
                enabled: !designer.pending
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    Field {
                        id: titleInput
                        Layout.fillWidth: true
                        Layout.minimumWidth: 80
                        maximumLength: 64
                        placeholderText: w.t("Template name")
                        onTextEdited: designer.problem = ""
                    }
                    Repeater {
                        model: designer.compact ? [] : sectionPicker.model
                        B {
                            required property int index
                            required property string modelData
                            label: modelData
                            bg: sectionPicker.currentIndex === index ? w.selectionColor : "transparent"
                            ink: sectionPicker.currentIndex === index ? w.selectionInk : dim
                            onClicked: designer.tab(index)
                        }
                    }
                    Pick {
                        id: sectionPicker
                        visible: designer.compact
                        Layout.preferredWidth: w.russian ? 190 : 162
                        model: [w.t("Fields"),w.t("Layout"),w.t("Style"),w.t("Automation"),w.t("Cards")]
                        currentIndex: designer.cardSettings ? 4 : designer.arranging ? designer.styling ? 2 : 1 : designer.automation ? 3 : 0
                        onActivated: index => designer.tab(index)
                    }
                }
                ColumnLayout {
                    visible: designer.arranging
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Pick {
                            Layout.preferredWidth: designer.compact ? 112 : 154
                            model: [w.t("Forward"),w.t("Reverse")].concat(designer.variants.map(v => v.name))
                            currentIndex: designer.variant ? designer.variantIndex+2 : designer.reverse ? 1 : 0
                            onActivated: index => {
                                const back = designer.backSide;
                                designer.pickCard(index);
                                designer.switchSide(index === 1,back);
                            }
                        }
                        B {
                            label: w.t("Front")
                            bg: !designer.backSide ? w.accentColor : w.controlColor
                            ink: !designer.backSide ? w.onAccent : fg
                            onClicked: designer.switchSide(designer.reverse,false)
                        }
                        B {
                            label: w.t("Back")
                            bg: designer.backSide ? w.accentColor : w.controlColor
                            ink: designer.backSide ? w.onAccent : fg
                            onClicked: designer.switchSide(designer.reverse,true)
                        }
                        Item { Layout.fillWidth: true }
                        B {
                            visible: designer.compact
                            label: designer.previewOnly ? w.t("Blocks") : w.t("Preview")
                            bg: w.raisedColor
                            onClicked: designer.previewOnly = !designer.previewOnly
                        }
                        B {
                            visible: !designer.compact
                            label: w.t("Reset side")
                            enabled: !!designer.viewType?.layout?.[designer.side]
                            ink: w.accentColor
                            onClicked: designer.replaceParts(null,0)
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 16
                        Flickable {
                            id: styleScroll
                            visible: designer.styling && (!designer.compact || !designer.previewOnly)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 395
                            Layout.minimumWidth: 328
                            contentHeight: styleForm.implicitHeight
                            clip: true
                            ScrollBar.vertical: ScrollBar {}
                            ColumnLayout {
                                id: styleForm
                                width: styleScroll.width - 12
                                spacing: 8
                                RowLayout {
                                    Pick {
                                        Layout.fillWidth: true
                                        model: designer.parts.map((b,i) => (i+1)+"   "+w.blockName(designer.draft,b.key))
                                        currentIndex: designer.chosen
                                        onActivated: index => designer.selectBlock(index)
                                    }
                                    B {
                                        label: w.t("Reset style")
                                        enabled: !!designer.block.style
                                        onClicked: designer.changeBlock({style:{}})
                                    }
                                }
                                T {
                                    visible: !designer.block.key
                                    text: w.t("Add a block in Layout first.")
                                }
                                Repeater {
                                    model: [
                                        [w.t("Font"),"font",["Default"].concat(Qt.fontFamilies())],
                                        [w.t("Size"),"size",[]],
                                        [w.t("Weight"),"weight",["Default",400,500,600,700]],
                                        [w.t("Align"),"align",["Default","Left","Center","Right"]],
                                        [w.t("Text"),"ink",["Default","Primary","Muted","Accent"]],
                                        [w.t("Fill"),"background",["None","Surface","Accent"]],
                                        [w.t("Padding"),"padding",[]],[w.t("Margin"),"margin",[]],[w.t("Radius"),"radius",[]]
                                    ]
                                    RowLayout {
                                        id: setting
                                        required property var modelData
                                        readonly property string key: modelData[1]
                                        readonly property var options: modelData[2]
                                        readonly property var value: designer.look[key]
                                        readonly property bool paint: ["ink","background"].includes(key)
                                        visible: !!designer.block.key && (index >= 5 || !["divider","spacer","kanji","strokes","audio","pitch"].includes(designer.block.key))
                                        required property int index
                                        Layout.fillWidth: true
                                        T { Layout.preferredWidth: 78; text: setting.modelData[0] }
                                        Pick {
                                            visible: setting.options.length > 0
                                            Layout.fillWidth: true
                                            model: setting.options.map((value,i) => setting.key === "font" && i ? value : w.t(String(value)))
                                            currentIndex: String(setting.value).startsWith("#") && setting.paint ? -1 : Math.max(0,setting.options.indexOf(setting.value))
                                            displayText: currentIndex < 0 ? w.t("Custom") : currentText
                                            onActivated: i => designer.styleValue(setting.key,i ? setting.options[i] : undefined)
                                        }
                                        Field {
                                            visible: setting.paint
                                            Layout.preferredWidth: 104
                                            placeholderText: "#RRGGBB"
                                            maximumLength: 7
                                            text: String(setting.value).startsWith("#") ? setting.value : ""
                                            onTextEdited: {
                                                if (/^#[0-9a-f]{6}$/i.test(text) || !text)
                                                    designer.styleValue(setting.key,text || undefined);
                                            }
                                            onEditingFinished: text = Qt.binding(() => String(setting.value).startsWith("#") ? setting.value : "")
                                        }
                                        Slider {
                                            visible: !setting.options.length
                                            Layout.fillWidth: true
                                            stepSize: 1
                                            from: setting.key === "size" ? 9 : 0
                                            to: setting.key === "size" ? 120 : 40
                                            value: setting.value ?? from
                                            onMoved: designer.styleValue(setting.key,value === from ? undefined : Math.round(value))
                                        }
                                        T {
                                            visible: !setting.options.length
                                            Layout.preferredWidth: 62
                                            text: setting.value ? setting.value+" px" : w.russian ? "Авто" : "Default"
                                        }
                                    }
                                }
                            }
                        }
                        ColumnLayout {
                            visible: !designer.styling && (!designer.compact || !designer.previewOnly)
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 395
                            Layout.minimumWidth: 328
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Pick {
                                    id: addChoice
                                    Layout.fillWidth: true
                                    model: designer.options
                                    textRole: "name"
                                    valueRole: "key"
                                }
                                B {
                                    label: w.t("Add")
                                    icon: "plus"
                                    enabled: designer.parts.length < 96
                                    ink: w.accentColor
                                    bg: w.controlColor
                                    onClicked: designer.addBlock(addChoice.currentValue)
                                }
                                B {
                                    visible: designer.compact
                                    tip: w.t("Reset side")
                                    icon: "undo"
                                    enabled: !!designer.viewType?.layout?.[designer.side]
                                    onClicked: designer.replaceParts(null,0)
                                }
                            }
                            Flickable {
                                id: blockScroll
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                contentHeight: designer.parts.length * 50
                                ScrollBar.vertical: ScrollBar {}
                                property int dragFrom: -1
                                property real pointer: 0
                                property real offset: 0
                                readonly property real draggedY: Math.max(0,Math.min(contentHeight - 50,contentY + pointer - offset))
                                readonly property int dragTo: Math.round(draggedY / 50)
                                Timer {
                                    interval: 16
                                    repeat: true
                                    running: blockScroll.dragFrom >= 0
                                    onTriggered: {
                                        const dy = blockScroll.pointer < 24 ? -7 : blockScroll.pointer > blockScroll.height-24 ? 7 : 0;
                                        if (dy)
                                            blockScroll.contentY = Math.max(0,Math.min(blockScroll.contentHeight-blockScroll.height,blockScroll.contentY+dy));
                                    }
                                }
                                T {
                                    width: blockScroll.width
                                    visible: !designer.parts.length
                                    text: w.t("Add a field to this side.")
                                    horizontalAlignment: Text.AlignHCenter
                                    color: dim
                                    y: 12
                                }
                                Repeater {
                                    model: designer.parts
                                    Rectangle {
                                        id: blockRow
                                        required property int index
                                        required property var modelData
                                        readonly property bool moving: blockScroll.dragFrom === index
                                        readonly property bool selected: designer.chosen === index
                                        readonly property int shift: blockScroll.dragFrom < 0 ? 0
                                            : index > blockScroll.dragFrom && index <= blockScroll.dragTo ? -1
                                            : index < blockScroll.dragFrom && index >= blockScroll.dragTo ? 1 : 0
                                        visible: moving || (y + height > blockScroll.contentY && y < blockScroll.contentY + blockScroll.height)
                                        y: moving ? blockScroll.draggedY : (index + shift) * 50
                                        z: moving ? 2 : 0
                                        width: blockScroll.width - 10
                                        height: 45
                                        radius: 13
                                        color: selected ? w.selectionColor : w.raisedColor
                                        border.color: moving ? w.accentColor : "transparent"
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: designer.selectBlock(blockRow.index)
                                        }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.rightMargin: 5
                                            spacing: 2
                                            Item {
                                                implicitWidth: 38
                                                Layout.fillHeight: true
                                                T {
                                                    anchors.centerIn: parent
                                                    text: "⠿"
                                                    font.pixelSize: 20
                                                    color: blockRow.selected ? w.selectionInk : dim
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    objectName: blockRow.index === 0 ? "layoutHandle" : ""
                                                    preventStealing: true
                                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                                    onPressed: mouse => {
                                                        designer.chosen = blockRow.index;
                                                        blockScroll.offset = mouse.y;
                                                        blockScroll.pointer = mapToItem(blockScroll,mouse.x,mouse.y).y;
                                                        blockScroll.dragFrom = blockRow.index;
                                                    }
                                                    onPositionChanged: mouse => {
                                                        if (pressed)
                                                            blockScroll.pointer = mapToItem(blockScroll,mouse.x,mouse.y).y;
                                                    }
                                                    onReleased: {
                                                        const to = blockScroll.dragTo;
                                                        blockScroll.dragFrom = -1;
                                                        designer.reorder(blockRow.index,to);
                                                    }
                                                    onCanceled: blockScroll.dragFrom = -1
                                                }
                                            }
                                            T {
                                                Layout.fillWidth: true
                                                textFormat: Text.PlainText
                                                text: (blockRow.modelData.key === "title" ? blockRow.modelData.text : w.blockName(designer.draft,blockRow.modelData.key))
                                                    + (blockRow.modelData.mode === "hint" ? w.t("  ·  Hint") : "")
                                                elide: Text.ElideRight
                                                weight: 650
                                                font.pixelSize: 14
                                                color: blockRow.selected ? w.selectionInk : fg
                                            }
                                            B {
                                                implicitHeight: 32
                                                implicitWidth: 34
                                                icon: "columns"
                                                visible: !!Blocks.pairable(blockRow.modelData) && !!Blocks.pairable(designer.parts[blockRow.index-1])
                                                    && !designer.parts[blockRow.index-1]?.pair && !designer.parts[blockRow.index+1]?.pair
                                                tip: blockRow.modelData.pair ? w.t("Place on separate row") : w.t("Place beside previous block")
                                                bg: blockRow.modelData.pair ? w.accentColor : "transparent"
                                                ink: blockRow.modelData.pair ? w.onAccent : blockRow.selected ? w.selectionInk : dim
                                                onClicked: {
                                                    designer.chosen = blockRow.index;
                                                    designer.changeBlock({pair:!blockRow.modelData.pair});
                                                }
                                            }
                                            B {
                                                implicitHeight: 34
                                                implicitWidth: 34
                                                label: "↑"
                                                ink: blockRow.selected ? w.selectionInk : dim
                                                enabled: blockRow.index > 0
                                                tip: w.t("Move up · Ctrl+Up")
                                                onClicked: designer.reorder(blockRow.index,blockRow.index - 1)
                                            }
                                            B {
                                                implicitHeight: 34
                                                implicitWidth: 34
                                                label: "↓"
                                                ink: blockRow.selected ? w.selectionInk : dim
                                                enabled: blockRow.index + 1 < designer.parts.length
                                                tip: w.t("Move down · Ctrl+Down")
                                                onClicked: designer.reorder(blockRow.index,blockRow.index + 1)
                                            }
                                            B {
                                                implicitHeight: 34
                                                implicitWidth: 34
                                                icon: "close"
                                                ink: blockRow.selected ? w.selectionInk : dim
                                                tip: w.t("Remove from this side")
                                                onClicked: designer.discardBlock(blockRow.index)
                                            }
                                        }
                                    }
                                }
                            }
                            Field {
                                visible: designer.block.key === "title"
                                Layout.fillWidth: true
                                placeholderText: w.t("Heading text")
                                maximumLength: 100
                                text: designer.block.text || ""
                                onTextEdited: designer.changeBlock({text:text})
                            }
                            RowLayout {
                                visible: !!designer.block.key && !["divider","spacer","title"].includes(designer.block.key)
                                Layout.fillWidth: true
                                Pick {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 100
                                    model: [w.t("If filled"),w.t("Always"),w.t("Tap to reveal")]
                                    currentIndex: designer.block.mode === "hint" ? 2 : designer.block.mode === "always" ? 1 : 0
                                    onActivated: designer.changeBlock({mode:["filled","always","hint"][currentIndex]})
                                }
                                B {
                                    label: w.t("Label")
                                    bg: designer.block.label ? w.selectionColor : w.controlColor
                                    ink: designer.block.label ? w.selectionInk : dim
                                    onClicked: designer.changeBlock({label:!designer.block.label})
                                }
                                B {
                                    visible: designer.japanese && designer.block.key === "front" && Blocks.enabled(designer.draft,"reading")
                                    label: w.t("Furigana")
                                    bg: designer.block.ruby ? w.selectionColor : w.controlColor
                                    ink: designer.block.ruby ? w.selectionInk : dim
                                    onClicked: designer.changeBlock({ruby:!designer.block.ruby})
                                }
                            }
                        }
                        Rectangle {
                            visible: !designer.compact || designer.previewOnly
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 430
                            radius: 20
                            color: w.inputColor
                            RowLayout {
                                id: previewHeader
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 12
                                T {
                                    Layout.fillWidth: true
                                    leftPadding: 6
                                    text: w.t("Live preview")
                                    font.pixelSize: 14
                                    color: dim
                                }
                                B {
                                    implicitHeight: 32
                                    visible: !!designer.originalDeck
                                    label: designer.useNote ? w.t("Use sample") : w.t("Use note")
                                    ink: w.accentColor
                                    onClicked: designer.useNote = !designer.useNote
                                }
                            }
                            Flickable {
                                id: previewScroll
                                anchors.fill: parent
                                anchors.margins: 14
                                anchors.topMargin: previewHeader.height + 24
                                contentHeight: Math.max(height, previewFace.implicitHeight)
                                boundsBehavior: Flickable.StopAtBounds
                                clip: true
                                ScrollBar.vertical: ScrollBar {}
                                CardFace {
                                    id: previewFace
                                    readonly property string condition: designer.variant?.requires || ""
                                    readonly property bool missing: !!condition && !Blocks.value(designer.sample,condition,{}).trim()
                                    visible: !missing
                                    width: parent.width - 12
                                    anchors.centerIn: parent
                                    schema: designer.viewType
                                    side: designer.side
                                    note: designer.sample
                                    preview: true
                                }
                                T {
                                    visible: previewFace.missing || !previewFace.rendered.length
                                    anchors.centerIn: parent
                                    width: parent.width - 24
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    text: previewFace.missing ? w.t("This card needs ")+w.blockName(designer.draft,previewFace.condition)+w.t(". The preview has no value for it.") : w.t("No content")
                                    color: dim
                                }
                            }
                        }
                    }
                }
                Flickable {
                    id: cardOptions
                    visible: designer.cardSettings
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentHeight: cardForm.implicitHeight
                    ScrollBar.vertical: ScrollBar {}
                    ColumnLayout {
                        id: cardForm
                        width: cardOptions.width - 12
                        spacing: 12
                        Heading { text: w.t("Additional cards") }
                        T {
                            Layout.fillWidth: true
                            color: dim
                            wrapMode: Text.Wrap
                            text: w.t("Every note has a forward card. Reverse is optional in the note editor. Add other cards with independent schedules here.")
                        }
                        RowLayout {
                            Pick {
                                id: presetBox
                                Layout.fillWidth: true
                                model: [w.t("Recall"),w.t("Reading"),w.t("Listening"),w.t("Writing"),w.t("Custom")]
                            }
                            B {
                                label: w.t("Add card")
                                icon: "plus"
                                enabled: designer.variants.length < 32
                                bg: w.accentColor
                                ink: w.onAccent
                                onClicked: designer.addVariant(presetBox.currentIndex)
                            }
                        }
                        Pick {
                            visible: designer.variants.length > 0
                            Layout.fillWidth: true
                            model: designer.variants.map(v => v.name)
                            currentIndex: designer.variantIndex
                            displayText: designer.variant ? currentText : w.t("Select a card to edit")
                            onActivated: i => designer.pickCard(i+2)
                        }
                        ColumnLayout {
                            visible: !!designer.variant
                            Layout.fillWidth: true
                            spacing: 10
                            RowLayout {
                                Field {
                                    Layout.fillWidth: true
                                    placeholderText: w.t("Card name")
                                    text: designer.variant?.name || ""
                                    maximumLength: 48
                                    onTextEdited: designer.updateVariant({name:text})
                                }
                                CheckBox {
                                    text: w.t("Enabled")
                                    checked: !!designer.variant?.enabled
                                    onClicked: designer.updateVariant({enabled:checked})
                                }
                            }
                            RowLayout {
                                T { text: w.t("Generate when") }
                                Pick {
                                    Layout.fillWidth: true
                                    model: [{key:"",name:w.t("Always")}].concat(designer.specs.filter(f => f.enabled).map(f => ({key:f.key,name:w.fieldText(f)+w.t(" is filled")})))
                                    textRole: "name"
                                    currentIndex: model.findIndex(f => f.key === designer.variant?.requires)
                                    onActivated: i => designer.updateVariant({requires:model[i].key})
                                }
                            }
                            T {
                                Layout.fillWidth: true
                                color: dim
                                wrapMode: Text.Wrap
                                text: !designer.draft?.id || !designer.variant?.slot ? w.t("Save to generate cards for matching notes.") :
                                    (designer.counts.cards || 0)+w.t(" active   ·   ")+(designer.counts.reviews || 0)+w.t(" reviews   ·   ")+(designer.counts.passed || 0)+w.t(" passed")
                            }
                            RowLayout {
                                B { label: w.t("Edit layout"); bg: w.controlColor; onClicked: designer.tab(1) }
                                Item { Layout.fillWidth: true }
                                B { label: w.t("Remove"); ink: w.learnTone; onClicked: designer.removeVariant() }
                            }
                            T {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: dim
                                text: w.t("Disable to pause and resume later. Removing a type keeps its history but a new type starts fresh.")
                            }
                        }
                    }
                }
                RowLayout {
                    visible: !designer.arranging && !designer.cardSettings
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: designer.compact ? 10 : 24
                    ColumnLayout {
                        Layout.preferredWidth: designer.compact ? 168 : 300
                        Layout.maximumWidth: designer.compact ? 168 : 300
                        Layout.minimumWidth: designer.compact ? 168 : 245
                        Layout.fillHeight: true
                        spacing: 8
                        T { text: w.t("Fields"); color: dim; font.pixelSize: 14 }
                        ListView {
                            id: fieldList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: designer.specs
                            ScrollBar.vertical: ScrollBar {}
                            delegate: B {
                                required property int index
                                required property var modelData
                                width: fieldList.width - 8
                                height: 37
                                labelLimit: width - 18
                                label: w.fieldText(modelData) + (modelData.enabled ? (modelData.mandatory ? " *" : "") : w.t(" · off"))
                                bg: designer.pos === index ? w.selectionColor : w.raisedColor
                                ink: designer.pos === index ? w.selectionInk : modelData.enabled ? fg : dim
                                tip: modelData.enabled ? w.t(modelData.format) : w.t("Hidden")
                                onClicked: designer.select(index)
                            }
                        }
                        RowLayout {
                            B {
                                icon: "plus"
                                tip: w.t("Add field")
                                bg: w.controlColor
                                enabled: designer.specs.length < 64
                                onClicked: designer.add()
                            }
                            B {
                                label: "↑"
                                tip: w.t("Move up")
                                enabled: designer.pos > 0
                                onClicked: designer.move(-1)
                            }
                            B {
                                label: "↓"
                                tip: w.t("Move down")
                                enabled: designer.pos < designer.specs.length - 1
                                onClicked: designer.move(1)
                            }
                        }
                    }
                    T {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 420
                        Layout.minimumWidth: 180
                        visible: designer.automation && (!designer.japanese || Study.visual(designer.spec.format))
                        wrapMode: Text.Wrap
                        color: w.dim
                        text: Study.visual(designer.spec.format) ? w.t("Select images per note.") :
                            w.t("To enable dictionary suggestions, select the prompt in Fields and turn on Japanese tools.")
                    }
                    ColumnLayout {
                        visible: designer.automation && designer.japanese && !Study.visual(designer.spec.format)
                        Layout.fillWidth: true
                        Layout.preferredWidth: 420
                        Layout.minimumWidth: 180
                        Layout.fillHeight: true
                        spacing: 10
                        T {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: w.fieldText(designer.spec) || ""
                            weight: 700
                        }
                        T {
                            text: w.t("Source")
                            visible: designer.spec.key !== "front"
                            color: dim
                        }
                        Pick {
                            Layout.fillWidth: true
                            visible: designer.spec.key !== "front"
                            model: Blocks.sources(designer.spec.key).map(item => ({key:item.key,name:w.t(item.name)}))
                            textRole: "name"
                            currentIndex: model.findIndex(item => item.key === Blocks.source(designer.spec))
                            onActivated: i => {
                                const key = model[i].key;
                                const policy = Blocks.policy(designer.spec);
                                designer.setValue("source",key);
                                designer.setValue("policy",policy);
                            }
                        }
                        T {
                            text: w.t("When a match is selected")
                            visible: designer.spec.key !== "front"
                            color: dim
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                        }
                        Pick {
                            id: policyBox
                            visible: designer.spec.key !== "front"
                            Layout.fillWidth: true
                            readonly property var rules: ["auto","empty","suggest","manual"]
                            model: [w.t("Automatic"),w.t("Empty only"),w.t("Suggest"),w.t("Manual")]
                            currentIndex: rules.indexOf(Blocks.policy(designer.spec))
                            onActivated: i => designer.setValue("policy",rules[i])
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: designer.spec.key === "front" ? w.t("Type here to look up a word or kanji. Choose a match to fill the other fields.")
                                : !designer.spec.enabled ? w.t("Enable this field in Fields to use it.")
                                : Blocks.example(designer.spec) ? w.t("Examples and translations switch together. If one needs confirmation, both wait.")
                                : [w.t("Fill empty fields and update previous automatic values. Keep manual edits."),
                                   w.t("Keep any existing value."),w.t("Wait for confirmation before filling."),w.t("Leave this field unchanged.")][policyBox.currentIndex] || ""
                        }
                        Item { Layout.fillHeight: true }
                    }
                    Flickable {
                        visible: !designer.automation
                        id: detailsScroll
                        Layout.preferredWidth: 420
                        Layout.minimumWidth: 180
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: detailsForm.implicitHeight
                        clip: true
                        ScrollBar.vertical: ScrollBar {}
                        ColumnLayout {
                            id: detailsForm
                            width: detailsScroll.width - 10
                            spacing: 9
                            T { text: w.t("Field name"); font.pixelSize: 14; color: dim }
                            Field {
                                id: fieldName
                                Layout.fillWidth: true
                                maximumLength: 48
                                onTextEdited: designer.setValue("label",text)
                            }
                            T { text: w.t("Type"); font.pixelSize: 14; color: dim }
                            Pick {
                                Layout.fillWidth: true
                                enabled: designer.custom || designer.fixed
                                model: designer.formats.map(k=>w.t(k))
                                currentIndex: Math.max(0,designer.formats.indexOf(designer.spec.format))
                                onActivated: index => {
                                    const format=designer.formats[index];
                                    if (Study.visual(format)) {
                                        designer.setValue("initial","");
                                        designer.setValue("check",false);
                                        designer.setValue("policy","manual");
                                    }
                                    designer.setValue("format",format);
                                }
                            }
                            T { text: w.t("Placeholder"); font.pixelSize: 14; color: dim }
                            Field {
                                id: hintInput
                                Layout.fillWidth: true
                                placeholderText: w.t("Optional hint")
                                maximumLength: 160
                                onTextEdited: designer.setValue("hint",text)
                            }
                            T { visible: designer.spec.key !== "audio" && !Study.visual(designer.spec.format); text: w.t("Default value"); font.pixelSize: 14; color: dim }
                            Field {
                                id: initialInput
                                visible: designer.spec.key !== "audio" && !Study.visual(designer.spec.format)
                                Layout.fillWidth: true
                                placeholderText: w.t("Optional value")
                                onTextEdited: designer.setValue("initial",text)
                            }
                            CheckBox {
                                visible: !Study.visual(designer.spec.format) && !["front","audio","tags"].includes(designer.spec.key)
                                text: w.t("Check typed answer")
                                palette.windowText: w.fg
                                checked: !!designer.spec.check
                                onClicked: designer.setValue("check",checked)
                            }
                            CheckBox {
                                visible: designer.spec.key==="front"
                                text: w.t("Japanese tools")
                                palette.windowText: w.fg
                                checked: designer.spec.japanese ?? designer.draft?.base !== "Basic"
                                onClicked: designer.setValue("japanese",checked)
                            }
                            CheckBox {
                                enabled: !designer.fixed
                                text: w.t("Show in editor")
                                checked: !!designer.spec.enabled
                                onClicked: designer.setValue("enabled",checked)
                                palette.windowText: fg
                            }
                            CheckBox {
                                enabled: !designer.fixed && !!designer.spec.enabled
                                text: w.t("Required")
                                checked: !!designer.spec.mandatory
                                onClicked: designer.setValue("mandatory",checked)
                                palette.windowText: fg
                            }
                            T {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: dim
                                font.pixelSize: 13
                                text: designer.fixed ? w.t("The question and answer are required. You can rename both.")
                                    : designer.custom ? w.t("Filled fields appear on the answer side.")
                                    : w.t("Hide this field to keep its saved values.")
                            }
                            B {
                                visible: designer.custom
                                label: w.t("Remove field")
                                ink: w.learnTone
                                onClicked: designer.removeField()
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    B {
                        visible: !!designer.draft?.id
                        readonly property bool builtin: designer.draft?.id === designer.draft?.base
                        label: builtin ? w.t("Reset") : w.t("Delete")
                        ink: w.learnTone
                        onClicked: designer.ask(builtin ? w.t("Restore the built-in template?") : w.t("Delete this template and its deck defaults?"),
                            {action:builtin ? "reset" : "delete",id:designer.draft.id,revision:designer.draft.revision,confirm:true})
                    }
                    Item { Layout.fillWidth: true }
                    B { label: w.t("Cancel"); onClicked: designer.back() }
                    B {
                        label: w.t("Save")
                        bg: w.accentColor
                        ink: w.onAccent
                        onClicked: designer.submit(Object.assign({},designer.draft,{action:"save",name:titleInput.text.trim() === w.typeName(designer.draft) ? designer.draft.name : titleInput.text.trim()}))
                    }
                }
            }
            T {
                visible: !!designer.problem
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: designer.problem
                wrapMode: Text.Wrap
                color: w.learnTone
            }
            RowLayout {
                visible: !!designer.pending
                Layout.fillWidth: true
                T {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: designer.warning
                    font.pixelSize: 14
                }
                B { label: w.t("Cancel"); onClicked: designer.pending = null }
                B {
                    label: w.t("Confirm")
                    bg: w.learnTone
                    onClicked: designer.submit(designer.pending)
                }
            }
        }
    }

    Popup {
        id: library
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(w.width - 36, 696)
        height: Math.min(w.height - 36, 772)
        padding: 22
        modal: true
        Overlay.modal: Scrim {}
        focus: true
        closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape
        background: Box { border.color: w.edgeColor }
        property var packs: []
        property var pendingRemoval: null
        property int token: -1000000
        property string action: ""
        property string message: ""
        property string current: ""
        readonly property bool busy: action !== ""
        readonly property bool hasWords: packs.some(p => p.group === "words" && p.active)
        readonly property var categories: ({
            words: w.t("Word dictionary"), examples: w.t("Examples"), kanji: w.t("Kanji & stroke order"),
            pitch: w.t("Pitch accent"), audio: w.t("Pronunciation")
        })
        function run(operation, pack = null) {
            if (busy)
                return;
            action = operation;
            current = pack ? w.t(pack.title) : "";
            message = operation === "download" ? w.t("Connecting…") : w.t("Checking resources…");
            backend.submit(--token, JSON.stringify({
                op: "resources", action: operation, id: pack?.id || "",
                confirm: operation === "remove" && pendingRemoval?.id === pack?.id
            }));
            pendingRemoval = null;
        }
        onOpened: {
            pendingRemoval = null;
            list.contentY = 0;
            run("list");
        }
        Timer {
            interval: 300
            repeat: true
            running: library.action === "download"
            onTriggered: library.message = w.t(backend.resources(false)) || w.t("Preparing…")
        }
        Connections {
            target: backend
            function onCompleted(token, result) {
                if (token !== library.token)
                    return;
                const r = JSON.parse(result);
                const action = library.action;
                library.action = "";
                if (r.error) {
                    library.message = w.t(r.error);
                    return;
                }
                library.packs = r.packs;
                library.message = r.external ? w.t("External dictionary overrides the resource manager: ") + r.external
                    : action === "download" ? library.current + w.t(" installed.")
                    : action === "remove" ? library.current + w.t(" removed.")
                    : "";
            }
        }
        contentItem: ColumnLayout {
            spacing: 10
            RowLayout {
                Heading {
                    Layout.fillWidth: true
                    text: w.t("Offline resources")
                }
                B {
                    icon: "close"
                    tip: w.t("Close")
                    enabled: !library.busy
                    onClicked: library.close()
                }
            }
            T {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: dim
                font.pixelSize: 13
                text: w.t("Choose one set per category. Changes apply to new lookups. Saved notes and their attached media stay in your collection.")
            }
            Flickable {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: rows.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Column {
                    id: rows
                    width: list.width - 12
                    spacing: 4
                    Repeater {
                        model: library.packs
                        Column {
                            id: entry
                            required property var modelData
                            required property int index
                            width: rows.width
                            spacing: 5
                            T {
                                visible: entry.index === 0 || library.packs[entry.index - 1]?.group !== entry.modelData.group
                                text: library.categories[entry.modelData.group] || ""
                                topPadding: 3
                                color: w.accentColor
                                weight: 700
                                font.pixelSize: 13
                            }
                            Rectangle {
                                width: parent.width
                                height: Math.max(52, line.implicitHeight + 10)
                                radius: 15
                                color: entry.modelData.active ? w.selectionColor : w.raisedColor
                                RowLayout {
                                    id: line
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 9
                                    spacing: 4
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        T {
                                            Layout.fillWidth: true
                                            text: w.t(entry.modelData.title)
                                            wrapMode: Text.Wrap
                                            font.pixelSize: 15
                                            weight: 680
                                            color: entry.modelData.active ? w.selectionInk : fg
                                        }
                                        T {
                                            Layout.fillWidth: true
                                            font.pixelSize: 12
                                            wrapMode: Text.Wrap
                                            color: entry.modelData.active ? w.selectionInk : dim
                                            text: entry.modelData.installed
                                                ? (entry.modelData.active ? w.t("Active") : w.t("Installed")) + "  ·  " + (entry.modelData.size / 1048576).toLocaleString(w.calendarLocale, "f", 1) + w.t(" MiB")
                                                : entry.modelData.id === "kanji" && !library.hasWords ? w.t("Enable a word dictionary first")
                                                : w.t("Download  ·  ≈ ") + entry.modelData.download.replace(" MiB", w.t(" MiB"))
                                        }
                                    }
                                    B {
                                        enabled: !library.busy && !library.pendingRemoval &&
                                            (entry.modelData.installed || entry.modelData.id !== "kanji" || library.hasWords)
                                        label: !entry.modelData.installed ? w.t("Download") : entry.modelData.active ? w.t("Disable") : w.t("Use")
                                        implicitHeight: 36
                                        bg: entry.modelData.active ? panel : w.accentColor
                                        ink: entry.modelData.active ? fg : w.onAccent
                                        onClicked: library.run(!entry.modelData.installed ? "download" : entry.modelData.active ? "off" : "use", entry.modelData)
                                    }
                                    B {
                                        visible: entry.modelData.installed
                                        enabled: !library.busy && !library.pendingRemoval
                                        label: w.t("Remove")
                                        implicitHeight: 36
                                        ink: entry.modelData.active ? w.selectionInk : dim
                                        onClicked: library.pendingRemoval = entry.modelData
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: w.edgeColor
            }
            RowLayout {
                Layout.fillWidth: true
                T {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    maximumLineCount: 4
                    elide: Text.ElideMiddle
                    color: library.message || library.pendingRemoval ? fg : dim
                    font.pixelSize: 13
                    text: library.pendingRemoval ? w.t("Remove ") + w.t(library.pendingRemoval.title) + w.t(" from this device?")
                        : library.message || w.t("Downloads use curl and Python 3.10+. Indexes are built on this device.")
                }
                B {
                    visible: library.action === "download" || !!library.pendingRemoval
                    label: w.t("Cancel")
                    ink: w.accentColor
                    onClicked: {
                        if (library.pendingRemoval)
                            library.pendingRemoval = null;
                        else
                            backend.resources(true);
                    }
                }
                B {
                    visible: !!library.pendingRemoval
                    label: w.t("Remove")
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: library.run("remove", library.pendingRemoval)
                }
            }
        }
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
        Overlay.modal: Scrim {}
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
            show(w.t("Replace this collection?"), w.t("Restore only your own backups. Current notes and review history will be replaced. Meguri saves a safety copy first. Existing audio files stay in place.\n\n") + file, "restore");
        }
        function run(q, title) {
            if (busy)
                return;
            busy = true;
            operation = q.op;
            show(title, w.t("Please keep Meguri open until this finishes."));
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
                    jobs.show(w.t("Could not finish"), w.t(r.error));
                    return;
                }
                if (r.saved) {
                    if (jobs.testing) {
                        jobs.run({
                            op: "restore",
                            path: r.saved,
                            confirm: true
                        }, w.t("Restoring"));
                        return;
                    }
                    jobs.show(w.t("Full backup saved"), w.t("Copy this file to another device to transfer the collection and its audio.\n\n") + r.saved);
                } else if (r.previous) {
                    if (jobs.testing)
                        console.log("MEGURI_RESTORE_OK");
                    jobs.show(w.t("Collection restored"), w.t("Safety copy of the previous database\n\n") + r.previous);
                    refresh();
                } else if (Array.isArray(r.missing)) {
                    let problems = r.missing.concat(r.external);
                    let details = problems.length ? problems.slice(0, 6).join("\n") : w.t("All referenced media files are available.");
                    jobs.show(w.t("Media check"), r.references + w.t(" referenced   ·   ") + r.missing.length + w.t(" missing   ·   ") + r.external.length + w.t(" external\n\n") + details);
                } else {
                    jobs.show(w.t("Import complete"), (w.russian ? "Добавлено заметок — " + r.imported + ". " : r.imported + " notes added. ") + (r.missing ? r.missing + w.t(" missing or unsupported media references. ") : "") + w.t("Open Browse to review them."));
                    if (["anki-test","anki-card"].includes(initialPage) && db.demo && r.imported > 0) {
                        jobs.close();
                        page = 1;
                        call({op:"list"});
                        const sample = db.cards.find(n => n.attachments?.length);
                        if (!sample) throw Error(w.t("No imported media"));
                        edit(sample,0);
                        draftPreview.show();
                        draftPreview.turn(0,true);
                        if (!draftFace.rendered.length || !draftPreview.note.attachments.length)
                            throw Error(w.t("Missing imported field"));
                        console.log("MEGURI_ANKI_OK");
                        if (initialPage === "anki-test") Qt.callLater(Qt.quit);
                        return;
                    }
                    if (initialPage === "wizard" && db.demo && r.total === 22 && r.imported === 2) {
                        console.log("MEGURI_IMPORT_OK");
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
                    label: jobs.action ? w.t("Cancel") : w.t("Done")
                    ink: w.accentColor
                    bg: w.controlColor
                    onClicked: jobs.close()
                }
                B {
                    visible: !!jobs.action
                    label: w.t("Restore")
                    bg: tones[1]
                    ink: w.onAccent
                    onClicked: jobs.run({
                        op: "restore",
                        path: jobs.path,
                        confirm: true
                    }, w.t("Restoring collection"))
                }
            }
        }
    }
    function fileUrl(path) {
        return backend.fileUrl(path);
    }
    FileDialog {
        id: picker
        title: w.t("Import audio")
        nameFilters: [w.t("Audio (*.wav *.ogg *.opus *.mp3 *.m4a *.flac *.aac)")]
        onAccepted: {
            fields.field(10).automatic = false;
            fields.field(10).text = fromFile(selectedFile);
        }
    }
    Popup {
        id: batch
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(w.width-32,650)
        height: Math.min(w.height-32,mode === 5 && !result ? 610 : result ? 398 : single ? 294 : 378)
        padding: 22
        closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape
        property int token: 0
        property bool busy: false
        signal previewReady()
        signal applied()
        modal: true
        Overlay.modal: Scrim {}
        focus: true
        background: Box { border.color: w.edgeColor }
        property var single: null
        property var proposal: null
        property var result: null
        property string problem: ""
        property var mapping: ({})
        property int mode: 0
        readonly property var actions: ["move","addTags","removeTags","replace","append","convert","pause","resume"]
        readonly property var captions: [w.t("Move to deck"),w.t("Add tags"),w.t("Remove tags"),w.t("Set field"),w.t("Append to field"),w.t("Change template"),w.t("Suspend cards"),w.t("Resume cards")]
        readonly property var types: db.templates?.types || []
        readonly property var fieldsList: {
            const out = [];
            for (const t of types) {
                for (const f of t.fields) {
                    if (f.enabled && !Study.visual(f.format) && f.key !== "audio" && !out.some(o => o.key === f.key))
                        out.push({name:w.fieldText(f)+(f.key.startsWith("x_") ? " · "+t.name : ""),key:f.key});
                }
            }
            return out;
        }
        readonly property var slots: {
            const items = [{name:w.t("All cards"),slot:-1},{name:w.t("Forward"),slot:0},{name:w.t("Reverse"),slot:1}];
            for (const t of types)
                for (const v of t.variants || [])
                    if (v.enabled) items.push({name:v.name+" · "+t.name,slot:v.slot});
            if (!single) return items;
            return single.siblings.map(c => ({slot:c.slot,name:(c.slot < -1 ? w.taskName(c.slot) : items.find(i => i.slot === c.slot)?.name || w.t("Card"))+(c.paused ? w.t(" · suspended") : w.t(" · active")),paused:c.paused}));
        }
        function show(note) {
            single = note;
            mode = note ? 6 : 0;
            mapping = {};
            result = null;
            proposal = null;
            problem = "";
            batchText.text = "";
            batchTarget.currentIndex = 0;
            batchDeck.currentIndex = 0;
            batchField.currentIndex = 0;
            batchSlot.currentIndex = 0;
            batchScroll.contentY = 0;
            open();
        }
        function preview() {
            problem = "";
            const slot = slots[batchSlot.currentIndex];
            const q = {op:"bulk",action:single ? slot.paused ? "resume" : "pause" : batch.actions[batch.mode],
                count:single ? 1 : browse.count,ids:single ? [single.note] : browse.ids,all:!single && browse.all,
                field:batchField.currentValue,destination:batchDeck.currentValue,slot:slot?.slot,
                target:batchTarget.currentValue,mapping:mapping,value:batchText.text};
            proposal = q;
            send();
        }
        function send() {
            if (busy) return;
            busy = true;
            token = ++requestId;
            backend.submit(token,payload(proposal));
        }
        function finish(r) {
            busy = false;
            if (r.error) {
                problem = w.t(r.error);
                result = null;
                return;
            }
            if (!r.bulk.done) {
                proposal = Object.assign({},proposal,{confirm:r.bulk.token});
                result = r.bulk;
                previewReady();
                return;
            }
            applyResult(r);
            close();
            browse.clear();
            notice(w.t("Updated ")+w.quantity(db.bulk.changed, db.bulk.unit === "cards" ? "card" : "note"));
            applied();
        }
        contentItem: ColumnLayout {
            enabled: !batch.busy
            spacing: 14
            RowLayout {
                Heading {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: batch.single ? batch.single.front : w.russian ? "Изменить заметки · " + browse.count : "Edit " + w.quantity(browse.count, "note")
                }
                B { icon: "close"; onClicked: batch.close() }
            }
            Pick {
                visible: !batch.single && !batch.result
                Layout.fillWidth: true
                model: batch.captions
                currentIndex: batch.mode
                onActivated: i => {
                    batch.mode = i;
                    batch.problem = "";
                    batchText.text = "";
                    batchScroll.contentY = 0;
                }
            }
            Flickable {
                id: batchScroll
                Layout.fillHeight: true
                Layout.fillWidth: true
                clip: true
                contentHeight: batchForm.implicitHeight
                ScrollBar.vertical: ScrollBar {}
                ColumnLayout {
                    id: batchForm
                    width: batchScroll.width-10
                    spacing: 12
                    ColumnLayout {
                        visible: !batch.result
                        Layout.fillWidth: true
                        spacing: 12
                        Pick {
                            id: batchDeck
                            visible: batch.mode === 0
                            Layout.fillWidth: true
                            model: db.decks
                            textRole: "path"
                            valueRole: "id"
                        }
                        Pick {
                            id: batchField
                            visible: [3,4].includes(batch.mode)
                            Layout.fillWidth: true
                            model: batch.fieldsList
                            textRole: "name"
                            valueRole: "key"
                        }
                        Field {
                            id: batchText
                            visible: batch.mode >= 1 && batch.mode <= 4
                            Layout.fillWidth: true
                            placeholderText: batch.mode <= 2 ? w.t("Tags separated by spaces") : w.t("Text")
                        }
                        T {
                            visible: batch.mode === 3
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: w.t("Replaces existing values. Leave blank to clear an optional field.")
                        }
                        Pick {
                            id: batchSlot
                            visible: batch.mode >= 6
                            Layout.fillWidth: true
                            model: batch.slots
                            textRole: "name"
                        }
                        T {
                            visible: batch.mode >= 6
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: w.t("Suspended cards stay in the collection and keep their schedules. Resume them to return them to the queue.")
                        }
                        Pick {
                            id: batchTarget
                            visible: batch.mode === 5
                            Layout.fillWidth: true
                            model: w.displayTypes(batch.types)
                            textRole: "name"
                            valueRole: "id"
                            onActivated: batch.mapping = ({})
                        }
                        T {
                            visible: batch.mode === 5
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: w.t("Choose a source for each destination. Matching keys keep their values. New fields use template defaults. Audio stays attached.")
                        }
                        Repeater {
                            model: batch.mode === 5 && !batch.result ? (batch.types[batchTarget.currentIndex]?.fields || []).filter(f => f.enabled && f.key !== "audio") : []
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                T {
                                    Layout.preferredWidth: batchForm.width*.35
                                    text: w.fieldText(modelData)
                                    elide: Text.ElideRight
                                }
                                Pick {
                                    Layout.fillWidth: true
                                    model: [{name:w.t("Same key / default"),key:""}].concat(batch.fieldsList)
                                    textRole: "name"
                                    currentIndex: Math.max(0,model.findIndex(f => f.key === batch.mapping[modelData.key]))
                                    onActivated: i => {
                                        const next = Object.assign({},batch.mapping);
                                        if (i) next[modelData.key] = model[i].key;
                                        else delete next[modelData.key];
                                        batch.mapping = next;
                                    }
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        visible: !!batch.result
                        Layout.fillWidth: true
                        spacing: 14
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            weight: 700
                            text: !batch.result ? "" : batch.captions[batch.actions.indexOf(batch.proposal.action)]+"   ·   "+w.quantity(batch.result.changed, batch.result.unit === "cards" ? "card" : "note")
                        }
                        T {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: dim
                            text: !batch.result ? "" : batch.mode === 0 ? batchDeck.currentText :
                                batch.mode === 5 ? batchTarget.currentText+w.t(" · Additional card types will be recalculated.") :
                                batch.mode >= 6 ? batchSlot.currentText : batch.mode >= 3 ? batchField.currentText : batchText.text
                        }
                        Repeater {
                            model: batch.result?.examples || []
                            T {
                                required property string modelData
                                Layout.fillWidth: true
                                text: modelData
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
            T {
                visible: !!batch.problem
                Layout.fillWidth: true
                color: w.learnTone
                text: batch.problem
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                B {
                    label: batch.result ? (w.russian ? "Назад" : "Back") : w.t("Cancel")
                    onClicked: {
                        if (batch.result) batch.result = null;
                        else batch.close();
                    }
                }
                B {
                    label: batch.busy ? w.t("Working…") : batch.result ? w.t("Apply") : batch.single ? batch.slots[batchSlot.currentIndex]?.paused ? w.t("Resume…") : w.t("Suspend…") : w.t("Preview changes")
                    bg: w.accentColor
                    ink: w.onAccent
                    onClicked: {
                        batchScroll.contentY = 0;
                        if (batch.result) batch.send();
                        else batch.preview();
                    }
                }
            }
        }
    }
    Popup {
        id: draftPreview
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: w.width
        height: w.height
        padding: Math.min(32,width/24)
        modal: true
        Overlay.modal: Scrim {}
        focus: true
        z: 15
        background: Rectangle { color: w.surfaceColor }
        property var note: ({})
        property var types: []
        property int pos: 0
        property bool back: false
        function show() {
            editor.matches = [];
            note = editor.snapshot(false);
            const items = Study.groups(editor.schema,note).map(slot=>({name:w.taskName(slot),slot:slot}));
            if (!items.length) items.push({name:w.t("Forward")});
            if (note.both) items.push({name:w.t("Reverse"),reverse:true});
            for (const v of editor.currentType.variants || [])
                if (v.enabled && (!v.requires || Blocks.value(note,v.requires,{}).trim()))
                    items.push({name:v.name,variant:v});
            types = items;
            open();
            turn(0,false);
        }
        function turn(index,reveal) {
            audio.stop();
            if (!reveal) { sampleResponse.clear(); Qt.callLater(sampleResponse.focusInput); }
            pos = index;
            back = reveal;
            draftScroll.contentY = 0;
            if (draftFace.autoplay) playFile(note.audio);
        }
        onClosed: audio.stop()
        Shortcut {
            sequence: bindings[0] || "Space"
            enabled: draftPreview.opened && !studio.visible && !sampleResponse.typing && !kanjiPanel.visible
            autoRepeat: false
            onActivated: draftPreview.turn(draftPreview.pos,!draftPreview.back)
        }
        Shortcut {
            sequence: bindings[7] || "R"
            enabled: draftPreview.opened && !studio.visible && !sampleResponse.typing && !kanjiPanel.visible && draftFace.autoplay
            onActivated: playFile(draftPreview.note.audio)
        }
        contentItem: ColumnLayout {
            spacing: 20
            RowLayout {
                Heading { text: w.t("Preview") }
                Item { Layout.fillWidth: true }
                Pick {
                    Layout.preferredWidth: Math.min(280,draftPreview.width*.45)
                    model: draftPreview.types
                    textRole: "name"
                    currentIndex: draftPreview.pos
                    onActivated: i => draftPreview.turn(i,false)
                }
                B { icon: "close"; tip: w.t("Back to editor"); onClicked: draftPreview.close() }
            }
            Box {
                Layout.fillWidth: true
                Layout.fillHeight: true
                T {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 20
                    color: dim
                    text: draftPreview.back ? w.t("Answer") : w.t("Question")
                }
                Response {
                    id: sampleResponse
                    width: Math.min(540,parent.width-48)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    expected: Study.expected(editor.currentType,draftPreview.note,draftFace.slot)
                    back: draftPreview.back
                    onSubmit: draftPreview.turn(draftPreview.pos,true)
                }
                Flickable {
                    id: draftScroll
                    anchors.fill: parent
                    anchors.bottomMargin: sampleResponse.visible ? sampleResponse.height+22 : 14
                    anchors.topMargin: 58
                    contentHeight: Math.max(height,draftFace.implicitHeight)
                    clip: true
                    ScrollBar.vertical: ScrollBar {}
                    CardFace {
                        id: draftFace
                        slot: draftPreview.types[draftPreview.pos]?.slot || (draftPreview.types[draftPreview.pos]?.reverse ? 1 : 0)
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        schema: Blocks.cardType(editor.ready ? editor.currentType : null,draftPreview.types[draftPreview.pos]?.variant)
                        note: draftPreview.note
                        side: Blocks.side(!!draftPreview.types[draftPreview.pos]?.reverse,draftPreview.back)
                        preview: true
                    }
                    T {
                        anchors.centerIn: parent
                        visible: !draftFace.rendered.length
                        text: w.t("No content on this side yet")
                        color: dim
                    }
                }
            }
            B {
                Layout.alignment: Qt.AlignHCenter
                label: (draftPreview.back ? w.t("Show question") : w.t("Show answer"))+"    ·    "+(bindings[0] || "")
                bg: w.accentColor
                ink: w.onAccent
                onClicked: draftPreview.turn(draftPreview.pos,!draftPreview.back)
            }
        }
    }
    Drawer {
        id: editor
        edge: Qt.RightEdge
        width: w.width < 630 ? w.width : Math.min(570, Math.max(486, Math.round(w.width * .34)))
        height: w.height
        Overlay.modal: Scrim {}
        padding: 0
        function reveal(input) {
            if (!ready || !input || !input.activeFocus || matches.length) return;
            const y = input.mapToItem(form, 0, 0).y;
            const bottom = y + Math.min(input.height, editorScroll.height);
            editorScroll.contentY = Math.max(0, Math.min(y, Math.max(editorScroll.contentY, bottom - editorScroll.height)));
        }
        dragMargin: 0
        property int note: 0
        property var attachments: []
        property var types: []
        property var currentType: ({})
        property var draft: ({})
        property bool ready: false
        readonly property var schema: currentType.fields || []
        readonly property bool generated: schema.some(f=>f.enabled && ["Cloze","Occlusion"].includes(f.format))
        readonly property bool japanese: schema.find(f=>f.key==="front")?.japanese ?? currentType.base !== "Basic"
        function has(key) {
            return schema.some(f => f.key === key && f.enabled);
        }
        function remember() {
            if (!ready)
                return;
            for (let i = 0; i < fields.count; i++) {
                const f = fields.itemAt(i).input;
                draft[schema[i].key] = {value: f.text, automatic: f.automatic};
            }
        }
        function activate(id, source = null) {
            if (source) {
                draft = {};
                for (const key of Object.keys(source.custom || {}))
                    draft[key] = {value:source.custom[key], automatic:false};
            } else
                remember();
            ready = false;
            proposals = {};
            selectedKana = "";
            matches = [];
            examples = [];
            exampleIndex = -1;
            types = db.templates.types;
            typeBox.currentIndex = Math.max(0, types.findIndex(t => t.id === id));
            currentType = types[typeBox.currentIndex];
            for (let i = 0; i < schema.length; i++) {
                const spec = schema[i];
                const input = fields.itemAt(i).input;
                const prev = draft[spec.key];
                const value = source?.custom?.[spec.key] ?? source?.[spec.key];
                input.text = prev?.value ?? value ?? (spec.enabled && !note ? spec.initial : "");
                input.automatic = prev?.automatic || false;
                input.cursorPosition = 0;
            }
            ready = true;
            editorScroll.contentY = 0;
        }

        readonly property string promptText: editor.ready ? fields.field(0).text.trim() : ""
        property string selectedKana: ""
        property var proposals: ({})
        readonly property string kana: editor.ready ? Blocks.kanaFor(promptText, has("reading") ? fields.field(1).text : "") || selectedKana : ""
        function enabledSource(key) {
            return schema.some(f => f.enabled && f.key === key && Blocks.policy(f) !== "manual");
        }
        function assign(input,value,automatic) {
            input.text = value;
            input.automatic = automatic;
            input.cursorPosition = 0;
        }
        function offer(spec,value) {
            if (Study.visual(spec.format)) return;
            const input = fields.byKey(spec.key).input;
            if (Blocks.canFill(spec,input))
                assign(input,value,true);
            else if (Blocks.policy(spec) === "suggest" && value && input.text !== value && !["audio","pitch"].includes(spec.key))
                proposals = Object.assign({},proposals,{[spec.key]:value});
        }
        readonly property var sound: japanese && promptText && kana && kana.length <= 64 && promptText.length <= 64
            ? JSON.parse(backend.pronunciation(promptText, kana)) : ({})
        readonly property var pitches: enabledSource("pitch") ? sound.pitches || [] : []
        readonly property string pitchText: editor.ready && has("pitch") ? fields.field(9).text : ""
        readonly property string audioPath: editor.ready && has("audio") ? fields.field(10).text : ""
        readonly property var character: editor.japanese && editor.currentType.base === "Kanji" && Array.from(promptText).length === 1
            ? JSON.parse(backend.kanji(promptText, true)) : ({})
        property var matches: []
        property var examples: []
        property int exampleIndex: -1
        readonly property var exampleSpecs: japanese ? schema.filter(f => !Study.visual(f.format) && Blocks.example(f)) : []
        readonly property bool supportsExamples: exampleSpecs.length > 0
        function loadExamples(word, kana, meaning, fill) {
            examples = supportsExamples ? JSON.parse(backend.examples(word, kana, meaning)) : [];
            exampleIndex = examples.findIndex(pair => exampleSpecs.every(f =>
                fields.byKey(f.key).input.text === pair[Blocks.source(f) === "extra" ? 0 : 1]));
            if (fill && exampleSpecs.every(f => Blocks.canFill(f,fields.byKey(f.key).input)))
                setExample(examples.length ? 0 : -1, !pitchText && !audioPath);
        }
        function invalidateExamples() {
            if (examples.length && exampleSpecs.every(f => fields.byKey(f.key).input.automatic && Blocks.policy(f) === "auto"))
                setExample(-1);
            examples = [];
            exampleIndex = -1;
        }
        function setExample(index, scroll = true) {
            const pair = examples[index] || ["", ""];
            for (const f of exampleSpecs)
                assign(fields.byKey(f.key).input,pair[Blocks.source(f) === "extra" ? 0 : 1],true);
            exampleIndex = index;
            if (scroll && index >= 0 && editor.currentType.base !== "Kanji")
                Qt.callLater(editor.revealExample);
        }
        function revealExample() {
            if (exampleIndex < 0 || matches.length || !visible)
                return;
            form.forceLayout();
            const top = fields.byKey(exampleSpecs[0].key).y;
            const last = fields.byKey(exampleSpecs[exampleSpecs.length-1].key);
            const bottom = last.y + last.height + 6;
            editorScroll.contentY = Math.min(top, Math.max(editorScroll.contentY, bottom - editorScroll.height));
        }
        function cycleExample(delta) {
            if (exampleIndex < 0 || examples.length < 2)
                return;
            setExample((exampleIndex + delta + examples.length) % examples.length);
        }
        Shortcut {
            sequence: "Alt+Left"
            enabled: editor.opened && !studio.visible && !draftPreview.visible && !designer.visible && !kanjiPanel.visible && editor.exampleIndex >= 0 && editor.examples.length > 1
            onActivated: editor.cycleExample(-1)
        }
        Shortcut {
            sequence: "Alt+Right"
            enabled: editor.opened && !studio.visible && !draftPreview.visible && !designer.visible && !kanjiPanel.visible && editor.exampleIndex >= 0 && editor.examples.length > 1
            onActivated: editor.cycleExample(1)
        }
        onClosed: {
            if (page===4) Qt.callLater(reviewResponse.focusInput);
            matches = [];
            audio.stop();
        }
        function lookup() {
            if (!japanese) { matches=[]; return; }
            const prompt = fields.field(0);
            const query = prompt.text.trim();
            const kanji = editor.currentType.base === "Kanji";
            matches = (!kanji && !has("reading") && !has("ru") && !has("audio") && !has("pitch") && !supportsExamples && !schema.some(f => f.enabled && (f.source || f.policy) && Blocks.policy(f) !== "manual")) || !query || (!kanji && /^[a-zA-Z]$/.test(query)) || prompt.inputMethodComposing
                ? [] : JSON.parse(kanji ? backend.kanji(query, false) : backend.suggest(query));
            if (!matches.length)
                return;
            choices.currentIndex = 0;
            choices.positionViewAtBeginning();
            const bottom = prompt.parent.y + prompt.height + 6 + suggestions.height;
            editorScroll.contentY = Math.max(0, Math.min(prompt.parent.y, bottom - editorScroll.height));
        }
        function choose(i) {
            const match = matches[i];
            if (!match)
                return;
            matches = [];
            proposals = {};
            selectedKana = match.kana || "";
            assign(fields.field(0),match.word,true);
            for (const f of schema) {
                if (!f.enabled || Blocks.example(f) || ["front","pitch","audio"].includes(f.key)) continue;
                offer(f,match[Blocks.source(f)] || "");
            }
            for (const f of schema) {
                if (!f.enabled) continue;
                if (f.key === "pitch") offer(f,String(pitches[0] ?? ""));
                if (f.key === "audio") offer(f,sound.audio || "");
            }
            loadExamples(match.word, match.kana, match.exampleMeaning || match.meaning, true);
            editorScroll.contentY = 0;
            fields.field(0).forceActiveFocus();
        }
        property string stamp: ""
        property var keys: ["front", "reading", "meaning", "ru", "onyomi", "kunyomi", "extra", "translation", "tags", "pitch", "audio"]
        background: Rectangle {
            color: panel
        }
        onOpened: remove.confirming = false
        function snapshot(validate) {
            let q = {
                op: "save",
                deck: deckBox.currentValue,
                note: note,
                stamp: stamp,
                kind: currentType.id,
                typeRevision: currentType.revision,
                custom: {},
                both: !generated && both.checked,
                attachments: attachments,
                pictures: {}
            };
            for (let i = 0; i < fields.count; i++) {
                const spec = schema[i];
                const f = fields.itemAt(i).input;
                if (validate && spec.enabled && spec.mandatory && !(generated && spec.key==="meaning") && !f.text.trim()) {
                    editorScroll.contentY = Math.max(0, fields.itemAt(i).y - 10);
                    f.forceActiveFocus();
                    notice(w.t("Fill in ") + w.fieldText(spec) + ".");
                    return;
                }
                if (spec.enabled && Study.visual(spec.format) && f.text) {
                    const pic=Study.image(f.text);
                    if (Object.prototype.hasOwnProperty.call(w.imageDrafts,pic.src))
                        q.pictures[spec.key]=w.imageDrafts[pic.src];
                }
                (spec.key.startsWith("x_") ? q.custom : q)[spec.key] = f.text.trim();
            }
            return q;
        }
        function save() {
            const q = snapshot(true);
            if (q && call(q)) {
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
                    text: editor.note ? w.t("Edit note") : w.t("Add note")
                    Layout.fillWidth: true
                }
                B {
                    label: w.t("Preview")
                    ink: w.accentColor
                    bg: w.controlColor
                    onClicked: draftPreview.show()
                }
                B {
                    icon: "settings"
                    tip: w.t("Edit template")
                    onClicked: designer.show(editor.currentType.id)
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
                    onActivated: if (!editor.note) editor.activate(db.templates.defaults[currentValue] || "Vocabulary")
                    model: db.decks
                    textRole: "path"
                    valueRole: "id"
                }
                Pick {
                    id: typeBox
                    Layout.preferredWidth: 140
                    model: w.displayTypes(editor.types)
                    textRole: "name"
                    valueRole: "id"
                    onActivated: {
                        editor.activate(currentValue);
                        if (editor.currentType.base === "Kanji" && editor.character.word) {
                            editor.matches = [editor.character];
                            editor.choose(0);
                        }
                    }
                }
            }
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                id: editorScroll
                contentHeight: form.height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Column {
                    id: form
                    width: editorScroll.width - 10
                    spacing: 10
                    Rectangle {
                        width: parent.width
                        visible: editor.ready && editor.japanese && !!(fields.field(0).text || fields.field(2).text || editor.pitchText)
                        height: Math.max(w.shortWindow ? 68 : 110, children[0].implicitHeight + 20)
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
                                base: editor.ready ? fields.field(0).text : ""
                                reading: editor.ready && editor.has("reading") ? fields.field(1).text : ""
                            }
                            T {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: editor.ready ? fields.field(2).text : ""
                            }
                            T {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: dim
                                visible: !!text
                                font.pixelSize: 13
                                text: editor.ready && editor.has("ru") ? fields.field(3).text : ""
                            }
                            Pitch {
                                width: parent.width
                                kana: editor.kana
                                pitch: editor.pitchText
                                ink: fg
                                accent: w.accentColor
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 6
                                visible: !!editor.audioPath || editor.enabledSource("audio") && !!editor.sound.audio || editor.pitches.length > 1 || (editor.pitches.length === 1 && editor.pitchText !== String(editor.pitches[0]))
                                B {
                                    visible: editor.pitches.length > 1 || (editor.pitches.length === 1 && editor.pitchText !== String(editor.pitches[0]))
                                    label: editor.pitches.length > 1 ? w.t("Next pitch") : w.t("Use pitch")
                                    height: 34
                                    ink: w.accentColor
                                    bg: w.controlColor
                                    onClicked: {
                                        const i = editor.pitches.findIndex(p => String(p) === editor.pitchText);
                                        editor.assign(fields.field(9), String(editor.pitches[(i + 1) % editor.pitches.length]), false);
                                    }
                                }
                                B {
                                    visible: editor.enabledSource("audio") && !!editor.sound.audio && editor.audioPath !== editor.sound.audio
                                    label: editor.audioPath ? w.t("Replace audio") : w.t("Use audio")
                                    height: 34
                                    ink: w.accentColor
                                    bg: w.controlColor
                                    onClicked: editor.assign(fields.field(10), editor.sound.audio, false)
                                }
                                B {
                                    visible: !!editor.audioPath
                                    label: w.t("Listen")
                                    height: 34
                                    bg: w.accentColor
                                    ink: w.onAccent
                                    onClicked: playFile(editor.audioPath)
                                }
                            }
                        }
                    }
                    B {
                        width: form.width
                        visible: !!editor.character.word
                        label: w.strokeSummary(editor.character.strokes) +
                            (editor.character.radical || "-") +
                            (editor.character.jlpt ? "   ·   JLPT ≈ N" + editor.character.jlpt : "") +
                            (editor.character.paths?.length ? w.t("   ·   Stroke order") : w.t("   ·   Details"))
                        icon: "go"
                        ink: w.accentColor
                        bg: w.raisedColor
                        onClicked: kanjiPanel.show(editor.character, deckBox.currentValue)
                    }
                    Repeater {
                        id: fields
                        model: editor.schema
                        function byKey(k) { return itemAt(editor.schema.findIndex(f => f.key === k)); }
                        function field(i) { return byKey(editor.keys[i]).input; }
                        Column {
                            id: row
                            required property var modelData
                            readonly property int slot: editor.keys.indexOf(modelData.key)
                            readonly property string caption: w.fieldText(modelData) + (modelData.mandatory && !(editor.generated && modelData.key==="meaning") ? " *" : "")
                            visible: modelData.enabled
                            width: form.width
                            spacing: 6
                            readonly property bool multiline: ["Multiline","Cloze","Code","Markdown","Formula"].includes(modelData.format)
                            readonly property var input: multiline ? sentence.item : single
                            readonly property bool visual: Study.visual(modelData.format)
                            Shortcut {
                                sequence: "Ctrl+V"
                                enabled: row.visual && row.visible && editor.opened && !studio.visible && !designer.visible && !draftPreview.visible &&
                                    editor.schema.find(f=>f.enabled && Study.visual(f.format))?.key===row.modelData.key
                                onActivated: {
                                    const file=backend.stageImage("","");
                                    if (file) {
                                        row.showImage();
                                        studio.useFile(file);
                                    } else if (w.activeFocusItem && typeof w.activeFocusItem.paste==="function") {
                                        w.activeFocusItem.paste();
                                    }
                                }
                            }
                            readonly property var illustration: visual ? Study.image(single.text) : ({})
                            function showImage(url) {
                                studio.begin(single,modelData.format==="Occlusion",illustration,0,false);
                                if (url !== undefined) studio.load(url,"");
                            }
                            function wrap(left,right) {
                                const f=input, start=f.selectionStart, end=f.selectionEnd;
                                const text=f.selectedText;
                                f.remove(start,end);
                                f.insert(start,left+text+right);
                                f.forceActiveFocus();
                                f.select(start+left.length,start+left.length+text.length);
                            }
                            Column {
                                visible: row.visual
                                width: parent.width
                                spacing: 6
                                RowLayout {
                                    width: parent.width
                                    T { Layout.fillWidth:true; text:row.caption; elide: Text.ElideRight }
                                    B {
                                        label: row.illustration.src ? w.t("Edit") : w.t("Image")
                                        bg:w.controlColor
                                        onClicked: row.showImage()
                                    }
                                    B { label:w.t("Paste"); ink:w.accentColor; onClicked: row.showImage("") }
                                    B { visible: !!row.illustration.src; icon:"close"; tip:w.t("Clear"); onClicked: single.clear() }
                                }
                                Rectangle {
                                    width: parent.width
                                    height: row.illustration.src ? 158 : 68
                                    radius: 12
                                    color: w.inputColor
                                    border.color: dropBox.containsDrag ? w.accentColor : w.edgeColor
                                    T {
                                        visible: !row.illustration.src
                                        anchors.centerIn: parent
                                        text: w.t("Drop an image or press Ctrl+V")
                                        color: dim
                                    }
                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        fillMode: Image.PreserveAspectFit
                                        source: row.visual ? w.imageUrl(row.illustration.src) : ""
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: row.showImage()
                                    }
                                    DropArea {
                                        id: dropBox
                                        anchors.fill: parent
                                        onDropped: drop => {if (drop.hasUrls) row.showImage(drop.urls[0].toString())}
                                    }
                                }
                            }
                            RowLayout {
                                visible: row.modelData.format==="Cloze"
                                width: parent.width
                                SpinBox { id: clozeId; editable:true; from:1; to:9999; Layout.preferredWidth:116 }
                                B {
                                    label: w.t("Hide selection")
                                    bg:w.controlColor
                                    ink:w.accentColor
                                    enabled: !!row.input?.selectedText?.trim()
                                    onClicked: {
                                        row.wrap("{{c"+clozeId.value+"::","}}");
                                        clozeId.increase();
                                    }
                                }
                                T { Layout.fillWidth:true; text:w.t("Same number = one card"); wrapMode:Text.Wrap; color:dim; font.pixelSize:12 }
                            }
                            Row {
                                visible: row.modelData.format==="Markdown" || row.modelData.format==="Formula"
                                spacing: 6
                                Repeater {
                                    model: !parent.visible ? [] : row.modelData.format==="Markdown"
                                        ? [["B","**","**"],["I","*","*"],["•","- ",""],["H","# ",""],["<>","\u0060","\u0060"]]
                                        : [["x²","^{","}"],["x₂","_{","}"],["√","\\sqrt{","}"],["a/b","\\frac{","}{b}"],["π","\\pi",""]]
                                    B {
                                        required property var modelData
                                        label: modelData[0]
                                        bg: w.controlColor
                                        implicitWidth: 48
                                        implicitHeight: 34
                                        onClicked: row.wrap(modelData[1],modelData[2])
                                    }
                                }
                            }

                            B {
                                readonly property string proposal: editor.proposals[row.modelData.key] || ""
                                visible: !!proposal && proposal !== row.input.text
                                label: w.t("Use ") + proposal
                                labelLimit: Math.max(50,row.width - 44)
                                tip: proposal
                                bg: w.controlColor
                                ink: w.accentColor
                                onClicked: {
                                    editor.assign(row.input,proposal,false);
                                    editor.proposals = Object.assign({},editor.proposals,{[row.modelData.key]:""});
                                }
                            }
                            RowLayout {
                                visible: row.modelData.key === editor.exampleSpecs[0]?.key && editor.supportsExamples && editor.examples.length > 0
                                width: parent.width
                                spacing: 6
                                T {
                                    Layout.fillWidth: true
                                    text: w.t("Examples")
                                    font.pixelSize: 14
                                    weight: 650
                                    color: w.dim
                                }
                                B {
                                    visible: editor.exampleIndex < 0
                                    label: editor.ready && editor.exampleSpecs.some(f => fields.byKey(f.key)?.input?.text)
                                        ? w.t("Replace example") : w.t("Use example")
                                    height: 32
                                    bg: w.controlColor
                                    ink: w.accentColor
                                    onClicked: editor.setExample(0)
                                }
                                B {
                                    visible: editor.exampleIndex >= 0
                                    enabled: editor.examples.length > 1
                                    label: "←"
                                    implicitWidth: 40
                                    tip: w.t("Previous example   Alt+Left")
                                    height: 32
                                    bg: w.controlColor
                                    ink: w.accentColor
                                    onClicked: editor.cycleExample(-1)
                                }
                                T {
                                    visible: editor.exampleIndex >= 0
                                    text: (editor.exampleIndex + 1) + " / " + editor.examples.length
                                    horizontalAlignment: Text.AlignHCenter
                                    Layout.preferredWidth: 58
                                    font.pixelSize: 13
                                }
                                B {
                                    visible: editor.exampleIndex >= 0
                                    enabled: editor.examples.length > 1
                                    label: "→"
                                    implicitWidth: 40
                                    tip: w.t("Next example   Alt+Right")
                                    height: 32
                                    bg: w.controlColor
                                    ink: w.accentColor
                                    onClicked: editor.cycleExample(1)
                                }
                            }
                            Loader {
                                id: sentence
                                active: row.multiline
                                visible: active
                                width: parent.width
                                sourceComponent: TextArea {
                                    persistentSelection: true
                                    font.family: row.modelData.format==="Code" ? "monospace" : face.name
                                    onActiveFocusChanged: if (activeFocus) Qt.callLater(editor.reveal, this)
                                    property bool automatic: false
                                    color: w.fg
                                    placeholderTextColor: w.dim
                                    placeholderText: w.fieldText(row.modelData, "hint")
                                    font.pixelSize: 15
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true
                                    leftPadding: 108
                                    rightPadding: 10
                                    topPadding: 11
                                    bottomPadding: 11
                                    implicitHeight: Math.max(44, contentHeight + 22)
                                    background: Rectangle {
                                        radius: 12
                                        color: w.inputColor
                                        border.color: parent.activeFocus ? w.accentColor : w.edgeColor
                                    }
                                    T {
                                        x: 14
                                        y: 12
                                        text: row.caption
                                        width: 90
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                        font.pixelSize: 13
                                        color: w.accentColor
                                    }
                                    onTextChanged: {
                                        automatic = false;
                                        if (activeFocus && Blocks.example(row.modelData))
                                            editor.exampleIndex = -1;
                                    }
                                }
                            }
                            Field {
                                id: single
                                readonly property int index: row.slot
                                width: form.width
                                objectName: index === 0 ? "dictionaryPrompt" : ""
                                property bool automatic: false
                                onTextEdited: {
                                    automatic = false;
                                    if (Blocks.example(row.modelData)) editor.exampleIndex = -1;
                                    if (index === 0 || index === 1) {
                                        editor.selectedKana = "";
                                        if (index === 0) editor.proposals = {};
                                        for (const i of [9, 10])
                                            if (fields.field(i).automatic && editor.schema.some(f => f.key === editor.keys[i] && Blocks.policy(f) === "auto"))
                                                fields.field(i).text = "";
                                    }
                                    if (index === 0) {
                                        editor.invalidateExamples();
                                        editor.lookup();
                                    }
                                }
                                onActiveFocusChanged: {
                                    if (activeFocus) Qt.callLater(editor.reveal, this)
                                    if (index === 0 && !activeFocus)
                                        editor.matches = [];
                                }
                                onInputMethodComposingChanged: {
                                    if (index === 0 && inputMethodComposing)
                                        editor.matches = [];
                                }
                                Keys.onShortcutOverride: event => {
                                    if (index === 0 && editor.matches.length && event.key === Qt.Key_Escape)
                                        event.accepted = true;
                                }
                                Keys.onPressed: event => {
                                    if (index !== 0 || inputMethodComposing || event.modifiers !== Qt.NoModifier)
                                        return;
                                    if (!editor.matches.length) {
                                        if (event.key === Qt.Key_Down && text.length) {
                                            editor.lookup();
                                            event.accepted = editor.matches.length > 0;
                                        }
                                        return;
                                    }
                                    const n = editor.matches.length;
                                    if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                                        const delta = event.key === Qt.Key_Up ? -1 : 1;
                                        choices.currentIndex = (choices.currentIndex + delta + n) % n;
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                        editor.choose(choices.currentIndex);
                                    else if (event.key === Qt.Key_Escape)
                                        editor.matches = [];
                                    else
                                        return;
                                    event.accepted = true;
                                }
                                leftPadding: 108
                                visible: !row.multiline && !row.visual
                                rightPadding: index === 10 ? 88 : 10
                                B {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: row.slot === 10
                                    label: w.t("Choose")
                                    ink: w.accentColor
                                    onClicked: picker.open()
                                }
                                T {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 14
                                    text: row.caption
                                    width: 90
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    color: w.accentColor
                                    font.pixelSize: 13
                                }
                                placeholderText: w.fieldText(row.modelData, "hint")
                            }
                        }
                    }
                    T {
                        width: form.width
                        wrapMode: Text.Wrap
                        color: dim
                        font.pixelSize: 13
                        visible: editor.japanese && editor.has("reading")
                        text: w.t("Furigana · 食べる → た||     今日の → 2:きょう|")
                    }
                    Row {
                        visible: editor.has("audio")
                        spacing: 12
                        B {
                            label: w.t("Audio library")
                            bg: w.controlColor
                            ink: w.accentColor
                            onClicked: {
                                picker.currentFolder = fileUrl(db.dataRoot + "/media");
                                picker.open();
                            }
                        }
                        B {
                            label: w.t("Clear audio")
                            visible: editor.ready && !!fields.field(10).text
                            ink: dim
                            onClicked: {
                                audio.stop();
                                fields.field(10).clear();
                            }
                        }
                    }
                    CheckBox {
                        id: both
                        visible: !editor.note && !editor.generated
                        text: w.t("Also create a reverse card")
                        palette.windowText: fg
                    }
                }
                Rectangle {
                    id: suggestions
                    visible: editor.matches.length > 0
                    z: 5
                    width: form.width
                    readonly property var prompt: editor.ready ? fields.byKey("front") : null
                    y: prompt ? prompt.y + prompt.height + 6 : 0
                    height: Math.min(editorScroll.height - 54, Math.min(4, editor.matches.length) * 62 + 12)
                    radius: 16
                    color: w.raisedColor
                    border.color: w.edgeColor
                    ListView {
                        id: choices
                        anchors.fill: parent
                        anchors.margins: 6
                        clip: true
                        model: editor.matches
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {}
                        delegate: Rectangle {
                            id: suggestion
                            required property int index
                            required property var modelData
                            width: choices.width
                            height: 62
                            radius: 11
                            readonly property bool chosen: ListView.isCurrentItem
                            color: chosen ? w.selectionColor : hoverChoice.hovered ? w.controlColor : "transparent"
                            HoverHandler { id: hoverChoice }
                            TapHandler { onTapped: editor.choose(suggestion.index) }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 14
                                spacing: 12
                                Column {
                                    Layout.preferredWidth: Math.round(choices.width * 0.39)
                                    T {
                                        width: parent.width
                                        text: suggestion.modelData.word
                                        font.family: w.japaneseFont
                                        font.pixelSize: 18
                                        color: suggestion.chosen ? w.selectionInk : fg
                                        elide: Text.ElideRight
                                    }
                                    T {
                                        width: parent.width
                                        text: suggestion.modelData.kana
                                        font.pixelSize: 12
                                        color: suggestion.chosen ? w.selectionInk : w.accentColor
                                        elide: Text.ElideRight
                                    }
                                }
                                Column {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 3
                                    T {
                                        width: parent.width
                                        text: suggestion.modelData.meaning
                                        color: suggestion.chosen ? w.selectionInk : fg
                                        elide: Text.ElideRight
                                    }
                                    T {
                                        width: parent.width
                                        text: suggestion.modelData.ru
                                        visible: !!text
                                        color: suggestion.chosen ? w.selectionInk : dim
                                        font.pixelSize: 13
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
            RowLayout {
                B {
                    id: remove
                    property bool confirming: false
                    visible: editor.note !== 0 && page !== 4
                    label: confirming ? w.t("Confirm deletion") : w.t("Delete")
                    ink: tones[1]
                    onClicked: {
                        if (!confirming)
                            confirming = true;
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
                    label: w.t("Save note")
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
        enabled: editor.opened && !studio.visible && !draftPreview.visible && !designer.visible && !kanjiPanel.visible
        onActivated: editor.save()
    }
    Repeater {
        model: bindings
        Item {
            required property int index
            required property string modelData
            Shortcut {
                sequence: modelData
                enabled: page === 4 && !modal && !narrowMenu && !reviewResponse.typing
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
                    else if (index === 7 && answer.autoplay)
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
    readonly property string layoutOrder: db.demo && initialPage === "layout-drag"
        ? designer.parts.map(b => b.key).join(",") : ""
    readonly property string exampleTestPair: initialPage === "dictionary-test" && editor.ready
        ? fields.field(6).text + "|" + fields.field(7).text : ""
    readonly property bool dictionaryTestPassed: initialPage === "dictionary-test"
        && editor.ready && fields.field(1).text === "に|ほん"
        && fields.field(2).text === "Japan" && fields.field(3).text === "Ручной перевод"
    function demoView() {
        if (!db.demo)
            return;
        if (initialPage.startsWith("study-")) {
            const mode=initialPage.slice(6);
            const list=Study.library(db.templates.blank,russian);
            const id=({anatomy:0,mask:1,diagram:1,cloze:2,write:2,keys:3,typing:3,formula:4,code:5,test:1})[mode];
            if (id===undefined) return;
            for (const type of list) {
                if (!call(Object.assign({op:"template",action:"save"},type))) throw Error("Invalid preset "+type.name);
            }
            const kind=db.templates.types.find(t=>t.name===list[id].name).id;
            edit({kind:kind},1);
            fields.field(0).text=["Biceps brachii","Identify the hidden area","A {{c1::triangle}} has {{c2::three::number}} sides.","2 + 2","a^2 + b^2 = c^2","**Return** the square of a number"][id];
            fields.field(2).text=["Musculus biceps brachii","Diagram","Geometry","4","c = \\sqrt{a^2 + b^2}","def square(x):\n    return x * x"][id];
            if (id===1) {
                const f=fields.byKey("x_diagram").input;
                studio.begin(f,true,Study.image(""),0,false);
                studio.load(fileUrl(testImage),"");
                if (!studio.photoData.src) throw Error("No image");
                if (mode==="test") {
                    const original=studio.photoData.src;
                    studio.load(imageUrl(original),"0,0,0.8,0.8");
                    if (studio.photoData.src===original) throw Error("Crop failed");
                }
                studio.draw([{x:.14,y:.19},{x:.39,y:.19},{x:.39,y:.34},{x:.14,y:.34}]);
                studio.draw([{x:.45,y:.52},{x:.71,y:.52},{x:.65,y:.71},{x:.46,y:.68}]);
                studio.photoData=Object.assign({},studio.photoData,{all:true});
                if (mode==="diagram") return;
                f.text=JSON.stringify(studio.photoData);
                studio.close();
            }
            if (mode==="anatomy" || mode==="write") return;
            if (mode==="keys") {
                if (!call(editor.snapshot(true))) throw Error("Cannot save typed question");
                editor.close();
                search.text="2 + 2";
                start(1,true);
                return;
            }
            draftPreview.show();
            if (mode==="formula" || mode==="code") draftPreview.turn(0,true);
            if (mode==="test") {
                if (draftPreview.types.length!==2) throw Error("Preview group count");
                draftPreview.close();
                if (!call(editor.snapshot(true))) throw Error("Image save failed");
                const r=JSON.parse(backend.request(JSON.stringify({op:"list",view:"browse",search:"Identify the hidden area"})));
                if (r.cards.length!==1 || r.cards[0].siblings.length!==2 || !Study.image(r.cards[0].custom.x_diagram).src.startsWith("media/pic-"))
                    throw Error("Saved masks");
                editor.close();
                const clozeType=db.templates.types.find(t=>t.name===list[2].name);
                edit({kind:clozeType.id},1);
                const field=fields.field(0);
                field.text="A triangle has three sides.";
                field.select(2,10);
                fields.byKey("front").wrap("{{c1::","}}");
                if (field.text!=="A {{c1::triangle}} has three sides.") throw Error("Selection lost");
                draftPreview.show();
                if (sampleResponse.expected!=="triangle") throw Error("No typed answer");
                sampleResponse.enter("Triangle");
                if (!draftPreview.back) throw Error("No answer");
                draftPreview.close();
                if (!call(editor.snapshot(true))) throw Error("Cloze save failed");
                console.log("MEGURI_STUDY_OK");
                Qt.quit();
            }
            return;
        }

        if (initialPage === "language-test") {
            page = 3;
            const original = JSON.stringify(db.templates);
            const first = db.decks[0].name;
            for (const index of [1, 0]) {
                languagePicker.activated(index);
                if (!call({op:"list"}) || languagePicker.currentIndex !== index ||
                        labels[3] !== (index ? "Настройки" : "Settings") ||
                        JSON.stringify(db.templates) !== original || db.decks[0].name !== first)
                    throw Error("Language switch failed");
            }
            console.log("MEGURI_LANGUAGE_OK");
            Qt.quit();
            return;
        }
        if (["anki-test","anki-preview","anki-card"].includes(initialPage)) {
            page = 3;
            anki.begin(db.dataRoot + "/sample.apkg");
            return;
        }
        if (initialPage.startsWith("bulk-")) {
            page = 1;
            if (initialPage.endsWith("small")) {width = 520; height = 520;}
            call({op:"list"});
            if (initialPage === "bulk-card") { batch.show(db.cards[0]); return; }
            browse.toggle(db.cards[0].note);
            browse.toggle(db.cards[1].note);
            if (initialPage === "bulk-list" || initialPage === "bulk-small") return;
            batch.show(null);
            if (initialPage.startsWith("bulk-map")) { batch.mode = 5; return; }
            batch.mode = 1;
            batchText.text = "practice";
            if (initialPage === "bulk-test") {
                batch.previewReady.connect(() => {
                    if (batch.result.changed !== (batch.single ? 1 : 2)) throw Error("Batch preview failed");
                    batch.send();
                });
                batch.applied.connect(() => {
                    if (!batch.single) {
                        if (db.cards.filter(n => n.tags.includes("practice")).length !== 2) throw Error("Batch edit failed");
                        batch.show(db.cards[0]);
                        batch.preview();
                    } else {
                        if (!db.cards[0].siblings[0].paused) throw Error("Suspend failed");
                        console.log("MEGURI_BULK_OK");
                        Qt.callLater(Qt.quit);
                    }
                });
            }
            batch.preview();
            return;
        }
        if (initialPage.startsWith("draft-")) {
            edit({front:"日本",reading:"に|ほん",meaning:"Japan",ru:"Япония",kind:"Vocabulary"},1);
            both.checked = true;
            draftPreview.show();
            if (draftFace.rendered[0].value !== "日本") throw Error("Draft question");
            draftPreview.turn(0,true);
            if (initialPage === "draft-test") {
                if (!draftFace.rendered.some(b => b.value === "Japan")) throw Error("Draft answer");
                draftPreview.turn(1,false);
                if (draftFace.rendered[0].value !== "Japan") throw Error("Draft reverse");
                draftPreview.close();
                if (fields.field(0).text !== "日本") throw Error("Lost draft");
                console.log("MEGURI_DRAFT_OK");
                Qt.callLater(Qt.quit);
            }
            return;
        }
        if (initialPage === "fsrs-view") {
            page = 3;
            Qt.callLater(preferences.showDemoSection);
            return;
        }
        if (initialPage.startsWith("cards-")) {
            page = 3;
            if (initialPage.endsWith("small")) { width = 520; height = 520; }
            designer.show();
            if (initialPage === "cards-library") { designer.browsing = true; return; }
            if (initialPage === "cards-test") {
                designer.begin(Blocks.collection(db.templates.library)[0]);
                designer.submit(Object.assign({},designer.draft,{action:"save"}));
                if (!designer.types.some(t => t.name === "Japanese · Four skills" && t.variants.length === 4))
                    throw Error("Library copy failed");
            }
            designer.begin(designer.types.find(t => t.id === "Vocabulary"));
            designer.tab(4);
            designer.addVariant(1);
            designer.addVariant(2);
            if (initialPage === "cards-layout") designer.tab(1);
            if (initialPage === "cards-test") {
                designer.pickCard(2);
                designer.tab(1);
                designer.styleValue("size",42);
                designer.submit(Object.assign({},designer.draft,{action:"save"}));
                if (!designer.pending?.confirmCards?.[0]) throw Error("No generation preview");
                designer.submit(designer.pending);
                const type = designer.types.find(t => t.id === "Vocabulary");
                const reading = type.variants[0];
                designer.loadCounts();
                if (!designer.statistics[reading.slot].cards || reading.layout.front[0].style.size !== 42)
                    throw Error("Failed to generate cards");
                designer.close();
                page = 4;
                queue = [{kind:"Vocabulary",front:"日本",reading:"に|ほん",meaning:"Japan",reverse:reading.slot}];
                revealed = true;
                if (answer.rendered[0].key !== "reading") throw Error("Wrong variant");
                console.log("MEGURI_CARDS_OK");
                Qt.callLater(Qt.quit);
            }
            return;
        }
        if (initialPage.startsWith("layout-")) {
            page = 3;
            designer.show();
            const small = initialPage === "layout-small";
            if (small) { width = 520; height = 520; }
            designer.begin(designer.types.find(t => t.id === "Vocabulary"));
            designer.arranging = true;
            designer.switchSide(false,true);
            if (initialPage.startsWith("layout-style") || initialPage.startsWith("layout-auto")) {
                if (initialPage.endsWith("small")) { width = 520; height = 520; }
                designer.tab(2);
                designer.changeBlock({style:{size:42,ink:"Accent",background:"Surface",padding:12,radius:16}});
                if (initialPage.startsWith("layout-auto")) {
                    designer.tab(3);
                    designer.select(designer.specs.findIndex(f => f.key === "meaning"));
                }
            }
            if (initialPage === "layout-pair") {
                designer.selectBlock(3);
                designer.changeBlock({pair:true});
                blockScroll.contentY = 0;
            }
            if (initialPage === "layout-hints") {
                designer.switchSide(false,false);
                designer.addBlock("reading");
                designer.changeBlock({mode:"hint"});
                designer.addBlock("title");
                designer.changeBlock({text:"Read the word"});
                designer.reorder(2,0);
            }
            if (initialPage === "layout-test") {
                designer.addBlock("title");
                designer.discardBlock(designer.chosen);
                if (designer.parts.some(b => b.key === "title"))
                    throw new Error("Could not remove the heading");
                designer.replaceParts(null,0);
                designer.switchSide(false,false);
                designer.changeBlock({ruby:true});
                designer.addBlock("ru");
                designer.reorder(1,0);
                designer.changeBlock({mode:"hint"});
                designer.selectBlock(1);
                designer.changeBlock({pair:true});
                designer.styleValue("size",48);
                designer.tab(3);
                designer.select(designer.specs.findIndex(f => f.key === "meaning"));
                designer.setValue("policy","suggest");
                designer.setValue("source","kana");
                designer.tab(1);
                designer.switchSide(true,true);
                designer.addBlock("spacer");
                designer.submit(Object.assign({},designer.draft,{action:"save"}));
                const saved = designer.types.find(t => t.id === "Vocabulary");
                if (saved.layout.front[0].mode !== "hint" || !saved.layout.front[1].ruby ||
                    saved.layout.reverseBack[saved.layout.reverseBack.length - 1].key !== "spacer")
                    throw new Error("Layout save failed");
                designer.close();
                edit({kind:"Vocabulary",ru:"manual"},1);
                editor.matches = [{word:"日本",reading:"に|ほん",kana:"にほん",ru:"Япония",meaning:"Japan"}];
                editor.choose(0);
                if (saved.layout.front[1].style.size !== 48 || fields.field(2).text || editor.proposals.meaning !== "にほん" || fields.field(3).text !== "manual")
                    throw Error("Style or automation failed");
                editor.close();
                page = 4;
                queue = [{kind:"Vocabulary", front:"日本", reading:"に|ほん", meaning:"Japan",ru:"Япония"}];
                if (answer.rendered[0].key === "ru" && answer.rendered[1].ruby && Blocks.rows(answer.rendered)[0].length === 2)
                    console.log("MEGURI_LAYOUT_OK");
                Qt.callLater(Qt.quit);
            }
            return;
        }
        if (initialPage === "templates" || initialPage === "template-small" || initialPage === "template-edit" || initialPage === "template-test" || initialPage === "template-review" || initialPage === "template-note") {
            page = 3;
            designer.show();
            if (initialPage === "templates")
                return;
            if (initialPage === "template-small") {
                width = 520;
                height = 520;
            }
            designer.begin(designer.types.find(t => t.id === "Basic"), "new");
            designer.add();
            designer.setValue("label","Mnemonic");
            designer.setValue("format","Multiline");
            designer.setValue("mandatory",true);
            designer.setValue("hint","What helps you remember?");
            designer.setValue("initial","My first hint");
            for (let i = 0; i < 10; i++)
                designer.move(-1);
            designer.select(designer.pos);
            titleInput.text = "Study notes";
            if (initialPage === "template-edit" || initialPage === "template-small")
                return;
            const key = designer.spec.key;
            designer.submit(Object.assign({},designer.draft,{action:"save",name:titleInput.text}));
            const id = db.templateResult.id;
            designer.submit({action:"default",deck:1,id:id});
            designer.close();
            edit({},1);
            fields.field(0).text = "Memory";
            fields.field(2).text = "記憶";
            if (initialPage === "template-note")
                return;
            if (editor.currentType.id !== id || fields.byKey(key).input.text !== "My first hint")
                throw new Error("Missing field or default");
            fields.byKey(key).input.text = "remember this";
            editor.activate("Vocabulary");
            editor.activate(id);
            if (fields.byKey(key).input.text !== "remember this" || fields.field(0).text !== "Memory")
                throw new Error("Draft was lost");
            editor.save();
            const r = JSON.parse(backend.request(JSON.stringify({op:"list",view:"browse",search:"remember this"})));
            if (r.cards.length !== 1 || r.cards[0].custom[key] !== "remember this" || r.cards[0].kind !== id)
                throw new Error("Missing custom value");
            if (initialPage === "template-review") {
                page = 4;
                queue = r.cards;
                revealed = true;
                return;
            }
            edit(r.cards[0],1);
            if (fields.byKey(key).input.text !== "remember this" || fields.field(2).text !== "記憶")
                throw new Error("Missing stored value");
            designer.show(id);
            designer.select(designer.specs.findIndex(f => f.key === key));
            designer.removeField();
            designer.submit(Object.assign({},designer.draft,{action:"save"}));
            if (designer.pending?.confirmCount !== 1)
                throw new Error("Missing field deletion warning");
            designer.submit(designer.pending);
            fields.field(2).text = "edited";
            editor.save();
            const check = JSON.parse(backend.request(JSON.stringify({op:"list",view:"browse",search:"Memory"})));
            if (check.cards.some(c => c.kind === id && c.meaning === "edited" && !c.custom[key]))
                console.log("MEGURI_TEMPLATES_OK");
            Qt.callLater(Qt.quit);
            return;
        }

        if (initialPage === "palette-test") {
            surfaceColorChanged.connect(() => console.log("MEGURI_FRAME", String(surfaceColor)));
            console.log("MEGURI_PALETTE_READY", String(surfaceColor));
        }
        if (initialPage.startsWith("kanji")) {
            if (initialPage === "kanji-small") {
                width = 520;
                height = 520;
            }
            edit({kind: "Kanji"}, 2);
            fields.field(0).text = "mizu";
            editor.lookup();
            editor.choose(0);
            if (initialPage !== "kanji-editor" && editor.character.word) {
                kanjiPanel.show(editor.character, 1);
                if (initialPage === "kanji-play")
                    Qt.callLater(diagram.toggle);
                if (initialPage === "kanji-test")
                    Qt.callLater(() => {
                        diagram.step(1);
                        kanjiPanel.addWord();
                        const added = kanjiPanel.changed;
                        kanjiPanel.addWord();
                        if (added && kanjiPanel.status.includes("already")
                            && diagram.current === 1 && diagram.lines[0][96].y > 80
                            && fields.field(0).text === "水" && fields.field(4).text === "スイ"
                            && fields.field(5).text === "みず")
                            console.log("MEGURI_KANJI_OK");
                        Qt.quit();
                    });
            }
        }
        if (initialPage === "examples-small") {
            width = 560;
            height = 540;
        }
        if (initialPage === "examples" || initialPage === "examples-small") {
            edit({}, 1);
            fields.field(0).text = "nihon";
            editor.lookup();
            editor.choose(0);
        }
        if (initialPage === "dictionary-test")
            edit({ru: "Ручной перевод"}, 1);
        if (initialPage === "dictionary" || initialPage === "dictionary-filled") {
            edit({}, 1);
            fields.field(0).text = initialPage === "dictionary" ? "hashi" : "nihongo";
            editor.lookup();
            if (initialPage === "dictionary-filled")
                editor.choose(0);
        }
        if (initialPage === "resources") {
            page = 3;
            library.open();
        }
        if (initialPage === "collection") {
            page = 3;
            Qt.callLater(preferences.showDemoSection);
        }
        if (initialPage === "long-review") {
            page = 4;
            revealed = true;
            queue = [{kind:"Vocabulary",deck:1,front:"日本語を勉強しています。",meaning:"Long answer ".repeat(20),extra:"文章です。".repeat(12),ru:"Очень длинное пояснение ".repeat(10)}];
        }
        if (initialPage === "stress") {
            const items = db.decks.map(d => Object.assign({},d,{name:"Длинное название колоды ".repeat(8),counts:[10000,5000,33333]}));
            db = Object.assign({},db,{decks:items});
        }
        if (initialPage === "empty") {
            db = Object.assign({},db,{decks:[],total:0,counts:[0,0,0],days:Array(91).fill(0)});
        }
        if (initialPage === "duplicate") {
            deckDialog(0);
            deckTitle.text = "Kanji";
            saveDeck.clicked();
        }
        if (initialPage === "sidebar") {
            width = 2560;
            height = 1440;
            toggle();
        }
        if (initialPage === "ruby") {
            edit({}, 1);
            fields.field(0).text = "今日の天気";
            fields.field(1).text = "2:きょう||てん|き";
            fields.field(2).text = "Today’s weather";
            fields.field(3).text = "Сегодняшняя погода";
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
                deckTitle.text = db.decks[0].name;
                saveDeck.clicked();
                if (dialog.issue !== "A deck with this name already exists." || !dialog.visible)
                    throw Error("duplicate deck feedback");
                deckTitle.text = "Test deck";
                if (dialog.issue)
                    throw Error("stale deck feedback");
                saveDeck.clicked();
                let d = db.decks.find(d => d.name === "Test deck");
                if (d.parentId !== 5)
                    throw Error("parent selection");
                edit({}, d.id);
                fields.field(0).text = "雪";
                fields.field(2).text = "Snow";
                const pairs = [["雪です。", "It is snowing."], ["雪が降った。", "It snowed."]];
                editor.examples = pairs;
                editor.setExample(0);
                editor.loadExamples("missing", "", "", true);
                if (fields.field(6).text || fields.field(7).text)
                    throw Error("stale example");
                fields.field(6).text = "Manual";
                editor.loadExamples("missing", "", "", true);
                if (fields.field(6).text !== "Manual")
                    throw Error("manual example lost");
                editor.examples = pairs;
                editor.setExample(1);
                editor.save();
                start(d.id);
                if (card.extra !== pairs[1][0] || card.translation !== pairs[1][1])
                    throw Error("example persistence");
                if (card.front !== "雪" || bindings[3] !== "G")
                    throw Error("editor");
                flip();
                rate(3);
                if (queue.length || done !== 1)
                    throw Error("rating");
                undo();
                if (card.front !== "雪" || done !== 0)
                    throw Error("undo");
                console.log("MEGURI_SMOKE_OK");
            });
    }
}
