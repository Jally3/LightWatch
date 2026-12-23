<p align="center">
  <img src="docs/images/icon.png" width="92" alt="LightWatch 应用图标">
</p>
<h1 align="center">LightWatch</h1>
<p align="center">在 Mac 桌面看 CPU 和内存，持续高占用时找出对应进程。</p>
<p align="center">
  <a href="https://github.com/Jally3/LightWatch/releases/download/v1.0.0/LightWatch-1.0.0-universal.dmg"><strong>下载 v1.0.0 通用版 DMG</strong></a>
  · <a href="https://github.com/Jally3/LightWatch/releases/latest">发行说明</a>
  · <a href="#从源码构建">从源码构建</a>
</p>
<p align="center">macOS 13+ · Apple 芯片与 Intel · Swift / AppKit · 本地运行</p>

LightWatch 在屏幕上放一枚可拖动的悬浮窗，不占用菜单栏和 Dock。点一下就能看最近 5 分钟的负载曲线、内存压力、Swap 和进程排行。即使错过了通知，也可以回看告警发生时的进程快照。

<p align="center">
  <img src="docs/images/main.png" width="46%" alt="监控详情，显示 CPU 与内存曲线、进程排行、PID 和调用栈取样按钮">
  <img src="docs/images/settings.png" width="46%" alt="监控设置，可调整进程阈值、持续时间和登录自启动">
</p>
<p align="center"><sub>监控详情与设置面板。截图使用模拟数据。</sub></p>

## 安装与首次使用

1. 下载 [DMG](https://github.com/Jally3/LightWatch/releases/download/v1.0.0/LightWatch-1.0.0-universal.dmg)，打开后把 **LightWatch.app** 拖入 **Applications（应用程序）**。升级前请先退出旧版。
2. 从「应用程序」启动 LightWatch，在主屏右上角找到悬浮窗。拖到屏幕边缘即可吸附，也可以拖到另一台显示器。下次启动会记住位置。
3. 允许通知后，点悬浮窗 → 齿轮 → **发送测试通知**。如需开机后常驻，勾选「登录时自动启动」，默认关闭。未授权通知时，橙色警示图标和本地日志仍可用。

> [!IMPORTANT]
> v1.0.0 使用临时签名（ad hoc），未使用 Developer ID 签名，也未经 Apple 公证。macOS 可能阻止首次打开。请先核对下载来源，参阅 [Apple 的安全打开指南](https://support.apple.com/zh-cn/102445)，或自行从源码构建。

<details>
<summary>校验下载的 DMG</summary>

将 DMG 和同一发行版的 [SHA-256 文件](https://github.com/Jally3/LightWatch/releases/download/v1.0.0/LightWatch-1.0.0-universal.dmg.sha256) 放入同一目录。在该目录运行以下命令，结果应显示 `OK`。

```sh
shasum -a 256 -c LightWatch-1.0.0-universal.dmg.sha256
```
</details>

## 收到高占用提醒后怎么查

**整机 CPU 只有 10%，为什么进程 CPU 却接近 100%？** 进程按单个核心计量，多线程可以超过 100%。在多核 Mac 上，一个线程占满单核时，整机平均负载仍可能很低。

1. 点 **异常记录**，查看告警时间、持续时长、峰值、PID、父进程 ID、可执行文件路径，以及当时 CPU 和内存占用最高的各 5 个进程。
2. 若任务已经结束，进程仍在排行中持续高占用，核对 PID 后点击该行右侧的 **波形按钮**。LightWatch 会调用 macOS 自带的 `sample` 采集 3 秒调用栈并打开报告。
3. 对照正在运行的任务和代码检查热点函数。编译、索引和测试也会产生高负载，仅凭一次告警无法判定死循环或内存泄漏。LightWatch 不会自动暂停或终止进程。

系统保护的进程可能无法读取或取样。每次采样之间已经退出的短命进程也可能不会出现在排行里。

## 默认告警规则

每 5 秒采样一次。可在齿轮菜单修改单进程 CPU、内存、持续时间和整机 CPU 阈值。

| 监控对象 | 触发条件 | 持续时间 |
| --- | --- | ---: |
| 单进程 CPU | ≥ 90%（单核） | 60 秒 |
| 单进程内存 | ≥ 4 GB | 60 秒 |
| 整机 CPU | ≥ 85% | 120 秒 |
| 系统内存压力 | 偏高 | 60 秒 |
| 系统内存压力 | 严重 | 10 秒，压力升级时可提前提醒 |

同一轮的告警合并发送。同一进程的同类提醒有 10 分钟冷却期，期间仍记录状态变化。休眠、长时间采样中断或更改阈值后重新计时。

内存按 1 GB = 1024³ 字节显示。单进程使用 macOS 的 `phys_footprint` 指标，整机已用内存为估算值，可能与「活动监视器」略有差异。判断系统是否吃紧时，请结合内存压力与 Swap 变化。

## 本地数据与卸载

- 应用不主动联网，不采集完整命令行。为兼容早期版本，保留应用标识符 `local.qingshao.monitor` 和日志目录 `~/Library/Logs/QingShao/`。
- **日志目录** 可直接打开访达。异常记录达到约 2 MiB 后，下次写入时轮换并保留上一份。手动取样报告单独保存，不自动清理。分享前请检查用户名、文件路径和其他私密信息。
- 卸载时先关闭登录自启动，点详情面板中的 **退出 LightWatch**，再移除应用。按需保留或删除日志目录。

## 从源码构建

在 macOS 上安装 Xcode 或包含 Swift 和 macOS SDK 的命令行工具。无需第三方依赖。

```sh
git clone https://github.com/Jally3/LightWatch.git
cd LightWatch
./src/build.sh
open build/LightWatch.app
```

| 命令 | 用途 |
| --- | --- |
| `./src/build.sh` | 为当前 Mac 架构构建应用 |
| `UNIVERSAL=1 ./src/build.sh` | 构建包含 arm64 和 x86_64 的通用应用 |
| `./src/test.sh` | 测试悬浮窗、告警、日志和本机采样，含约 1.2 秒的单线程负载 |
| `./src/package.sh` | 在 `build/` 生成通用版 DMG 和同名 `.sha256` 文件 |

图形测试需要登录桌面会话。遇到问题时，欢迎[提交 Issue](https://github.com/Jally3/LightWatch/issues)，附上 macOS 版本、芯片类型和复现步骤。
