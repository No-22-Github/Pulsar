#include "DisplayBackend.h"

#include "SystemHelpers.h"

#include <QByteArray>
#include <QCoreApplication>
#include <QDir>
#include <QDebug>
#include <QEvent>
#include <QKeyEvent>
#include <QGuiApplication>
#include <QSettings>
#include <QSocketNotifier>
#include <QTimer>
#include <QWindow>

#include <fcntl.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <cstring>
#include <utility>

namespace {

constexpr auto kDefaultPowerKeyPath = "/dev/input/event0";
constexpr auto kDefaultTouchInhibitPath =
    "/sys/devices/platform/soc@0/ac0000.geniqup/a90000.i2c/i2c-12/12-0020/rmi4-00/input/input5/inhibited";

constexpr auto kScreenOffMethodKey = "display/screenOffMethod";
constexpr auto kScreenOffTimeoutKey = "display/screenOffTimeoutSec";
constexpr int kDefaultScreenOffTimeoutSec = 0;
constexpr int kMaxScreenOffTimeoutSec = 1800;
constexpr auto kScreenOffMethodDpms = "dpms";
constexpr auto kScreenOffMethodBacklight = "backlight";

QSettings orbitalSettings()
{
    return QSettings(QSettings::IniFormat, QSettings::UserScope, "Pulsar", "Display");
}

QString environmentOrFallback(const char *name, const QString &fallback)
{
    const QByteArray value = qgetenv(name).trimmed();
    if (value.isEmpty()) {
        return fallback;
    }

    return QString::fromLocal8Bit(value);
}

QStringList parsePathList(const QString &combined)
{
    QStringList paths;
    for (const QString &p : combined.split(QLatin1Char(','), Qt::SkipEmptyParts)) {
        const QString trimmed = p.trimmed();
        if (!trimmed.isEmpty() && !paths.contains(trimmed)) {
            paths.append(trimmed);
        }
    }
    return paths;
}

QString volumeKeyName(unsigned short keyCode)
{
    switch (keyCode) {
    case KEY_VOLUMEUP:
        return QStringLiteral("up");
    case KEY_VOLUMEDOWN:
        return QStringLiteral("down");
    default:
        return QStringLiteral("unknown");
    }
}

} // namespace

DisplayBackend::DisplayBackend(QObject *parent)
    : QObject(parent)
{
    m_touchInhibitPath = environmentOrFallback("ORBITAL_TOUCH_INHIBIT_PATH",
                                               QString::fromLatin1(kDefaultTouchInhibitPath));
    const QString rawPower = environmentOrFallback("ORBITAL_POWER_KEY_PATH",
                                                   QString::fromLatin1(kDefaultPowerKeyPath));
    m_powerKeyPaths = parsePathList(rawPower);

    const QString rawVolume = environmentOrFallback("ORBITAL_VOLUME_KEY_PATH", rawPower);
    m_volumeKeyPaths = parsePathList(rawVolume);

    QSettings settings = orbitalSettings();
    // Only opt into DRM power management on devices that support it.
    const bool allowDpms = qEnvironmentVariableIntValue("PULSAR_ALLOW_DPMS") == 1;
    m_screenOffMethod = allowDpms && settings.value(QLatin1String(kScreenOffMethodKey)).toString() == QLatin1String(kScreenOffMethodDpms)
        ? QLatin1String(kScreenOffMethodDpms) : QLatin1String(kScreenOffMethodBacklight);
    const bool standalone = QCoreApplication::instance()->property("standalone").toBool();

    bool timeoutOk = false;
    const int storedTimeout = settings.value(QLatin1String(kScreenOffTimeoutKey),
                                             kDefaultScreenOffTimeoutSec).toInt(&timeoutOk);
    if (timeoutOk && storedTimeout >= 0 && storedTimeout <= kMaxScreenOffTimeoutSec) {
        m_screenOffTimeoutSec = storedTimeout;
    } else {
        m_screenOffTimeoutSec = kDefaultScreenOffTimeoutSec;
    }

    m_idleTimer = new QTimer(this);
    m_idleTimer->setSingleShot(true);
    connect(m_idleTimer, &QTimer::timeout, this, &DisplayBackend::onIdleTimeout);

    findBacklightPath();
    if (!standalone) {
        m_screenOffTimeoutSec = 0;
        return;
    }
    if (allowDpms)
        initDrmPanel();
    initPowerKeyMonitor();
    initVolumeKeyMonitor();

    if (QCoreApplication::instance()) {
        QCoreApplication::instance()->installEventFilter(this);
    }
    scheduleIdleTimer();
}

