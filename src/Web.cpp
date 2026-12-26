#include <QCryptographicHash>
#include "Board.h"
#include <QDesktopServices>
#include <QHttpServer>
#include <QTcpServer>
#include <QFile>
#include <QUuid>
#include <QJsonObject>

void Board::openWeb() {
    if (web.isEmpty())
        studio();
    if (!web.isEmpty())
        QDesktopServices::openUrl(QUrl(web));
}

void Board::studio(int port) {
    if (server) {
        server->deleteLater();
        server = nullptr;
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
    api->route("/", Req::Method::Get, [] {
        QFile f(":/web/index.html");
        f.open(QIODevice::ReadOnly);
        Res response("text/html; charset=utf-8", f.readAll());
        auto h = response.headers();
        h.append("X-Frame-Options", "DENY");
        h.append("Referrer-Policy", "no-referrer");
        response.setHeaders(h);
        return response;
    });
    api->route("/api", Req::Method::Get | Req::Method::Post, [this, host, token](const Req &r) -> Res {
        if (r.value("Host") != host || r.value("Authorization") != "Bearer " + token ||
            (!r.value("Origin").isEmpty() && r.value("Origin") != "http://" + host))
            return Code::Forbidden;
        auto revision = [this] {
            return QCryptographicHash::hash(raw, QCryptographicHash::Sha256).toHex();
        };
        if (r.method() == Req::Method::Post) {
            if (r.value("X-Revision") != revision())
                return Res("text/plain", QByteArray("Dashboard changed. Reload before saving."),
                           Code::Conflict);
            auto error = apply(r.body(), true);
            if (!error.isEmpty())
                return Res("text/plain", error.toUtf8(), Code::BadRequest);
            report({});
        }
        Res response(QJsonObject{{"revision", QString::fromLatin1(revision())},
                                 {"config", QString::fromUtf8(raw)},
                                 {"values", QJsonObject::fromVariantMap(live)}});
        auto h = response.headers();
        h.append("Cache-Control", "no-store");
        response.setHeaders(h);
        return response;
    });
    web = "http://" + host + "/#" + token;
    report({});
}
