# StepX Neo 试用成功：我怎样用 Mac 让手机听懂「返回桌面」

**照相机先生（王崟海）** · [@iyinhai](https://github.com/iyinhai) · <13071879111@qq.com> · 2026 年 12 月 22 日

我在 [qybaihe/skyphone](https://github.com/qybaihe/skyphone) 的基础上，给自己的 StepX Neo 做了一个 Mac 启动脚本。第一次测试，我把手机停在系统设置页，用「返回桌面，然后停止」这条语音指令做测试。手机回到了桌面。我在 Mac 上结束了会话，随后又拔掉数据线，单独验证了无线投屏。

这次最有用的经验是把 **ChatGPT 登录、手机配对、语音控制** 分开验证。Mac 上登录成功，只说明账号凭据已经保存。手机能不能拔线，取决于无线 ADB 能否独立连接。

[查看启动脚本](../scripts/skyphone-stepx.command) · [查看无线判断的修改](../src/reconnect.rs) · [上游 v0.3.0 下载](https://github.com/qybaihe/skyphone/releases/tag/v0.3.0)

## 哪些操作在真机上跑通了

手机是 StepX Neo（系统型号 PZ261A），Android 16，屏幕 1200 × 2670。电脑是 Apple M5 Mac，32 GB 内存。使用 Skyphone CLI v0.3.0、ADB 37.0.1 和 Skyphone 下载的 scrcpy-server v5.1。

| 场景 | 我做了什么 | 观察到的结果 |
| --- | --- | --- |
| USB 投屏 | 用 `--dry-run` 测试动态画面 | 474 × 1056，5 秒 88 帧，约 17.6 fps |
| USB 语音 | 浏览器登录，选择手机麦克风，发出返回桌面的指令 | Skydive 会话和 WebRTC 数据通道均已建立，手机从设置页回到桌面 |
| 无线操作 | 保留 USB 线，明确指定无线设备，打开设置并执行 Home 手势 | 手机回到了桌面 |
| 拔线复核 | 确认 ADB 只剩无线设备，再做本地投屏测试 | 474 × 1056，3 秒 37 帧，约 12.3 fps |

帧率来自短时间采样，静止画面和滑动画面的结果会不同。**拔线后测的是本地投屏，语音是在 USB 下验证的。** 没有测试微信发消息、小红书发帖或闲鱼交易，也没有验证安卓独立 APK 或本地开源模型。

## 我改了什么

- **双击启动。** [macOS 脚本](../scripts/skyphone-stepx.command) 只选择绑定过的手机。两条连接都在时优先 USB，`--wifi` 强制走无线。开始共享前会提示并再次核对设备。
- **不用把序列号写进脚本。** 公开版用 `--bind` 在自己的 Mac 上记录目标手机，文件是 `~/.skyphone/stepx-device`，权限为 `0600`。这一步只负责选对手机，Android 无线配对还要单独完成。
- **识别无线设备名。** 拔线后，ADB 显示的有时是以 `._adb-tls-connect._tcp` 结尾的服务名。上游 v0.3.0 按有没有冒号区分连接，可能把这种名称认作 USB。我在 [Rust 代码](../src/reconnect.rs) 里补了这一种判断。使用上游发布的 CLI 时，脚本会显式设置无线参数为 15 fps、2 Mbps。

真机测试使用的是上游二进制和最初的自用脚本。公开版把设备绑定独立出来，还补了 Rust 判断和离线测试。我用公开版脚本的 `--wifi --check` 复核了这台真机的无线连接。下文用上游 CLI 即可复现，无须先编译 Rust。

## 在另一台 Mac 上复现

### 1. 准备 CLI 和脚本

安装 [Android Platform Tools](https://developer.android.com/tools/releases/platform-tools) 或用 Homebrew 安装 `android-platform-tools`。从 [上游发布页](https://github.com/qybaihe/skyphone/releases/tag/v0.3.0) 下载适合 Mac 芯片的 **CLI 压缩包**，用发布页的 `SHA256SUMS.txt` 校验，解压后将 `skyphone` 放入 `~/.local/bin` 或其他 PATH 目录。

```sh
export PATH="$HOME/.local/bin:$PATH"
adb version
skyphone --version
git clone https://github.com/iyinhai/skyphone.git
cd skyphone
./scripts/skyphone-stepx.command --help
```

### 2. 先用数据线确认设备

手机开启「开发者选项 → USB 调试」，解锁并接上 Mac。首次连接时核对手机上的授权提示，允许自己的电脑调试。只连接一台 USB 手机。

```sh
adb devices
./scripts/skyphone-stepx.command --bind
./scripts/skyphone-stepx.command --check
```

如果状态是 `unauthorized`，先处理手机上的授权弹窗。看到 `device` 再继续。`--check` 只检查设备连接，不登录、不投屏、不开麦。

### 3. 配对无线调试

让 Mac 和手机连接同一个可信 Wi-Fi。在手机上进入「开发者选项 → 无线调试」，打开开关，允许当前网络，然后选择「使用配对码配对设备」。

**两个端口容易混淆。** 配对弹窗里的端口交给 `adb pair`，无线调试主页上的端口交给 `adb connect`。在 Mac 终端执行下面的命令，按提示输入手机当前显示的地址和端口。

```sh
printf '配对弹窗中的 IP:端口 > '
read -r pair_address
adb pair "$pair_address"
```

在终端提示时输入手机上的六位配对码。配对完成后回到无线调试主页。

```sh
printf '无线调试主页上的 IP:端口 > '
read -r connect_address
adb connect "$connect_address"
./scripts/skyphone-stepx.command --wifi --check
```

看到 Wi-Fi 连接成功后，拔掉数据线，再运行一次 `./scripts/skyphone-stepx.command --check`。只有无线设备在线时，可以在桌面上做短时投屏测试。

```sh
skyphone run --dry-run --dry-run-secs 3 --fps 15 --bitrate 2000000
```

本地测试不连接 Skydive，但可能唤醒屏幕、回到桌面并滑动来测量帧率。若同时出现多条设备记录，用 `adb devices` 查看，并给命令加上 `--device` 和对应的无线设备名。

### 4. 启动语音

```sh
skyphone login
./scripts/skyphone-stepx.command
```

浏览器登录通常只需做一次。以后可以直接在 Finder 里双击 `skyphone-stepx.command`。解锁手机，退出私人应用，按回车开始。等终端提示 `Voice input active`，再对手机说「打开系统设置」或「返回桌面」。在 Mac 终端按 **Control+C** 结束会话。

启动时选择 USB 或 Wi-Fi，运行中换连接请先结束再启动。Mac 需要保持唤醒并能访问 Skydive。实时语音需要账号具备相应权限，不能仅凭套餐名称判断。

## 我遇到的三个问题

| 现象 | 解决方法 |
| --- | --- |
| 无线调试开着，Mac 仍找不到手机 | 我发现手机和电脑连在不同网络。换到同一个 Wi-Fi 后，才看到了无线服务。如果路由器开启设备隔离，先换到允许设备互访的可信网络。 |
| 配对过了，重开无线调试却连不上 | 连接端口可能变化。先用 `--wifi --check` 尝试自动发现，再用主页上的新地址执行 `adb connect`。 |
| 终端显示 Home 已执行，屏幕仍在设置页 | 在这台手机的一次无线测试中，按键方式没有让画面切换，改用 `skyphone nav home` 的默认手势后成功。多条连接时记得明确指定 `--device`。 |

## 换成开源 Computer Use，还能复用什么

下一步我想保留现有的无线 ADB 配对，换一个开源智能体做同样的「返回桌面」测试。手机侧仍然负责提供屏幕信息和执行动作，Mac 上的智能体读取界面、选择动作，再检查结果。

可以先用 [Mobile MCP](https://github.com/mobile-next/mobile-mcp) 把界面控件和点击能力接给已有的智能体，或试 [Open-AutoGLM](https://github.com/zai-org/Open-AutoGLM) 的手机任务流程。要复现对着手机说话的体验，还得接入麦克风、语音识别和停止控制。这两条路线都还没有在这台 StepX Neo 上实测。

## 使用边界和复查

开启实时语音后，屏幕内容和手机麦克风会传给 Skydive。脚本只在会话开始前提示，工具不会对每一次点击都弹窗确认。不要在共享过程中打开支付、验证码或私密聊天页面。用完可关闭手机的无线调试。不要上传 `auth.json`、配对码、设备序列号或原始日志。

本仓库沿用[上游 MIT 许可证](../LICENSE)。启动脚本测试使用模拟设备，无需连接真机。若要运行 Rust 测试，请先按[编译说明](../CONTRIBUTING.md)安装依赖。

```sh
python3 tests/test_stepx_launcher.py
cargo test --locked --lib reconnect::tests
```

延伸阅读：[Android 官方无线调试说明](https://developer.android.com/tools/adb?hl=zh-cn#wireless) · [Skyphone 安全说明](../SECURITY.md) · [上游项目](https://github.com/qybaihe/skyphone)
