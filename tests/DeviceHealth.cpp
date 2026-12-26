// c++ -std=c++20 tests/DeviceHealth.cpp $(pkg-config --cflags --libs Qt6Core) -o /tmp/pulsar-health
#include "../src/DeviceHealth.h"
#include <QTemporaryDir>
#include <cassert>

int main() {
    QTemporaryDir sys;
    assert(sys.isValid());
    auto put = [&](const QString &path, QByteArray data) {
        QFile f(sys.filePath(path));
        assert(QDir().mkpath(QFileInfo(f).absolutePath()));
        assert(f.open(QFile::WriteOnly));
        assert(f.write(data) == data.size());
    };
    put("class/thermal/thermal_zone0/type", "gpu1");
    put("class/thermal/thermal_zone0/temp", "26101");
    put("class/thermal/thermal_zone1/type", "gpu2");
    put("class/thermal/thermal_zone1/temp", "26132");
    put("class/backlight/panel/brightness", "3071");
    put("class/backlight/panel/max_brightness", "4095");
    put("bus/iio/devices/iio:device4/in_illuminance_raw", "2330");
    put("bus/iio/devices/iio:device4/in_illuminance_scale", "0.5");

    const QString battery = "devices/platform/mt6375-battery/power_supply/battery";
    put(battery + "/type", "Battery");
    put(battery + "/temp", "250");
    put(battery + "/capacity", "100");
    put(battery + "/voltage_now", "4360000");
    put(battery + "/current_now", "22000");
    put(battery + "/health", "Good");
    assert(QDir().mkpath(sys.filePath("class/power_supply")));
    assert(QFile::link(sys.filePath(battery), sys.filePath("class/power_supply/battery")));
    DeviceHealth::Sensors sensors(sys.path());
    const auto values = sensors.snapshot();
    assert(values["batteryEstimated"].toBool());
    assert(values["pmicTemp"].toDouble() == 25.0);
    assert(!values.contains("batteryTemp") && !values.contains("batteryHealth"));
    assert(qFuzzyCompare(values["batteryPower"].toDouble(), .09592));
    assert(values["ambientLux"].toDouble() == 1165);
    assert(values["brightness"].toInt() == 75);
    assert(values["gpuTemp"].toDouble() == 26.132);
    assert(!values.contains("cpuTemp"));

    put("bus/iio/devices/iio:device4/in_illuminance_raw", "bad");
    assert(!sensors.snapshot().contains("ambientLux"));
    DeviceHealth::LightCurve curve;
    int level = 75;
    assert(curve.target(-1, level, 8, 75) == level);
    assert(curve.target(NAN, level, 8, 75) == level);
    assert(curve.target(0, level, 8, 75) == 71);
    for (int i = 0; i < 40; ++i)
        level = curve.target(0, level, 8, 75);
    assert(level >= 8 && level <= 10);
    for (int i = 0; i < 40; ++i)
        level = curve.target(20000, level, 8, 75);
    assert(level >= 73 && level <= 75);
}
