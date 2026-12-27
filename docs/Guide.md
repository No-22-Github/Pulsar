# Pulsar 使用指南

[返回项目首页](../README.md)

## 使用

- 点击卡片查看 5 分钟、1 小时或 24 小时的数值趋势。详情对应卡片的主字段，默认网络卡片为下载速度，系统历史为 CPU。概览图显示最近 60 个采样点。
- 长按卡片进入编辑，拖到另一张卡片换位。点卡片可调整大小、移页或移除。加号添加本机指标、终端或设置快捷方式。新页面在加入第一张卡片时创建。左右滑动切页。
- 默认采用 8 列网格，宽屏自动重排。默认用 Orbital 深色主题。从左上角侧栏进入 Settings → Boards & Display，可调整方向、缩放、全屏、壁纸及纯色、渐变、毛玻璃、液态玻璃。玻璃使用壁纸的降采样模糊与边缘折射近似，滚动时不实时重采样桌面。
- 终端按需启动，返回看板后保留同一 PTY，退出程序结束会话。root 和 `--no-terminal` 模式隐藏终端。终端命令不会经 Web 传输。
- 设置中开启 Web 后点击打开编辑器。页面提供卡片排序、多页编辑、横竖屏布局预览、数据源、趋势、显示参数及 TOML 编辑和导出。链接含临时凭据，请勿分享。默认不监听，开启后仅监听 127.0.0.1。远程可用 `ssh -N -L 8787:127.0.0.1:8787 user@phone`，在本机打开手机显示的完整链接。停止后再开启会换凭据。

## 常驻采集

使用相同账号和同一配置路径运行 `pulsar --collect --config /var/lib/pulsar/board.toml`。此模式使用 QCoreApplication，不打开屏幕、终端或管理端口。每两秒检查一次界面锁，界面退出后接管原有数据源和 SQLite 历史，界面返回后让出。切换期间可能有短暂空档或请求重叠；界面进程卡死但未释放锁时不会接管。请使用支持 flock 的本地文件系统。后台会继续请求已配置的数据源。

系统服务模板在 `packaging/pulsar-collector.service`，Beryl 独立运行包还需 `packaging/beryl/collector.conf` 作为同名服务的 drop-in，以找到打包的 Qt 库和 HTTPS 插件。使用 `systemctl enable --now pulsar-collector` 启用，`systemctl disable --now pulsar-collector` 停用。可运行 `python3 tests/collector.py <可执行文件路径>` 验证交接。

## Pulsar Studio

左栏「组件库」提供内置卡片和已加载的卡片插件预览。卡片按实际可用尺寸安排环图、标题、数值、注释与趋势。选择已保存的 HTTP JSON 数据源，点「从字段创建卡片」读取字段，勾选多条路径即可批量建卡，共用该源的采集请求。草稿可粘贴 JSON 样例在浏览器内解析。趋势页提供分段极值、阈值统计、最后超限时间和 CSV。超限计数按采样点计算。

「显示」中可查看环境光、温度、亮度与电源状态。独立看板可开启 `auto_brightness`，通过 `brightness_min` 与 `brightness_max` 设定百分比范围，手动调节优先 30 秒。Beryl 的电量来自电压估算，`pmicTemp` 为充电芯片结温。

网页使用 Vue 3、Vite 和 Tailwind CSS。C++ 进程通过 Qt HTTP Server 提供静态资源和 API，不需要在设备上运行 Node。Mac 上如需连接本项目的红米手机，在仓库根目录执行

```sh
scripts/studio.sh root@172.16.42.1
# 使用完可关闭 SSH 转发
scripts/studio.sh root@172.16.42.1 --stop
```

脚本会自动打开电脑的默认浏览器。若想手动打开，请使用上文的 SSH 端口转发命令。脚本依赖手机运行带 `--web 8787` 的服务，使用 SSH 访问仅限所有者读取的 `/var/lib/pulsar/board.toml.studio`。重启服务后重新执行脚本。仅打开端口地址没有编辑权限。授权的编辑者可以读取整份配置、配置从设备发出的 HTTP 请求及更改显示设置，请只给可信用户访问。

在「数据源」添加接口，在「卡片」选择对应名称并填写如 `data.0.value` 的字段路径，最后保存到设备。浏览器每 3 秒读取设备数据。草稿使用设备上一次采样值，保存后切换采集源。网页预览不读取设备壁纸。保存冲突时点「合并修改」，按卡片 ID、数据源名称和字段比较两边改动。合并结果须再次保存。冲突字段会保留在原处，可以撤销相关修改后重试，或导出自己的草稿再读取设备版本。直接修改磁盘文件后需要在设备上重新加载。

