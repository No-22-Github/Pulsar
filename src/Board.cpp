#include "Preferences.h"
#include <cmath>
#include <ctime>
#include "Board.h"
#include "plugins/PluginManager.h"
#include "backend/TerminalBackend.h"
#include <QFileInfo>
#include <QSaveFile>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QProcess>
#include <QCryptographicHash>
#include <QDateTime>
#include <QRegularExpression>

namespace {
bool remoteJson(const QString &url) {
    return url.startsWith("http://", Qt::CaseInsensitive) ||
           url.startsWith("https://", Qt::CaseInsensitive);
}
bool numericCard(const QVariantMap &block) {
    return block["type"] == "plugin:chart" || block["type"] == "sparkline" || block["type"] == "ring";
}
bool sampled(const QVariantMap &block) {
    return block["type"] != "plugin:docker" && block["type"] != "toggle" && block["type"] != "icon" && block["type"] != "clock";
}

// Studio only receives selectable paths and types, never the entire API payload.
// Keep the catalog bounded even for long forecasts and large nested arrays.
struct FieldCatalog {
    QVariantList fields;
    bool truncated = false;
    int budget = 2048;

    void visit(const QVariant &value, const QString &path = {}, int depth = 0) {
        if (depth > 12 || path.size() > 256 || fields.size() >= 256 || --budget < 0) {
            truncated = true;
            return;
        }
        const auto child = [&](const QString &key) { return path.isEmpty() ? key : path + "." + key; };
        if (value.typeId() == QMetaType::QVariantMap) {
            static const QRegularExpression secret(
                "token|secret|password|passwd|authorization|api[_-]?key|cookie|credential|private[_-]?key",
                QRegularExpression::CaseInsensitiveOption);
            static const QRegularExpression safeKey(R"(^[\p{L}\p{N}_-]{1,64}$)");
            const auto object = value.toMap();
            for (auto it = object.cbegin(); it != object.cend(); ++it) {
                if (budget <= 0 || fields.size() >= 256) {
                    truncated = true;
                    break;
                }
                if (safeKey.match(it.key()).hasMatch() && !secret.match(it.key()).hasMatch())
                    visit(it.value(), child(it.key()), depth + 1);
                else
                    --budget;
            }
        } else if (value.typeId() == QMetaType::QVariantList) {
            const auto list = value.toList();
            if (list.size() > 8)
                truncated = true;
            for (int i = 0; i < qMin(8, list.size()); ++i)
                visit(list.at(i), child(QString::number(i)), depth + 1);
        } else if (!path.isEmpty() && !value.isNull()) {
            const auto type = value.typeId() == QMetaType::Bool ? "boolean"
                              : value.typeId() == QMetaType::QString ? "string" : "number";
            fields.append(QVariantMap{{"path", path}, {"type", type}});
        }
    }
};
} // namespace

Board::Board(const QString &path) : file(path) {
    plugins = PluginManager::shared()->cards();
    preferences = Preferences::options();
    clock.start();
    metrics.sample();
    const auto dbFile = path + ".sqlite";
    const bool opened = sqlite3_open(dbFile.toUtf8(), &db) == SQLITE_OK;
    // API text may contain private data. Restrict access before creating WAL files.
    if (!opened || !QFile::setPermissions(dbFile, QFile::ReadOwner | QFile::WriteOwner) ||
        sqlite3_exec(
            db,
            "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;"
            "CREATE TABLE IF NOT EXISTS samples(k TEXT,t INTEGER,v REAL,PRIMARY KEY(k,t)) WITHOUT ROWID;"
            "CREATE INDEX IF NOT EXISTS by_time ON samples(t);"
            "CREATE TABLE IF NOT EXISTS latest(k TEXT PRIMARY KEY,t INTEGER,label TEXT,number REAL) "
            "WITHOUT ROWID;",
            nullptr, nullptr, nullptr) != SQLITE_OK) {
        qWarning() << "History unavailable" << sqlite3_errmsg(db);
        sqlite3_close(db);
        db = nullptr;
    }
    auto tick = new QTimer(this);
    connect(tick, &QTimer::timeout, this, [this] { poll(); });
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
    if (server)
        QFile::remove(file + ".studio");
    sqlite3_close(db);
}
QObject *Board::shell() {
    return session ? session : newShell();
}

