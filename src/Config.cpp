#include "Config.h"
#include <tomlplusplus/toml.hpp>
#include <QUrl>
#include <QRegularExpression>
#include <QSet>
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
    QSet<QString> ids;
    for (auto &node : *cards) {
        toml::node_view b{node};
        QString id = QString::fromUtf8(b["id"].value_or(""));
        QString name = QString::fromUtf8(b["source"].value_or(""));
        QString title = QString::fromUtf8(b["title"].value_or(""));
        QString path = QString::fromUtf8(b["path"].value_or(""));
        QString unit = QString::fromUtf8(b["unit"].value_or(""));
        QString color = QString::fromUtf8(b["color"].value_or("#65e3bd"));
        int span = b["span_col"].value_or(1), page = b["page"].value_or(1);
        if (!id.contains(key) || ids.contains(id) || !sources.contains(name) || title.isEmpty() ||
            path.isEmpty() || !color.contains(QRegularExpression("^#[a-fA-F0-9]{6}$")) || span < 1 ||
            span > 2 || page < 1 || page > 12 || (b["page"] && !b["page"].is_integer()) ||
            (b["span_col"] && !b["span_col"].is_integer()))
            return QString("Invalid block #%1: check id, source, title, path, color, page or span_col")
                .arg(ids.size() + 1);
        QString type = QString::fromUtf8(b["type"].value_or(unit == "%" ? "ring" : "metric"));
        if (!QStringList{"ring", "network", "history", "metric", "icon"}.contains(type))
            return "Unknown widget type";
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
        blocks.append({{"type", type},
                       {"style", style},
                       {"css", css},
                       {"id", id},
                       {"source", name},
                       {"title", title},
                       {"path", path},
                       {"unit", unit},
                       {"color", color},
                       {"span", span},
                       {"page", page},
                       {"interval", sources[name].interval}});
    }
    return {};
}

// Only edit validated documents. The resulting TOML is validated again on save.
QByteArray editConfig(const QByteArray &data, const QString &op, const QVariantMap &args) {
    auto t = toml::parse(data.toStdString());
    auto &blocks = *t["block"].as_array();
    auto str = [&](QString k) { return args.value(k).toString().toStdString(); };
    if (op == "display") {
        if (!t.contains("display"))
            t.insert("display", toml::table{});
        auto &d = *t["display"].as_table();
        for (auto k : {"theme", "wallpaper"})
            if (args.contains(k))
                d.insert_or_assign(k, str(k));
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
        if (!found)
            t["source"].as_array()->push_back(
                toml::table{{"name", "device"}, {"url", "builtin://system"}, {"interval", 3}});
        blocks.push_back(toml::table{{"id", str("id")},
                                     {"source", device},
                                     {"type", str("type")},
                                     {"span_col", args["span"].toInt()},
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
        if (op == "remove")
            blocks.erase(i);
        if (op == "resize")
            i->as_table()->insert_or_assign("span_col", 3 - (*i->as_table())["span_col"].value_or(1));
        if (op == "page")
            i->as_table()->insert_or_assign("page", args["page"].toInt());
        if (op == "move") {
            auto j = find(str("target"));
            if (j == blocks.end() || i == j)
                return data;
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
