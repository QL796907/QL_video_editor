# AGENTS.md

给在这个仓库里改代码的代理看的约定。修改规则时，同步改 `.cursor/rules/project-rules.mdc`，两处说法保持一致。

## 项目现状

轻剪（`ql_video_editor`）。Flutter 应用在 `apps/ql_editor`（Windows 和 Android），命令行 MCP 在 `apps/ql_mcp`。剪辑逻辑只在 `packages/editor_core`，MCP 工具在 `packages/editor_mcp`。工程文件是 `.qlproj`。

桌面端启动后在本机打开 HTTP MCP，界面右上角「给 AI 用」可以复制连接。命令行 `ql_mcp` 用 stdio，配置示例在 `examples/cursor-mcp.json`。Android 默认不打开 MCP；界面里打开「允许同一网络里的手机连接」后才会监听。

本机开发环境由 `tool/install-sdk.sh` 安装：Flutter 在 `~/sdk/flutter`，Android SDK 在 `~/sdk/android-sdk`，签名钥匙在 `~/sdk/signing`（不进仓库）。GitHub Actions 发版时从仓库密钥读取同一把钥匙：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。密钥还没配到 GitHub 时，CI 会打出用调试钥匙签名的 APK，并在日志里说明。

Windows 安装包只能在 GitHub Actions 的 Windows 机器上编。打 `v*` 标签会同时上传安装包和 APK。

## 提交

每完成一轮更改目标，在 `main` 上自动 commit 并 push 到 `origin/main`。

- 不要另开分支。
- 不要创建、更新或等待 Pull Request。
- 一轮里的改动合成一次提交，提交说明写清这轮做了什么。
- 这一轮还没做完（包括 Android 验收没过）时，不要用「完成」收尾。需要先把进度存上时，提交说明里写明未完成的事项和原因。

## 发版

每次发版必须同时附带两个文件，缺一不可：

- Windows 安装包
- Android APK

两个文件都放进同一次 GitHub Release。还没做出这两个包，就不能当作一次发版。

Android SDK 和签名钥匙放在环境里，不提交进仓库，这样换机器还能继续打包、签名：

- Android SDK 装进开发环境（环境的安装步骤或环境快照），并写好 `ANDROID_HOME` 一类路径。不要只装在某一次临时会话里。
- 签名钥匙只放环境密钥：keystore 文件、store 密码、key 别名、key 密码。仓库里不放钥匙，也不写密码；`.gitignore` 忽略 `*.jks`、`*.keystore`。
- 还没有钥匙时生成一对，立刻存进环境密钥，之后一直用这一对签 release APK，保证用户能覆盖安装。
- 新机器或新会话从环境里取 SDK 和钥匙。环境里还没有时要补上，不能临时换一把新钥匙发版。

## AGENTS.md 维护

- 根目录没有 `AGENTS.md` 时，自动创建。文件名用 `AGENTS.md`。
- 每完成一轮更改目标后，只改这份文件里实际有变化的部分。
- 不要因为一轮小改动就重写整份文件。

## Android 验收

验收标准：本机 Android 编译通过，这一轮才算做完。

- 仓库里已有 Android 工程时，用该工程自己的 Gradle 任务编译（发版用 release 包，其余用工程里对应的 debug/release 任务），编译命令退出码必须为 0。
- 这台机器暂时编不了时，必须在给用户的说明里写清楚，不能写成已完成。算「编不了」的情况包括：没有 Android SDK、Android SDK 路径不可用、Gradle 起不来、依赖同步失败、编译失败。
- 说明里写上实际原因（缺什么、命令是什么、关键报错是什么）。不要改口说「应该能编过」或跳过不提。

## 代理

需要访问外网时（下载依赖、访问 GitHub、Gradle/Maven 同步失败等），可以走本机代理 `127.0.0.1:10808`。

- 该端口常见为 SOCKS5：`socks5://127.0.0.1:10808`
- 若本地客户端在这个端口提供的是 HTTP 代理：`http://127.0.0.1:10808`

先按客户端实际协议试一种，不通再试另一种。只在需要时使用，不要把代理地址写进业务代码或提交进仓库。

## README

第一次发版时，自动把根目录 `README.md` 写成给下载安装的人看的说明。之后每次发版，按同一要求更新已经变化的部分（下哪个包、怎么装、第一次怎么用、会卡住人的提示）。

这份 README 同时用作 GitHub Release 的说明，两处内容保持一致。

要求：

- 读者是会下载安装、但不懂代码的普通人。
- 逻辑通顺、简洁、无歧义，一两分钟能读完。
- 用中文 Markdown。语气轻松、好读，不夸张。
- 顺序固定：先说这是什么、能帮什么忙；再说下哪个包；怎么安装、怎么打开；第一次怎么用；最后补几条真会卡住人的小提示。
- Windows 用户对应 Windows 安装包，手机用户对应 APK。文件名写这次发版里实际上传的名字。
- 不要写技术栈、编译、API、贡献指南等开发者内容。
- 还没发过版时，不要提前把 README 写成这份安装说明，也不要写成开发者文档。

## 最近一轮

2026-11-28 22:40–22:50（北京时间）发出三个版本，每个都有 Windows 安装包和 APK：

- v0.1.0：`QingJian-Setup-0.1.0.exe`、`QingJian-0.1.0.apk`
- v0.2.0：界面在 AI 修改时显示「AI 正在编辑」
- v0.3.0：说明里写明动图可以导出 GIF 或 WebP

本机 `flutter build apk --debug` 和 `flutter build apk --release` 都通过。本机 release 证书 SHA-256 是 `db7939d79152c519e56ce8fac2c891a76adee661246a5540bc2fda3fbe20a755`，钥匙在 `~/sdk/signing/ql-release.jks`。GitHub 还没配签名密钥，Actions 上的 APK 暂时用调试钥匙。配上 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD` 之后，新包才会用同一把钥匙；已经装过调试签名包的手机要先卸掉再装。钥匙文件不要提交。
