// Invoked only by the isolated demo's keyboard scenario.
#include <QKeyEvent>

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
        qInfo("KIOKU_KEYS_OK");
        QCoreApplication::quit();
    });
    timer->start(40);
}
