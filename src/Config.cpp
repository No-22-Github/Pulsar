#include "Preferences.h"
#include "Config.h"
#include <tomlplusplus/toml.hpp>
#include <QUrl>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSet>
#include <QRect>
#include <cmath>
#include <sstream>

QString Config::parse(const QByteArray &data) {
    if (data.size() > 131072)
        return "Config exceeds 128 KiB";
    toml::table t;
    try {
        t = toml::parse(data.toStdString());
    } catch (const toml::parse_error &e) {
        return QString("Line %1: %2")
            .arg(e.source().begin.line)
            .arg(QString::fromUtf8(e.description().data(), e.description().size()));
    }
    auto d = t["display"];
    angle = d["rotation"].value_or(0);
    scale = d["scale"].value_or(1.);
    fullscreen = d["fullscreen"].value_or(false);
    theme = QString::fromUtf8(d["theme"].value_or("solid"));
    wallpaper = QString::fromUtf8(d["wallpaper"].value_or(""));
    appearance = {{"background", "#121212"},
                  {"surface", "#1e1e1e"},
                  {"foreground", "#ffffff"},
                  {"muted", "#aaaaaa"},
                  {"accent", "#65e3bd"}};
    for (auto it = appearance.begin(); it != appearance.end(); ++it) {
        auto node = d[it.key().toStdString()];
        if (!node)
            continue;
        auto value = QString::fromUtf8(node.value_or(""));
        if (!value.contains(QRegularExpression("^#[a-fA-F0-9]{6}$")))
            return it.key() + " must be #RRGGBB";
        it.value() = value;
    }
    auto video = QString::fromUtf8(d["video_wallpaper"].value_or(""));
    if ((d["video_wallpaper"] && !d["video_wallpaper"].is_string()) ||
        (!video.isEmpty() && (!video.startsWith('/') || video.contains(QChar::Null) ||
                              !video.endsWith(".mp4", Qt::CaseInsensitive))))
        return "video_wallpaper must be an absolute local .mp4 path";
    appearance["video_wallpaper"] = video;
    auto effect = QString::fromUtf8(d["ambient"].value_or("off"));
    if ((d["ambient"] && !d["ambient"].is_string()) ||
        !QStringList{"off", "aurora", "dusk", "tide"}.contains(effect))
        return "Unknown ambient effect";
    appearance["ambient"] = effect;
    auto number = [&](const char *key, int fallback, int min, int max) {
        int n = d[key].value_or(fallback);
        appearance[key] = n;
        return !d[key] || (d[key].is_integer() && n >= min && n <= max);
    };
    if (!number("ambient_fps", 10, 1, 30))
        return "ambient_fps must be 1–30";
    if (!number("cutout_inset", 0, 0, 96))
        return "cutout_inset must be 0–96";
    if (!number("grid_rows", 0, 0, 40) ||
        (appearance["grid_rows"].toInt() > 0 && appearance["grid_rows"].toInt() < 4))
        return "grid_rows must be 0 or 4–40";
    if (!number("cycle_seconds", 0, 0, 3600) ||
        (appearance["cycle_seconds"].toInt() && appearance["cycle_seconds"].toInt() < 5))
        return "cycle_seconds must be 0 or 5–3600";
    QStringList titles;
    if (auto a = d["page_titles"]) {
        if (!a.is_array() || a.as_array()->size() > 12)
            return "Expected up to 12 page titles";
        for (auto &node : *a.as_array()) {
            auto title = QString::fromUtf8(node.value_or("")).trimmed();
            if (!node.is_string() || title.size() > 40)
                return "Page titles must be strings up to 40 characters";
            titles.append(title);
        }
    }
    appearance["page_titles"] = titles;
    for (const auto &opt : Preferences::toggles) {
        const auto value = d[opt.key];
        if (!value)
            continue;
        if (!value.is_boolean())
            return QString::fromUtf8(opt.key) + " must be boolean";
        appearance[opt.key] = value.value_or(opt.initial);
    }
    if (d["terminal_font_size"] && !number("terminal_font_size", 15, 12, 22))
        return "terminal_font_size must be 12–22";
    if (d["terminal_scheme"]) {
        const auto scheme = QString::fromUtf8(d["terminal_scheme"].value_or(""));
        if (!TerminalBackend::schemeNames().contains(scheme))
            return "Unknown terminal scheme";
        appearance["terminal_scheme"] = scheme;
    }
    if (!number("radius", 12, 0, 48))
        return "radius must be 0–48";
    if (!number("idle_black_seconds", 0, 0, 86400) || !number("idle_dim_seconds", 0, 0, 86400) || !number("shift_interval", 60, 10, 3600) ||
        !number("dim_percent", 65, 10, 90) || (d["oled_shift"] && !d["oled_shift"].is_boolean()))
        return "Invalid OLED settings";
    if (!number("shift_pixels", 1, 1, 4) || !number("brightness_min", 8, 1, 100) ||
        !number("brightness_max", 75, 1, 100) ||
        appearance["brightness_min"].toInt() > appearance["brightness_max"].toInt() ||
        (d["auto_brightness"] && !d["auto_brightness"].is_boolean()))
        return "Expected shift_pixels 1–4 and brightness bounds 1–100 (min <= max)";
    appearance["auto_brightness"] = d["auto_brightness"].value_or(false);
    const int black = appearance["idle_black_seconds"].toInt();
    if (black && (black < 10 || black <= appearance["idle_dim_seconds"].toInt()))
        return "纯黑待机时间至少 10 秒，且须大于空闲变暗时间";
    appearance["oled_shift"] = d["oled_shift"].value_or(false);
    auto readFont = [](auto &node, QVariantMap &out, double fallback) {
        auto family = QString::fromUtf8(node["font_family"].value_or(""));
        auto factor = node["font_scale"].value_or(fallback);
        if ((node["font_family"] && !node["font_family"].is_string()) || family.size() > 128 ||
            (node["font_scale"] && (!node["font_scale"].is_number() || !std::isfinite(factor) ||
                                    ((factor < .75 || factor > 1.5) && !(fallback == 0 && factor == 0)))))
            return false;
        out["font_family"] = family;
        out["font_scale"] = factor;
        return true;
    };
    if (!readFont(d, appearance, 1))
        return "Invalid display font or scale (0.75–1.5)";
    QStringList themes{"gradient", "solid", "frost", "liquid"};
    if (!themes.contains(theme))
        return "Unknown theme";
    backend = QString::fromUtf8(d["backend"].value_or("auto"));
    framebuffer = QString::fromUtf8(d["framebuffer"].value_or("/dev/fb0"));
    touch = QString::fromUtf8(d["touch"].value_or(""));
    if ((d && !d.is_table()) || (d["rotation"] && !d["rotation"].is_integer()) ||
        (d["scale"] && !d["scale"].is_number()) || (d["fullscreen"] && !d["fullscreen"].is_boolean()) ||
        angle < 0 || angle > 270 || angle % 90 || !std::isfinite(scale) || scale < .5 || scale > 4)
        return "Expected rotation 0/90/180/270, scale 0.5–4 and boolean fullscreen";
    if (!QStringList{"auto", "linuxfb", "eglfs", "wayland", "xcb"}.contains(backend) ||
        !framebuffer.contains(QRegularExpression("^/dev/fb[0-9]+$")) ||
        (!touch.isEmpty() && !touch.contains(QRegularExpression("^/dev/input/event[0-9]+$"))))
        return "Invalid backend, framebuffer or touch path";
    auto src = t["source"].as_array();
    auto cards = t["block"].as_array();
    if (!src || !cards || !cards->size() || cards->size() > 64 || src->size() > 32)
        return "Expected [[source]] (1–32) and [[block]] (1–64)";
    QRegularExpression key("^[a-zA-Z0-9_-]{1,64}$");
    for (auto &node : *src) {
        toml::node_view s{node};
        QString name = QString::fromUtf8(s["name"].value_or(""));
        QString url = QString::fromUtf8(s["url"].value_or(""));
        int interval = s["interval"].value_or(10);
        if (!name.contains(key) || sources.contains(name) || interval < 1 || interval > 86400 ||
            (s["interval"] && !s["interval"].is_integer()))
            return "Check source name, duplicate or interval (1–86400 seconds)";
        QUrl u(url, QUrl::StrictMode);
        if (url != "builtin://system" &&
            !url.contains(
                QRegularExpression("^systemd://[A-Za-z0-9_][A-Za-z0-9_.@-]{0,120}\\.service$")) &&
            (!u.isValid() || u.host().isEmpty() || !u.userInfo().isEmpty() ||
             (u.scheme() != "https" && u.scheme() != "http")))
            return "Unsupported source URL: " + name;
        sources.insert(name, {url, interval});
    }
    columns = d["grid_columns"].value_or(8);
    if (d["grid_columns"] && (!d["grid_columns"].is_integer() || columns < 4 || columns > 16))
        return "grid_columns must be 4–16";
    legacy = !d["grid_columns"];
    for (auto &node : *cards) {
        toml::node_view b{node};
        if (b["row"] || b["col"] || b["span_row"] || b["span_col"].value_or(1) > 2)
            legacy = false;
    }
    QMap<int, QList<QRect>> occupied;
    QSet<QString> ids;
    for (auto &node : *cards) {
        toml::node_view b{node};
        QString id = QString::fromUtf8(b["id"].value_or(""));
        QString name = QString::fromUtf8(b["source"].value_or(""));
        QString title = QString::fromUtf8(b["title"].value_or(""));
        QString path = QString::fromUtf8(b["path"].value_or(""));
        QString unit = QString::fromUtf8(b["unit"].value_or(""));
        QVariantMap font;
        if (!readFont(b, font, 0))
            return "Invalid card font or scale";
        QString color =
            b["color"] ? QString::fromUtf8(b["color"].value_or("")) : appearance["accent"].toString();
        QString type = QString::fromUtf8(b["type"].value_or(unit == "%" ? "ring" : "metric"));
        int span = b["span_col"].value_or(
                legacy ? 1 : (type == "history" || type == "network" ? columns : columns / 2)),
            page = b["page"].value_or(1);
        if (!id.contains(key) || ids.contains(id) || !sources.contains(name) || title.isEmpty() ||
            path.isEmpty() || !color.contains(QRegularExpression("^#[a-fA-F0-9]{6}$")) || span < 1 ||
            span > columns || page < 1 || page > 12 || (b["page"] && !b["page"].is_integer()) ||
            (b["span_col"] && !b["span_col"].is_integer()))
            return QString("Invalid block #%1: check id, source, title, path, color, page or span_col")
                .arg(ids.size() + 1);
        if (legacy)
            span *= 4;
        int height = b["span_row"].value_or(
            type == "history" ? 11 : (type == "icon" || type == "network" ? 2 : 4));
        int row = b["row"].value_or(0), col = b["col"].value_or(0);
        if ((b["span_row"] && !b["span_row"].is_integer()) || height < 1 || height > 32)
            return "Invalid span_row (1–32): " + id;
        if (b["row"] || b["col"]) {
            if (!b["row"].is_integer() || !b["col"].is_integer() || row < 1 || row > 4096 || col < 1 ||
                col > columns - span + 1)
                return "Invalid grid position: " + id;
            QRect area(col, row, span, height);
            for (const auto &rect : occupied[page])
                if (area.intersects(rect))
                    return "Overlapping grid position: " + id;
            occupied[page].append(area);
        }
        if (!QStringList{"ring", "network", "history", "metric", "icon", "clock", "sparkline", "journal", "toggle", "http_switch", "service"}.contains(
                type) && !type.contains(QRegularExpression("^plugin:[a-z][a-z0-9-]*$")))
            return "Unknown widget type";
        QVariantMap limits;
        for (auto key : {"alert_below", "alert_above"}) {
            if (!b[key])
                continue;
            double n = b[key].value_or(0.);
            if (!b[key].is_number() || !std::isfinite(n))
                return "Invalid threshold: " + id;
            limits[key] = n;
        }
        if (limits.size() == 2 && limits["alert_below"].toDouble() >= limits["alert_above"].toDouble())
            return "Lower threshold must be below upper threshold: " + id;
        QString style = QString::fromUtf8(b["style"].value_or(""));
        if (!style.isEmpty() && !themes.contains(style))
            return "Unknown card style";
        QVariantMap css;
        for (const QString &rule : QString::fromUtf8(b["css"].value_or("")).split(';')) {
            if (rule.trimmed().isEmpty())
                continue;
            auto pair = rule.split(':');
            if (pair.size() != 2)
                return "Bad CSS declaration";
            QString prop = pair[0].trimmed(), value = pair[1].trimmed();
            if (prop == "border-radius" && value.contains(QRegularExpression("^[0-9]{1,2}px$")))
                css[prop] = qMin(48, value.chopped(2).toInt());
            else if (QStringList{"background-color", "color", "border-color"}.contains(prop) &&
                     value.contains(QRegularExpression("^#[A-Fa-f0-9]{6}$")))
                css[prop] = value;
            else
                return "Unsupported CSS declaration: " + rule;
        }
        pages = qMax(pages, page);
        ids.insert(id);
        bool system = sources[name].url == "builtin://system";
        if ((type == "network" || type == "history" || type == "icon") && !system)
            return "Network, system history and shortcuts need a builtin://system source";
        QVariantMap control;
        QString plot = QString::fromUtf8(b["plot"].value_or("area"));
        if (type == "plugin:chart" && !QStringList{"line","area","bar"}.contains(plot))
            return "Invalid chart style";
        if (type == "plugin:docker" && (!system || path != "docker"))
            return "Docker needs builtin://system and path docker";
        if (type == "service") {
            if (!sources[name].url.startsWith("systemd://") || path != "state")
                return "Service control needs systemd:// and path state";
            control["unit"] = sources[name].url.mid(10);
        }
        if (type == "http_switch") {
            if (!sources[name].url.startsWith("http://", Qt::CaseInsensitive) &&
                !sources[name].url.startsWith("https://", Qt::CaseInsensitive))
                return "HTTP switch needs an HTTP(S) state source";
            for (const QString &side : {QString("on"), QString("off")}) {
                for (const auto suffix : {"_url", "_body", "_method", "_value"}) {
                    auto node = b[(side + suffix).toStdString()];
                    if (node && !node.is_string())
                        return id + " · 控制参数必须是字符串";
                }
                auto field = [&](QString suffix, const char *fallback) {
                    return QString::fromUtf8(b[(side + suffix).toStdString()].value_or(fallback));
                };
                const QString url = field("_url", "");
                const QUrl target(url, QUrl::StrictMode);
                const QString method = field("_method", "POST");
                const QString body = field("_body", "");
                if (!target.isValid() || target.host().isEmpty() || target.hasFragment() ||
                    !target.userInfo().isEmpty() || (target.scheme() != "http" && target.scheme() != "https"))
                    return id + " · 请填写有效的 " + side + " HTTP(S) 控制地址";
                if (!QStringList{"GET","PUT","POST","PATCH","DELETE"}.contains(method) ||
                    body.size() > 8192 || (!body.isEmpty() && (method == "GET" ||
                        QJsonDocument::fromJson(body.toUtf8()).isNull())))
                    return id + " · 请检查请求方式或 JSON 请求体";
                control[side + "_value"] = field("_value", side == "on" ? "true" : "false").trimmed();
                control[side + "_url"] = url;
                control[side + "_method"] = method;
                control[side + "_body"] = body;
            }
            if (control["on_value"].toString().isEmpty() || control["off_value"].toString().isEmpty() ||
                control["on_value"] == control["off_value"])
                return id + " · 开和关的状态值必须非空且不同";
        }
        if (type == "journal" && (!sources[name].url.startsWith("systemd://") || path != "journal"))
            return "Journal needs a systemd:// source and path journal";
        if (type == "toggle" && (!system || !QStringList{"auto_brightness", "oled_shift", "show_time",
                "show_date", "show_battery", "show_page_title", "key_previews", "compact_keyboard",
                "terminal_portrait", "fast_repeat"}.contains(path)))
            return "Unknown local toggle";
        if (type == "clock" && (!system || path != "clock"))
            return "Clock needs builtin://system and path clock";
        if (type == "icon" && path != "settings" && path != "terminal")
            return "Unknown local shortcut";
        blocks.append({{"system", system}, {"control", control},
                       {"origin", system ? QString("本机") : sources[name].url.startsWith("systemd://")
                            ? sources[name].url : QUrl(sources[name].url).host()},
                       {"limits", limits},
                       {"font_family", font["font_family"]},
                       {"font_scale", font["font_scale"]},
                       {"type", type}, {"plot", plot},
                       {"style", style},
                       {"css", css},
                       {"id", id},
                       {"source", name},
                       {"title", title},
                       {"path", path},
                       {"unit", unit},
                       {"color", color},
                       {"span_col", span},
                       {"span_row", height},
                       {"row", row},
                       {"col", col},
                       {"page", page},
                       {"interval", type == "plugin:docker" ? 10 : sources[name].interval}});
    }
    return {};
}