DisplayBackend::~DisplayBackend()
{
    disarmTouchWake();
    for (int fd : m_powerInputFds) {
        if (fd >= 0) {
            close(fd);
        }
    }

    for (int fd : m_volumeInputFds) {
        if (fd >= 0) {
            close(fd);
        }
    }

    if (m_drmFd >= 0) {
        close(m_drmFd);
    }

    if (m_drmMasterFd >= 0) {
        close(m_drmMasterFd);
    }
}

int DisplayBackend::brightness() const
{
    return m_brightnessPercent;
}

bool DisplayBackend::isScreenOn() const
{
    return m_isScreenOn;
}

QString DisplayBackend::screenOffMethod() const
{
    return m_screenOffMethod;
}

void DisplayBackend::setScreenOffMethod(const QString &method)
{
    const QString normalized = (method == QLatin1String(kScreenOffMethodBacklight))
        ? QLatin1String(kScreenOffMethodBacklight)
        : QLatin1String(kScreenOffMethodDpms);

    if (normalized == m_screenOffMethod) {
        return;
    }

    m_screenOffMethod = normalized;

    QSettings settings = orbitalSettings();
    settings.setValue(QLatin1String(kScreenOffMethodKey), m_screenOffMethod);

    emit screenOffMethodChanged();
}

int DisplayBackend::screenOffTimeoutSec() const
{
    return m_screenOffTimeoutSec;
}

void DisplayBackend::setScreenOffTimeoutSec(int seconds)
{
    int normalized = seconds;
    if (normalized < 0) {
        normalized = 0;
    }
    if (normalized > kMaxScreenOffTimeoutSec) {
        normalized = kMaxScreenOffTimeoutSec;
    }

    if (normalized == m_screenOffTimeoutSec) {
        return;
    }

    m_screenOffTimeoutSec = normalized;

    QSettings settings = orbitalSettings();
    settings.setValue(QLatin1String(kScreenOffTimeoutKey), m_screenOffTimeoutSec);

    scheduleIdleTimer();
    emit screenOffTimeoutChanged();
}

void DisplayBackend::poke()
{
    if (m_screenOffTimeoutSec <= 0 || !m_isScreenOn) {
        return;
    }
    scheduleIdleTimer();
}

void DisplayBackend::onIdleTimeout()
{
    if (m_screenOffTimeoutSec <= 0 || !m_isScreenOn) {
        return;
    }
    qDebug() << "Idle timeout (" << m_screenOffTimeoutSec << "s): turning screen off.";
    toggleScreen();
}

void DisplayBackend::wakeScreen()
{
    if (!m_isScreenOn) {
        toggleScreen();
    } else {
        scheduleIdleTimer();
    }
}

void DisplayBackend::scheduleIdleTimer()
{
    if (!m_idleTimer) {
        return;
    }
    if (m_screenOffTimeoutSec <= 0 || !m_isScreenOn) {
        m_idleTimer->stop();
        return;
    }
    m_idleTimer->start(m_screenOffTimeoutSec * 1000);
}

bool DisplayBackend::eventFilter(QObject *watched, QEvent *event)
{
    // EGLFS also reports POWER through Qt. The evdev monitor already
    // handles short presses on release, so never wake on the matching down.
    if (event && !m_powerInputFds.isEmpty() &&
        (event->type() == QEvent::KeyPress || event->type() == QEvent::KeyRelease)) {
        const auto *key = static_cast<QKeyEvent *>(event);
        const auto scan = key->nativeScanCode();
        if (key->key() == Qt::Key_PowerOff || key->key() == Qt::Key_PowerDown ||
            ((key->key() == Qt::Key_unknown || key->key() == 0) && (scan == KEY_POWER || scan == KEY_POWER + 8))) {
            event->accept();
            return true;
        }
    }
    if (!m_isScreenOn && event && (event->type() == QEvent::TouchBegin ||
        event->type() == QEvent::MouseButtonPress || event->type() == QEvent::KeyPress)) {
        wakeScreen();
        return true;
    }
    // Any real user input seen by Qt restarts the idle countdown.
    // Passive: never consumes events.
    if (m_isScreenOn && m_screenOffTimeoutSec > 0 && event) {
        switch (event->type()) {
        case QEvent::TouchBegin:
        case QEvent::MouseButtonPress:
        case QEvent::Wheel:
        case QEvent::KeyPress:
            scheduleIdleTimer();
            break;
        default:
            break;
        }
    }
    return QObject::eventFilter(watched, event);
}

