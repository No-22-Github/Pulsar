#include "Board.h"
#include <QDateTime>

// Preserve extrema and threshold crossings even when an entire peak is
// shorter than one graph bucket. Counts refer to samples, not incidents.
QVariantMap Board::timeline(QString id, int seconds) {
    if (!db || (seconds != 300 && seconds != 3600 && seconds != 86400))
        return {};

    int interval = 0;
    QVariantMap limits;
    for (const auto &b : std::as_const(config.blocks)) {
        if (b["id"] != id)
            continue;
        interval = b["interval"].toInt();
        limits = b["limits"].toMap();
        break;
    }
    if (!interval || !seriesKeys.contains(id))
        return {};
    return readTimeline(series(id), seconds, interval, limits);
}

// Composite widgets can inspect another local field without creating a visible card.
QVariantMap Board::metricTimeline(QString id, QString path, int seconds) {
    if (!db || (seconds != 300 && seconds != 3600 && seconds != 86400))
        return {};
    for (const auto &b : std::as_const(config.blocks)) {
        if (b["id"] != id) continue;
        if (!b["system"].toBool() || path == b["path"]) return timeline(id, seconds);
        if (!QStringList{"cpu","memory","rx","tx"}.contains(path)) return {};
        for (const auto &other : std::as_const(config.blocks))
            if (other["source"] == b["source"] && other["path"] == path && seriesKeys.contains(other["id"].toString()))
                return timeline(other["id"].toString(), seconds);
        return readTimeline("@" + b["source"].toString() + ":" + path, seconds, b["interval"].toInt(), {});
    }
    return {};
}

QVariantMap Board::readTimeline(QString key, int seconds, int interval, QVariantMap limits) {
    const auto now = QDateTime::currentSecsSinceEpoch();
    sqlite3_stmt *s = nullptr;
    // An unbound threshold is NULL and never matches the comparison.
    if (sqlite3_prepare_v2(db,
                           "SELECT max(t),avg(v),min(v),max(v),count(*),sum(v<?5),sum(v>?6),"
                           "max(CASE WHEN v<?5 OR v>?6 THEN t END) FROM samples "
                           "WHERE k=?1 AND t>=?2 AND t<=?3 GROUP BY t/?4 ORDER BY min(t)",
                           -1, &s, nullptr) != SQLITE_OK)
        return {};
    const int step = qMax(1, seconds / 240);
    sqlite3_bind_text(s, 1, key.toUtf8(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_int64(s, 2, now - seconds);
    sqlite3_bind_int64(s, 3, now);
    sqlite3_bind_int(s, 4, step);
    if (limits.contains("alert_below"))
        sqlite3_bind_double(s, 5, limits["alert_below"].toDouble());
    if (limits.contains("alert_above"))
        sqlite3_bind_double(s, 6, limits["alert_above"].toDouble());
    QVariantList times, values, lows, highs, counts;
    double lo = 0, hi = 0, sum = 0;
    int count = 0, below = 0, above = 0;
    qint64 lastAlert = 0;
    while (sqlite3_step(s) == SQLITE_ROW) {
        double avg = sqlite3_column_double(s, 1), min = sqlite3_column_double(s, 2),
               max = sqlite3_column_double(s, 3);
        int n = sqlite3_column_int(s, 4);
        times.append(sqlite3_column_int64(s, 0));
        values.append(avg);
        lows.append(min);
        highs.append(max);
        counts.append(n);
        lo = count ? qMin(lo, min) : min;
        hi = count ? qMax(hi, max) : max;
        count += n;
        sum += avg * n;
        below += sqlite3_column_int(s, 5);
        above += sqlite3_column_int(s, 6);
        if (sqlite3_column_type(s, 7) != SQLITE_NULL)
            lastAlert = sqlite3_column_int64(s, 7);
    }
    sqlite3_finalize(s);
    return {{"start", now - seconds},
            {"end", now},
            {"gap", qMax(3 * interval, 2 * step)},
            {"step", step},
            {"times", times},
            {"values", values},
            {"lows", lows},
            {"highs", highs},
            {"counts", counts},
            {"limits", limits},
            {"below", below},
            {"above", above},
            {"lastAlert", lastAlert},
            {"count", count},
            {"min", lo},
            {"max", hi},
            {"mean", count ? sum / count : 0.}};
}
