#include "BoardData.h"
#include <QtTest>
#include <QQuickItem>
#include <functional>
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
    // QML delegates live in the visual tree, which differs from QObject ownership.
    auto findItem = [&](const QString &key, QQuickItem *scope = nullptr) {
        std::function<QQuickItem *(QQuickItem *)> find = [&](QQuickItem *item) -> QQuickItem * {
            if (!item->isVisible())
                return nullptr;
            if (item->objectName() == key || item->property("text").toString() == key)
                return item;
            for (auto child : item->childItems())
                if (auto result = find(child))
                    return result;
            return nullptr;
        };
        auto item = find(scope ? scope : w->contentItem());
        if (!item)
            qFatal("Missing visible item %s", qPrintable(key));
        return item;
    };
    auto click = [&](const QString &name, QQuickItem *scope = nullptr, int settleMs = 130) {
        auto item = findItem(name, scope);
        auto pt = item->mapToScene(item->boundingRect().center()).toPoint();
        if (!QRect(QPoint(), w->size()).contains(pt))
            qFatal("Item %s outside viewport", qPrintable(name));
        QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, pt);
        QTest::qWait(55);
        QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, pt);
        QTest::qWait(settleMs);
    };
    auto drawerEntry = [&](const QString &name) {
        check(w->property("drawerVisible").toBool(), "drawer opened");
        click(name, findItem("drawerList"), 540);
        check(!w->property("drawerVisible").toBool(), "drawer closed after selection");
    };
    w->resize(448, 850);
    wait();
    tap(28, 40);
    shot("drawer");
    drawerEntry("Settings");
    shot("original-settings");
    check(depth() == 2, "Orbital settings");
    click("终端、软键盘、顶栏与 OLED", nullptr, 540);
    check(depth() == 3 && findItem("inputSettings"), "input settings");
    shot("input-settings");
    for (const auto key : {"terminal_portrait", "key_previews", "compact_keyboard", "fast_repeat",
                           "show_time", "show_date", "show_battery", "show_page_title"}) {
        const auto before = b.display().value(key).toBool();
        click(key);
        check(b.display().value(key).toBool() != before && findItem(key)->property("checked").toBool() != before,
              key);
        click(key);
        check(b.display().value(key).toBool() == before, "switch restored");
    }
    tap(28, 27);
    check(depth() == 2, "back to settings");
    click("Boards & Display", nullptr, 540);
    shot("boards-settings");
    check(depth() == 2, "board settings");
    tap(38, 38);

    shot("boards");
    auto initial = b.raw;
    check(!b.apply("[display]\nvideo_wallpaper='https://example.com/test.mp4'", true).isEmpty() &&
          b.raw == initial, "reject remote video");
    check(!b.apply("[display]\nidle_dim_seconds=120\nidle_black_seconds=60", true).isEmpty() &&
          b.raw == initial, "reject blackout before dim");
    check(!qApp->property("videoPaper").toMap().value("supported").toBool(), "disable video on software backend");
    b.edit("display", {{"idle_black_seconds", 600}});
    w->setProperty("blacked", true);
    tap(28, 40);
    check(!w->property("blacked").toBool() && !w->property("drawerVisible").toBool(),
          "wake tap does not open drawer");
    check(b.apply(initial, true).isEmpty(), "restore display after idle checks");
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
    click("Done");
    check(!w->property("editing").toBool(), "finish editing");
    if (b.terminal) {
        tap(28, 40);
        drawerEntry("Terminal");
        shot("shell");
        auto first = b.currentShell();
        check(depth() == 2 && first && first->property("running").toBool(), "PTY from drawer");
        const auto originalWidth = findItem("shellTab0")->width();
        click("newShell");
        auto second = b.currentShell();
        check(second && second != first && b.terminalSessions().size() == 2, "new terminal tab");
        auto stableTabs = [&] {
            return originalWidth > 0 && findItem("shellTab0")->width() == originalWidth &&
                   findItem("shellTab1")->width() == originalWidth;
        };
        check(stableTabs(), "tab widths stable on creation");
        click("shellTab0");
        check(b.currentShell() == first && stableTabs(), "stable tab widths when switching left");
        click("shellTab1");
        check(b.currentShell() == second && stableTabs(), "stable tab widths when switching right");
        shot("tabs");
        click("closeShell");
        click("cancelCloseShell");
        check(b.currentShell() == second && stableTabs(), "cancel tab close");
        click("closeShell");
        click("confirmCloseShell");
        check(b.currentShell() == first && b.terminalSessions().size() == 1, "close active terminal tab");
        tap(32, 32);
        check(depth() == 1, "back from terminal");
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
    auto pages = w->findChild<QObject *>("dashboardPages");
    check(pages != nullptr, "dashboard pager");
    auto pull = [&](int from, int to) {
        QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, {from, 160});
        for (int step = 1; step <= 12; ++step) {
            QTest::mouseMove(w, {from + (to - from) * step / 12, 160}, 10);
            QTest::qWait(10);
        }
        QTest::qWait(18);
    };
    auto release = [&](int x) {
        QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, {x, 160});
        QTest::qWait(340);
    };
    pull(390, 100);
    const auto edge = pages->property("pull").toDouble();
    check(edge < -1 && edge >= -74, "resisted last-page overscroll");
    release(100);
    check(qAbs(pages->property("pull").toDouble()) < .1 && w->property("page") == 2,
          "edge returns without turning");
    pull(100, 260);
    QTest::qWait(150);
    release(260);
    check(w->property("page") == 2, "pause before release cancels quick swipe");
    pull(100, 260);
    release(260);
    check(w->property("page") == 1, "short fast swipe");
    pull(340, 180);
    release(180);
    check(w->property("page") == 2, "short reverse swipe");
    b.edit("display", {{"rotation", 90}, {"theme", "liquid"}});
    wait();
    shot("rotate");
    // The Qt overlay is outside the rotated board. Test the physical top edge.
    auto landscapeTap = [&](int x, int y) { tap(w->width()-y, x); };
    auto wobbleSwipe = [&](int start, int end) {
        const int x = w->width()-135;
        QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, {x, start});
        for(int i=1; i<=5; ++i)
            QTest::mouseMove(w, {x-8*i, start}, 12);
        for(int i=1; i<=22; ++i)
            QTest::mouseMove(w, {x-40+i, start+(end-start)*i/22}, 12);
        QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, {x-18,end});
        QTest::qWait(350);
    };
    b.edit("display", {{"cutout_inset", 44}});
    wait();
    check(qAbs(pages->property("width").toDouble() - w->height()) < 1, "landscape pager reaches both edges with cutout");
    wobbleSwipe(140,710);
    check(w->property("page") == 1, "landscape swipe after initial vertical jitter");
    wobbleSwipe(710,140);
    check(w->property("page") == 2, "reverse landscape swipe after vertical jitter");
    b.edit("display", {{"cutout_inset", 0}});
    wait();
    landscapeTap(28,36);
    check(w->property("drawerVisible").toBool(), "landscape drawer");
    shot("landscape-drawer");
    auto menu = w->findChild<QObject *>("drawerList");
    check(menu != nullptr, "drawer menu");
    const int menuX = w->width()-100;
    QTest::mousePress(w, Qt::LeftButton, Qt::NoModifier, {menuX,155});
    for (int i=1; i<=12; ++i)
        QTest::mouseMove(w, {menuX-i*8,155}, 12);
    QTest::qWait(30);
    check(menu->property("pull").toDouble() > 1, "drawer resisted drag");
    QTest::mouseRelease(w, Qt::LeftButton, Qt::NoModifier, {menuX-96,155});
    QTest::qWait(350);
    check(qAbs(menu->property("pull").toDouble()) < .1 && w->property("drawerVisible").toBool(),
          "drawer springs back without activating a menu entry");
    // The visible spring can finish before ListView releases its flick grab.
    check(QTest::qWaitFor([&] { return !menu->property("moving").toBool(); }, 500),
          "drawer overscroll finished");
    if (b.terminal) {
        drawerEntry("Terminal");
        shot("terminal-portrait");
        check(w->property("inTerminal").toBool() && w->property("viewAngle").toInt()==0,
              "terminal portrait override");
        tap(28,24);
        check(w->property("viewAngle").toInt()==90 && b.display()["angle"].toInt()==90,
              "restore dashboard orientation");
    } else {
        landscapeTap(520, 120);
    }
    check(w->property("visiblePage").toInt()==2,"landscape keeps second page");
    for(int angle : {0,90,270,0,90}) {
        b.edit("display", {{"rotation",angle}});
        wait();
        check(w->property("visiblePage").toInt()==2 && w->property("page").toInt()==2,"rotation keeps page aligned");
    }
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
    b.edit("resize", {{"id","cpu"},{"span_col",3},{"span_row",5}});
    b.edit("place", {{"id","cpu"},{"row",1},{"col",2}});
    b.reload();
    const auto cpu = b.cards().first().toMap();
    check(cpu["col"]==2 && cpu["row"]==1 && cpu["span_col"]==3 && cpu["span_row"]==5, "grid persistence");
    auto pinned = b.raw;
    b.edit("place", {{"id","ram"},{"row",5},{"col",4}});
    check(!b.message().isEmpty() && b.raw==pinned,"reject overlapping pinned cards");
    b.edit("place", {{"id","cpu"},{"row",1},{"col",7}});
    check(!b.message().isEmpty() && b.raw==pinned,"reject grid overflow");
    b.edit("place", {{"id","ram"},{"row",1},{"col",5}});
    wait();
    check(b.message().isEmpty(),"adjacent grid cards");
    shot("grid");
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
    const auto trend = b.timeline("test-a",300);
    check(trend["count"].toInt()==1 && trend["min"].toDouble()==42 &&
          trend["max"].toDouble()==42 && trend["values"].toList().size()==1, "timestamped history");
    check(b.plugins.contains("plugin:chart") && b.plugins.contains("plugin:docker"), "discover card plugins");
    QByteArray cards = R"(
[[source]]
name="device"
url="builtin://system"
interval=1
[[block]]
id="plot"
source="device"
title="Load"
path="cpu"
type="plugin:chart"
plot="bar"
[[block]]
id="containers"
source="device"
title="Containers"
path="docker"
type="plugin:docker"
)";
    check(!b.apply(QByteArray(cards).replace("bar", "invalid"), false).isEmpty(), "reject invalid plot");
    check(b.apply(cards, false).isEmpty(), "apply card plugins");
    wait();
    check(findItem("pluginPlot")->width() > 0, "render live plot");
    click("dockerSummary", nullptr, 540);
    check(findItem("dockerDetail")->width() > 0, "open Docker details");
    checkBoardData();
    return 0;
}