QObject *Board::newShell() {
    if (!terminal || sessions.size() >= shellLimit())
        return nullptr;
    auto backend = new TerminalBackend(this, nextShellNumber++);
    backend->applyPreferences(display());
    sessions.append(backend);
    emit terminalSessionsChanged();
    switchShell(backend);
    return backend;
}

void Board::switchShell(QObject *target) {
    if (target == session || !sessions.contains(target))
        return;
    auto previous = static_cast<TerminalBackend *>(session);
    if (previous)
        previous->setForeground(false);
    session = target;
    static_cast<TerminalBackend *>(session)->setForeground(true);
    emit currentShellChanged();
}

void Board::closeShell(QObject *target) {
    const auto index = sessions.indexOf(target);
    if (index < 0)
        return;
    sessions.removeAt(index);
    if (target == session) {
        if (sessions.isEmpty()) {
            session = nullptr;
            emit currentShellChanged();
        } else {
            switchShell(sessions.at(qMin(index, sessions.size() - 1)));
        }
    }
    emit terminalSessionsChanged();
    target->deleteLater();
}
QVariantList Board::cards() const {
    QVariantList result;
    for (auto &b : config.blocks)
        result << QVariant(b);
    return result;
}
QVariantMap Board::display() const {
    QVariantMap result = {{"angle", config.angle},
                          {"scale", config.scale},
                          {"pages", config.pages},
                          {"columns", config.columns},
                          {"theme", config.theme},
                          {"wallpaper", config.wallpaper},
                          {"key", QString::fromLatin1(config.wallpaper.toUtf8().toHex())},
                          {"fullscreen", config.fullscreen}};
    result.insert(preferences["defaults"].toMap());
    result.insert(config.appearance);
    return result;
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
    if (!commands.isEmpty() || !expected.isEmpty())
        return "正在确认控制结果，请稍后保存";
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
    const auto prefs = display();
    for (auto *shell : std::as_const(sessions))
        static_cast<TerminalBackend *>(shell)->applyPreferences(prefs);
    // Keep active requests across layout edits. A renamed or retargeted feed
    // invalidates only its own request, even if its old response arrives later.
    QVariantMap kept;
    for (auto it = old.sources.cbegin(); it != old.sources.cend(); ++it) {
        const auto &name = it.key();
        const auto current = config.sources.constFind(name);
        if (current == config.sources.cend() || current->url != it->url) {
            fieldCatalogs.remove(name);
            busy.remove(name);
            due.remove(name);
            manualAfter.remove(name);
        } else {
            if (current->interval != it->interval)
                due.remove(name);
            if (it->url == "builtin://system" && live.contains("@" + name))
                kept["@" + name] = live.value("@" + name);
        }
    }
    QMap<QString, QVariantMap> previous;
    for (const auto &block : old.blocks)
        previous.insert(block["id"].toString(), block);
    seriesKeys.clear();
    for (const auto &block : config.blocks) {
        if (!sampled(block))
            continue;
        const auto id = block["id"].toString();
        const auto name = block["source"].toString();
        const auto url = config.sources.value(name).url;
        const auto path = block["path"].toString();
        const auto fingerprint = QCryptographicHash::hash((url + "\n" + path).toUtf8(),
                                                          QCryptographicHash::Sha256);
        seriesKeys[id] = id + ":" + QString::fromLatin1(fingerprint.toHex().left(20));
        const auto prior = previous.value(id);
        if (prior["source"] == name && old.sources.value(name).url == url &&
            prior["path"] == path && prior["type"] == block["type"] && prior["control"] == block["control"]) {
            if (live.contains(id))
                kept[id] = live.value(id);
            continue;
        }
        due.remove(name);
        hourDue.remove(id);
        QVariantMap row;
        if (db && remoteJson(url) && block["type"] != "http_switch")
            row = restore(id, numericCard(block));
        if (busy.contains(name))
            row["refreshing"] = true;
        if (!row.isEmpty())
            kept[id] = row;
    }
    hourDue.removeIf([this](auto it) { return !seriesKeys.contains(it.key()); });
    dockerSnapshot.clear();
    dockerDue = 0;
    live = kept;
    emit layoutChanged();
    emit updated();
    QTimer::singleShot(120, this, [this] { poll(); });
    return {};
}
void Board::refresh(QString id) {
    for (const auto &block : config.blocks) {
        if (block["id"] != id || !sampled(block))
            continue;
        const auto name = block["source"].toString();
        const auto now = clock.elapsed();
        if (busy.contains(name) || manualAfter.value(name) > now)
            return;
        manualAfter[name] = now + 2000;
        due.remove(name);
        poll(name);
        return;
    }
}

