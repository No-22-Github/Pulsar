#pragma once

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QMutex>
#include <QVariantMap>
#include <cmath>

// Read-only Linux power_supply, thermal and IIO snapshot shared by Studio,
// dashboard data sources and the native display controller.
namespace DeviceHealth {
inline QByteArray read(const QString &path) {
    QFile f(path);
    return f.open(QFile::ReadOnly) ? f.read(256).trimmed() : QByteArray{};
}

inline double number(const QString &path) {
    bool ok = false;
    const double n = read(path).toDouble(&ok);
    return ok && std::isfinite(n) ? n : NAN;
}

struct Sensors {
    QString battery;
    QString light;
    QString backlight;
    QStringList cpu;
    QStringList gpu;

    explicit Sensors(const QString &root = "/sys") {
        auto devices = [&](const QString &suffix) {
            QDir dir(root + suffix);
            QStringList paths;
            for (const auto &entry : dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot))
                paths << dir.filePath(entry);
            return paths;
        };
        for (const auto &path : devices("/class/power_supply")) {
            if (read(path + "/type") == "Battery" && read(path + "/scope") != "Device") {
                battery = path;
                break;
            }
        }
        for (const auto &path : devices("/bus/iio/devices")) {
            if (QFile::exists(path + "/in_illuminance_input") ||
                (QFile::exists(path + "/in_illuminance_raw") && QFile::exists(path + "/in_illuminance_scale"))) {
                light = path;
                break;
            }
        }
        backlight = devices("/class/backlight").value(0);
        for (const auto &path : devices("/class/thermal")) {
            if (!path.section('/', -1).startsWith("thermal_zone"))
                continue;
            auto type = read(path + "/type").toLower();
            if (type.startsWith("cpu") || type == "x86_pkg_temp")
                cpu << path + "/temp";
            else if (type.startsWith("gpu"))
                gpu << path + "/temp";
        }
    }

    QVariantMap snapshot() const {
        QVariantMap out;
        if (!light.isEmpty()) {
            double lux = number(light + "/in_illuminance_input");
            if (!std::isfinite(lux)) {
                const double scale = number(light + "/in_illuminance_scale");
                if (scale > 0)
                    lux = number(light + "/in_illuminance_raw") * scale;
            }
            if (std::isfinite(lux) && lux >= 0)
                out["ambientLux"] = lux;
        }
        if (!backlight.isEmpty()) {
            const double max = number(backlight + "/max_brightness");
            const double level = number(backlight + "/brightness");
            if (max > 0 && level >= 0 && level <= max)
                out["brightness"] = qRound(level * 100. / max);
        }
        auto hottest = [&](const QString &name, const QStringList &paths) {
            for (const auto &path : paths) {
                const double t = number(path) / 1000.;
                if (t >= -50 && t <= 200 && t > out.value(name, -51).toDouble())
                    out[name] = t;
            }
        };
        hottest("cpuTemp", cpu);
        hottest("gpuTemp", gpu);
        if (battery.isEmpty())
            return out;

        // The beryl driver reports ADC TEMPJC (IC junction), voltage-derived capacity
        // and a constant HEALTH_GOOD. None of these measure cell ageing.
        const bool estimated = QFileInfo(battery).canonicalFilePath().contains("/mt6375-battery/");
        out["batteryEstimated"] = estimated;
        auto add = [&](const QString &field, const QString &attr, double divisor) {
            const auto value = number(battery + "/" + attr);
            if (std::isfinite(value))
                out[field] = value / divisor;
        };
        const double capacity = number(battery + "/capacity");
        if (capacity >= 0 && capacity <= 100)
            out["battery"] = qRound(capacity);
        add("batteryVoltage", "voltage_now", 1e6);
        add("batteryCurrent", "current_now", 1e3);
        add(estimated ? "pmicTemp" : "batteryTemp", "temp", 10);
        add("batteryCycles", "cycle_count", 1);
        if (out.contains("batteryVoltage") && out.contains("batteryCurrent"))
            out["batteryPower"] = out["batteryVoltage"].toDouble() * out["batteryCurrent"].toDouble() / 1000.;
        const auto online = read(battery + "/online");
        if (online == "1" || online == "0")
            out["batteryOnline"] = online == "1";
        out["batteryNote"] = QString::fromUtf8(read(battery + "/status"));
        if (!estimated) {
            auto state = read(battery + "/health");
            if (!state.isEmpty())
                out["batteryHealth"] = QString::fromUtf8(state);
        }
        for (const auto &kind : {QString("charge"), QString("energy")}) {
            const double full = number(battery + "/" + kind + "_full");
            const double design = number(battery + "/" + kind + "_full_design");
            if (design > 0 && full > 0) {
                out["batteryCapacityRatio"] = full / design * 100.;
                out["batteryFull"] = full / 1e6;
                out["batteryDesign"] = design / 1e6;
                out["batteryUnit"] = kind == "charge" ? " Ah" : " Wh";
                break;
            }
        }
        return out;
    }
};

inline QVariantMap sample() {
    // Keep this cache outside the executable TLS area. The vendor GPU
    // userspace also uses the ARM64 thread pointer through libhybris.
    static QMutex mutex;
    QMutexLocker guard(&mutex);
    static const Sensors sensors;
    static QVariantMap cached;
    static QElapsedTimer age;
    if (!age.isValid() || age.elapsed() >= 1900) {
        cached = sensors.snapshot();
        age.start();
    }
    return cached;
}

// Map the logarithmic range of indoor light to a bounded percentage of panel output.
// Filter in screen space, not lux, so a brief flash does not dominate the next minute.
struct LightCurve {
    double filtered = NAN;
    int target(double lux, int current, int low, int high) {
        if (!std::isfinite(lux) || lux < 0)
            return current;
        const double ratio = std::min(1., std::log1p(lux) / std::log1p(10000.));
        const double next = low + ratio * (high - low);
        filtered = !std::isfinite(filtered) ? next : filtered * .68 + next * .32;
        const int goal = qBound(low, qRound(filtered), high);
        if (current >= low && current <= high && qAbs(goal - current) < 3)
            return current;
        return current + qBound(-4, goal - current, 7);
    }
};
}
