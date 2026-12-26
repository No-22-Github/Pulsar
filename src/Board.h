#pragma once
#include "Config.h"
#include <QNetworkAccessManager>
#include <QElapsedTimer>
#include <QSet>
#include <QTimer>
#include <sqlite3.h>

class Metrics {
    QMap<int, QPair<quint64, quint64>> last;
    quint64 total = 0, idle = 0, rx = 0, tx = 0;
    QElapsedTimer elapsed;

  public:
    QVariantMap sample();
};

class Board : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList cards READ cards NOTIFY layoutChanged)
    Q_PROPERTY(QVariantMap display READ display NOTIFY layoutChanged)
    Q_PROPERTY(QVariantMap values READ values NOTIFY updated)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QString file MEMBER file CONSTANT)
    Q_PROPERTY(QString web MEMBER web NOTIFY changed)
    Q_PROPERTY(bool terminal MEMBER terminal CONSTANT)
  public:
    explicit Board(const QString &path);
    ~Board();
    QString file, web;
    bool terminal = true;
    QByteArray raw;
    QString apply(const QByteArray &text, bool write);
    QVariantList cards() const;
    QVariantMap display() const;
    QVariantMap values() const { return live; }
    QString message() const { return notice; }
    Q_INVOKABLE void edit(QString op, QVariantMap args);
    Q_INVOKABLE void reload();
    Q_INVOKABLE void studio(int port = 8787);
    Q_INVOKABLE void openWeb();
    Q_INVOKABLE QVariantList history(QString id, int seconds);
    Q_INVOKABLE QObject *shell();
  signals:
    void layoutChanged();
    void updated();
    void changed();

  private:
    Config config;
    QString notice;
    QVariantMap live;
    QMap<QString, qint64> due;
    QSet<QString> busy;
    QElapsedTimer clock;
    QNetworkAccessManager http;
    Metrics metrics;
    QObject *session = nullptr, *server = nullptr;
    int epoch = 0;
    sqlite3 *db = nullptr;
    void poll();
    void receive(QString name, QVariant data, QString error, int generation);
    QString series(QString id) const;
    void report(QString text);
};
