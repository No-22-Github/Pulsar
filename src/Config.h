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
    int pages = 1;
    QString backend, framebuffer, touch;
    QMap<QString, Source> sources;
    QList<QVariantMap> blocks;
    QString parse(const QByteArray &data);
};
QByteArray editConfig(const QByteArray &, const QString &, const QVariantMap &);
