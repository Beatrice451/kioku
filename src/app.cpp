#include "meguri-srs/src/bridge.cxxqt.h"
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include "../tests/keyboard.h"

#include <QClipboard>
#include <QImageReader>
#include <QTemporaryDir>
#include <QUuid>
#include <QUrl>
#include <QDir>
#include <memory>
#include <QStyleHints>
#include <QPalette>

QString local_url(const QString &path) {
    return QUrl::fromLocalFile(QDir::fromNativeSeparators(path)).toString(QUrl::FullyEncoded);
}

QString local_path(const QString &url) {
    const auto file = QUrl::fromEncoded(url.toUtf8());
    return file.isLocalFile() ? QDir::fromNativeSeparators(file.toLocalFile()) : QString{};
}

class SystemTheme : public QObject {
    Backend &backend;
public:
    explicit SystemTheme(Backend &b) : backend(b) {
        qApp->installEventFilter(this);
        connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged,
                this, &SystemTheme::refresh, Qt::QueuedConnection);
        refresh();
    }
    void refresh() {
        backend.systemPalette(QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Light,
                              QGuiApplication::palette().accent().color().name());
    }
    bool eventFilter(QObject *, QEvent *event) override {
        if (event->type() == QEvent::ApplicationPaletteChange) refresh();
        return false;
    }
};

QString stage_image(const QString &source, const QString &crop) {
    static QTemporaryDir staging;
    if (!staging.isValid()) return {};
    QImage image;
    if (source.isEmpty()) {
        image = QGuiApplication::clipboard()->image();
    } else {
        const QUrl url(source);
        if (!url.isLocalFile()) return {};
        QImageReader reader(url.toLocalFile());
        const auto fmt = reader.format().toLower();
        if (fmt != "png" && fmt != "jpeg" && fmt != "webp" && fmt != "bmp") return {};
        const auto size = reader.size();
        if (!size.isValid() || qint64(size.width()) * size.height() > 32000000) return {};
        reader.setAutoTransform(true);
        image = reader.read();
    }
    if (image.isNull() || qint64(image.width()) * image.height() > 32000000) return {};
    if (!crop.isEmpty()) {
        const auto p = crop.split(',');
        if (p.size()!=4) return {};
        const QRectF box(p[0].toDouble(), p[1].toDouble(), p[2].toDouble(), p[3].toDouble());
        if (!box.isValid() || !QRectF(0,0,1.001,1.001).contains(box)) return {};
        image = image.copy(QRectF(box.x()*image.width(),box.y()*image.height(),
                                 box.width()*image.width(),box.height()*image.height()).toAlignedRect());
    }
    const auto path = staging.filePath(QUuid::createUuid().toString()+".png");
    return image.save(path,"PNG") ? path : QString();
}

int launch(const QString &scheme) {
    int argc = 1;
    char name[] = "meguri-srs";
    char *argv[] = {name, nullptr};
#ifdef Q_OS_WIN
    if (!qEnvironmentVariableIsSet("QT_QUICK_CONTROLS_STYLE"))
        qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
#endif
    QGuiApplication app(argc, argv);
    QGuiApplication::setApplicationDisplayName(QStringLiteral("Meguri"));
    QGuiApplication::setDesktopFileName(QStringLiteral("meguri-srs"));
    QGuiApplication::setWindowIcon(QIcon(QStringLiteral(":/packaging/meguri-srs.png")));
    Backend backend;
#ifdef Q_OS_WIN
    std::unique_ptr<SystemTheme> systemTheme;
    if (scheme.isEmpty()) systemTheme = std::make_unique<SystemTheme>(backend);
#endif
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
    engine.rootContext()->setContextProperty("initialPage",qEnvironmentVariable("MEGURI_PAGE"));
    engine.rootContext()->setContextProperty("testImage",qEnvironmentVariable("MEGURI_TEST_IMAGE"));
    engine.load(QUrl("qrc:/qml/Main.qml"));
    if(engine.rootObjects().isEmpty()) return 1;
    auto window = qobject_cast<QQuickWindow*>(engine.rootObjects().first());
    if (qEnvironmentVariable("MEGURI_PAGE") == "study-keys") testTypedReview(window);
    if (qEnvironmentVariable("MEGURI_PAGE") == "keyboard") testKeyboard(window);
    if (qEnvironmentVariable("MEGURI_PAGE") == "dictionary-test") testDictionary(window);
    if (qEnvironmentVariable("MEGURI_PAGE") == "layout-drag") testLayoutDrag(window);
    const auto path = qEnvironmentVariable("MEGURI_SCREENSHOT");
    if (!path.isEmpty() && qGuiApp->platformName() == "offscreen") {
        const auto size = qEnvironmentVariable("MEGURI_SIZE").split('x');
        if (size.size() == 2 && size[0].toInt() >= window->minimumWidth()
            && size[1].toInt() >= window->minimumHeight()) {
            const QSize viewport(size[0].toInt(), size[1].toInt());
            QTimer::singleShot(240, window, [window, viewport] { window->resize(viewport); });
        }
    }
    if(!path.isEmpty()) QTimer::singleShot(850,window,[=]{
        QCoreApplication::exit(window->grabWindow().save(path) ? 0 : 2);
    });
    return app.exec();
}
