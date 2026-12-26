#include <QtTest>
#include <QHttpServer>
#include <QTcpServer>
#include <QTemporaryDir>

static int interactions(QQuickWindow *w, Board &b) {
    auto check = [&](bool ok, const char *name) {
        if (!ok)
            qFatal("Failed %s: %s", name, qPrintable(b.message()));
        qInfo() << "PASS" << name;
    };
    auto wait = [] { QTest::qWait(540); };
    auto tap = [&](int x, int y) {
        QTest::mouseClick(w, Qt::LeftButton, Qt::NoModifier, QPoint(x, y));
        wait();
    };
    auto shot = [&](QString name) { w->grabWindow().scaledToWidth(430).save(name + ".png"); };
    auto depth = [&] { return w->property("depth").toInt(); };
    w->resize(448, 850);
    wait();
    auto initial = b.raw;
    check(!b.apply("[display]\nrotation=5", true).isEmpty() && b.raw == initial, "invalid edit rejected");
    tap(90, 148);
    shot("details");
    check(depth() == 2, "open detail");
    tap(37, 40);
    check(depth() == 1, "back");
    QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, {90, 140});
    QTest::qWait(1100);
    check(w->property("editing").toBool(), "long press");
    QTest::mouseMove(w, {320, 140}, 150);
    QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, {320, 140});
    wait();
    check(b.cards().first().toMap()["id"] == "ram", "reorder");
    tap(390, 35);
    tap(418, 35);
    shot("settings");
    check(depth() == 2, "settings");
    tap(38, 40);
    if (b.terminal) {
        tap(372, 35);
        shot("shell");
        check(depth() == 2 && b.shell()->property("running").toBool(), "PTY");
        tap(32, 32);
    }
    b.edit("add", {{"id", "another"},
                   {"title", "Test"},
                   {"path", "load"},
                   {"page", 2},
                   {"color", "#FFFFFF"},
                   {"span", 1},
                   {"type", "metric"}});
    wait();
    check(b.display()["pages"] == 2, "add page");
    QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, {400, 140});
    for (int x = 380; x > 4; x -= 20)
        QTest::mouseMove(w, {x, 140}, 15);
    QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, {4, 140});
    wait();
    check(w->property("page") == 2, "swipe page");
    b.edit("display", {{"rotation", 90}, {"theme", "liquid"}});
    wait();
    shot("rotate");
    b.reload();
    check(b.display()["angle"] == 90 && b.cards().size() == 7 && b.cards().first().toMap()["id"] == "ram",
          "persistence");
    b.edit("remove", {{"id", "another"}});
    wait();
    shot("landscape");
    check(b.display()["pages"] == 1, "remove");
    b.studio(0);
    QUrl endpoint(b.web);
    QByteArray token = endpoint.fragment().toUtf8();
    endpoint.setFragment(QString());
    endpoint.setPath("/api");
    QNetworkAccessManager net;
    QByteArray revision;
    auto request = [&](bool auth, QByteArray post = {}) {
        QNetworkRequest req(endpoint);
        if (auth)
            req.setRawHeader("Authorization", "Bearer " + token);
        req.setRawHeader("X-Revision", revision);
        req.setHeader(QNetworkRequest::ContentTypeHeader, "text/plain");
        auto reply = post.isEmpty() ? net.get(req) : net.post(req, post);
        QSignalSpy signal(reply, &QNetworkReply::finished);
        signal.wait(3000);
        if (post.isEmpty() && auth)
            revision =
                QJsonDocument::fromJson(reply->readAll()).object()["revision"].toString().toLatin1();
        return reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    };
    check(request(false) == 403, "reject missing web credentials");
    check(request(true) == 200 && !revision.isEmpty(), "read board");
    check(request(true, "invalid") == 400, "reject broken TOML");
    check(request(true, initial) == 200, "apply web changes");
    check(request(true, initial) == 409, "reject stale browser");
    check(b.display()["angle"] == 0, "web restored original");
    int calls = 0;
    QHttpServer mock;
    auto socket = new QTcpServer(&mock);
    check(socket->listen(QHostAddress::LocalHost, 0) && mock.bind(socket), "local fixture");
    mock.route("/status", [&] {
        ++calls;
        return QJsonObject{{"items", QJsonArray{42, 73}}};
    });
    auto source = QString(R"(
[[source]]
name="fixture"
url="http://127.0.0.1:%1/status"
interval=60
[[block]]
id="test-a"
source="fixture"
title="First"
path="items.0"
css="background-color: #242424; border-radius: 14px;"
[[block]]
id="test-b"
source="fixture"
title="Second"
path="items.1"
)")
                      .arg(socket->serverPort());
    check(b.apply(initial + source.toUtf8(), true).isEmpty(), "apply JSON source");
    wait();
    check(calls == 1 && b.values()["test-a"].toMap()["text"] == "42" &&
              b.values()["test-b"].toMap()["text"] == "73",
          "one request, two JSON fields");
    check(b.history("test-a", 300) == QVariantList{42.0}, "SQLite sample");
    return 0;
}
