# LEX

macOS 菜单栏轻量翻译 / OCR 工具。

## 下载安装

在 GitHub [Releases](https://github.com/sunyuan686/lex/releases) 页面下载最新版本：

| 文件 | 说明 |
| --- | --- |
| `LEX-<版本>.dmg` | 推荐。打开后把 LEX 拖进「应用程序」 |
| `LEX-<版本>.zip` | 与 DMG 内容相同的压缩包 |

安装步骤：

1. 下载 `LEX-<版本>.dmg`
2. 双击打开，把 `LEX` 拖到 `Applications`（应用程序）文件夹
3. 从「应用程序」或 Spotlight 启动 LEX，菜单栏会出现图标
4. 第一次使用截图 OCR 时，在「系统设置 → 隐私与安全性 → 屏幕录制」中为 LEX 打开开关（授权后可能需要重新打开 App 生效）

安装包已使用 Developer ID 签名并通过 Apple 公证，首次打开无需手动放行。

## 系统要求

| 项目 | 要求 |
| --- | --- |
| macOS | **14.0 Sonoma** 或更新版本 |
| 硬件 | Apple Silicon（M 系列）与 Intel Mac 均支持（通用二进制） |
| 屏幕录制权限 | 截图 OCR 翻译、纯 OCR 需要，在系统设置中为 LEX 开启 |
| 网络 | 翻译需要联网；系统 OCR（Vision）在本机离线完成 |

## 默认快捷键

| 功能 | 快捷键 |
| --- | --- |
| 输入翻译 | ⌥A |
| 截图 OCR 翻译 | ⌥S |
| 纯 OCR | ⇧⌥S |

可在设置中修改。

## 命名

LEX = lexicon（词库 / 词义）。

## 功能

- 菜单栏常驻
- 快捷键弹出翻译面板，输入文本翻译
- 快捷键截图 OCR，识别结果写入输入框并翻译
- 快捷键纯 OCR：弹出识别结果，默认可复制到剪贴板；修改后手动再复制
- 翻译 / OCR 服务商分列管理，支持自定义提供商

## 形态

原生 macOS 菜单栏 App。面板即用即走，不做重型窗口。

## 开发

本机启动（固定签名 + 固定路径，屏幕录制授权可复用）：

```bash
./run-signed.sh
```

会安装到 `~/Applications/LEX.app`，使用 `project.yml` 中 `DEVELOPMENT_TEAM`（当前 `6H43LM8996`）的 Apple Development 签名。不要再跑 `/tmp/Lex.app` 或未签名包。

也可用 Xcode 打开 `Lex.xcodeproj`，Signing 选同一团队后 Run。

## 发布（Developer ID 直接分发）

产物：`dist/LEX-<version>.dmg` 与 `dist/LEX-<version>.zip`（通用二进制，Developer ID 签名 + 公证 + 装订，用户双击即开；最低系统 macOS 14.0）。

第一次需要做的准备：

1. Xcode → Settings → Accounts 登录付费团队（`DEVELOPMENT_TEAM`，当前 `6H43LM8996`）
2. 生成 App 专用密码（account.apple.com → Sign-In and Security → App-Specific Passwords），保存公证凭证：

```bash
xcrun notarytool store-credentials lex-notary
```

之后每次发布：

```bash
./release.sh             # 构建 + 公证 + 打包到 dist/
./release.sh --github    # 同上，并创建/更新 GitHub Release 上传 DMG + zip
```

流程：`xcodebuild archive` → `-exportArchive`（`developer-id`，Xcode 自动签名，Developer ID 证书由 Apple 远程托管，本机无需安装）→ App 公证 + 装订 → 打包 DMG → DMG 公证 + 装订 → `spctl` 校验。`--github` 会用 `gh` CLI 打 tag `v<version>` 并创建 Release（已存在则覆盖上传附件）。版本号在 `project.yml` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` 里改（也可 `LEX_BUILD_NUMBER=2 ./release.sh` 临时覆盖）。

详见 [DESIGN.md](./DESIGN.md)。
