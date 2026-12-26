#pragma once
#include "../src/Board.h"
#include <QHttpServer>
#include <QTcpServer>
#include <QTemporaryDir>
#include <QtTest>

// Exercise the actual HTTP, persistence and config reload paths without external APIs.
static void checkBoardData() {
    auto check = [](bool ok, const char *name) {
        if (!ok)
            qFatal("Failed board data: %s", name);
    };
    QTemporaryDir dir;
    QHttpServer mock;
    auto socket = new QTcpServer(&mock);
    check(dir.isValid() && socket->listen(QHostAddress::LocalHost, 0) && mock.bind(socket), "fixture");
    int calls = 0;
    QByteArray response = R"({"items":[42.125,"Sunny"]})";
    mock.route("/data", [&] {
        ++calls;
        return response;
    });
    const auto cfg = QByteArray(R"(
[[source]]
name="feed"
url="http://127.0.0.1:PORT/data"
interval=3600
[[block]]
id="temp"
type="sparkline"
source="feed"
title="Temperature"
path="items.0"
[[block]]
id="weather"
source="feed"
title="Condition"
path="items.1"
)").replace("PORT", QByteArray::number(socket->serverPort()));
    const auto file = dir.filePath("test.toml");
    auto wait = [&](Board &board, int expected) {
        check(QTest::qWaitFor([&] {
            return calls == expected && !board.values()["temp"].toMap()["refreshing"].toBool();
        }, 3000), "HTTP completion");
    };
    QVariant time;
    {
        Board board(file);
        check(board.apply(cfg, false).isEmpty(), "config");
        wait(board, 1);
        auto row = board.values()["temp"].toMap();
        time = row["time"];
        check(time.toLongLong() > 0 && !row["stale"].toBool() && row["number"] == 42.125 &&
              row["hour"].toList() == QVariantList{42.125}, "raw value and first hour");
        response = "invalid";
        board.refresh("weather");
        check(board.values()["temp"].toMap()["refreshing"].toBool(), "shared request");
        board.refresh("temp");
        wait(board, 2);
        board.refresh("weather");
        check(!board.values()["temp"].toMap()["refreshing"].toBool(), "manual cooldown");
        row = board.values()["temp"].toMap();
        check(row["stale"].toBool() && row["time"] == time && row["error"] == "Invalid JSON" &&
              row["points"].toList() == QVariantList{42.125}, "preserve last good sample");
    }
    {
        Board board(file);
        response = R"({"items":["oops",null]})";
        check(board.apply(cfg, false).isEmpty(), "restart");
        auto row = board.values()["temp"].toMap();
        check(row["time"] == time && row["stale"].toBool() && row["number"] == 42.125 &&
              board.values()["weather"].toMap()["text"] == "Sunny", "persistent last good values");
        wait(board, 3);
        row = board.values()["temp"].toMap();
        check(row["error"] == "No sample" && row["time"] == time && row["stale"].toBool() &&
              board.timeline("temp", 3600)["count"] == 1, "no invalid samples in history");
        response = R"({"items":[0, "Cloudy"]})";
        board.refresh("temp");
        wait(board, 4);
        row = board.values()["temp"].toMap();
        check(!row["stale"].toBool() && row["error"] == "" && row["number"] == 0.0, "recovery");
        check(board.apply(QByteArray(cfg).replace("items.0", "items.2"), false).isEmpty() &&
              !board.values()["temp"].toMap().contains("time") && board.history("temp", 3600).isEmpty(),
              "JSON path isolation");
        check(board.apply(QByteArray(cfg).replace("/data", "/other"), false).isEmpty() &&
              !board.values()["weather"].toMap().contains("text") && board.history("temp", 3600).isEmpty(),
              "URL isolation");
    }
    qInfo() << "PASS JSON retention, manual refresh, recovery and source isolation";
}