void Board::poll(QString only) {
    const auto now = clock.elapsed();
    if (now >= dockerDue && !dockerBusy)
        dockerRequest();
    QVariantMap system;
    bool started = false;
    for (const auto &name : config.sources.keys()) {
        if ((!only.isEmpty() && only != name) || commands.contains(name) || busy.contains(name) || due.value(name) > now)
            continue;
        const auto src = config.sources.value(name);
        const bool local = src.url == "builtin://system";
        bool used = false;
        for (const auto &block : config.blocks) {
            if (block["source"] != name || !sampled(block))
                continue;
            used = true;
            if (!local) {
                const auto id = block["id"].toString();
                auto row = live.value(id).toMap();
                row["refreshing"] = true;
                live[id] = row;
                started = true;
            }
        }
        // An explicit Studio lookup may inspect a saved but unused JSON source.
        // Automatic polling remains limited to sources with active cards.
        if (!used && (only != name || !remoteJson(src.url)))
            continue;
        due[name] = now + src.interval * 1000LL;
        const auto generation = ++epoch;
        busy[name] = generation;
        auto done = [this, name, generation](QVariant data, QString err) {
            receive(name, data, err, generation);
        };
        if (local) {
            if (system.isEmpty())
                system = metrics.sample();
            done(system, {});
        } else if (src.url.startsWith("systemd://")) {
            auto proc = new QProcess(this);
            connect(proc, &QProcess::finished, this, [proc, done](int code, QProcess::ExitStatus status) {
                QVariantMap fields;
                for (const auto &line : proc->readAllStandardOutput().split('\n')) {
                    const int eq = line.indexOf('=');
                    if (eq > 0)
                        fields[QString::fromLatin1(line.left(eq))] = QString::fromUtf8(line.mid(eq + 1));
                }
                const auto state = fields.value("ActiveState").toString();
                QVariantMap result{{"active", state == "active"}, {"state", state},
                                   {"pid", fields.value("MainPID").toInt()},
                                   {"restarts", fields.value("NRestarts").toInt()},
                                   {"substate", fields.value("SubState")}};
#ifdef Q_OS_LINUX
                const auto entered = fields.value("ActiveEnterTimestampMonotonic").toLongLong();
                timespec boot{};
                if (state == "active" && entered > 0 && clock_gettime(CLOCK_MONOTONIC, &boot) == 0)
                    result["uptime"] = qMax<qint64>(0, boot.tv_sec - entered / 1000000);
#endif
                const bool missing = fields.value("LoadState") == "not-found";
                done(result, missing ? "服务不存在" :
                     (code != 0 || state.isEmpty() || status != QProcess::NormalExit ? "服务不可用" : ""));
                proc->deleteLater();
            });
            connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError e) {
                if (e == QProcess::FailedToStart) {
                    done({}, "No systemctl");
                    proc->deleteLater();
                }
            });
            QTimer::singleShot(4000, proc, &QProcess::kill);
            proc->start("/usr/bin/systemctl", {"show", "--no-pager",
                "--property=ActiveState,SubState,LoadState,MainPID,NRestarts,ActiveEnterTimestampMonotonic",
                "--", src.url.mid(10)});
        } else {
            QNetworkRequest req{QUrl(src.url)};
            req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                             QNetworkRequest::ManualRedirectPolicy);
            req.setRawHeader("Accept", "application/json");
            req.setRawHeader("User-Agent", "Pulsar/0.1 (https://github.com/No-22-Github)");
            auto reply = http.get(req);
            reply->setReadBufferSize(1048577);
            connect(reply, &QNetworkReply::readyRead, reply, [reply] {
                if (reply->bytesAvailable() > 1048576) {
                    reply->setProperty("oversize", true);
                    reply->abort();
                }
            });
            QTimer::singleShot(12000, reply, &QNetworkReply::abort);
            connect(reply, &QNetworkReply::finished, this, [done, reply] {
                reply->deleteLater();
                int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                if (reply->property("oversize").toBool())
                    return done({}, "Response too large");
                if (reply->error() == QNetworkReply::OperationCanceledError)
                    return done({}, "Timeout");
                if (code && code / 100 != 2)
                    return done({}, "HTTP " + QString::number(code));
                if (reply->error() || !code)
                    return done({}, "Offline");
                auto doc = QJsonDocument::fromJson(reply->readAll());
                done(doc.toVariant(), doc.isNull() ? "Invalid JSON" : "");
            });
        }
    }
    if (started)
        emit updated();
}

