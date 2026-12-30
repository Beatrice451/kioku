// Invoked only by the isolated demo's keyboard scenario.
#include <QKeyEvent>
#include <QInputMethodEvent>

static void testKeyboard(QQuickWindow *window) {
    auto timer = new QTimer(window);
    QObject::connect(timer, &QTimer::timeout, window, [window, timer] {
        if (!window->property("keyboardTestReady").toBool()) return;
        timer->stop();
        auto press = [window](int key, Qt::KeyboardModifiers mods = Qt::NoModifier) {
            for (auto type : {QEvent::KeyPress, QEvent::KeyRelease}) {
                QKeyEvent event(type, key, mods);
                QCoreApplication::sendEvent(window, &event);
            }
        };
        press(Qt::Key_Space);
        if (!window->property("revealed").toBool()) qFatal("Reveal failed");
        press(Qt::Key_G);
        if (window->property("done").toInt() != 1) qFatal("Custom rating failed");
        press(Qt::Key_Z, Qt::ControlModifier);
        if (window->property("done").toInt() != 0) qFatal("Undo failed");
        press(Qt::Key_Escape);
        if (window->property("page").toInt() != 0) qFatal("Exit review failed");
        if (window->property("expanded").toBool()) qFatal("Sidebar should start collapsed");
        press(Qt::Key_B, Qt::ControlModifier);
        if (!window->property("expanded").toBool()) qFatal("Expand sidebar failed");
        press(Qt::Key_B, Qt::ControlModifier);
        if (window->property("expanded").toBool()) qFatal("Collapse sidebar failed");
        press(Qt::Key_F, Qt::ControlModifier);
        if (window->property("page").toInt() != 1) qFatal("Search failed");
        qInfo("MEGURI_KEYS_OK");
        QCoreApplication::quit();
    });
    timer->start(40);
}

#include <QQuickItem>
#include <QMouseEvent>

// Exercise real Qt events with the isolated dictionary fixture.
static void testDictionary(QQuickWindow *window) {
    auto timer = new QTimer(window);
    QObject::connect(timer, &QTimer::timeout, window, [window, timer] {
        auto prompt = window->activeFocusItem();
        if (!prompt || prompt->objectName() != "dictionaryPrompt") return;
        timer->stop();
        auto press = [window](int key, QString text = {}, Qt::KeyboardModifiers mods = {}) {
            for (auto type : {QEvent::KeyPress, QEvent::KeyRelease}) {
                QKeyEvent event(type, key, mods, text);
                QCoreApplication::sendEvent(window, &event);
            }
        };
        auto type = [&](QString text) {
            press(Qt::Key_A, {}, Qt::ControlModifier);
            for (auto ch : text) press(ch.toUpper().unicode(), QString(ch));
        };
        // Emulate IME composition without changing the desktop input method.
        press(Qt::Key_A, {}, Qt::ControlModifier);
        QInputMethodEvent preedit(QStringLiteral("きょうのてんき"), {});
        QCoreApplication::sendEvent(prompt, &preedit);
        QInputMethodEvent commit;
        commit.setCommitString(QStringLiteral("今日の天気"));
        QCoreApplication::sendEvent(prompt, &commit);
        if (!prompt->hasActiveFocus() || prompt->property("text").toString() != "今日の天気")
            qFatal("Japanese input method commit failed");
        type("hashi");
        press(Qt::Key_Escape);
        if (!prompt->hasActiveFocus()) qFatal("Esc closed the editor");
        press(Qt::Key_Down);
        press(Qt::Key_Down);
        press(Qt::Key_Return);
        if (prompt->property("text").toString() != "箸") qFatal("Dictionary keyboard choice failed");
        type("nihon");
        QTimer::singleShot(350, window, [window, prompt, press] {
            auto pos = prompt->mapToScene(QPointF(90, prompt->height() + 35));
            for (auto type : {QEvent::MouseButtonPress, QEvent::MouseButtonRelease}) {
                QMouseEvent event(type, pos, window->mapToGlobal(pos.toPoint()), Qt::LeftButton,
                    type == QEvent::MouseButtonPress ? Qt::LeftButton : Qt::NoButton, {});
                QCoreApplication::sendEvent(window, &event);
            }
            if (prompt->property("text").toString() != "日本") qFatal("Dictionary mouse choice failed");
            if (!window->property("dictionaryTestPassed").toBool()) qFatal("Dictionary field ownership failed");
            auto pair = [window] { return window->property("exampleTestPair").toString(); };
            if (pair() != "日本へようこそ。|Welcome to Japan.") qFatal("Auto example failed");
            press(Qt::Key_Right, {}, Qt::AltModifier);
            if (pair() != "日本に住んでいます。|I live in Japan.") qFatal("Next example failed");
            press(Qt::Key_Right, {}, Qt::AltModifier);
            if (pair() != "日本へようこそ。|Welcome to Japan.") qFatal("Example wrap failed");
            press(Qt::Key_Left, {}, Qt::AltModifier);
            if (pair() != "日本に住んでいます。|I live in Japan.") qFatal("Previous example failed");
            qInfo("MEGURI_DICTIONARY_OK");
            QCoreApplication::quit();
        });
    });
    timer->start(60);
}