void DisplayBackend::configureDisplay(const QVariantMap &cfg)
{
    const bool enable = cfg.value("auto_brightness").toBool()
        && QCoreApplication::instance()->property("standalone").toBool();
    const int low = cfg.value("brightness_min", 8).toInt();
    const int high = cfg.value("brightness_max", 75).toInt();
    if (enable == m_autoBrightness && low == m_brightnessMin && high == m_brightnessMax)
        return;
    m_autoBrightness = enable;
    m_brightnessMin = low;
    m_brightnessMax = high;
    m_curve = {};
    m_manual.invalidate();
    m_lastAmbient.invalidate();
}

void DisplayBackend::updateAmbientLight(double lux)
{
    if (!m_autoBrightness || !m_isScreenOn || m_backlightPath.isEmpty() || m_maxBrightness <= 0 ||
        (m_manual.isValid() && m_manual.elapsed() < 30000) ||
        (m_lastAmbient.isValid() && m_lastAmbient.elapsed() < 1900))
        return;
    m_lastAmbient.start();
    const int next = m_curve.target(lux, m_brightnessPercent, m_brightnessMin, m_brightnessMax);
    if (next != m_brightnessPercent)
        applyBrightness(next);
}

void DisplayBackend::setBrightness(int percent)
{
    // A manual adjustment temporarily takes precedence over the light sensor.
    m_manual.start();
    applyBrightness(percent);
}

void DisplayBackend::applyBrightness(int percent)
{
    if (percent < 0) {
        percent = 0;
    }

    if (percent > 100) {
        percent = 100;
    }

    const bool needWrite = (m_brightnessPercent != percent);
    if (!m_backlightPath.isEmpty() && m_maxBrightness > 0) {
        if (!m_isScreenOn) {
            m_brightnessPercent = percent;
            emit brightnessChanged();
            return;
        }

        int actualVal = static_cast<int>(static_cast<double>(percent) / 100.0 * m_maxBrightness);
        if (actualVal == 0 && percent > 0) {
            actualVal = 1;
        }

        if (!Backend::writeTextFile(m_backlightPath + "/brightness", QString::number(actualVal))) {
            qDebug() << "Failed to write to" << m_backlightPath + "/brightness";
            return;
        }
    }

    m_brightnessPercent = percent;
    if (needWrite) {
        emit brightnessChanged();
    }
}

void DisplayBackend::onPowerInputEvent(int fd)
{
    struct input_event ev;
    while (read(fd, &ev, sizeof(ev)) > 0) {
        if (ev.type != EV_KEY || ev.code != KEY_POWER) {
            continue;
        }

        if (ev.value == 1) {
            qDebug() << "Key Down: Timer Started";
            poke();
            m_longPressTimer->start();
        } else if (ev.value == 0) {
            if (m_longPressTimer->isActive()) {
                m_longPressTimer->stop();
                qDebug() << "Short Press Detected. Toggling Screen...";
                toggleScreen();
            } else {
                qDebug() << "Release ignored (Long press already handled).";
            }
        }
    }
}

void DisplayBackend::initPowerKeyMonitor()
{
    m_longPressTimer = new QTimer(this);
    m_longPressTimer->setSingleShot(true);
    m_longPressTimer->setInterval(1500);

    connect(m_longPressTimer, &QTimer::timeout, this, []() {
        qDebug() << "Manual Long Press Detected (1.5s)! Exiting...";
        QCoreApplication::exit(42);
    });

    for (const QString &path : m_powerKeyPaths) {
        const int fd = open(path.toStdString().c_str(), O_RDONLY | O_NONBLOCK);
        if (fd < 0) {
            qWarning() << "Failed to open power key input device:" << path
                       << "Check permissions (sudo or udev)!";
            continue;
        }

        auto *notifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(notifier, &QSocketNotifier::activated, this, [this, fd]() {
            onPowerInputEvent(fd);
        });

        m_powerInputFds.append(fd);
        m_powerNotifiers.append(notifier);

        qDebug() << "Listening for Power Key on" << path;
    }
}

