#include "kioku/src/bridge.cxxqt.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include "../tests/keyboard.h"

int launch() {
    int argc = 1;
    char name[] = "kioku";
    char *argv[] = {name, nullptr};
    QGuiApplication app(argc, argv);
    Backend backend;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("initialPage",qEnvironmentVariable("KIOKU_PAGE"));
    engine.load(QUrl("qrc:/qml/Main.qml"));
    if(engine.rootObjects().isEmpty()) return 1;
    auto window = qobject_cast<QQuickWindow*>(engine.rootObjects().first());
    if (qEnvironmentVariable("KIOKU_PAGE") == "keyboard") testKeyboard(window);
    const auto path = qEnvironmentVariable("KIOKU_SCREENSHOT");
    if(!path.isEmpty()) QTimer::singleShot(850,window,[=]{
        QCoreApplication::exit(window->grabWindow().save(path) ? 0 : 2);
    });
    return app.exec();
}
