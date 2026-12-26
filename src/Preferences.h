#pragma once
#include <QSettings>
#include <QVariant>
#include "backend/TerminalBackend.h"

// Shared by the on-device settings page, Studio and TOML validation.
// Only consult legacy QSettings for keys absent from the board file.
namespace Preferences {
struct Toggle {
    const char *key;
    const char *group;
    const char *label;
    bool initial;
    const char *legacy = nullptr;
};
inline constexpr Toggle toggles[] = {
    {"terminal_portrait", "终端", "横屏看板打开终端时切回竖屏", true},
    {"key_previews", "软键盘", "按键气泡", true, "terminal/keyPreviews"},
    {"compact_keyboard", "软键盘", "紧凑布局", false, "terminal/compactKeyboard"},
    {"fast_repeat", "软键盘", "退格和方向键快速连发", false, "terminal/fastRepeat"},
    {"show_time", "顶栏", "时间", true},
    {"show_date", "顶栏", "日期与星期", true},
    {"show_battery", "顶栏", "电量与充电状态", true},
    {"show_page_title", "顶栏", "自定义页名", true},
};
inline QVariantMap defaults() {
    QSettings old;
    QVariantMap values;
    for (const auto &opt : toggles)
        values[opt.key] = opt.legacy ? old.value(opt.legacy, opt.initial).toBool() : opt.initial;
    values["terminal_font_size"] = qBound(12, old.value("terminal/fontPixelSize", 15).toInt(), 22);
    const auto name = old.value("terminal/colorScheme").toString();
    const auto schemes = TerminalBackend::schemeNames();
    values["terminal_scheme"] = schemes.contains(name) ? name : schemes.first();
    return values;
}
inline QVariantMap options() {
    QVariantList items;
    for (const auto &opt : toggles)
        items.append(QVariantMap{{"key", opt.key}, {"group", opt.group}, {"label", opt.label}});
    QVariantMap colors;
    const auto schemes = TerminalBackend::schemeNames();
    for (const auto &scheme : schemes)
        colors[scheme] = TerminalBackend::paletteFor(scheme);
    return {{"toggles", items}, {"defaults", defaults()}, {"schemes", schemes}, {"colors", colors}};
}
} // namespace Preferences
