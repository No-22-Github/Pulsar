#include "Backdrop.h"
#include "VideoPaper.h"
#include "GridDefaults.h"
#include <QScreen>
#include <QFont>
#include <QEvent>
#include <QTimer>
#include <QElapsedTimer>

#include "Board.h"
#include "Collector.h"
#include "FrameStats.h"
#ifdef Q_OS_LINUX
#include "SystemMonitor.h"
#endif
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
class Activity : public QObject {
  public:
    explicit Activity(QQuickWindow *window) : window(window) {
        for (auto timer : {&dim, &black}) {
            timer->setSingleShot(true);
            timer->setTimerType(Qt::PreciseTimer);
        }
        connect(&dim, &QTimer::timeout, this, [window] { window->setProperty("dimmed", true); });
        connect(&black, &QTimer::timeout, this, [window] { window->setProperty("blacked", true); });
    }
    void configure(const QVariantMap &cfg) {
        dim.stop();
        black.stop();
        dim.setInterval(cfg["idle_dim_seconds"].toInt() * 1000);
        black.setInterval(cfg["idle_black_seconds"].toInt() * 1000);
        wake();
    }
  private:
    QQuickWindow *window;
    QTimer dim, black;
    void wake() {
        if (window->property("blacked").toBool()) window->setProperty("blacked", false);
        if (window->property("dimmed").toBool()) window->setProperty("dimmed", false);
        if (dim.interval()) dim.start();
        if (black.interval()) black.start();
    }
    bool eventFilter(QObject *, QEvent *event) override {
        switch (event->type()) {
        case QEvent::TouchBegin:
        case QEvent::TouchUpdate:
        case QEvent::TouchEnd:
        case QEvent::MouseButtonPress:
        case QEvent::MouseMove:
        case QEvent::KeyPress:
        case QEvent::Wheel:
            if (dim.interval() || black.interval()) {
                // The first tap on a black screen only wakes it. Let the platform's
                // power handler wake a physically sleeping panel first.
                if (event->type() == QEvent::MouseMove && window->property("blacked").toBool())
                    return false;
                const bool consume = window->property("blacked").toBool() &&
                                     window->property("panelOn").toBool();
                wake();
                if (consume) {
                    event->accept();
                    return true;
                }
            }
            break;
        default:
            break;
        }
        return false;
    }
};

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
    cli.addOption({"collect", "Collect metrics without a display when the dashboard is closed"});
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
    if (cli.isSet("collect")) {
        if (first || cli.isSet("web") || cli.isSet("capture") || cli.isSet("standalone")) {
            qCritical() << "--collect requires an existing profile and no UI options";
            return 2;
        }
        return collect(argc, argv, path);
    }
    DisplayLease displayLease(path);
    if (!displayLease.claim())
        qWarning() << "Could not mark dashboard as active";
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
    if (qEnvironmentVariableIntValue("PULSAR_PVR") == 1)
        qunsetenv("LD_PRELOAD"); // Keep the display bridge out of PTY children.
    cli.process(args);
    QQuickStyle::setStyle("Basic");
    Board board(path);
    board.terminal = !cli.isSet("no-terminal") && geteuid() != 0;
    if (first && (standalone || cli.isSet("fullscreen")) && app.primaryScreen()) {
        auto screen = app.primaryScreen();
        raw = initialGrid(raw, screen->size(),
                          physicalPixels(screen->size(), screen->devicePixelRatio(), standalone));
    }
    const auto defaultFont = app.font();
    QObject::connect(&board, &Board::layoutChanged, &app, [&] {
        auto family = board.display()["font_family"].toString();
        auto font = defaultFont;
        if (!family.isEmpty())
            font.setFamily(family);
        if (app.font() != font)
            app.setFont(font);
    });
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
    qmlRegisterType<VideoPaper>("MyDesktop.Backend", 1, 0, "VideoPaper");
    qmlRegisterModule("MyDesktop.Backend", 1, 0);
#ifdef Q_OS_LINUX
    QCoreApplication::instance()->setProperty("standalone", standalone);
    SystemMonitor device;
    device.configureDisplay(board.display());
    QObject::connect(&board, &Board::layoutChanged, &device,
                     [&] { device.configureDisplay(board.display()); });
#endif
    QQmlApplicationEngine engine;
    auto context = engine.rootContext();
#ifdef Q_OS_LINUX
    context->setContextProperty("linuxMonitor", &device);
#else
    context->setContextProperty("linuxMonitor", QVariant::fromValue<QObject *>(nullptr));
#endif
    context->setContextProperty("cachePages", QGuiApplication::platformName() == "eglfs" &&
                                                  !qEnvironmentVariableIsSet("PULSAR_NO_PAGE_CACHE"));
    context->setContextProperty("appName", QCoreApplication::applicationName());
    context->setContextProperty("appBuildHash", QCoreApplication::applicationVersion());
    context->setContextProperty("standaloneDevice", standalone);
    context->setContextProperty("oledBlackout", qEnvironmentVariableIntValue("PULSAR_OLED_BLACKOUT") == 1);
    context->setContextProperty("allowDpms", qEnvironmentVariableIntValue("PULSAR_ALLOW_DPMS") == 1);
    engine.addImageProvider("surface", new Backdrop());
    engine.rootContext()->setContextProperty("board", &board);
    engine.rootContext()->setContextProperty("kiosk", standalone || cli.isSet("fullscreen"));
    engine.load(QUrl("qrc:/MyDesktop/Backend/qml/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    auto window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    QObject::connect(window, &QQuickWindow::frameSwapped, window,
                     [] { FrameStats::instance().swap(); }, Qt::DirectConnection);
    Activity activity(window);
    app.installEventFilter(&activity);
    auto refresh = [&] { activity.configure(board.display()); };
    QObject::connect(&board, &Board::layoutChanged, window, refresh);
    refresh();
    if (qEnvironmentVariableIsSet("PULSAR_FRAME_TRACE")) {
        QObject::connect(
            window, &QQuickWindow::frameSwapped, window,
            [] {
                static QElapsedTimer clock;
                if (clock.isValid())
                    qInfo() << "frame-us" << clock.nsecsElapsed() / 1000;
                clock.start();
            },
            Qt::DirectConnection);
    }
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
