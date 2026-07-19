import AppKit
import SwiftUI

struct SettingsRootView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("通用", systemImage: "gearshape") }
            HotKeySettingsView()
                .tabItem { Label("快捷键", systemImage: "keyboard") }
            TranslateSettingsView()
                .tabItem { Label("翻译", systemImage: "globe") }
            OCRSettingsView()
                .tabItem { Label("OCR", systemImage: "text.viewfinder") }
            AboutSettingsView()
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 560, height: 420)
    }
}

struct GeneralSettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        Form {
            Toggle("登录时启动", isOn: $settings.launchAtLogin)
            Toggle("显示菜单栏图标", isOn: $settings.showMenuBarIcon)
            Toggle("失焦自动关闭", isOn: $settings.dismissOnResign)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct HotKeySettingsView: View {
    @StateObject private var model = HotKeySettingsModel()

    var body: some View {
        Form {
            hotkeyRow(
                title: "输入翻译",
                subtitle: "弹出面板，聚焦输入框",
                chord: model.input,
                slot: .input
            )
            hotkeyRow(
                title: "OCR翻译",
                subtitle: "框选识别后写入输入框并翻译",
                chord: model.ocrTranslate,
                slot: .ocrTranslate
            )
            hotkeyRow(
                title: "OCR",
                subtitle: "框选识别后弹出结果；默认复制，改后手动再复制",
                chord: model.pureOCR,
                slot: .pureOCR
            )

            if let statusMessage = model.statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("恢复默认") {
                model.restoreDefaults()
            }
        }
        .padding(20)
        .onAppear { model.reload() }
        .onDisappear { model.cancelRecording() }
    }

    @ViewBuilder
    private func hotkeyRow(
        title: String,
        subtitle: String,
        chord: HotKeyChord,
        slot: HotKeySettingsModel.Slot
    ) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            HotKeyRecorderButton(
                chord: chord,
                isRecording: model.activeSlot == slot,
                onTap: { model.toggle(slot) }
            )
        }
        .padding(.vertical, 4)
    }
}

struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(spacing: 4) {
                Text("LEX")
                    .font(.system(size: 20, weight: .semibold))
                Text("Version 0.1.0")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text("菜单栏翻译 / OCR 工具")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
