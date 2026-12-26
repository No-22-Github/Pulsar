#include "Backdrop.h"
#include "Board.h"
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QCommandLineParser>
#include <QImage>
#include <QPainter>
#include <unistd.h>

#ifdef PULSAR_TEST_UI
#include "../tests/Interaction.h"
#endif
int main(int argc, char **argv) {
    QCoreApplication::setApplicationName("Pulsar");
    QCoreApplication::setOrganizationName("Pulsar");
    QCoreApplication::setApplicationVersion("0.1.0");
    QStringList args;
    for (int i = 0; i < argc; i++)
        args << QString::fromLocal8Bit(argv[i]);
    QCommandLineParser cli;
    cli.addHelpOption();
    cli.addVersionOption();
    cli.addOption({"config", "Path to board.toml", "path"});
    cli.addOption({"check", "Validate TOML without opening a window", "path"});
    cli.addOption({"standalone", "Use the device profile and fullscreen"});
    cli.addOption({"fullscreen", "Start in fullscreen"});
    cli.addOption({"no-terminal", "Disable local PTY"});
    cli.addOption({"web", "Start loopback Studio on this port", "port"});
    cli.addOption({"capture", "Save a preview PNG and exit", "file"});
    if (!cli.parse(args)) {
        qCritical() << cli.errorText();
        return 2;
    }
    if (cli.isSet("check")) {
        QFile f(cli.value("check"));
        if (!f.open(QIODevice::ReadOnly))
            return 2;
        auto e = Config().parse(f.read(131073));
        if (!e.isEmpty())
            qCritical().noquote() << e;
        return e.isEmpty() ? 0 : 1;
    }
    auto path = cli.value("config");
#ifdef PULSAR_TEST_UI
    QTemporaryDir scratch;
    if (!scratch.isValid())
        return 2;
    path = scratch.filePath("board.toml");
#endif
    if (path.isEmpty())
        path = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation) + "/board.toml";
    QDir().mkpath(QFileInfo(path).absolutePath());
    bool first = !QFile::exists(path);
    QFile f(first ? ":/config/default.toml" : path);
    if (!f.open(QIODevice::ReadOnly)) {
        qCritical() << f.errorString();
        return 2;
    }
    auto raw = f.read(131073);
    f.close();
    Config c;
    auto error = c.parse(raw);
    if (!error.isEmpty()) {
        qCritical() << error;
        return 2;
    }
    bool standalone = cli.isSet("standalone");
#ifdef Q_OS_LINUX
    if (standalone) {
        auto backend = c.backend;
        if (backend == "auto" && !qEnvironmentVariableIsSet("WAYLAND_DISPLAY") &&
            !qEnvironmentVariableIsSet("DISPLAY") && !qEnvironmentVariableIsSet("QT_QPA_PLATFORM"))
            backend = "linuxfb";
        if (backend == "linuxfb") {
            qputenv("QT_QPA_PLATFORM", "linuxfb:fb=" + c.framebuffer.toUtf8());
            qputenv("QT_QUICK_BACKEND", "software");
            qputenv("QT_QPA_FB_HIDECURSOR", "1");
        } else if (backend != "auto")
            qputenv("QT_QPA_PLATFORM", backend.toUtf8());
        if (!c.touch.isEmpty() && (backend == "linuxfb" || backend == "eglfs")) {
            qputenv("QT_QPA_FB_DISABLE_INPUT", "1");
            qputenv("QT_QPA_GENERIC_PLUGINS", "evdevtouch:" + c.touch.toUtf8());
        }
    }
#endif
    QGuiApplication app(argc, argv);
    cli.process(args);
    QQuickStyle::setStyle("Basic");
    Board board(path);
    board.terminal = !cli.isSet("no-terminal") && geteuid() != 0;
    error = board.apply(raw, first);
    if (!error.isEmpty()) {
        qCritical() << error;
        return 2;
    }
    qInfo().noquote() << "Pulsar" << path << QGuiApplication::platformName();
    if (cli.isSet("web")) {
        auto port = cli.value("web").toUShort();
        if (!port)
            return 2;
        board.studio(port);
        if (board.web.isEmpty()) {
            qCritical() << board.message();
            return 2;
        }
    }
    QQmlApplicationEngine engine;
    engine.addImageProvider("surface", new Backdrop());
    engine.rootContext()->setContextProperty("board", &board);
    engine.rootContext()->setContextProperty("kiosk", standalone || cli.isSet("fullscreen"));
    engine.load(QUrl("qrc:/MyDesktop/Backend/qml/Panel.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    auto window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (cli.isSet("capture"))
        QTimer::singleShot(3900, window, [&] {
            auto im = window->grabWindow();
            app.exit(im.scaledToWidth(460, Qt::SmoothTransformation).save(cli.value("capture")) ? 0 : 1);
        });
#ifdef PULSAR_TEST_UI
    QTimer::singleShot(500, window, [&] { app.exit(interactions(window, board)); });
#endif
    return app.exec();
}
