#pragma once
#include <QQuickImageProvider>
#include <QImageReader>
#include <QPainter>
#include <QPainterPath>
#include <cmath>

// Cache one wallpaper and two filtered versions. No per-frame framebuffer reads.
class Backdrop : public QQuickImageProvider {
    QImage paper, frost, glass;
    QString key;
    void prepare(QString path, QSize size) {
        QString next = path + QString("/%1x%2").arg(size.width()).arg(size.height());
        if (!paper.isNull() && key == next)
            return;
        key = next;
        paper = QImage(size, QImage::Format_RGB32);
        paper.fill(QColor("#0c101d"));
        QPainter p(&paper);
        p.setRenderHint(QPainter::SmoothPixmapTransform);
        QImageReader reader(path);
        reader.setAutoTransform(true);
        if (!path.isEmpty() && reader.canRead()) {
            reader.setScaledSize(
                reader.size().scaled(size, Qt::KeepAspectRatioByExpanding).boundedTo({4096, 4096}));
            auto im =
                reader.read().scaled(size, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
            p.drawImage((size.width() - im.width()) / 2, (size.height() - im.height()) / 2, im);
            p.fillRect(paper.rect(), QColor(5, 8, 20, 82));
        } else {
            p.scale(size.width() / 500., size.height() / 900.);
            auto glow = [&](int x, int y, int radius, QColor c) {
                QRadialGradient g(x, y, radius);
                g.setColorAt(0, c);
                c.setAlpha(0);
                g.setColorAt(1, c);
                p.fillRect(QRect(0, 0, 500, 900), g);
            };
            glow(420, 150, 450, QColor("#51468f"));
            glow(100, 680, 405, QColor("#135064"));
            p.setRenderHint(QPainter::Antialiasing);
            for (int n = 0; n < 85; n++) {
                QPainterPath line;
                line.moveTo(-50, 540 + n * 3);
                line.cubicTo(180, 590 - n, 320, 70 + n * 6, 560, 230 + n * 2);
                p.setPen(QPen(QColor(120, 208, 235, 40 - n / 3), 1.1));
                p.drawPath(line);
            }
        }
        p.end();
        auto blur = [&](int ratio) {
            return paper.scaled(size / ratio, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                .scaled(size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        };
        frost = blur(30);
        glass = blur(8);
    }

  public:
    Backdrop() : QQuickImageProvider(Image) {}
    QImage requestImage(const QString &id, QSize *out, const QSize &) override {
        auto a = id.split('/');
        auto num = [&](int i) { return a.value(i).toInt(); };
        QSize size(qBound(90, num(1), 3200), qBound(90, num(2), 3200));
        prepare(QString::fromUtf8(QByteArray::fromHex(a.value(7).toLatin1())), size);
        if (a.first() == "paper") {
            *out = size;
            return paper;
        }
        bool liquid = a.first() == "liquid";
        auto &src = liquid ? glass : frost;
        int w = qBound(1, num(5), 3200), h = qBound(1, num(6), 1600);
        QImage tile(w, h, QImage::Format_ARGB32_Premultiplied);
        tile.fill(Qt::transparent);
        QPainter p(&tile);
        p.setRenderHint(QPainter::Antialiasing);
        p.setRenderHint(QPainter::SmoothPixmapTransform);
        int r = num(8);
        // Nested rounded samples compress the image towards the lens rim.
        for (int i = 0; i <= (liquid ? 10 : 0); ++i) {
            QPainterPath clip;
            clip.addRoundedRect(QRectF(i, i, w - 2 * i, h - 2 * i), qMax(0, r - i), qMax(0, r - i));
            p.setClipPath(clip);
            double inset = liquid ? 9 * std::pow(1. - i / 10., 2) : 0;
            p.drawImage(QRectF(0, 0, w, h), src,
                        QRectF(num(3) + inset, num(4) + inset, w - 2 * inset, h - 2 * inset));
        }
        *out = tile.size();
        return tile;
    }
};
