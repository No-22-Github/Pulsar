#pragma once
#include <QImage>
#include <QQuickPaintedItem>
#include <QProcess>
#include <QTimer>

// Local H.264 only. Never negotiate a software output format on the decoder.
class VideoPaper : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString path READ path WRITE setPath)
    Q_PROPERTY(bool active READ active WRITE setActive)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(bool accelerated READ accelerated NOTIFY statusChanged)
    Q_PROPERTY(bool supported READ supported NOTIFY statusChanged)
public:
    VideoPaper();
    ~VideoPaper() override;
    void paint(QPainter *) override;
    QString path() const { return file; }
    QString status() const { return message; }
    bool active() const { return enabled; }
    bool accelerated() const { return gpu; }
    bool supported() const { return gpu && !program.isEmpty() && !backend.isEmpty(); }
    void setPath(const QString &value);
    void setActive(bool value);
signals:
    void statusChanged();
private:
    void restart();
    void stop();
    void report(QString text);
    void fail();
    void readFrames();
    QString program, backend, node, file, message;
    bool gpu = false, enabled = false, failed = false;
    QProcess *decoder = nullptr;
    QTimer watchdog, debounce;
    QImage frame;
    QByteArray pending;
    QSize output;
};