// Only edit validated documents. The resulting TOML is validated again on save.
QByteArray editConfig(const QByteArray &data, const QString &op, const QVariantMap &args) {
    auto t = toml::parse(data.toStdString());
    auto &blocks = *t["block"].as_array();
    Config current;
    if (!current.parse(data).isEmpty())
        return data;
    if (current.legacy) {
        if (!t.contains("display"))
            t.insert("display", toml::table{});
        t["display"].as_table()->insert_or_assign("grid_columns", current.columns);
        for (size_t n = 0; n < blocks.size(); ++n)
            blocks[n].as_table()->insert_or_assign("span_col", current.blocks[n]["span_col"].toInt());
    }
    auto str = [&](QString k) { return args.value(k).toString().toStdString(); };
    if (op == "display") {
        if (!t.contains("display"))
            t.insert("display", toml::table{});
        auto &d = *t["display"].as_table();
        for (auto k : {"theme", "wallpaper", "terminal_scheme", "video_wallpaper", "ambient"})
            if (args.contains(k))
                d.insert_or_assign(k, str(k));
        for (const auto &opt : Preferences::toggles)
            if (args.contains(opt.key))
                d.insert_or_assign(opt.key, args[opt.key].toBool());
        if (args.contains("auto_brightness"))
            d.insert_or_assign("auto_brightness", args["auto_brightness"].toBool());
        for (auto k : {"brightness_min", "brightness_max", "shift_pixels", "cutout_inset"})
            if (args.contains(k))
                d.insert_or_assign(k, args[k].toInt());
        if (args.contains("oled_shift"))
            d.insert_or_assign("oled_shift", args["oled_shift"].toBool());
        for (auto k : {"ambient_fps", "terminal_font_size", "idle_black_seconds", "idle_dim_seconds", "shift_interval", "dim_percent"})
            if (args.contains(k))
                d.insert_or_assign(k, args[k].toInt());
        if (args.contains("cycle_seconds"))
            d.insert_or_assign("cycle_seconds", args["cycle_seconds"].toInt());
        if (args.contains("rotation"))
            d.insert_or_assign("rotation", args["rotation"].toInt());
        if (args.contains("scale"))
            d.insert_or_assign("scale", args["scale"].toDouble());
        if (args.contains("fullscreen"))
            d.insert_or_assign("fullscreen", args["fullscreen"].toBool());
    } else if (op == "add") {
        std::string device = "device";
        bool found = false;
        for (auto &s : *t["source"].as_array())
            if ((*s.as_table())["url"].value_or("") == std::string("builtin://system")) {
                device = (*s.as_table())["name"].value_or("device");
                found = true;
                break;
            }
        if (!found) {
            int suffix = 1;
            while (current.sources.contains(QString::fromStdString(device)))
                device = "device_" + std::to_string(++suffix);
        }
        if (!found)
            t["source"].as_array()->push_back(
                toml::table{{"name", device}, {"url", "builtin://system"}, {"interval", 3}});
        blocks.push_back(toml::table{{"id", str("id")},
                                     {"source", device},
                                     {"type", str("type")},
                                     {"span_col", current.columns / 2},
                                     {"title", str("title")},
                                     {"path", str("path")},
                                     {"unit", str("unit")},
                                     {"color", str("color")},
                                     {"page", args["page"].toInt()}});
    } else {
        auto find = [&](std::string id) {
            return std::find_if(blocks.begin(), blocks.end(),
                                [&](auto &b) { return (*b.as_table())["id"].value_or("") == id; });
        };
        auto i = find(str("id"));
        if (i == blocks.end())
            return data;
        auto &cardTable = *i->as_table();
        if (op == "resize") {
            cardTable.insert_or_assign("span_col", args["span_col"].toInt());
            cardTable.insert_or_assign("span_row", args["span_row"].toInt());
        }
        if (op == "place") {
            cardTable.insert_or_assign("row", args["row"].toInt());
            cardTable.insert_or_assign("col", args["col"].toInt());
        }
        if (op == "page" || op == "auto") {
            cardTable.erase("row");
            cardTable.erase("col");
            if (op == "page")
                cardTable.insert_or_assign("page", args["page"].toInt());
        }
        if (op == "remove")
            blocks.erase(i);
        else if (op == "move") {
            auto j = find(str("target"));
            if (j == blocks.end() || i == j)
                return data;
            for (auto field : {"row", "col"}) {
                auto a = (*i->as_table())[field].value<int>(), b = (*j->as_table())[field].value<int>();
                if (b)
                    i->as_table()->insert_or_assign(field, *b);
                else
                    i->as_table()->erase(field);
                if (a)
                    j->as_table()->insert_or_assign(field, *a);
                else
                    j->as_table()->erase(field);
            }
            auto card = std::move(*i->as_table());
            auto index = j - blocks.begin();
            blocks.erase(i);
            blocks.insert(blocks.begin() + index, std::move(card));
        }
    }
    std::ostringstream os;
    os << t << '\n';
    return QByteArray::fromStdString(os.str());
}
