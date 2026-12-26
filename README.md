# Pulsar · v0.1

一个可用触摸操作的 Linux 看板。可以在 Wayland 桌面按需打开，也可以在没有桌面的设备上占用一块屏幕。Mac 版使用同一份 Qt Quick 界面，适合开发调试。

Pulsar 基于 [Orbital 2e06f8b](https://github.com/AthBe1337/Orbital/tree/2e06f8b65a19d0dbf346dc80b02eaea9047dca12)，沿用其环形仪表、历史图表和本地 PTY 终端。配置借鉴 [TinyDash](https://github.com/No-22-Github/TinyDash-ESP-S31) 的 source 与 block 分离方式。两者配置不完全兼容。

## 使用

- 点击卡片查看 5 分钟、1 小时或 24 小时的数值趋势。详情对应卡片的主字段，默认网络卡片为下载速度，系统历史为 CPU。概览图显示最近 60 个采样点。
- 长按卡片进入编辑，拖到另一张卡片换位。点卡片可调整大小、移页或移除。加号添加本机指标、终端或设置快捷方式。新页面在加入第一张卡片时创建。左右滑动切页。
- 两列或四列由可用宽度决定，横竖屏共用顺序。默认用 Orbital 深色主题。齿轮打开设置，可调整方向、缩放、全屏、壁纸及纯色、渐变、毛玻璃、液态玻璃。玻璃使用壁纸的降采样模糊与边缘折射近似，滚动时不实时重采样桌面。
- 终端按需启动，返回看板后保留同一 PTY，退出程序结束会话。root 和 `--no-terminal` 模式隐藏终端。终端命令不会经 Web 传输。
- 设置中开启 Web 后点击打开编辑器。页面提供数据预览、JSON 卡片表单、完整 TOML 编辑、校验和导出。链接含临时凭据，请勿分享。默认不监听，开启后仅监听 127.0.0.1。远程可用 `ssh -N -L 8787:127.0.0.1:8787 user@phone`，在本机打开手机显示的完整链接。停止后再开启会换凭据。

## 构建与本机调试

依赖 C++17、CMake 3.21+、Ninja、SQLite 和 Qt 6.8+，包括 Quick、Controls、Dialogs、Shapes、SVG、WebSockets 和 HttpServer。toml++ 3.4.0 随源码附带。

macOS 安装 Xcode 命令行工具与 Qt。可以使用 Qt 在线安装器并指定 `CMAKE_PREFIX_PATH`，或在仓库内安装本地开发环境。

```sh
uvx --from aqtinstall aqt install-qt mac desktop 6.8.3 clang_64 \
  -O "$PWD/build-deps" -m qthttpserver qtwebsockets
scripts/dev.sh
open build/Pulsar.app
```

`scripts/dev.sh` 增量编译后直接运行，参数转交程序。生成的是本机调试包，依赖本机 Qt 路径。

Debian 13 ARM64 原生构建

```sh
sudo apt install --no-install-recommends g++ cmake ninja-build libsqlite3-dev \
  qt6-base-dev qt6-declarative-dev qt6-svg-dev qt6-httpserver-dev qt6-websockets-dev \
  qt6-wayland qt6-svg-plugins qml6-module-qtquick qml6-module-qtquick-controls \
  qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtquick-dialogs \
  qml6-module-qtquick-shapes qml6-module-qtquick-layouts qml6-module-qtqml-workerscript \
  fonts-dejavu-core fonts-noto-cjk
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel 4
sudo cmake --install build
pulsar
```

桌面模式跟随 Qt 的平台选择。Wayland 上 GPU 驱动不稳定时可用 `QT_QUICK_BACKEND=software pulsar`。退出程序会停止本进程采集，其他服务不受 Pulsar 生命周期管理。

## 配置与设备适配

首次启动会复制 [默认配置](config/default.toml)。设置页显示当前路径。可用 `--config /path/to/board.toml` 选配置，`--check file.toml` 单独校验，`--web 8787` 启动本地编辑器，`--fullscreen` 强制全屏。外部修改后在设置页重新加载。界面保存会重新排版 TOML 并丢弃注释。SQLite 文件在同目录，保留约一天数值，长时间范围以分桶均值显示，缺测期间没有插值样本。

`[display]` 下支持 `rotation`（顺时针 0/90/180/270）、`scale`（0.5 至 4，受最小画布约束）、`wallpaper`（本机绝对路径）、`fullscreen` 和 `theme`（solid / gradient / frost / liquid）。独立模式可指定 `backend`（auto / linuxfb / eglfs / wayland / xcb）、`framebuffer` 和可选的 `touch` 事件路径。后三项重启生效。自动模式优先桌面环境，无桌面时使用 linuxfb。无需指定触摸设备时保留空字符串。

在配置末尾追加以下片段即可创建第二页。替换示例地址。HTTP(S) GET 只读 JSON，点分路径支持数组下标。相同 source 每次只发一个请求，超时 5 秒，上限 1 MiB。避免把凭据写进 URL 或可导出配置。

```toml
[[source]]
name = "worker"
url = "https://example.com/status"
interval = 15

[[block]]
id = "pending"
source = "worker"
title = "Queue"
type = "metric"
path = "jobs.0.pending"
unit = "jobs"
page = 2
span_col = 1
style = "solid"
css = "background-color: #242424; color: #eeeeee; border-radius: 16px; border-color: #404040;"

[[source]]
name = "docker"
url = "systemd://docker.service"
interval = 10

[[block]]
id = "docker-state"
title = "Docker"
source = "docker"
path = "active"
page = 2
```

系统源 `builtin://system` 提供 cpu、memory、disk、battery、load、rx、tx。网速为非回环接口汇总，虚拟网卡可能重复计数。macOS 内存为 VM 统计估算值，与 Linux MemAvailable 口径不同。服务源依赖 systemctl，支持 active 和 state。卡片类型有 ring、metric、network、history 和 icon。每张卡有唯一 id，按配置顺序排列，最多 12 页、64 张卡。CSS 仅解析示例中的四项声明，使用六位十六进制颜色和像素圆角。

## 独立运行

在空闲的 Linux 控制台用 `pulsar --standalone` 验证显示和输入。启用 [systemd 示例](packaging/pulsar.service) 前，确认本机有 fbdev、video 和 input 组，且 tty1 无其他桌面或键盘服务占用。示例与 getty@tty1 冲突，先保留 SSH 管理通道。使用 /usr/local 安装前缀时可执行

```sh
id pulsar >/dev/null 2>&1 || sudo useradd --system --home-dir /var/lib/pulsar --shell /usr/sbin/nologin pulsar
sudo install -m644 packaging/pulsar.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now pulsar.service
```

服务配置在 /var/lib/pulsar/board.toml。恢复控制台可用 `sudo systemctl disable --now pulsar.service` 和 `sudo systemctl start getty@tty1`。postmarketOS 等采用 OpenRC 的系统可以从桌面运行应用，当前未提供 OpenRC 服务。

## 测试

```sh
cmake -S . -B build-tests -G Ninja -DPULSAR_TEST_UI=ON
cmake --build build-tests --parallel 4
ctest --test-dir build-tests --output-on-failure
```

使用单独的测试目录，测试版可执行文件会自动操作并退出。Qt Test 使用临时配置，覆盖长按排序、页面滑动、详情、终端、方向与保存、Web 鉴权及版本冲突、模拟 JSON 接口和 SQLite 回读。

## 来源

保留 [AthBe1337 的 MIT 许可](LICENSE) 和 [上游使用说明](docs/Orbital.md)。本版入口为 qml/Panel.qml，旧的 Main.qml、插件、设备管理页及 Orbital 启动脚本作为上游参考保留，没有全部接入。第三方组件包括 [toml++](third_party/tomlplusplus/toml.hpp) 及 Qt。分发二进制前需核对所选 Qt 模块的许可，特别是 Qt HTTP Server。
