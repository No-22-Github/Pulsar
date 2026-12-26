#include "Board.h"
#include <QLocalSocket>
#include <QJsonDocument>
#include <QDateTime>

void Board::dockerRequest(QString action, QString container) {
    if (dockerBusy) {
        if (action != "list") report("Docker 正在刷新，请稍后重试");
        return;
    }
    const auto publish = [this](const QVariantMap &row) {
        for (const auto &b : config.blocks)
            if (b["type"] == "plugin:docker") live[b["id"].toString()] = row;
        emit updated();
    };
    const auto enabled = [this]() {
        for (const auto &b : config.blocks)
            if (b["type"] == "plugin:docker") return true;
        return false;
    };
    dockerDue = clock.elapsed() + 10000;
    if (!enabled()) return;
    dockerBusy = true;
    auto socket = new QLocalSocket(this);
    socket->setReadBufferSize(131073);
    auto finish = [this, socket, enabled, publish](QVariantMap row) {
        if (socket->property("finished").toBool()) return;
        socket->setProperty("finished", true);
        socket->deleteLater();
        dockerBusy = false;
        if (!enabled()) return;
        if (!row.contains("containers")) {
            auto error = row.value("error", "Docker 采集服务不可用");
            row = dockerSnapshot;
            row["error"] = error;
            row["stale"] = row.contains("time");
        } else {
            row["time"] = QDateTime::currentSecsSinceEpoch();
        }
        row["pending"] = false;
        dockerSnapshot = row;
        publish(row);
    };
    connect(socket, &QLocalSocket::connected, this, [=]() {
        socket->write(QJsonDocument::fromVariant(QVariantMap{{"action", action}, {"name", container}})
                      .toJson(QJsonDocument::Compact) + '\n');
    });
    connect(socket, &QLocalSocket::readyRead, this, [=]() {
        if (socket->canReadLine())
            finish(QJsonDocument::fromJson(socket->readLine()).toVariant().toMap());
    });
    connect(socket, &QLocalSocket::errorOccurred, this, [=]() { finish({}); });
    QTimer::singleShot(27000, socket, [=]() { finish({{"error","Docker 请求超时"}}); });
    if (action == "list" && !dockerSnapshot.isEmpty()) {
        auto row = dockerSnapshot;
        row["refreshing"] = true;
        publish(row);
    }
    if (action != "list") {
        auto row = dockerSnapshot;
        row["pending"] = true;
        publish(row);
    }
    socket->connectToServer("/run/pulsar-docker/api.sock");
}
