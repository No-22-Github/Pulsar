#pragma once

#include <QByteArray>
#include <QSize>
#include <QFile>
#include <tomlplusplus/toml.hpp>
#include <algorithm>
#include <cmath>
#include <sstream>

// Qt rounds logical pixels at fractional DPR. On the standalone framebuffer,
// prefer its native dimensions only if they agree within that rounding error.
inline QSize physicalPixels(QSize logical, double ratio, bool framebuffer) {
    const QSize estimate = logical * ratio;
    if (framebuffer) {
        QFile fb("/sys/class/graphics/fb0/virtual_size");
        if (fb.open(QIODevice::ReadOnly)) {
            const auto dims = fb.readLine().trimmed().split(',');
            const QSize native(dims.value(0).toInt(), dims.value(1).toInt());
            if (native.isValid() && std::abs(native.width() - estimate.width()) <= ratio &&
                std::abs(native.height() - estimate.height()) <= ratio)
                return native;
        }
    }
    return estimate;
}

// Keep the Studio recommendation in web/src/grid.mjs in sync.
// An unscaled framebuffer reports physical pixels as logical pixels.
inline QSize recommendedGrid(QSize logical, QSize physical) {
    if (logical.isEmpty())
        logical = physical;
    if (logical.isEmpty())
        return {};
    const int w = std::min(logical.width(), logical.height());
    const int h = std::max(logical.width(), logical.height());
    const int px = physical.isEmpty() ? w : std::min(physical.width(), physical.height());
    const double target = px == w && w >= 600 ? px / 135. : w / 50.;
    const int columns = std::clamp(2 * int(std::round(target / 2)), 4, 16);
    const int rows = std::clamp(int(std::round((h - 78.) * columns / std::max(1, w - 24))), 8, 40);
    return {columns, rows};
}

// Called only for a new file. Adapt the shipped four gauges and two plots,
// leaving any supplied explicit layout alone.
inline QByteArray initialGrid(const QByteArray &defaults, QSize logical, QSize physical) {
    const auto grid = recommendedGrid(logical, physical);
    if (grid.isEmpty())
        return defaults;
    toml::table root;
    try {
        root = toml::parse(defaults.toStdString());
    } catch (const toml::parse_error &) {
        return defaults;
    }
    auto *display = root["display"].as_table();
    auto *blocks = root["block"].as_array();
    if (!display || display->contains("grid_rows") || !blocks || blocks->size() != 6)
        return defaults;
    const int gauge = std::min(grid.width() / 2, std::max(2, (grid.height() - 4) / 2));
    const int network = std::min((gauge + 1) / 2, grid.height() - 2 * gauge - 3);
    const int history = std::min(32, grid.height() - 2 * gauge - network);
    for (size_t i = 0; i < blocks->size(); ++i) {
        auto *b = blocks->get(i)->as_table();
        if (!b || b->contains("col") || b->contains("row") ||
            (*b)["type"].value_or(std::string{}) != (i < 4    ? "ring"
                                                     : i == 4 ? "network"
                                                              : "history"))
            return defaults;
        b->insert_or_assign("span_col", i < 4 ? grid.width() / 2 : grid.width());
        b->insert_or_assign("span_row", i < 4 ? gauge : i == 4 ? network : history);
    }
    display->insert_or_assign("grid_columns", grid.width());
    display->insert_or_assign("grid_rows", grid.height());
    std::ostringstream stream;
    stream << root << '\n';
    return QByteArray::fromStdString(stream.str());
}
