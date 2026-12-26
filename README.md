# Pulsar

**随手打开的 Linux 触摸看板，也可以是整台设备的常驻界面。**

Pulsar v0.1 从 [Orbital](https://github.com/AthBe1337/Orbital/tree/2e06f8b65a19d0dbf346dc80b02eaea9047dca12) 起步，保留轻量 PTY 终端，以 [TinyDash](https://github.com/No-22-Github/TinyDash-ESP-S31) 的数据源与卡片设计组织监控内容。目标设备包括运行 Debian 或 postmarketOS 的手机。开发者可以在 macOS 上直接预览与调试。

## v0.1 设计

- 同一套 Qt Quick 界面支持桌面窗口、全屏和独立设备模式。
- 本机指标、服务状态、HTTP JSON 共享采集与历史记录。点开卡片查看趋势。
- 用 TOML 调整显示角度、缩放、数据源和卡片，用本地 Web 页面维护配置。
- 终端只在本机打开。后台服务与图形界面按需启动。

初始提交保留上游代码作为基线，后续提交实现上述功能。上游说明见 [Orbital 文档](docs/Orbital.md)。沿用 [MIT 许可证](LICENSE)，保留 AthBe1337 的版权声明。
