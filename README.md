# Pulsar

Pulsar 是一个基于 [Orbital](https://github.com/AthBe1337/Orbital) 的 Linux 触控看板。把旧手机横放在桌上，就能随时看到机器负载、网络流量和服务状态。你可以在手机上直接操作，也可以在电脑上用 **Pulsar Studio** 编排卡片。

![Redmi Note 14 5G 上的 Pulsar 横屏看板，第一行是四个环形仪表，第二行是历史曲线、网速和服务状态](docs/images/dashboard.png)

## 用卡片拼出每一页

长按卡片就能移动、调整大小或移到另一页。轻点指标卡，趋势图会在当前看板上弹出。左右滑动可以翻页，旋转屏幕时，Pulsar 会用同一份布局重新排列卡片。

例如，把系统概览放在第一页，第二页显示[上海天气](config/shanghai.toml)，第三页留给 Docker 容器和自定义 API。多张卡片可以共用一个 JSON 接口，分别显示不同字段。

## 在浏览器里管理看板

**Pulsar Studio** 是随应用提供的 Web UI。左侧管理页面和卡片，中间预览设备画面，右侧设置数据源、样式和告警阈值。

![Pulsar Studio 编辑器，选中 CPU 卡片后可以调整网格尺寸、数据字段和颜色](docs/images/studio.png)

在竖屏预览中拖动卡片定位，拉右下角调整大小，或直接填写列、行、宽、高。切到横屏检查自动排列效果，满意后点「保存到设备」。编辑时可以撤销、重做，也可以导出 TOML 配置。

## 运行方式

- **桌面应用**　运行 `pulsar`，需要时打开，用完退出。
- **专用看板**　在没有桌面环境的 Linux 设备上运行 `pulsar --standalone`，也可以用 [systemd 服务](packaging/pulsar.service) 开机启动。
- **Web 管理**　运行 `pulsar --web 8787` 后，使用应用提供的授权链接访问 Studio。服务只监听设备本机，跨设备访问请使用 [SSH 端口转发](docs/Guide.md#使用)。

[构建与本机调试](docs/Guide.md#构建与本机调试) · [设备适配](docs/Guide.md#配置与设备适配) · [卡片插件](docs/Guide.md#卡片插件) · [完整使用指南](docs/Guide.md)

## 与 Orbital 的关系

Pulsar 从 AthBe1337 的 [Orbital 提交 2e06f8b](https://github.com/AthBe1337/Orbital/tree/2e06f8b65a19d0dbf346dc80b02eaea9047dca12) 分支开发，保留了上游的 Qt Quick 界面、侧栏与设置、环形仪表、历史图表、本地 PTY 终端和插件加载机制。

在此基础上，Pulsar 将首页改成可配置的多页卡片网格，加入 Studio、外部数据源和卡片插件。网格布局以及数据源与卡片分离的设计也借鉴了 [TinyDash](https://github.com/No-22-Github/TinyDash-ESP-S31)。

[Orbital 原始说明](docs/Orbital.md) · [MIT 许可证](LICENSE)
