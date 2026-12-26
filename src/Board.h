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
    Q_PROPERTY(QVariantMap plugins MEMBER plugins CONSTANT)
    Q_PROPERTY(QVariantList cards READ cards NOTIFY layoutChanged)
    Q_PROPERTY(QVariantMap display READ display NOTIFY layoutChanged)
    Q_PROPERTY(QVariantMap values READ values NOTIFY updated)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QString file MEMBER file CONSTANT)
    Q_PROPERTY(QString web MEMBER web NOTIFY changed)
    Q_PROPERTY(bool terminal MEMBER terminal CONSTANT)
    Q_PROPERTY(QVariantMap preferences MEMBER preferences CONSTANT)
    Q_PROPERTY(QList<QObject *> terminalSessions READ terminalSessions NOTIFY terminalSessionsChanged)
    Q_PROPERTY(QObject *currentShell READ currentShell NOTIFY currentShellChanged)
    Q_PROPERTY(int shellLimit READ shellLimit CONSTANT)
  public:
    explicit Board(const QString &path);
    ~Board();
    QString file, web;
    bool terminal = true;
    QVariantMap preferences, plugins;
    Q_INVOKABLE void dockerRequest(QString action = "list", QString container = {});
    QByteArray raw;
    QString apply(const QByteArray &text, bool write);
    QVariantList cards() const;
    QVariantMap display() const;
    QVariantMap values() const { return live; }
    QString message() const { return notice; }
    Q_INVOKABLE void edit(QString op, QVariantMap args);
    Q_INVOKABLE void reload();
    Q_INVOKABLE QString control(QString id, QString verb);
    Q_INVOKABLE void refresh(QString id);
    Q_INVOKABLE void studio(int port = 8787);
    Q_INVOKABLE void openWeb();
    Q_INVOKABLE QVariantMap metricTimeline(QString id, QString path, int seconds);
    Q_INVOKABLE QVariantMap timeline(QString id, int seconds);
    Q_INVOKABLE QVariantList history(QString id, int seconds);
    QList<QObject *> terminalSessions() const { return sessions; }
    QObject *currentShell() const { return session; }
    int shellLimit() const { return 8; }
    Q_INVOKABLE QObject *shell();
    Q_INVOKABLE QObject *newShell();
    Q_INVOKABLE void switchShell(QObject *target);
    Q_INVOKABLE void closeShell(QObject *target);
  signals:
    void terminalSessionsChanged();
    void currentShellChanged();
    void layoutChanged();
    void updated();
    void changed();

  private:
    Config config;
    QVariantMap dockerSnapshot;
    bool dockerBusy = false;
    qint64 dockerDue = 0;
    QString notice;
    QVariantMap live;
    QMap<QString, qint64> due, manualAfter, hourDue;
    QMap<QString, quint64> busy;
    QSet<QString> commands;
    QMap<QString, QString> expected;
    QMap<QString, qint64> verifyUntil;
    QMap<QString, QString> seriesKeys;
    QMap<QString, QVariantMap> fieldCatalogs;
    QElapsedTimer clock;
    QNetworkAccessManager http;
    Metrics metrics;
    QList<QObject *> sessions;
    QObject *session = nullptr, *server = nullptr;
    int nextShellNumber = 1;
    quint64 epoch = 0;
    sqlite3 *db = nullptr;
    void poll(QString only = {});
    QVariantMap restore(const QString &id, bool numericOnly) const;
    void receive(QString name, QVariant data, QString error, quint64 generation);
    QString series(QString id) const;
    QVariantMap readTimeline(QString key, int seconds, int interval, QVariantMap limits);
    void report(QString text);
};
