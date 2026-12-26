#pragma once
#include <QElapsedTimer>
#include <QMutex>
#include <QVariantMap>
#include <algorithm>
#include <deque>

// Qt swap intervals include intentional idling. Compute stats only when Studio polls.
class FrameStats {
    QElapsedTimer clock;
    QMutex mutex;
    std::deque<qint64> stamps;
    FrameStats() { clock.start(); }
public:
    static FrameStats &instance() {
        static FrameStats data;
        return data;
    }
    void swap() {
        QMutexLocker lock(&mutex);
        stamps.push_back(clock.nsecsElapsed());
        if (stamps.size() > 1024) stamps.pop_front();
    }
    QVariantMap snapshot() {
        QList<double> gaps;
        int frames = 0;
        {
            QMutexLocker lock(&mutex);
            const auto since = clock.nsecsElapsed() - 3000000000LL;
            qint64 previous = 0;
            for (auto t : stamps) {
                if (t < since) continue;
                if (previous) gaps.append((t-previous) / 1e6);
                previous = t;
                ++frames;
            }
        }
        std::sort(gaps.begin(), gaps.end());
        QVariantMap out{{"swaps",frames}};
        if (!gaps.isEmpty()) {
            out["median"] = gaps[gaps.size()/2];
            out["p95"] = gaps[(gaps.size()*95-1)/100];
        }
        return out;
    }
};
