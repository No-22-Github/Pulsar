#include "Board.h"
#include <QNetworkReply>
#include <QProcess>
#include <QTimer>
#include <unistd.h>

// Only committed card IDs and fixed verbs cross the Studio/QML boundary.
QString Board::control(QString id, QString verb) {
    QVariantMap block;
    for (const auto &item : std::as_const(config.blocks))
        if (item["id"] == id) block = item;
    const bool service = block["type"] == "service";
    const bool api = block["type"] == "http_switch";
    if (!(service && QStringList{"start", "stop", "restart"}.contains(verb)) &&
        !(api && (verb == "on" || verb == "off")))
        return "不支持的控制操作";
    const auto name = block["source"].toString();
    const auto settings = block["control"].toMap();
    const auto unit = settings.value("unit").toString();
    if (service && geteuid() == 0) {
        const auto units = qEnvironmentVariable("PULSAR_SYSTEMD_UNITS").split(',');
        if (!units.contains(unit) && !units.contains("*"))
            return "请在 root 服务配置中明确授权 " + unit;
    }
    auto row = live.value(id).toMap();
    for (const auto &other : std::as_const(config.blocks))
        if (other["source"] == name && expected.contains(other["id"].toString()))
            return "正在确认控制结果";
    if (commands.contains(name))
        return "控制请求正在执行";
    if (api && (!row.contains("on") || row["stale"].toBool() || !row["error"].toString().isEmpty()))
        return "请先确认开关当前状态";
    if (api && row["on"].toBool() == (verb == "on"))
        return "状态已变化，请刷新";
    commands.insert(name);
    busy.remove(name); // Invalidate pre-command GETs, even if they finish late.
    row["pending"] = true;
    row["refreshing"] = false;
    row.remove("actionError");
    live[id] = row;
    emit updated();

    auto done = [this, name, id, verb](QString problem) {
        auto row = live.value(id).toMap();
        if (problem.isEmpty()) {
            expected[id] = verb;
            verifyUntil[id] = clock.elapsed() + 6000;
        } else {
            row["actionError"] = problem;
            row["pending"] = false;
            live[id] = row;
        }
        commands.remove(name);
        due.remove(name);
        poll(name);
    };
    if (service) {
        auto proc = new QProcess(this);
        proc->setStandardOutputFile(QProcess::nullDevice());
        connect(proc, &QProcess::finished, this, [proc, done](int code, QProcess::ExitStatus status) {
            const auto detail = proc->readAllStandardError();
            proc->deleteLater();
            if (status != QProcess::NormalExit)
                return done("操作超时或中断，请核对服务状态");
            if (code == 0) return done({});
            done(detail.contains("not found") ? "找不到该服务" : "操作失败，请检查服务日志和 polkit 授权");
        });
        connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) {
                proc->deleteLater();
                done("systemctl 不可用");
            }
        });
        QTimer::singleShot(15000, proc, &QProcess::kill);
        proc->start("/usr/bin/systemctl", {"--no-ask-password", verb, "--", unit});
    } else {
        QNetworkRequest req{QUrl(settings[verb + "_url"].toString())};
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        const auto method = settings[verb + "_method"].toByteArray();
        const auto body = settings[verb + "_body"].toByteArray();
        if (!body.isEmpty()) req.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
        auto reply = method == "GET" ? http.get(req) : http.sendCustomRequest(req, method, body);
        reply->setReadBufferSize(65536);
        connect(reply, &QNetworkReply::readyRead, reply, [reply] { reply->readAll(); });
        QTimer::singleShot(10000, reply, &QNetworkReply::abort);
        connect(reply, &QNetworkReply::finished, this, [reply, done] {
            reply->deleteLater();
            const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (code && (code < 200 || code >= 300)) return done("HTTP " + QString::number(code));
            if (reply->error() || !code) return done("请求超时或连接失败，请核对实际状态");
            done({});
        });
    }
    return {};
}