### 手动拼卡片

沿用 [TinyDash 的网格坐标](https://github.com/No-22-Github/TinyDash-ESP-S31/blob/56977bd5329d28fc5bf750f73c5e867e71fcf20f/firmware/flash_data/config.toml)。在 Studio 中选择竖屏，点选卡片后拖动主体定位，拉右下角改变宽高。也可以在右侧的「列、行、宽、高」输入精确数字。修改后点「保存到设备」。左侧列表支持调整自动排列的顺序。

- 左上角是第 1 列、第 1 行。每页独立。顶部「网格设置」可改 `[display].grid_columns`（4–16）和 `grid_rows`（4–40，0 自动行高），也可按屏幕推荐或按比例调整卡片。横屏列数翻倍，按实际占用行数适配一屏，仅左右翻页。竖屏超出一屏仍可上下滚动。首次独立或全屏启动且没有配置文件时，根据屏幕逻辑尺寸及物理分辨率生成网格。已有布局保持不变。
- 拖放或输入数字会固定该卡片。按页先保留固定区域，其余卡片从左至右、从上至下找可用空间。拖动时虚线标记自动让位的卡片。左侧显示所在行，点击卡片名可以定位到它。红色预览表示与固定卡片冲突，松手取消此次拖放。「解除固定」保留尺寸，「本页自动排列」清除本页所有固定位置。
- 横屏（宽度大于高度）按竖屏位置的阅读顺序在双倍列数上重新填空，切回竖屏保留手动位置。横屏预览不支持直接拖放。预览不加载手机壁纸，文字和图表按实际设备缩放。
- 每个 `[[block]]` 使用 `span_col` 和 `span_row`（1–32 行）。可选的 `col`、`row` 必须成对填写。比如 8 列中左侧大卡填 `col=1, row=1, span_col=5, span_row=6`，右侧两张 3×3 卡填第 6 列的第 1、4 行。
- 旧配置若未设置 grid_columns、row、col、span_row 且所有宽度不超过 2，会按旧版半宽和全宽转换为 4 和 8 格。建议先通过表单保存一次再手改 TOML。新配置显式写入 grid_columns，避免旧格式歧义。

### 外观、OLED 与键盘

在 Studio「设备显示」调整主题、圆角和字体。全局颜色为 `background`、`surface`、`foreground`、`muted`、`accent`，格式为 `#RRGGBB`。卡片有单独的强调色和 CSS 时优先使用自己的设置。`radius` 支持 0–48 像素，`font_family` 使用设备字体名，卡片字号系数 `font_scale` 支持 0.75–1.5，可在单个卡片上覆盖。终端保留独立的等宽字体和配色。浏览器未安装相同字体时，预览会回退到本机字体。

可直接填设备上的壁纸路径，或上传 PNG、JPEG（最多 8 MiB、2400 万像素，单边不超过 8192）。上传会立即在配置目录的 wallpapers 子目录保存图片，点保存后才切换壁纸。取消草稿不会删除已上传的文件。Studio 不会回传设备文件。

顶栏插头表示已连接外电。红米 beryl 使用电池的 `online` 判断外电，点击电量可查看驱动原始状态和电流。无 online 属性时按 Charging 状态回退。

OLED 保护默认关闭。可在手机设置或 Studio 的「显示」调整。在 `[display]` 打开 `oled_shift = true` 后主界面按 `shift_interval`（10–3600 秒，默认 60）做微移，幅度由 `shift_pixels` 指定（1–4 逻辑像素）。`idle_dim_seconds` 为 0 时不变暗，最多 86400 秒。`dim_percent` 控制黑色遮罩的不透明度（10–90，默认 65）。变暗时触摸或按键恢复显示，操作仍传给当前界面。该功能可减轻静态显示负担，无法保证消除烧屏。

「常亮推荐」启用每 60 秒微移、空闲 120 秒后覆盖 65% 黑色遮罩。需要夜间长时间离开的设备可另设 `idle_black_seconds`，0 关闭，10–86400 秒且须大于变暗时间。纯黑待机保留网络采集，暂停视频和轮播，首次轻触只唤醒。它显示纯黑画面，面板仍通电。硬件息屏仍由 Settings 的 Screen Off 单独管理。

### GPU 动态背景

在「显示」选择极光、暮色或潮汐。配置项 `ambient` 支持 `off`、`aurora`、`dusk` 和 `tide`，`ambient_fps` 支持 1–30，默认 10。动态背景优先于视频，在拖动、打开设置和变暗期间暂停。无 GPU 合成时保留静态背景。Studio 的交换统计覆盖近三秒，包含静止等待，与动画目标帧率含义不同。

着色器源文件为 `shaders/ambient.frag`，用 Qt 6.8 的 `QSB=/path/to/qsb scripts/bake-ambient.sh` 更新随源码分发的 qsb。Beryl 可选 `packaging/beryl/gbm.conf` 仅向 Pulsar 暴露新桥接库。先安装对应文件，再启用 drop-in。复用 Android 图形栈时避免在可执行文件新增静态 TLS。真机回归中，传感器缓存改用共享锁后，启动时的渲染线程崩溃消失，具体原因尚未确认。

### 本地视频壁纸

在 Studio 的「显示」输入设备端绝对路径，或在手机的看板显示设置选文件。例如在已有的 `[display]` 中加上 `video_wallpaper = "/home/user/waves.mp4"`。保留 `wallpaper` 作为静态回退。视频文件须本机可读，不支持 URL。空字符串停用。

需要 FFmpeg、GPU 合成以及 H.264 硬解。macOS 使用 Metal 或 OpenGL 与 VideoToolbox，Linux 目前支持 OpenGL 与 Intel/AMD VA-API。仅接受硬件表面经 `hwdownload` 导出的 NV12，文件不兼容、解码超时、软件后端或无硬解设备时保留静态背景。播放静音循环，输出限长边 640、15 fps。存在 CPU 缩放、格式转换与帧拷贝，非零拷贝。毛玻璃卡片仍使用静态底图。当前 beryl #108 缺少内核媒体设备和可用解码后端，视频禁用。

从左侧栏进入设置 → 终端、软键盘、顶栏与 OLED。Studio 的「设置」也可调整终端方向、字号、配色、按键气泡、紧凑布局、快速连发和顶栏项目。两端共用 `[display]`，已有终端会话同步更新。退格与方向键按下立即响应，长按 390 ms 后开始连发，移出或收起键盘会停止。

### 常驻看板

在 Studio 的页面菜单中可以命名、复制、移动或删除页面。复制单张卡片会保留数据源与样式，由网格寻找空位。撤销和重做保留最近 60 步，支持 Ctrl/Cmd+Z 和 Ctrl/Cmd+Shift+Z。输入框内保留原生文本撤销。撤销已保存的改动后，还需保存草稿才会同步到手机。点顶栏历史图标可跳到任一操作；回退后开始新编辑会清除后续步骤。Ctrl/Cmd+S 保存，Ctrl/Cmd+D 复制卡片，按 / 搜索所有页面，F 切换专注模式，Esc 取消拖动。选中竖屏画布中的卡片后用方向键移动，Shift 加方向键调整尺寸。

同一标签页、同一 Studio 授权会话内，刷新可恢复草稿及记录。浏览器的 sessionStorage 含配置全文（可能包含 API 地址等敏感内容）。存储空间不足时先舍弃较早的记录。操作历史可清空，但保留当前草稿。关闭标签页或重启 Pulsar 后不能依赖这份缓存，需要长期留档时请导出 TOML。

在「显示」设置自动轮播时间。手机上也可从侧栏的 Settings → Boards & Display 操作。轮播跳过空页，在触摸、编辑、详情、终端或变暗时暂停。标题栏可以暂停或恢复。以下字段放入现有的 `[display]` 段。

```toml
page_titles = ["设备", "上海天气"]
cycle_seconds = 30      # 默认 0 关闭，启用时 5–3600 秒
terminal_portrait = true # 在竖屏手机上单独切回竖屏终端
```

「时钟」用本机时区显示日期与时间，不发起网络请求。Studio 使用浏览器时区。「迷你趋势」支持本机或 JSON 数字字段，复用近一小时分桶数据。详情可拖动查看各时间段采样均值，长时间缺测处留空。最低、平均、最高基于所选时间窗的原始数值计算。

数值卡可独立配置 `alert_below` 和 `alert_above`。仅在严格低于或高于限值时提示，使用格式化前的数值。看板顶栏的琥珀色数字汇总所有页的异常，点开可以查看详情。提醒仅在本机显示。可追加以下示例到带有 `device` 本机源的配置末尾。

```toml
[[block]]
id = "local_clock"
type = "clock"
title = "本地时间"
source = "device"
path = "clock"
page = 3
span_col = 4
span_row = 3

[[block]]
id = "memory_trend"
type = "sparkline"
title = "内存使用"
source = "device"
path = "memory"
page = 3
unit = "%"
alert_above = 85
span_col = 4
span_row = 3
```

JSON 请求失败时保留最近成功的读数，显示橙点和过期状态。设备的 SQLite 数据库会保存相应的数值、截短后的文本和时间，不保存整份 JSON。变更 URL 或字段路径会隔离旧读数。打开详情或 Studio 设备趋势可以手动刷新，同源卡片复用一次请求。失败的响应不写入趋势曲线。

### 移动终端

顶栏显示时间、日期和电量，点击电池查看详情。自定义页名会在空间允许时显示。

从侧栏或快捷方式进入同一个终端。可同时保留 8 个标签，横滑切换可见标签，点 + 新建，点 × 确认关闭。外接键盘支持 Ctrl+Shift+T 新建和 Ctrl+Shift+W 请求关闭。横屏看板可以独立打开竖屏终端，返回后恢复原方向。按键预览默认开启。长按输出可选词，拖动两侧把手调整范围，靠近上下边缘时滚动。使用悬浮工具条复制、粘贴或全选。标签页对应独立的 PTY，会话保留到手动关闭或 Pulsar 进程退出。重启服务会中断会话。

### 设备方向与配置

- 顶部的横屏、竖屏按钮同步控制设备。没有其他修改时立即生效。有草稿时先预览，点击「保存到设备」才一起生效。反向安装可在「显示」里选择 180° 或 270°。
- 全局「配置」默认只读。点「编辑 TOML」进入编辑，Esc 或取消可直接返回。点「应用到草稿」会调用设备校验，不会写盘或重启采集。最后点击「保存到设备」才发布修改。
- 新建数据源须输入有效地址并确认。删除卡片不会同时删除共享数据源。对于旧网页留下的空地址，在「数据源」删除未引用的空条目即可。

### 上海在线卡片

[上海天气示例](../config/shanghai.toml) 可追加到默认配置后。第 2 页使用固定市中心坐标 31.2304、121.4737，数据请求由设备发出。气温、湿度、风速、海平面气压、云量取自最新返回的预报序列首个时次，降水取其下一小时累计量。它们是预报值，与实测值可能有差异。上海日出日落按 Asia/Shanghai 返回。

预报数据来自 [MET Norway](https://api.met.no/weatherapi/locationforecast/2.0/documentation)（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)），每 30 分钟更新。日出日落来自 [Sunrise-Sunset](https://sunrise-sunset.org/)，每小时刷新。旋转屏幕不重置采集周期。网络失败时最迟 60 秒后重试。

## 构建与本机调试

构建网页需要 Node.js 22.12+ 和 npm，首次构建会自动执行 npm ci。也可以先在开发机执行 `cd web && npm ci && npm run build`，将 web/dist 随源码带到 Linux，配置 CMake 时传入 `-DPULSAR_PREBUILT_WEB=ON`。

依赖 C++17、CMake 3.21+、Ninja、SQLite 和 Qt 6.8+，包括 Quick、Controls、Dialogs、Shapes、SVG、WebSockets 和 HttpServer。toml++ 3.4.0 随源码附带。

macOS 安装 Xcode 命令行工具与 Qt。可以使用 Qt 在线安装器并指定 `CMAKE_PREFIX_PATH`，或在仓库内安装本地开发环境。

```sh
uvx --from aqtinstall aqt install-qt mac desktop 6.8.3 clang_64 \
  -O "$PWD/build-deps" -m qthttpserver qtwebsockets
scripts/dev.sh
```

`scripts/dev.sh` 增量编译后直接运行，参数转交程序。生成的是本机调试包，依赖本机 Qt 路径。

Debian 13 ARM64 原生构建

```sh
sudo apt install --no-install-recommends g++ cmake ninja-build libsqlite3-dev pkg-config libdrm-dev \
  qt6-base-dev qt6-declarative-dev qt6-svg-dev qt6-httpserver-dev qt6-websockets-dev \
  qt6-wayland qt6-svg-plugins qml6-module-qtquick qml6-module-qtquick-controls \
  qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtquick-dialogs \
  qml6-module-qtquick-shapes qml6-module-qtquick-layouts qml6-module-qtqml-workerscript \
  fonts-dejavu-core fonts-noto-cjk
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DORBITAL_BUILD_PLUGINS=ON
cmake --build build --parallel 4
sudo cmake --install build
pulsar
```

桌面模式跟随 Qt 的平台选择。Wayland 上 GPU 驱动不稳定时可用 `QT_QUICK_BACKEND=software pulsar`。退出程序会停止本进程采集，其他服务不受 Pulsar 生命周期管理。

## 配置与设备适配

首次启动会复制 [默认配置](../config/default.toml)。设置页显示当前路径。可用 `--config /path/to/board.toml` 选配置，`--check file.toml` 单独校验，`--web 8787` 启动本地编辑器，`--fullscreen` 强制全屏。外部修改后在设置页重新加载。界面保存会重新排版 TOML 并丢弃注释。SQLite 文件在同目录，保留约一天数值，长时间范围以分桶均值显示，缺测期间没有插值样本。

`[display]` 下支持 `rotation`（顺时针 0/90/180/270）、`scale`（0.5 至 4，受最小画布约束）、`wallpaper`（本机绝对路径）、`fullscreen` 和 `theme`（solid / gradient / frost / liquid）。独立模式可指定 `backend`（auto / linuxfb / eglfs / wayland / xcb）、`framebuffer` 和可选的 `touch` 事件路径。后三项重启生效。自动模式优先桌面环境，无桌面时使用 linuxfb。无需指定触摸设备时保留空字符串。

在配置末尾追加以下片段即可创建第二页。替换示例地址。HTTP(S) GET 只读 JSON，点分路径支持数组下标。相同 source 每次只发一个请求，超时 12 秒，上限 1 MiB。避免把凭据写进 URL 或可导出配置。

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
col = 1
row = 1
span_col = 4
span_row = 3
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

系统源 `builtin://system` 提供 cpu、memory、disk、battery、load、rx、tx。网速为非回环接口汇总，虚拟网卡可能重复计数。macOS 内存为 VM 统计估算值，与 Linux MemAvailable 口径不同。服务源依赖 systemctl，支持 active 和 state。基础卡片包括 ring、metric、network、history、clock、sparkline 和 icon。服务控制、日志、开关及插件配置见下文。每张卡有唯一 id，按配置顺序排列，最多 12 页、64 张卡。CSS 仅解析示例中的四项声明，使用六位十六进制颜色和像素圆角。

## 独立运行

在空闲的 Linux 控制台用 `pulsar --standalone` 验证显示和输入。启用 [systemd 示例](../packaging/pulsar.service) 前，确认本机有 fbdev、video 和 input 组，且 tty1 无其他桌面或键盘服务占用。示例与 getty@tty1 冲突，先保留 SSH 管理通道。使用 /usr/local 安装前缀时可执行

```sh
id pulsar >/dev/null 2>&1 || sudo useradd --system --home-dir /var/lib/pulsar --shell /usr/sbin/nologin pulsar
sudo install -m644 packaging/pulsar.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now pulsar.service
```

[红米专用覆盖配置](../packaging/beryl/beryl.conf) 和 [启动脚本](../packaging/beryl/run) 对应 /opt/pulsar 中的独立 Qt 库、字体和当前设备节点，不能原样套用到其他型号。红米上恢复原 TTY 时，在停止并禁用 pulsar 后执行 `systemctl enable --now getty@tty1 buffyboard beryl-osk-trigger`。

使用 beryl #110 配套的 GPU 隔离配置时，须一起更新 `packaging/beryl/run` 和 `pvr.conf`。systemd 在 Pulsar 的挂载命名空间内绑定三个只读库目录，启动器选择 `/opt/beryl-gpu/` 下的 ICD。旧镜像仍可使用原路径。基础控制台镜像（`GPU=0`）不安装 PVR 覆盖配置。

这台红米已有 PowerVR Vulkan、Zink、GBM 桥接库及 Android 库挂载服务。把 `packaging/beryl/run` 和 `kms.json` 放在 /opt/pulsar，另将 `pvr.conf` 放在 /etc/systemd/system/pulsar.service.d/ 后，重新加载 systemd 并重启服务。保留 `backend = "auto"`。GPU 配置让非 root 用户仅在服务运行时持有 /dev/pvr_sync，在 Qt 加载平台插件前预加载 GBM 和 DRM，并针对该设备关闭 Qt Quick 深度排序以避免丢失二维图层。回退时移走 pvr.conf，再执行 `systemctl daemon-reload && systemctl restart pulsar`。

EGLFS 下预载相邻页，横滑期间复用页面纹理，停止后恢复实时绘制。可临时用 `PULSAR_NO_PAGE_CACHE=1` 关闭纹理缓存做对照。`PULSAR_FRAME_TRACE=1` 输出 Qt 帧间隔（微秒），`QSG_RENDER_TIMING=1` 输出同步、绘制及交换阶段耗时。测量结束应移除这些环境变量，避免持续写日志。Qt 提交时间不等于屏幕实际翻页时间，需结合 DRM 完成事件及实际画面核对。

服务配置在 /var/lib/pulsar/board.toml。恢复控制台可用 `sudo systemctl disable --now pulsar.service` 和 `sudo systemctl start getty@tty1`。postmarketOS 等采用 OpenRC 的系统可以从桌面运行应用，当前未提供 OpenRC 服务。

## 测试

```sh
cmake -S . -B build-tests -G Ninja -DPULSAR_TEST_UI=ON
cmake --build build-tests --parallel 4
ctest --test-dir build-tests --output-on-failure
# 另需已编译的常规 build/Pulsar.app 和 Chrome，Linux 可设 PULSAR_BIN 绝对路径
(cd web && npm test)
```

使用单独的测试目录，测试版可执行文件会自动操作并退出。Qt Test 使用临时配置，覆盖长按排序、页面滑动、详情、终端、方向与保存、Web 鉴权及版本冲突、模拟 JSON 接口和 SQLite 回读。

## 卡片与扩展

### 服务日志与设置开关

Studio 的组件库可添加「服务日志」和「设置开关」。横屏预览随窗口缩放。竖屏编辑区宽度达到 940 像素时，旁边会显示下一页，单页看板则显示横屏预览。按 F 可单独查看当前页。

日志卡使用已有的 `systemd://` 数据源，字段为 `journal`。轻点卡片打开最近 24 条消息，最新的排在最前。每条最多 300 个字符，只保留本次启动的记录。日志不写入看板历史数据库。默认示例使用 `pulsar-collector.service`。

在 Linux 设备上，管理员按服务启用只读导出。需要 Python 3、systemd 和 pulsar 组。下面的示例只开放采集服务。

```sh
sudo install -Dm644 packaging/pulsar-journal.py /usr/local/libexec/pulsar-journal.py
sudo install -m644 packaging/pulsar-journal@.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now pulsar-journal@pulsar-collector.service
```

如需查看 docker.service，先检查日志是否含密钥或用户数据，再启用 `pulsar-journal@docker.service` 并在 Studio 填写 `systemd://docker.service`。运行 `sudo systemctl disable --now pulsar-journal@docker.service` 可撤销该导出。导出文件位于 /run，pulsar 组成员可读。配置了对应卡片后，已认证的 Studio 客户端也能看到消息。选择服务前请评估日志内容，消息不会自动脱敏。

设置开关绑定 `builtin://system`。在卡片属性中选择控制项，例如 `oled_shift`、`auto_brightness` 或 `show_time`。在手机上轻点即可写入配置，在网页上勾选「开启」后保存生效。开关只接受支持的布尔设置，不执行命令。

### HTTP 开关与服务控制

在 Studio 组件库选择「HTTP 开关」或「服务控制」。保存后，设备和已认证的 Studio 都可以执行操作。编辑画布只选中卡片。在右侧属性面板使用实际控制按钮。对同一数据源，命令执行和状态确认期间不会接受第二个控制请求。

#### HTTP 开关

状态接口必须用 GET 读取 JSON。下面的示例匹配 `{"data":{"power":true}}`。读数也可为数字或字符串，例如 `on_value = "1"` 和 `off_value = "0"`。布尔值使用小写字符串。控制请求可以发往同一地址或不同地址，支持 POST、PUT、PATCH、DELETE 和 GET。请求体可留空，也可填 JSON 对象或数组，GET 不带请求体。

```toml
[[source]]
name = "lamp"
url = "http://lamp.local/api/state"
interval = 5

[[block]]
id = "desk_light"
type = "http_switch"
title = "台灯"
source = "lamp"
path = "data.power"
on_value = "true"
off_value = "false"
on_method = "PUT"
on_url = "http://lamp.local/api/power"
on_body = '{"enabled":true}'
off_method = "PUT"
off_url = "http://lamp.local/api/power"
off_body = '{"enabled":false}'
```

请求由手机发出，地址必须能从手机访问。HTTP 开关在手机上轻点一次就会发出命令。状态未知、已过期或不匹配时禁用切换。控制请求不跟随重定向，10 秒超时。收到 2xx 后重新读取状态，短时间内只重试读取，不重复发送命令。未确认时以实际读数为准。当前未提供自定义认证头或密钥管理。配置、导出文件和网页草稿可能包含请求体，不要将密钥放入 URL 或请求体。

#### systemd 权限

```toml
[[source]]
name = "worker"
url = "systemd://example.service"
interval = 5

[[block]]
id = "worker_control"
title = "后台任务"
type = "service"
source = "worker"
path = "state"
```

手机点开卡片再选择启动、停止或重启。只有固定的 systemctl 动作可用，不处理 shell 命令。服务控制与读取日志分别授权。以下权限配置在设备端由管理员操作，Studio 不能给自己提权。

**普通用户模式** 保留本地终端。编辑 [polkit 示例](../packaging/50-pulsar-control.rules.example) 中的 units 和 verbs，只列出允许管理的服务和动作。在设备上安装规则。此权限对 pulsar 账户的所有进程有效，包括本地终端。检查目标服务的启动文件和脚本是否只允许可信管理员修改。

```sh
sudo install -o root -g root -m644 packaging/50-pulsar-control.rules.example /etc/polkit-1/rules.d/50-pulsar-control.rules
```

删除上述安装的规则可撤销这份授权。没有 polkit 的系统仍可读取 systemd 的服务状态。

**可选 root 模式** 适用于专用 Beryl 看板。使用新版 [启动器](../packaging/beryl/run)，先编辑 [root 覆盖配置](../packaging/beryl/root.conf.example)，将 PULSAR_SYSTEMD_UNITS 改为逗号分隔的完整服务名。默认未列出的服务不允许控制。此限制只约束服务卡片，整个程序及其插件仍具有 root 权限。仅使用可信程序、资源、配置及网络端点，不要向他人分享 Studio 链接。root 模式禁止内置终端。

```sh
sudo install -d -m700 /var/lib/pulsar-root
sudo install -o root -g root -m600 config/default.toml /var/lib/pulsar-root/board.toml
sudo install -o root -g root -m644 packaging/beryl/root.conf.example /etc/systemd/system/pulsar.service.d/root.conf
sudo systemctl daemon-reload
sudo systemctl restart pulsar
```

首次初始化才复制默认配置。独立的 root 配置不会继承普通账户的历史、壁纸和草稿。后台采集器仍使用原有普通用户配置。要恢复普通模式，移除上述 root.conf，执行 daemon-reload 后重启 pulsar。切换模式会结束原会话，请重新打开 Studio。

### 前摄安全区与卡片预览

在 Studio「显示」或设备看板设置调整居中挖孔安全区。`[display]` 中的 `cutout_inset` 取 0–96，单位为界面缩放前的逻辑像素，0 关闭。Redmi Note 14 5G 当前使用 44。按物理竖屏上边缘居中挖孔布局，横屏随 90° 和 270° 切换左右留边，竖屏将电量和告警放到右侧。宽度不足时整行下移。开启 OLED 位移会自动增加对应余量。

点按信息卡打开临时预览，点遮罩或关闭按钮退出。系统趋势可切换 CPU、内存和网络，拖动图表读取采样。选择「详细信息」保留当前指标和时间范围，并提供硬件明细和编辑入口。命令开关和快捷方式继续执行原操作。上下行流量共享刻度，上传历史从支持该指标的版本开始记录。

### 卡片插件

Pulsar 与 Orbital 设置页共用 PluginManager。应用启动时先读取内置插件，再扫描环境变量 `ORBITAL_PLUGIN_DIR` 指向的目录。每个子目录放一份 manifest.json。重复 ID 以先加载的为准，缺失依赖和循环依赖不会注册。仅带 card 的插件出现在手机的「添加」和 Studio 组件库里，也可以同时声明原有的 page、service、dependencies。

例如在可信、由管理员管理的目录下创建 `tiny-load/manifest.json` 和 `tiny-load/Card.qml`。

```json
{"id":"tiny-load","name":"一分钟负载","version":"1.0.0","card":"Card.qml","path":"load"}
```

```qml
import QtQuick
Item {
    required property var card
    required property var row
    required property var theme
    Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: parent.card.title + "   " + (parent.row.text ?? "—")
        color: parent.theme.fg
    }
}
```

给 pulsar.service 添加 `Environment=ORBITAL_PLUGIN_DIR=/opt/pulsar/plugins` 后重新加载 systemd 并重启应用，选择新组件即可。TOML 类型为 `plugin:tiny-load`。path 和 unit 为新卡的默认值。row 随采样更新，可读取 text、number、points、error 和 stale。可在清单增加 `"detail":"Detail.qml"`，接收 card 和 row，替换点按弹窗的内容。未提供时使用标准历史详情。插件入口为同目录 QML 文件名。删除插件后原卡保留占位，恢复插件并重启即可。QML 以应用权限执行，**只安装可信代码**。网页仅接收组件元数据，第三方组件按普通数值预览，不会在浏览器运行 QML。

内置「图形卡片」类型为 `plugin:chart`。选择本机或 HTTP JSON 数值字段，在 Studio 选择面积、折线或柱状图，对应 `plot = "area"`、`"line"`、`"bar"`。卡面绘制最近 48 个有效采样，点按查看 SQLite 时间范围和统计。柱状图以零为基线。

### Docker 容器

「Docker」卡使用 `type = "plugin:docker"`、`path = "docker"` 和 builtin://system 数据源。Linux 上需要 Python 3、/usr/bin/docker、运行中的 Docker 及 pulsar 用户组。管理员可在仓库根目录安装独立采集服务。

```sh
sudo install -Dm644 packaging/pulsar-docker.py /usr/local/lib/pulsar-docker.py
sudo install -Dm644 packaging/pulsar-docker.service /etc/systemd/system/pulsar-docker.service
sudo systemctl daemon-reload
sudo systemctl enable --now pulsar-docker
```

有 Docker 卡时约每 10 秒共享一轮采集。显示引擎版本、镜像数、存储驱动或运行中与总数、状态、CPU 和内存，详情最多列 64 个容器。默认只读。采集进程通过 docker 组访问本机引擎，具备很高权限，脚本和服务必须由管理员维护。看板用户只需 pulsar 组即可访问受限的本机套接字。需要控制容器时，用 `systemctl edit pulsar-docker` 指定允许操作的完整名称。

```ini
[Service]
Environment=PULSAR_DOCKER_ALLOW=proxy,worker
```

重启 pulsar-docker 服务后，手机详情中可对指定容器确认启动、停止和重启。该权限对可访问套接字的本地进程生效。移除配置并重启采集服务即可恢复只读。

### Beryl 息屏与唤醒

Beryl 使用 EGLFS/KMS 时，Pulsar 可在短按电源键后隐藏窗口、停止渲染并通过 DRM DPMS 关闭显示链路。再次短按或触摸唤醒。后台采集和网络服务继续运行。已在带有补丁 0046 的 beryl 内核 #109 上测试。旧内核可能在停流后等待 vblank 超时。

启用完整停流需要 Pulsar 持有 DRM master。安装 [DPMS 配置](../packaging/beryl/dpms.conf.example) 到 `/etc/systemd/system/pulsar.service.d/dpms.conf`，在 Pulsar 用户的 `~/.config/Pulsar/Display.ini` 的 `[display]` 节设置 `screenOffMethod=dpms`，移除纯黑模式覆盖文件，再执行 `systemctl daemon-reload` 和 `systemctl restart pulsar`。示例中的触摸路径指向 Beryl FT3519，息屏期间独占此触摸设备。首个触点只负责唤醒，直到全部手指抬起才把触摸交还给界面，避免误操作卡片。路径不可用或设备已被占用时可按实体电源键唤醒。

删除 DPMS 覆盖文件并重新加载、重启服务可恢复默认的 `backlight`。该模式用 DCS 让面板休眠，DSI 继续送帧。另有 [OLED 纯黑模式](../packaging/beryl/oled-blackout.conf.example) 供诊断，设置 `PULSAR_OLED_BLACKOUT=1` 时保持面板和扫描运行。遇到实体键触发的延迟复位还应检查 beryl 内核模块 `mt6363_keys` 是否处理按键中断。

## 来源

保留 [AthBe1337 的 MIT 许可](../LICENSE) 和 [上游使用说明](Orbital.md)。入口为 qml/Main.qml，使用 Orbital 的侧栏、设置和详情弹窗。qml/Panel.qml 负责动态首页。Linux 加载 SystemMonitor，Mac 调试版使用兼容层，不能测试 Linux 的无线、电源和硬件插件。第三方组件包括 [toml++](../third_party/tomlplusplus/toml.hpp) 及 Qt。分发二进制前需核对所选 Qt 模块的许可，特别是 Qt HTTP Server。
