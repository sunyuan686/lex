import SwiftUI

struct TranslateSettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared
    @State private var showEditor = false
    @State private var editing = ServiceProvider(
        id: "",
        name: "",
        kind: .translate,
        isBuiltin: false,
        isEnabled: true,
        apiKey: "",
        baseURL: ""
    )

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Form {
                    Picker("默认目标语言", selection: Binding(
                        get: { settings.targetLanguage },
                        set: { settings.targetLanguage = $0 }
                    )) {
                        ForEach(TargetLanguage.allCases) { lang in
                            Text(lang.title).tag(lang)
                        }
                    }

                    Picker("当前翻译服务", selection: $settings.currentTranslateServiceID) {
                        ForEach(settings.enabledTranslateServices) { item in
                            Text(item.name).tag(item.id)
                        }
                    }

                    Toggle("OCR 后自动翻译", isOn: $settings.autoTranslateAfterOCR)
                }

                Text("翻译服务管理")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(settings.translateServices) { item in
                    ServiceRow(
                        item: item,
                        onToggle: {
                            var updated = item
                            if item.isBuiltin && item.isEnabled { return }
                            updated.isEnabled.toggle()
                            settings.upsertTranslate(updated)
                        },
                        onEdit: {
                            editing = item
                            showEditor = true
                        },
                        onDelete: {
                            settings.deleteTranslate(id: item.id)
                        }
                    )
                }

                Button("添加翻译服务") {
                    editing = ServiceProvider(
                        id: UUID().uuidString,
                        name: "",
                        kind: .translate,
                        isBuiltin: false,
                        isEnabled: true,
                        apiKey: "",
                        baseURL: "https://api.openai.com/v1"
                    )
                    showEditor = true
                }
                .buttonStyle(.bordered)
            }
            .padding(20)
        }
        .sheet(isPresented: $showEditor) {
            ServiceEditorSheet(provider: $editing, title: "翻译服务") {
                settings.upsertTranslate(editing)
                showEditor = false
            } onCancel: {
                showEditor = false
            }
        }
    }
}

struct OCRSettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared
    @State private var showEditor = false
    @State private var editing = ServiceProvider(
        id: "",
        name: "",
        kind: .ocr,
        isBuiltin: false,
        isEnabled: true,
        apiKey: "",
        baseURL: ""
    )

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Form {
                    Picker("当前 OCR 服务", selection: $settings.currentOCRServiceID) {
                        ForEach(settings.enabledOCRServices) { item in
                            Text(item.name).tag(item.id)
                        }
                    }
                }

                Text("OCR 服务管理")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(settings.ocrServices) { item in
                    ServiceRow(
                        item: item,
                        onToggle: {
                            var updated = item
                            if item.isBuiltin && item.isEnabled { return }
                            updated.isEnabled.toggle()
                            settings.upsertOCR(updated)
                        },
                        onEdit: {
                            editing = item
                            showEditor = true
                        },
                        onDelete: {
                            settings.deleteOCR(id: item.id)
                        }
                    )
                }

                Button("添加 OCR 服务") {
                    editing = ServiceProvider(
                        id: UUID().uuidString,
                        name: "",
                        kind: .ocr,
                        isBuiltin: false,
                        isEnabled: true,
                        apiKey: "",
                        baseURL: ""
                    )
                    showEditor = true
                }
                .buttonStyle(.bordered)

                Text("自定义 OCR：POST JSON {\"image_base64\": \"...\"}，响应 {\"text\": \"...\"}，Header 带 Bearer Key。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .sheet(isPresented: $showEditor) {
            ServiceEditorSheet(provider: $editing, title: "OCR 服务") {
                settings.upsertOCR(editing)
                showEditor = false
            } onCancel: {
                showEditor = false
            }
        }
    }
}

struct ServiceRow: View {
    let item: ServiceProvider
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.semibold))
                    if item.isBuiltin {
                        Text("系统")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text(item.isBuiltin ? "内置，无需配置" : (item.baseURL.isEmpty ? "未设置 Base URL" : item.baseURL))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { _ in onToggle() }
            ))
            .labelsHidden()
            .disabled(item.isBuiltin)
            if !item.isBuiltin {
                Button("编辑", action: onEdit)
                Button("删除", role: .destructive, action: onDelete)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct ServiceEditorSheet: View {
    @Binding var provider: ServiceProvider
    let title: String
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField("名称", text: $provider.name)
            SecureField("API Key", text: $provider.apiKey)
            TextField("Base URL（可选）", text: $provider.baseURL)
            HStack {
                Spacer()
                Button("取消", action: onCancel)
                Button("保存") {
                    guard !provider.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                          !provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    onSave()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
