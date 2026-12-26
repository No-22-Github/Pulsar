#include "VideoPaper.h"
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QPainter>
#include <QQuickWindow>
#include <QStandardPaths>

static bool hardwareScene(QQuickWindow *w) {
    const auto api = w->rendererInterface()->graphicsApi();
#ifdef Q_OS_MACOS
    if (api == QSGRendererInterface::Metal)
        return true;
#endif
    if (api != QSGRendererInterface::OpenGL || !QOpenGLContext::currentContext())
        return false;
    auto context = QOpenGLContext::currentContext();
    auto renderer = QByteArray(reinterpret_cast<const char *>(context->functions()->glGetString(GL_RENDERER))).toLower();
    return !renderer.isEmpty() && !renderer.contains("llvmpipe") && !renderer.contains("softpipe") &&
           !renderer.contains("swrast") && !renderer.contains("swiftshader") && !renderer.contains("software");
}

VideoPaper::VideoPaper() {
    program = QStandardPaths::findExecutable("ffmpeg");
#ifdef Q_OS_MACOS
    if (program.isEmpty())
        program = QStandardPaths::findExecutable("ffmpeg", {"/opt/homebrew/bin", "/usr/local/bin"});
    backend = "videotoolbox";
#elif defined(Q_OS_LINUX)
    // Restrict VA-API to known hardware drivers. A DRM render node alone is insufficient.
    QDir drm("/sys/class/drm");
    for (const auto &name : drm.entryList({"renderD*"}, QDir::Dirs)) {
        auto driver = QFileInfo(drm.filePath(name + "/device/driver")).canonicalFilePath().section('/', -1);
        if (driver == "i915" || driver == "xe" || driver == "amdgpu") {
            node = "/dev/dri/" + name;
            if (QFileInfo(node).isReadable()) {
                backend = "vaapi";
                break;
            }
        }
    }
#endif
    watchdog.setSingleShot(true);
    debounce.setSingleShot(true);
    connect(&watchdog, &QTimer::timeout, this, &VideoPaper::fail);
    connect(&debounce, &QTimer::timeout, this, &VideoPaper::restart);
    auto resize = [this] { if (enabled && !file.isEmpty() && supported()) debounce.start(250); };
    connect(this, &QQuickItem::widthChanged, this, resize);
    connect(this, &QQuickItem::heightChanged, this, resize);
    connect(this, &QQuickItem::windowChanged, this, [this](QQuickWindow *w) {
        if (!w) return;
        connect(w, &QQuickWindow::sceneGraphInitialized, this, [this,w] {
            const bool accelerated = hardwareScene(w);
            QMetaObject::invokeMethod(this, [this,accelerated] {
                gpu = accelerated;
                restart();
            }, Qt::QueuedConnection);
        }, Qt::DirectConnection);
        connect(w, &QQuickWindow::sceneGraphInvalidated, this, [this] {
            gpu = false;
            restart();
        }, Qt::QueuedConnection);
    });
    restart();
}
VideoPaper::~VideoPaper() {
    // No event loop remains to finish child shutdown on application exit.
    if (auto p = decoder) {
        stop();
        p->waitForFinished(500);
    }
}

void VideoPaper::report(QString text) {
    message = text;
    qApp->setProperty("videoPaper", QVariantMap{{"gpu", gpu}, {"supported", supported()}, {"status", text}});
    emit statusChanged();
}
void VideoPaper::setPath(const QString &value) {
    if (file == value) return;
    file = value;
    failed = false;
    restart();
}
void VideoPaper::setActive(bool value) {
    if (enabled == value) return;
    enabled = value;
    restart();
}
void VideoPaper::stop() {
    watchdog.stop();
    debounce.stop();
    if (auto p = decoder) {
        decoder = nullptr;
        p->disconnect(this);
        if (p->state() == QProcess::NotRunning) {
            p->deleteLater();
        } else {
            connect(p, &QProcess::finished, p, &QObject::deleteLater);
            p->kill();
        }
    }
    pending.clear();
    if (!frame.isNull()) {
        frame = {};
        update();
    }
}
void VideoPaper::fail() {
    failed = true;
    stop();
    report("硬解失败，保留静态背景");
}
void VideoPaper::restart() {
    stop();
    if (backend.isEmpty()) return report("未发现受支持的硬件解码设备，使用静态背景");
    if (!gpu) return report("未确认 GPU 合成，使用静态背景");
    if (program.isEmpty()) return report("未安装 FFmpeg，使用静态背景");
    if (file.isEmpty()) return report(backend + " · 选定文件后验证硬解");
    if (failed) return report("硬解失败，保留静态背景");
    if (!enabled || width() < 1 || height() < 1) return report("视频已暂停");
    if (!QFileInfo(file).isFile() || !QFileInfo(file).isReadable())
        return report("找不到本地视频，使用静态背景");
    const double ratio = 640.0 / qMax(width(), height());
    output = QSize(qMax(2, int(width()*ratio) & ~1), qMax(2, int(height()*ratio) & ~1));
    const QString size = QString("%1:%2").arg(output.width()).arg(output.height());
    // hwdownload requires a hardware frame. Software frames cannot pass this filter.
    QStringList args{"-nostdin","-loglevel","error","-xerror","-protocol_whitelist","file",
                     "-codec_whitelist","h264","-hwaccel",backend};
    if (backend == "vaapi") args << "-hwaccel_device" << node;
    args << "-hwaccel_output_format" << (backend == "vaapi" ? "vaapi" : "videotoolbox_vld")
         << "-stream_loop" << "-1" << "-re" << "-f" << "mov" << "-i" << file
         << "-map" << "0:v:0" << "-an" << "-sn" << "-dn"
         << "-vf" << "hwdownload,format=nv12,fps=15,scale=" + size + ":force_original_aspect_ratio=increase,crop=" + size
         << "-pix_fmt" << "bgra" << "-f" << "rawvideo" << "pipe:1";
    decoder = new QProcess(this);
    decoder->setStandardErrorFile(QProcess::nullDevice());
    connect(decoder, &QProcess::readyReadStandardOutput, this, &VideoPaper::readFrames);
    connect(decoder, &QProcess::finished, this, &VideoPaper::fail);
    connect(decoder, &QProcess::errorOccurred, this, &VideoPaper::fail);
    report("正在验证硬解");
    watchdog.start(6000);
    decoder->start(program, args, QIODevice::ReadOnly);
}
void VideoPaper::readFrames() {
    pending += decoder->readAllStandardOutput();
    const int bytes = output.width()*output.height()*4;
    const int count = pending.size()/bytes;
    if (!count) return;
    if (frame.isNull()) report(backend + " · 硬解播放中");
    frame = QImage(reinterpret_cast<const uchar *>(pending.constData()+(count-1)*bytes),
                   output.width(),output.height(),QImage::Format_RGB32).copy();
    pending.remove(0,count*bytes);
    watchdog.start(3000);
    update();
}
void VideoPaper::paint(QPainter *p) {
    if (!frame.isNull()) p->drawImage(boundingRect(),frame);
}
