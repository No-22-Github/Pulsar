#pragma once
#include "Board.h"
#include <QCoreApplication>
#include <QFile>
#include <QFileInfo>
#include <QLockFile>
#include <memory>
#include <sys/file.h>

// A shared lock marks the lifetime of any visible instance using this profile.
// The collector probes it without holding an exclusive lock during I/O.
class DisplayLease {
    QFile marker;
public:
    explicit DisplayLease(const QString &path) : marker(path + ".ui") {
        if (!marker.open(QIODevice::ReadWrite))
            qWarning() << "Cannot coordinate background collection" << marker.errorString();
    }
    bool claim() { return marker.isOpen() && flock(marker.handle(), LOCK_SH) == 0; }
    bool present() {
        if (!marker.isOpen() || flock(marker.handle(), LOCK_EX | LOCK_NB) != 0)
            return true;
        flock(marker.handle(), LOCK_UN);
        return false;
    }
    bool valid() const { return marker.isOpen(); }
};

inline int collect(int &argc, char **argv, const QString &path) {
    QCoreApplication app(argc, argv);
    DisplayLease display(path);
    QLockFile owner(path + ".collector.lock");
    owner.setStaleLockTime(0);
    if (!display.valid() || !owner.tryLock()) {
        qCritical() << "Unable to lock collector profile";
        return 2;
    }
    std::unique_ptr<Board> board;
    QTimer timer;
    auto tick = [&] {
        if (display.present()) {
            if (board) qInfo() << "Collection returned to dashboard";
            board.reset();
            return;
        }
        QFile input(path);
        if (!input.open(QIODevice::ReadOnly)) {
            board.reset();
            return;
        }
        const auto text = input.read(131073);
        if (board && board->raw == text) return;
        if (!board) {
            board = std::make_unique<Board>(path);
            board->terminal = false;
            qInfo() << "Background collection started";
        }
        const auto error = board->apply(text, false);
        if (!error.isEmpty()) {
            board.reset();
            qWarning().noquote() << error;
        }
    };
    QObject::connect(&timer, &QTimer::timeout, &app, tick);
    timer.start(2000);
    tick();
    return app.exec();
}