// Move a real delegate using the handle, then move it back with the shortcut.
static QQuickItem *firstLayoutHandle(QQuickItem *item) {
    if (item->objectName() == "layoutHandle" && item->isVisible()) return item;
    for (auto child : item->childItems())
        if (auto match = firstLayoutHandle(child)) return match;
    return nullptr;
}

static void testLayoutDrag(QQuickWindow *window) {
    auto timer = new QTimer(window);
    QObject::connect(timer, &QTimer::timeout, window, [window, timer] {
        auto handle = firstLayoutHandle(window->contentItem());
        if (!handle || !window->property("layoutOrder").toString().startsWith("front,divider,meaning")) return;
        timer->stop();
        auto origin = handle->mapToScene(QPointF(15, 20));
        auto mouse = [window, origin](QEvent::Type type, int dy) {
            QPointF pos = origin + QPointF(0, dy);
            QMouseEvent event(type,pos,window->mapToGlobal(pos.toPoint()),
                type == QEvent::MouseMove ? Qt::NoButton : Qt::LeftButton,
                type == QEvent::MouseButtonRelease ? Qt::NoButton : Qt::LeftButton,{});
            QCoreApplication::sendEvent(window, &event);
        };
        mouse(QEvent::MouseButtonPress,0);
        mouse(QEvent::MouseMove,40);
        mouse(QEvent::MouseMove,100);
        mouse(QEvent::MouseButtonRelease,100);
        if (!window->property("layoutOrder").toString().startsWith("divider,meaning,front"))
            qFatal("Layout drag failed");
        for (auto type : {QEvent::KeyPress, QEvent::KeyRelease}) {
            QKeyEvent event(type,Qt::Key_Up,Qt::ControlModifier);
            QCoreApplication::sendEvent(window, &event);
        }
        if (!window->property("layoutOrder").toString().startsWith("divider,front,meaning"))
            qFatal("Layout shortcut failed");
        qInfo("MEGURI_DRAG_OK");
        QCoreApplication::quit();
    });
    timer->start(100);
}

// Digits and spaces must reach the answer field before the review shortcuts.
static void testTypedReview(QQuickWindow *window) {
    auto timer = new QTimer(window);
    QObject::connect(timer, &QTimer::timeout, window, [window, timer] {
        auto field = window->activeFocusItem();
        if (!field || field->objectName() != "typedResponse") return;
        timer->stop();
        auto press = [window](int key, const QString &text) {
            for (auto type : {QEvent::KeyPress, QEvent::KeyRelease}) {
                QKeyEvent event(type, key, Qt::NoModifier, text);
                QCoreApplication::sendEvent(window, &event);
            }
        };
        press(Qt::Key_4, "4");
        press(Qt::Key_Space, " ");
        if (field->property("text").toString() != "4 " || window->property("revealed").toBool())
            qFatal("Answer intercepted by review shortcut");
        press(Qt::Key_Return, "\r");
        if (!window->property("revealed").toBool() || window->property("done").toInt() != 0)
            qFatal("Typed answer must reveal without rating");
        press(Qt::Key_3, "3");
        if (window->property("done").toInt() != 1) qFatal("Rating shortcut not restored");
        qInfo("MEGURI_TYPED_OK");
        QCoreApplication::quit();
    });
    timer->start(60);
}