QString Board::series(QString id) const {
    return seriesKeys.value(id);
}

QVariantMap Board::restore(const QString &id, bool numericOnly) const {
    QVariantMap row;
    sqlite3_stmt *s = nullptr;
    if (sqlite3_prepare_v2(db, "SELECT t,label,number FROM latest WHERE k=?", -1, &s, nullptr) != SQLITE_OK)
        return row;
    sqlite3_bind_text(s, 1, series(id).toUtf8(), -1, SQLITE_TRANSIENT);
    if (sqlite3_step(s) == SQLITE_ROW && (!numericOnly || sqlite3_column_type(s, 2) != SQLITE_NULL)) {
        row["time"] = qint64(sqlite3_column_int64(s, 0));
        if (sqlite3_column_type(s, 2) != SQLITE_NULL)
            row["number"] = sqlite3_column_double(s, 2);
        row["text"] = QString::fromUtf8(reinterpret_cast<const char *>(sqlite3_column_text(s, 1)));
        row["error"] = "";
        row["stale"] = true;
        row["refreshing"] = false;
    }
    sqlite3_finalize(s);
    return row;
}

void Board::receive(QString name, QVariant data, QString error, quint64 generation) {
    if (busy.value(name) != generation)
        return;
    busy.remove(name);
    if (!error.isEmpty())
        due[name] = qMin(due.value(name), clock.elapsed() + 60000);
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
    // Group writes for a multi-card feed into a single WAL transaction.
    const bool remote = remoteJson(config.sources.value(name).url);
    if (remote && server) {
        FieldCatalog catalog;
        if (error.isEmpty())
            catalog.visit(data);
        fieldCatalogs[name] = {{"fields", catalog.fields}, {"truncated", catalog.truncated},
                               {"error", error}, {"time", now}};
    }
    const bool transaction = db && error.isEmpty() &&
                             sqlite3_exec(db, "BEGIN", nullptr, nullptr, nullptr) == SQLITE_OK;
    sqlite3_stmt *sample = nullptr, *latest = nullptr;
    if (transaction) {
        sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO samples VALUES (?,?,?)", -1, &sample, nullptr);
        if (remote)
            sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO latest VALUES (?,?,?,?)", -1, &latest, nullptr);
    }
    auto record = [sample, now](const QString &key, double value) {
        if (!sample) return;
        sqlite3_bind_text(sample, 1, key.toUtf8(), -1, SQLITE_TRANSIENT);
        sqlite3_bind_int64(sample, 2, now);
        sqlite3_bind_double(sample, 3, value);
        sqlite3_step(sample);
        sqlite3_reset(sample);
    };
    if (sample && config.sources.value(name).url == "builtin://system") {
        QSet<QString> needed, covered;
        for (const auto &b : std::as_const(config.blocks)) {
            if (b["source"] != name || !sampled(b)) continue;
            covered.insert(b["path"].toString());
            if (b["type"] == "history") needed.unite({"cpu","memory","rx","tx"});
            if (b["type"] == "network" || b["path"] == "rx" || b["path"] == "tx")
                needed.unite({"rx","tx"});
        }
        const auto metrics = data.toMap();
        for (const auto &path : needed.subtract(covered))
            if (metrics.contains(path)) record("@" + name + ":" + path, metrics[path].toDouble());
    }
    // The journal exporter is opt-in per service. Never store its output in SQLite.
    QVariantMap journal;
    bool missing = false;
    for (const auto &b : config.blocks) {
        if (b["source"] != name || !sampled(b))
            continue;
        auto id = b["id"].toString();
        if (b["type"] == "journal" || b["type"] == "service") {
            if (journal.isEmpty()) {
                const QString unit = config.sources.value(name).url.mid(10);
                QFile tail("/run/pulsar-log-" + unit + "/tail");
                journal = {{"refreshing", false}, {"unit", unit}, {"state", data.toMap().value("state")}};
                if (tail.open(QIODevice::ReadOnly)) {
                    journal["log"] = QString::fromUtf8(tail.read(32768));
                    journal["time"] = now;
                } else {
                    journal["error"] = "未开放此服务的日志";
                }
            }
            if (b["type"] == "journal") {
                live[id] = journal;
                continue;
            }
        }
        QVariant v = data;
        for (auto part : b["path"].toString().split('.')) {
            if (v.typeId() == QMetaType::QVariantList) {
                bool ok;
                int i = part.toInt(&ok);
                v = ok ? v.toList().value(i) : QVariant();
            } else
                v = v.toMap().value(part);
        }
        auto row = live.value(id).toMap();
        row["refreshing"] = false;
        const bool controlCard = b["type"] == "http_switch" || b["type"] == "service";
        const bool boolean = v.typeId() == QMetaType::Bool;
        bool numeric = false;
        const double n = v.toDouble(&numeric);
        const bool validNumber = numeric && std::isfinite(n);
        const bool text = v.typeId() == QMetaType::QString && !v.toString().trimmed().isEmpty();
        if (!error.isEmpty() || v.isNull() || (numeric && !validNumber) ||
            (numericCard(b) ? !validNumber || boolean : !validNumber && !text && !boolean)) {
            row["error"] = error.isEmpty() ? "No sample" : error;
            row["stale"] = row.contains("time");
            missing = true;
        } else {
            row["stale"] = false;
            row["error"] = "";
            row["time"] = now;
            row["text"] = boolean ? (v.toBool() ? "Online" : "Offline")
                          : numeric ? QString::number(n, 'f', n == std::trunc(n) ? 0 : 1)
                                    : v.toString().left(120);
            if (validNumber && !boolean)
                row["number"] = n;
            else
                row.remove("number");
            if (latest && !controlCard) {
                sqlite3_bind_text(latest, 1, series(id).toUtf8(), -1, SQLITE_TRANSIENT);
                sqlite3_bind_int64(latest, 2, now);
                sqlite3_bind_text(latest, 3, row["text"].toString().toUtf8(), -1, SQLITE_TRANSIENT);
                if (validNumber && !boolean)
                    sqlite3_bind_double(latest, 4, n);
                else
                    sqlite3_bind_null(latest, 4);
                sqlite3_step(latest);
                sqlite3_reset(latest);
            }
            if (validNumber && !controlCard) {
                auto points = row["points"].toList();
                points.append(n);
                while (points.size() > 48)
                    points.removeFirst();
                row["points"] = points;
                record(series(id), n);
            }
        }
        if (b["type"] == "service" || b["type"] == "http_switch") {
            const bool service = b["type"] == "service";
            if (service) {
                row["service"] = data.toMap();
                row["log"] = journal.value("log");
                const QString event = error.isEmpty() ? v.toString() : error;
                const auto pid = data.toMap().value("pid").toInt();
                const QString label = pid ? event + "   ·   PID " + QString::number(pid) : event;
                if (row.value("lastEvent") != label) {
                    auto events = row.value("events").toStringList();
                    events.prepend(QDateTime::currentDateTime().toString("HH:mm:ss ") + label);
                    row["events"] = events.mid(0, 24);
                    row["lastEvent"] = label;
                }
            }
            const auto control = b["control"].toMap();
            const auto value = v.toString().trimmed();
            const auto on = service ? QString("active") : control["on_value"].toString();
            const auto off = service ? QString("inactive") : control["off_value"].toString();
            row.remove("on");
            if (error.isEmpty() && (value == on || value == off)) {
                row["on"] = value == on;
                row["text"] = value;
                row["stale"] = false;
                row["error"] = "";
            } else if (!service && error.isEmpty()) {
                row["error"] = "状态值不匹配";
            }
            if (expected.contains(id)) {
                const auto verb = expected.value(id);
                const bool target = verb != "off" && verb != "stop";
                const bool confirmed = row.contains("on") && row["on"].toBool() == target;
                if (confirmed || clock.elapsed() >= verifyUntil.value(id)) {
                    row["pending"] = false;
                    if (!confirmed) row["actionError"] = "未确认目标状态，请核对";
                    verifyUntil.remove(id);
                    expected.remove(id);
                } else {
                    due[name] = clock.elapsed() + 800;
                }
            }
        }
        if (b["type"] == "sparkline" &&
            (hourDue.value(id) <= clock.elapsed() ||
             (row["error"] == "" && row.value("hour").toList().isEmpty() && db))) {
            row["hour"] = history(id, 3600);
            hourDue[id] = clock.elapsed() + 60000;
        }
        live[id] = row;
    }
    sqlite3_finalize(sample);
    sqlite3_finalize(latest);
    if (transaction && sqlite3_exec(db, "COMMIT", nullptr, nullptr, nullptr) != SQLITE_OK)
        sqlite3_exec(db, "ROLLBACK", nullptr, nullptr, nullptr);
    if (missing && remote)
        due[name] = qMin(due.value(name), clock.elapsed() + 60000);
    emit updated();
}
QVariantList Board::history(QString id, int seconds) {
    QVariantList result;
    if (!db || seconds <= 0 || !seriesKeys.contains(id))
        return result;
    sqlite3_stmt *s = nullptr;
    if (sqlite3_prepare_v2(db, "SELECT avg(v) FROM samples WHERE k=? AND t BETWEEN ? AND ? "
                               "GROUP BY t/? ORDER BY min(t)", -1, &s, nullptr) != SQLITE_OK)
        return result;
    const auto now = QDateTime::currentSecsSinceEpoch();
    sqlite3_bind_text(s, 1, series(id).toUtf8(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_int64(s, 2, now - seconds);
    sqlite3_bind_int64(s, 3, now);
    sqlite3_bind_int(s, 4, qMax(1, seconds / 240));
    while (sqlite3_step(s) == SQLITE_ROW)
        result.append(sqlite3_column_double(s, 0));
    sqlite3_finalize(s);
    return result;
}
