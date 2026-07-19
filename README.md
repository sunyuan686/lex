# LEX

macOS 菜单栏轻量翻译 / OCR 工具。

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
cd /Users/sunyuan/Desktop/project/lex
./run-signed.sh
```

会安装到 `~/Applications/LEX.app`，始终用个人团队 `6H43LM8996` 的 Apple Development 签名。不要再跑 `/tmp/Lex.app` 或未签名包。

也可用 Xcode 打开 `Lex.xcodeproj`，Signing 选同一团队后 Run。

详见 [DESIGN.md](./DESIGN.md)。
