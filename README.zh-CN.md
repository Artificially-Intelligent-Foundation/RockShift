# RockShift

[English](README.md) | [繁體中文](README.zh-TW.md)

RockShift 是桌面电脑操作助手。输入任务后，它可以读取应用窗口、操作控件并报告结果。你可以配置自己的模型 API，也可以使用实时视频和决策模型进行操作审核。

本检出是经过修改的分支。一些旧的开发文档描述上游版本；使用前请核对代码和以下设置指南。

## 在 macOS 上安装

当前检出支持 macOS 14 及以上版本。构建需要 Xcode、命令行工具、Node.js 20 或更新版本以及 npm。

```sh
npm ci
native/build.sh --control --adhoc
app/build.sh --adhoc --worktree-service
native/install-control.sh
```

安装脚本使用 `sudo -n`，运行前需要该命令可用的管理员权限。桌面应用安装在 `/Library/OpenSkydive` 并链接到“应用程序”，OpenSkydive Control 保存在用户的 Application Support 文件夹中。更新和签名说明见 [macOS 控制助手](docs/macos-control-helper.md)。

如需在终端使用命令，请在检出目录中运行 `npm link`。命令名称为 `rockshift`；`openskydive` 保留为兼容别名。现有应用标识、配置路径和钥匙串名称保持不变。

打开应用后，按提示向 OpenSkydive Control 授予辅助功能和屏幕录制权限。语音输入需要麦克风权限。只更新桌面应用时会保留已登记的助手；更改助手可能需要重新授权。

## 配置模型

打开“设置 > 模型”。在“提供商”中选择或添加服务商，填写基础 URL、模型 ID、坐标格式和 API 密钥。模型需要支持工具调用和截图理解。macOS 应用可以将输入的密钥保存在钥匙串中，也可以从环境变量读取。点击“保存并重启服务”。

新配置包含 `local-qwen4` 本地预设，地址为 `http://127.0.0.1:8130/v1`。它需要单独运行的兼容模型服务器。要使用其他模型，请修改或添加提供商。API 服务商可能对请求和截图收费。

使用实时视频时，在同一页面开启“实时视频”，选择 Gemini Live 或 Doubao Seed-Realtime，填写模型和密钥。模型 ID 可以自定义；自定义端点必须使用所选服务的协议。其他实时协议需要适配器。实时视频会向所选服务商发送窗口图像，可能产生费用。

## 决策模型与确认

在“决策模型”中开启操作审核，选择 TypeSafe Jev、Liquid AI d1 或自定义 System One 兼容 API。根据需要填写 URL、模型 ID 和密钥。对于不明确的操作，RockShift 会向该服务商发送任务指令、应用名称和操作类型。任务指令本身可能包含私人信息。

决策模型可以要求审核，不能授予权限，也不能保证发现所有风险操作。“审核每个操作”会要求确认内置规划器的每个输入操作。外部任务及审核范围见 [决策模型](docs/decision-models.md)。

## 使用

打开命令栏，输入或说出任务，然后检查结果。使用停止按钮中断任务。安装的助手支持时，助手可以使用截图和辅助功能信息进行点击、输入、窗口内拖动、选择原生菜单项和显示临时屏幕标注。确认提示支持 Tab 允许和 Esc 拒绝。模型描述可能不完整，请在允许前检查操作。

快速模式使用较短提示、较小截图、并行模型请求和较短等待。它可能增加 API 费用，也可能使小字更难辨认。详见 [快速模式](docs/fast-mode.md)。

## 问题排查

- 如果无法操作或查看窗口，请检查助手在 macOS 系统设置中的辅助功能和屏幕录制权限。
- 如果服务商没有响应，请检查 URL、模型 ID、密钥和服务器状态。本地模型服务器需要单独启动。
- 如果实时模型失败，请检查所选协议、模型 ID 和凭据是否匹配。
- 如果重新构建了助手，macOS 可能要求重新授权。详见 [macOS 控制助手](docs/macos-control-helper.md)。
- 安全模式下的应用内服务需要每次启动时生成的凭据。外部 MCP 客户端需要单独集成。

配置细节见 [自定义设置](docs/custom-setup.md)。开发文档位于 [docs](docs/)。

## 许可与署名

RockShift 源码可用。Zenith 有权许可的新贡献使用 [MITNC Strict](LICENSE)；[上游 MIT 授权](LICENSES/OpenSkydive-MIT.txt)、先前授权和第三方许可继续有效。详见 [许可范围](docs/license-scope.md) 和 [NOTICE](NOTICE.md)。 维护者代理政策见 [CLAUDE.md](CLAUDE.md)。