void DisplayBackend::onVolumeInputEvent(int fd)
{
    struct input_event ev;
    while (read(fd, &ev, sizeof(ev)) > 0) {
        if (ev.type != EV_KEY) {
            continue;
        }

        if (ev.code != KEY_VOLUMEUP && ev.code != KEY_VOLUMEDOWN) {
            continue;
        }

        // Screen off: volume keys only wake the screen (no volume change,
        // no screenshot combo) - same division as the old idle-watch stack.
        if (!m_isScreenOn) {
            if (ev.value == 1) {
                qDebug() << "Volume key press while screen off: waking.";
                wakeScreen();
            }
            continue;
        }

        poke();

        const QString key = volumeKeyName(ev.code);
        qDebug() << "Volume key event:" << key << "value:" << ev.value;
        emit volumeKeyEvent(key, ev.value);

        if (ev.value == 2) {
            continue;
        }

        if (ev.code == KEY_VOLUMEUP) {
            m_volumeUpPressed = (ev.value == 1);
        } else if (ev.code == KEY_VOLUMEDOWN) {
            m_volumeDownPressed = (ev.value == 1);
        }

        if (ev.value == 1 && m_volumeUpPressed && m_volumeDownPressed
            && !m_screenshotComboTriggered && m_isScreenOn) {
            m_screenshotComboTriggered = true;
            qDebug() << "Volume combo detected. Requesting screenshot.";
            emit screenshotRequested();
        }

        if (!m_volumeUpPressed && !m_volumeDownPressed) {
            m_screenshotComboTriggered = false;
        }
    }
}

void DisplayBackend::initVolumeKeyMonitor()
{
    for (const QString &path : m_volumeKeyPaths) {
        const int fd = open(path.toStdString().c_str(), O_RDONLY | O_NONBLOCK);
        if (fd < 0) {
            qWarning() << "Failed to open volume key input device:" << path
                       << "Check permissions (sudo or udev)!";
            continue;
        }

        auto *notifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(notifier, &QSocketNotifier::activated, this, [this, fd]() {
            onVolumeInputEvent(fd);
        });

        m_volumeInputFds.append(fd);
        m_volumeNotifiers.append(notifier);

        qDebug() << "Listening for Volume Keys on" << path;
    }
}

// Query all type-B slots, including contacts already down when we opened
// evdev and contacts whose events were dropped during a slow modeset.
static bool fingersDown(int fd)
{
    int ids[33];
    std::fill_n(ids, 33, -1);
    ids[0] = ABS_MT_TRACKING_ID;
    if (ioctl(fd, EVIOCGMTSLOTS(sizeof(ids)), ids) < 0)
        return false;
    for (int i = 1; i < 33; ++i) {
        if (ids[i] >= 0)
            return true;
    }
    return false;
}

