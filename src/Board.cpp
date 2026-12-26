#include <cmath>
#include "Board.h"
#include "backend/TerminalBackend.h"
#include <QFileInfo>
#include <QSaveFile>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QProcess>
#include <QCryptographicHash>
#include <QDateTime>

Board::Board(const QString &path) : file(path) {
    clock.start();
    metrics.sample();
    if (sqlite3_open((path + ".sqlite").toUtf8(), &db) != SQLITE_OK ||
        sqlite3_exec(
            db,
            "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;"
            "CREATE TABLE IF NOT EXISTS samples(k TEXT,t INTEGER,v REAL,PRIMARY KEY(k,t)) WITHOUT ROWID;"
            "CREATE INDEX IF NOT EXISTS by_time ON samples(t)",
            nullptr, nullptr, nullptr) != SQLITE_OK) {
        qWarning() << "History unavailable" << sqlite3_errmsg(db);
        sqlite3_close(db);
        db = nullptr;
    }
    auto tick = new QTimer(this);
    connect(tick, &QTimer::timeout, this, &Board::poll);
    tick->start(1000);
    auto prune = new QTimer(this);
    connect(prune, &QTimer::timeout, this, [this] {
        if (db)
            sqlite3_exec(db, "DELETE FROM samples WHERE t < unixepoch()-86400", nullptr, nullptr,
                         nullptr);
    });
    prune->start(600000);
}
Board::~Board() {
    sqlite3_close(db);
}
QObject *Board::shell() {
    if (terminal && !session)
        session = new TerminalBackend(this);
    return session;
}
QVariantList Board::cards() const {
    QVariantList result;
    for (auto &b : config.blocks)
        result << QVariant(b);
    return result;
}
QVariantMap Board::display() const {
    return {
        {"angle", config.angle},          {"scale", config.scale},
        {"pages", config.pages},          {"theme", config.theme},
        {"wallpaper", config.wallpaper},  {"key", QString::fromLatin1(config.wallpaper.toUtf8().toHex())},
        {"fullscreen", config.fullscreen}};
}
void Board::report(QString text) {
    notice = text;
    emit changed();
}
void Board::reload() {
    QFile f(file);
    if (!f.open(QIODevice::ReadOnly))
        return report(f.errorString());
    report(apply(f.read(131073), false));
}
void Board::edit(QString op, QVariantMap args) {
    report(apply(editConfig(raw, op, args), true));
}
QString Board::apply(const QByteArray &text, bool write) {
    Config next;
    auto err = next.parse(text);
    if (!err.isEmpty())
        return err;
    if (write) {
        QFile old(file);
        if (old.exists() && (!old.open(QIODevice::ReadOnly) || old.readAll() != raw))
            return "File changed on disk. Reload before saving.";
        QSaveFile f(file);
        if (!f.open(QIODevice::WriteOnly) || !f.setPermissions(QFile::ReadOwner | QFile::WriteOwner) ||
            f.write(text) != text.size() || !f.commit())
            return f.errorString();
    }
    auto old = config;
    raw = text;
    config = next;
    ++epoch;
    due.clear();
    busy.clear();
    QVariantMap kept;
    for (auto &b : config.blocks) {
        auto id = b["id"].toString();
        for (auto &item : old.blocks)
            if (item["id"] == id && item["path"] == b["path"] &&
                old.sources[item["source"].toString()].url == config.sources[b["source"].toString()].url)
                kept[id] = live[id];
    }
    for (auto key : live.keys())
        if (key.startsWith("@"))
            kept[key] = live[key];
    live = kept;
    emit layoutChanged();
    emit updated();
    QTimer::singleShot(120, this, &Board::poll);
    return {};
}
void Board::poll() {
    auto now = clock.elapsed();
    for (auto name : config.sources.keys()) {
        if (busy.contains(name) || due.value(name) > now)
            continue;
        auto src = config.sources[name];
        due[name] = now + src.interval * 1000LL;
        busy.insert(name);
        auto done = [this, name, g = epoch](QVariant data, QString err) { receive(name, data, err, g); };
        if (src.url == "builtin://system") {
            done(metrics.sample(), {});
        } else if (src.url.startsWith("systemd://")) {
            auto proc = new QProcess(this);
            connect(proc, &QProcess::finished, this, [proc, done](int code, QProcess::ExitStatus) {
                auto state = QString::fromUtf8(proc->readAllStandardOutput().trimmed());
                done(QVariantMap{{"active", code == 0}, {"state", state}},
                     state.isEmpty() ? "Service unavailable" : "");
                proc->deleteLater();
            });
            connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError e) {
                if (e == QProcess::FailedToStart) {
                    done({}, "No systemctl");
                    proc->deleteLater();
                }
            });
            QTimer::singleShot(4000, proc, &QProcess::kill);
            proc->start("/usr/bin/systemctl", {"is-active", "--", src.url.mid(10)});
        } else {
            QNetworkRequest req{QUrl(src.url)};
            req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                             QNetworkRequest::ManualRedirectPolicy);
            req.setRawHeader("Accept", "application/json");
            auto reply = http.get(req);
            reply->setReadBufferSize(1048577);
            connect(reply, &QNetworkReply::readyRead, reply, [reply] {
                if (reply->bytesAvailable() > 1048576)
                    reply->abort();
            });
            QTimer::singleShot(5000, reply, &QNetworkReply::abort);
            connect(reply, &QNetworkReply::finished, this, [done, reply] {
                reply->deleteLater();
                int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                if (reply->error() || code / 100 != 2)
                    return done({}, code ? "HTTP " + QString::number(code) : "Offline");
                auto doc = QJsonDocument::fromJson(reply->readAll());
                done(doc.toVariant(), doc.isNull() ? "Invalid JSON" : "");
            });
        }
    }
}
QString Board::series(QString id) const {
    for (auto &b : config.blocks)
        if (b["id"] == id)
            return id + ":" +
                   QCryptographicHash::hash(
                       (config.sources.value(b["source"].toString()).url + "\n" + b["path"].toString())
                           .toUtf8(),
                       QCryptographicHash::Sha256)
                       .toHex()
                       .left(20);
    return {};
}
void Board::receive(QString name, QVariant data, QString error, int generation) {
    if (generation != epoch)
        return;
    busy.remove(name);
    auto now = QDateTime::currentSecsSinceEpoch();
    if (config.sources[name].url == "builtin://system") {
        auto sys = data.toMap();
        auto group = live["@" + name].toMap();
        for (auto field : {"cpu", "memory", "rx", "tx"}) {
            auto history = group[field].toList();
            if (sys.contains(field))
                history.append(sys[field]);
            while (history.size() > 60)
                history.removeFirst();
            group[field] = history;
        }
        group["info"] = sys;
        live["@" + name] = group;
    }
    for (auto &b : config.blocks) {
        if (b["source"] != name || b["type"] == "icon")
            continue;
        auto id = b["id"].toString();
        QVariant v = data;
        for (auto part : b["path"].toString().split('.')) {
            if (v.typeId() == QMetaType::QVariantList) {
                bool ok;
                int i = part.toInt(&ok);
                v = ok ? v.toList().value(i) : QVariant();
            } else
                v = v.toMap().value(part);
        }
        auto row = live[id].toMap();
        if (!v.isValid() || v.isNull() || v.typeId() == QMetaType::QVariantMap ||
            v.typeId() == QMetaType::QVariantList) {
            row["error"] = error.isEmpty() ? "No sample" : error;
        } else {
            bool numeric = false;
            double n = v.toDouble(&numeric);
            row["error"] = "";
            row["time"] = now;
            row["text"] = v.typeId() == QMetaType::Bool ? (v.toBool() ? "Online" : "Offline")
                          : numeric ? QString::number(n, 'f', n == std::trunc(n) ? 0 : 1)
                                    : v.toString().left(120);
            if (numeric && std::isfinite(n)) {
                auto points = row["points"].toList();
                points.append(n);
                while (points.size() > 48)
                    points.removeFirst();
                row["points"] = points;
                if (db) {
                    sqlite3_stmt *s = nullptr;
                    sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO samples VALUES (?,?,?)", -1, &s,
                                       nullptr);
                    sqlite3_bind_text(s, 1, series(id).toUtf8(), -1, SQLITE_TRANSIENT);
                    sqlite3_bind_int64(s, 2, now);
                    sqlite3_bind_double(s, 3, n);
                    sqlite3_step(s);
                    sqlite3_finalize(s);
                }
            }
        }
        live[id] = row;
    }
    emit updated();
}
QVariantList Board::history(QString id, int seconds) {
    QVariantList result;
    if (!db)
        return result;
    sqlite3_stmt *s = nullptr;
    sqlite3_prepare_v2(db, "SELECT avg(v) FROM samples WHERE k=? AND t>=? GROUP BY t/? ORDER BY min(t)",
                       -1, &s, nullptr);
    sqlite3_bind_text(s, 1, series(id).toUtf8(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_int64(s, 2, QDateTime::currentSecsSinceEpoch() - seconds);
    sqlite3_bind_int(s, 3, qMax(1, seconds / 240));
    while (sqlite3_step(s) == SQLITE_ROW)
        result.append(sqlite3_column_double(s, 0));
    sqlite3_finalize(s);
    return result;
}
