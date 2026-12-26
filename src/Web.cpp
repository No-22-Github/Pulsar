#include "GridDefaults.h"
#include "FrameStats.h"
#include <QCryptographicHash>
#include "Board.h"
#include <QDesktopServices>
#include <QDateTime>
#include <QHttpServer>
#include <QTcpServer>
#include <QFile>
#include <QSaveFile>
#include <QUrlQuery>
#include <QJsonArray>
#include <QUuid>
#include <QBuffer>
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QImageReader>
#include <QWindow>
#include <QJsonObject>

void Board::openWeb() {
    if (web.isEmpty())
        studio();
    if (!web.isEmpty())
        QDesktopServices::openUrl(QUrl(web));
}

void Board::studio(int port) {
    if (server) {
        QFile::remove(file + ".studio");
        server->deleteLater();
        server = nullptr;
        fieldCatalogs.clear();
        web.clear();
        report({});
        return;
    }
    auto api = new QHttpServer(this);
    auto tcp = new QTcpServer(api);
    if (!tcp->listen(QHostAddress::LocalHost, port) || !api->bind(tcp)) {
        api->deleteLater();
        return report("Cannot bind localhost port");
    }
    server = api;
    auto host = "127.0.0.1:" + QByteArray::number(tcp->serverPort());
    auto token = QUuid::createUuid().toByteArray(QUuid::Id128);
    using Req = QHttpServerRequest;
    using Res = QHttpServerResponse;
    using Code = Res::StatusCode;
    auto asset = [api](QString route, QString path, QByteArray mime) {
        api->route(route, Req::Method::Get, [path, mime] {
            QFile f(":/web/" + path);
            if (!f.open(QIODevice::ReadOnly))
                return Res(Code::NotFound);
            Res response(mime, f.readAll());
            auto h = response.headers();
            h.append("X-Frame-Options", "DENY");
            h.append("Referrer-Policy", "no-referrer");
            h.append("Cache-Control", "no-store");
            h.append("Content-Security-Policy", "default-src 'self'; style-src 'self' 'unsafe-inline'; "
                                                "object-src 'none'; base-uri 'none'");
            response.setHeaders(h);
            return response;
        });
    };
    asset("/", "index.html", "text/html; charset=utf-8");
    asset("/studio.js", "studio.js", "text/javascript");
    asset("/studio.css", "studio.css", "text/css");
    auto allowed = [host, token](const Req &r) {
        return r.value("Host") == host && r.value("Authorization") == "Bearer " + token &&
               (r.value("Origin").isEmpty() || r.value("Origin") == "http://" + host);
    };
    api->route("/wallpaper", Req::Method::Post, [this, allowed](const Req &r) -> Res {
        if (!allowed(r))
            return Code::Forbidden;
        auto bytes = r.body();
        if (bytes.size() > 8 * 1024 * 1024)
            return Code::BadRequest;
        QBuffer buffer(&bytes);
        buffer.open(QIODevice::ReadOnly);
        QImageReader reader(&buffer);
        const auto format = reader.format();
        if (format != "jpeg" && format != "png")
            return Code::BadRequest;
        auto size = reader.size();
        if (size.isEmpty() || size.width() > 8192 || size.height() > 8192 ||
            qint64(size.width()) * size.height() > 24000000)
            return Code::BadRequest;
        reader.setAutoTransform(true);
        if (size.width() > 2560 || size.height() > 2560)
            reader.setScaledSize(size.scaled(2560, 2560, Qt::KeepAspectRatio));
        auto image = reader.read();
        if (image.isNull())
            return Code::BadRequest;
        auto dir = QFileInfo(file).absoluteDir();
        if (!dir.mkpath("wallpapers"))
            return Code::InternalServerError;
        auto path = dir.filePath(
            "wallpapers/" + QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex() + ".png");
        QSaveFile output(path);
        if (!output.open(QIODevice::WriteOnly) ||
            !output.setPermissions(QFile::ReadOwner | QFile::WriteOwner) || !image.save(&output, "PNG") ||
            !output.commit())
            return Code::InternalServerError;
        return Res(QJsonObject{{"path", path}});
    });
    api->route("/api", Req::Method::Get | Req::Method::Post, [this, allowed](const Req &r) -> Res {
        if (!allowed(r))
            return Code::Forbidden;
        auto revision = [this] {
            return QCryptographicHash::hash(raw, QCryptographicHash::Sha256).toHex();
        };
        QUrlQuery query(r.url());
        if (query.hasQueryItem("fields")) {
            // No URL or arbitrary headers are accepted. Resolve a persisted
            // source by name and reuse its normal bounded, non-redirecting GET.
            if (r.value("X-Revision") != revision())
                return Code::Conflict;
            const auto name = query.queryItemValue("fields");
            const auto source = config.sources.constFind(name);
            if (source == config.sources.cend() ||
                (!source->url.startsWith("https://", Qt::CaseInsensitive) &&
                 !source->url.startsWith("http://", Qt::CaseInsensitive)))
                return Code::NotFound;
            if (!r.body().isEmpty() || query.queryItems().size() != 1)
                return Code::BadRequest;
            const auto now = clock.elapsed();
            if (r.method() == Req::Method::Post && !busy.contains(name) &&
                manualAfter.value(name) <= now) {
                manualAfter[name] = now + 2000;
                due.remove(name);
                poll(name);
            }
            auto result = QJsonObject::fromVariantMap(fieldCatalogs.value(name));
            result["pending"] = busy.contains(name);
            Res response(result);
            auto headers = response.headers();
            headers.append("Cache-Control", "no-store");
            response.setHeaders(headers);
            return response;
        }
        if (r.method() == Req::Method::Post) {
            if (r.value("X-Revision") != revision())
                return Res("text/plain", QByteArray("Dashboard changed. Reload before saving."),
                           Code::Conflict);
            if (query.hasQueryItem("control")) {
                if (query.queryItems().size() != 1 || r.body().size() > 12)
                    return Code::BadRequest;
                const auto error = control(query.queryItemValue("control"), QString::fromUtf8(r.body()));
                if (!error.isEmpty())
                    return Res("text/plain", error.toUtf8(), Code::BadRequest);
                return Res(QJsonObject{{"values", QJsonObject::fromVariantMap(live)}});
            }
            if (query.hasQueryItem("refresh")) {
                auto id = query.queryItemValue("refresh");
                bool known = false;
                for (const auto &card : std::as_const(config.blocks))
                    if (card["id"] == id)
                        known = true;
                if (!known)
                    return Code::NotFound;
                refresh(id);
                return Res(QJsonObject{{"values", QJsonObject::fromVariantMap(live)}});
            }
            if (query.hasQueryItem("validate")) {
                Config draft;
                const auto issue = draft.parse(r.body());
                if (!issue.isEmpty())
                    return Res("text/plain", issue.toUtf8(), Code::BadRequest);
                return Res(QJsonObject{{"valid", true}});
            }
            auto error = apply(r.body(), true);
            if (!error.isEmpty())
                return Res("text/plain", error.toUtf8(), Code::BadRequest);
            report({});
        }
        QJsonObject body{{"revision", QString::fromLatin1(revision())},
                         {"values", QJsonObject::fromVariantMap(live)}};
        body.insert("frames", QJsonObject::fromVariantMap(FrameStats::instance().snapshot()));
        body.insert("video", QJsonObject::fromVariantMap(qApp->property("videoPaper").toMap()));
        if (r.method() == Req::Method::Post || !query.hasQueryItem("live")) {
            QJsonObject catalog;
            for (auto it = plugins.cbegin(); it != plugins.cend(); ++it) {
                auto meta = it.value().toMap();
                meta.remove("url");
                meta.remove("detail");
                catalog.insert(it.key(), QJsonObject::fromVariantMap(meta));
            }
            body.insert("plugins", catalog);
            body.insert("config", QString::fromUtf8(raw));
            body.insert("preferences", QJsonObject::fromVariantMap(preferences));
            body.insert("fonts", QJsonArray::fromStringList(QFontDatabase::families()));
        }
        for (auto w : QGuiApplication::topLevelWindows()) {
            if (!w->isVisible() || w->type() != Qt::Window || !w->property("studioBattery").isValid())
                continue;
            const auto now = QDateTime::currentDateTime();
            body.insert("device", QJsonObject{
                {"wallMillis", double(now.toMSecsSinceEpoch() + now.offsetFromUtc() * 1000LL)},
                {"battery", w->property("studioBattery").toInt()},
                {"powered", w->property("studioPowered").toBool()},
                {"paused", w->property("studioPaused").toBool()},
                {"phase", w->property("ambientPhase").toDouble()}});
            auto native = physicalPixels(w->size(), w->devicePixelRatio(),
                                         qApp->property("standalone").toBool());
            body.insert("screen", QJsonObject{{"width", w->width()},
                                              {"height", w->height()},
                                              {"physicalWidth", native.width()},
                                              {"physicalHeight", native.height()}});
            break;
        }
        if (query.hasQueryItem("history")) {
            int seconds = query.queryItemValue("seconds").toInt();
            if (seconds != 300 && seconds != 3600 && seconds != 86400)
                return Code::BadRequest;
            auto seriesData = timeline(query.queryItemValue("history"), seconds);
            body.insert("timeline", QJsonObject::fromVariantMap(seriesData));
            body.insert("points", QJsonArray::fromVariantList(seriesData["values"].toList()));
        }
        Res response(body);
        auto h = response.headers();
        h.append("Cache-Control", "no-store");
        response.setHeaders(h);
        return response;
    });
    auto link = "http://" + host + "/#" + token;
    QSaveFile auth(file + ".studio");
    if (!auth.open(QIODevice::WriteOnly) || !auth.setPermissions(QFile::ReadOwner | QFile::WriteOwner) ||
        auth.write(link) != link.size() || !auth.commit()) {
        api->deleteLater();
        server = nullptr;
        return report("Cannot write private Studio link");
    }
    web = link;
    report({});
}