// EGLFS can queue input for a hidden window and deliver it once visible.
// Take the touchscreen exclusively until the whole wake gesture is over.
void DisplayBackend::armTouchWake()
{
    const auto path = qgetenv("PULSAR_DPMS_TOUCH_PATH");
    if (path.isEmpty() || m_touchWake)
        return;

    const int fd = open(path.constData(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
        qWarning() << "Cannot arm touch wake on" << path << strerror(errno);
        return;
    }
    if (fingersDown(fd)) {
        // Let Qt see the release of a gesture that began before blanking.
        close(fd);
        QTimer::singleShot(80, this, [this] {
            if (m_dpmsOff)
                armTouchWake();
        });
        return;
    }
    if (ioctl(fd, EVIOCGRAB, 1) < 0) {
        qWarning() << "Cannot grab wake touchscreen" << path << strerror(errno);
        close(fd);
        return;
    }
    m_touchWake = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    connect(m_touchWake, &QSocketNotifier::activated, this, [this, fd]() {
        input_event ev;
        ssize_t n;
        bool contact = false;
        while ((n = read(fd, &ev, sizeof(ev))) == sizeof(ev)) {
            if (ev.type == EV_ABS && ev.code == ABS_MT_TRACKING_ID && ev.value >= 0)
                contact = true;
        }
        if (n == 0 || (n < 0 && errno != EAGAIN && errno != EINTR)) {
            disarmTouchWake();
            return;
        }
        if (!m_isScreenOn && contact)
            wakeScreen();
        else if (m_isScreenOn && !fingersDown(fd))
            disarmTouchWake();
    });
}

void DisplayBackend::disarmTouchWake()
{
    if (!m_touchWake)
        return;
    m_touchWake->setEnabled(false);
    close(m_touchWake->socket());
    m_touchWake->deleteLater();
    m_touchWake = nullptr;
}

void DisplayBackend::setWindowsVisible(bool visible)
{
    if (visible) {
        for (const auto &win : std::exchange(m_hiddenWindows, {})) {
            if (win)
                win->setVisible(true);
        }
        return;
    }
    for (auto *win : QGuiApplication::topLevelWindows()) {
        if (win->isVisible()) {
            m_hiddenWindows.append(win);
            win->setVisible(false);
        }
    }
}

void DisplayBackend::toggleScreen()
{
    m_isScreenOn = !m_isScreenOn;

    // Keep the DDIC and scanout awake. Main.qml blanks every overlay on OLED.
    if (qEnvironmentVariableIntValue("PULSAR_OLED_BLACKOUT") == 1) {
        qInfo() << (m_isScreenOn ? "Screen ON" : "Screen OFF") << "(OLED black frame)";
        scheduleIdleTimer();
        emit screenStateChanged();
        return;
    }

    const bool inhibit = !qEnvironmentVariableIsEmpty("ORBITAL_TOUCH_INHIBIT_PATH");
    const QString blPowerPath = m_backlightPath.isEmpty()
        ? QString()
        : m_backlightPath + "/bl_power";
    const bool useDpms = (m_screenOffMethod == QLatin1String(kScreenOffMethodDpms));
    const bool haveBacklight = !m_backlightPath.isEmpty();

    if (m_isScreenOn) {
        qDebug() << "Screen ON (method:" << m_screenOffMethod << ")";
        // Restore the CRTC before EGLFS can queue another page flip.
        if (m_dpmsOff && !setDpms(DRM_MODE_DPMS_ON)) {
            m_isScreenOn = false;
            return;
        }
        m_dpmsOff = false;
        if (m_touchWake && !fingersDown(m_touchWake->socket()))
            disarmTouchWake();
        if (inhibit)
            Backend::writeTextFile(m_touchInhibitPath, "0");

        if (haveBacklight && !Backend::writeTextFile(blPowerPath, "0")) {
            qDebug() << "Failed to write to" << blPowerPath;
        }

        int actualVal = static_cast<int>(static_cast<double>(m_brightnessPercent) / 100.0 * m_maxBrightness);
        if (actualVal == 0) {
            actualVal = 1;
        }

        if (haveBacklight && !Backend::writeTextFile(m_backlightPath + "/brightness", QString::number(actualVal))) {
            qDebug() << "Failed to write to" << m_backlightPath + "/brightness";
        }

        setWindowsVisible(true);
        QTimer::singleShot(50, this, []() {
            const auto windows = QGuiApplication::allWindows();
            for (QWindow *win : windows) {
                win->requestUpdate();
            }
        });
    } else {
        qDebug() << "Screen OFF (method:" << m_screenOffMethod << ")";
        if (inhibit)
            Backend::writeTextFile(m_touchInhibitPath, "1");
        if (useDpms && !inhibit)
            armTouchWake();
        if (inhibit || useDpms)
            setWindowsVisible(false);

        // A successful DRM disable already blanks the backlight.
        m_dpmsOff = useDpms && setDpms(DRM_MODE_DPMS_OFF);
        if (!m_dpmsOff) {
            disarmTouchWake();
            if (!inhibit)
                setWindowsVisible(true);
            if (haveBacklight && !Backend::writeTextFile(blPowerPath, "1"))
                qWarning() << "Failed to write to" << blPowerPath;
        }
    }

    if (m_isScreenOn) {
        scheduleIdleTimer();
    } else if (m_idleTimer) {
        m_idleTimer->stop();
    }

    emit screenStateChanged();
}

void DisplayBackend::findBacklightPath()
{
    QDir dir("/sys/class/backlight/");
    const QStringList entries = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    if (entries.isEmpty()) {
        return;
    }

    m_backlightPath = dir.filePath(entries.first());
    m_maxBrightness = Backend::readTextFile(m_backlightPath + "/max_brightness").toInt();
    readBrightness();
}

void DisplayBackend::readBrightness()
{
    if (m_backlightPath.isEmpty() || m_maxBrightness <= 0) {
        return;
    }

    const int currentVal = Backend::readTextFile(m_backlightPath + "/brightness").toInt();
    const int percent = qRound(100.0 * currentVal / m_maxBrightness);
    if (percent != m_brightnessPercent) {
        m_brightnessPercent = percent;
        emit brightnessChanged();
    }
}

void DisplayBackend::initDrmPanel()
{
    const QByteArray envDev = qgetenv("ORBITAL_DRM_DEVICE").trimmed();
    if (!envDev.isEmpty()) {
        tryOpenDrmDevice(QString::fromLocal8Bit(envDev));
        return;
    }

    QDir driDir("/dev/dri");
    const QStringList cards = driDir.entryList({"card*"}, QDir::System);
    for (const QString &name : cards) {
        tryOpenDrmDevice(driDir.filePath(name));
        if (m_drmConnectorId != 0) {
            return;
        }
    }

    qDebug() << "No DPMS-capable DRM connector found on any card";
}

void DisplayBackend::tryOpenDrmDevice(const QString &drmDev)
{
    m_drmFd = open(drmDev.toStdString().c_str(), O_RDWR | O_NONBLOCK);
    if (m_drmFd < 0) {
        qDebug() << "Cannot open DRM device:" << drmDev << "-" << strerror(errno);
        return;
    }

    drmModeRes *res = drmModeGetResources(m_drmFd);
    if (!res) {
        qDebug() << "Cannot get DRM resources from" << drmDev;
        close(m_drmFd);
        m_drmFd = -1;
        return;
    }

    for (int i = 0; i < res->count_connectors; i++) {
        drmModeConnector *conn = drmModeGetConnector(m_drmFd, res->connectors[i]);
        if (!conn) {
            continue;
        }

        if (conn->connection != DRM_MODE_CONNECTED) {
            drmModeFreeConnector(conn);
            continue;
        }

        for (int j = 0; j < conn->count_props; j++) {
            drmModePropertyRes *prop = drmModeGetProperty(m_drmFd, conn->props[j]);
            if (!prop) {
                continue;
            }

            if (std::strcmp(prop->name, "DPMS") == 0) {
                m_drmConnectorId = conn->connector_id;
                m_drmDpmsPropId = prop->prop_id;
                drmModeFreeProperty(prop);
                drmModeFreeConnector(conn);
                drmModeFreeResources(res);

                m_drmMasterFd = findDrmMasterFd(drmDev);
                if (m_drmMasterFd >= 0) {
                    qDebug() << "DRM panel DPMS control ready on" << drmDev
                             << "connector" << m_drmConnectorId;
                } else {
                    qDebug() << "DRM connector found on" << drmDev
                             << "but no master fd - DPMS will fail";
                }
                return;
            }

            drmModeFreeProperty(prop);
        }

        drmModeFreeConnector(conn);
    }

    drmModeFreeResources(res);
    close(m_drmFd);
    m_drmFd = -1;
    m_drmConnectorId = 0;
    m_drmDpmsPropId = 0;
}

int DisplayBackend::findDrmMasterFd(const QString &drmDevPath)
{
    QDir fdDir("/proc/self/fd");
    const QStringList entries = fdDir.entryList(QDir::Files | QDir::NoDotAndDotDot);

    for (const QString &entry : entries) {
        const QString linkPath = fdDir.filePath(entry);
        char buf[256];
        const ssize_t len = readlink(linkPath.toStdString().c_str(), buf, sizeof(buf) - 1);
        if (len < 0) {
            continue;
        }
        buf[len] = '\0';

        if (drmDevPath == QString::fromLocal8Bit(buf)) {
            bool ok = false;
            const int fd = entry.toInt(&ok);
            if (ok && fd != m_drmFd) {
                const int dupFd = dup(fd);
                if (dupFd >= 0) {
                    qDebug() << "Found DRM master fd:" << fd << "(dup:" << dupFd << ")";
                    return dupFd;
                }
            }
        }
    }

    return -1;
}

bool DisplayBackend::setDpms(int mode)
{
    const int fd = (m_drmMasterFd >= 0) ? m_drmMasterFd : m_drmFd;
    if (fd < 0 || m_drmConnectorId == 0 || m_drmDpmsPropId == 0) {
        return false;
    }

    const int ret = drmModeConnectorSetProperty(fd, m_drmConnectorId,
                                                 m_drmDpmsPropId, mode);
    if (ret < 0) {
        qDebug() << "Failed to set DPMS to" << mode << "errno:" << errno;
        return false;
    }
    return true;
}
