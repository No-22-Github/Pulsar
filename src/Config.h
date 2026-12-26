#pragma once
#include <QMap>
#include <QVariant>
struct Source {
    QString url;
    int interval;
};
struct Config {
    int angle = 0;
    double scale = 1;
    bool fullscreen = false;
    QString theme, wallpaper;
    QVariantMap appearance;
    int pages = 1, columns = 8;
    bool legacy = false;
    QString backend, framebuffer, touch;
    QMap<QString, Source> sources;
    QList<QVariantMap> blocks;
    QString parse(const QByteArray &data);
};
QByteArray editConfig(const QByteArray &, const QString &, const QVariantMap &);
