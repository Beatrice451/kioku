#include "kioku/src/bridge.cxxqt.h"
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include "../tests/keyboard.h"

int launch(const QString &scheme) {
    int argc = 1;
    char name[] = "kioku";
    char *argv[] = {name, nullptr};
    QGuiApplication app(argc, argv);
    Backend backend;
    // Writers may replace scheme.json by rename, invalidating the file watch.
    QFileSystemWatcher watcher;
    QTimer settle;
    if (!scheme.isEmpty()) {
        const auto file = QFileInfo(scheme).absoluteFilePath();
        const auto dir = QFileInfo(file).absolutePath();
        watcher.addPath(dir);
        if (QFileInfo::exists(file)) watcher.addPath(file);
        settle.setSingleShot(true);
        settle.setInterval(45);
        QObject::connect(&watcher, &QFileSystemWatcher::fileChanged, &settle,
                         [&settle] { settle.start(); });
        QObject::connect(&watcher, &QFileSystemWatcher::directoryChanged, &settle,
                         [&watcher, &settle, file] {
            if (!watcher.files().contains(file)) settle.start();
        });
        QObject::connect(&settle, &QTimer::timeout, &backend, [&, file] {
            if (!watcher.files().contains(file) && QFileInfo::exists(file))
                watcher.addPath(file);
            backend.reloadPalette();
        });
        backend.reloadPalette();
    }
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
