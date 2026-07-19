import AppKit
import SwiftUI

struct TranslatePanelView: View {
    @ObservedObject private var state = AppState.shared
    @ObservedObject private var settings = SettingsStore.shared
    @State private var focusInput = true

    var body: some View {
        LexPanelChrome {
            VStack(spacing: 0) {
                toolbar

                // Source slightly taller — editing is primary; both still scroll when long.
                GeometryReader { geo in
                    let gap: CGFloat = 8
                    let sourceH = (geo.size.height - gap) * 0.56
                    let resultH = geo.size.height - gap - sourceH
                    VStack(spacing: gap) {
                        sourcePane
                            .frame(width: geo.size.width, height: sourceH)
                        resultPane
                            .frame(width: geo.size.width, height: resultH)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 10)
            }
            .frame(width: LexTheme.panelWidth, height: LexTheme.translateHeight)
        }
        .onReceive(NotificationCenter.default.publisher(for: .lexFocusTranslateInput)) { _ in
            focusInput = false
            DispatchQueue.main.async { focusInput = true }
        }
        .onAppear { focusInput = true }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            LexToolButton(
                systemName: state.translatePinned ? "pin.fill" : "pin",
                isActive: state.translatePinned,
                help: state.translatePinned ? "取消钉住" : "钉住"
            ) {
                state.translatePinned.toggle()
            }

            HStack(spacing: 5) {
                Text(state.routeSourceTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Image(systemName: "arrow.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Menu {
                    ForEach(TargetLanguage.allCases) { lang in
                        Button {
                            state.setTargetLanguage(lang)
                        } label: {
                            HStack {
                                Text(lang.title)
                                if settings.targetLanguage == lang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(state.routeTargetTitle)
                            .font(.system(size: 12, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("选择目标语言")
            }
            .padding(.leading, 2)

            Spacer(minLength: 8)

            LexServiceBadge(title: settings.currentTranslateService.name)

            LexToolButton(systemName: "xmark", help: "关闭") {
                PanelController.shared.hideTranslate(force: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(LexToolbarBackground())
    }

    private var sourcePane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("原文")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.4)
                Spacer(minLength: 0)
                Text("Enter 翻译 · ⇧Enter 换行")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                LexCopyButton(text: state.translateSource)
            }

            SubmitTextEditor(
                text: $state.translateSource,
                onSubmit: { state.translateCurrent() },
                shouldBecomeFirstResponder: focusInput
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(8)
        .background(paneWell)
    }

    private var resultPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("译文")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.4)
                Spacer()
                LexCopyButton(text: state.translateResult)
            }

            ScrollView {
                resultBody
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(8)
        .background(paneWell)
    }

    @ViewBuilder
    private var resultBody: some View {
        if state.isTranslating {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("翻译中…")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 2)
        } else if let error = state.translateError, state.translateResult.isEmpty {
            Text(error)
                .font(.system(size: 13))
                .foregroundStyle(LexTheme.danger)
                .fixedSize(horizontal: false, vertical: true)
        } else if state.translateResult.isEmpty {
            Text("等待输入…")
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        } else {
            Text(state.translateResult)
                .font(.system(size: 15))
                .lineSpacing(3)
                .textSelection(.enabled)
        }
    }

    private var paneWell: some View {
        RoundedRectangle(cornerRadius: LexTheme.wellCorner, style: .continuous)
            .fill(LexTheme.wellFill)
            .overlay(
                RoundedRectangle(cornerRadius: LexTheme.wellCorner, style: .continuous)
                    .strokeBorder(LexTheme.line.opacity(0.7), lineWidth: 1)
            )
    }
}

struct OCRPanelView: View {
    @ObservedObject private var state = AppState.shared
    @ObservedObject private var settings = SettingsStore.shared
    @FocusState private var focused: Bool

    var body: some View {
        LexPanelChrome {
            VStack(spacing: 0) {
                toolbar

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("识别结果")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                            .tracking(0.4)
                        Spacer(minLength: 0)
                        statusText
                        LexCopyButton(text: state.ocrText, onCopy: {
                            state.copyOCRManually()
                        })
                    }

                    if let ocrError = state.ocrError, state.ocrText.isEmpty {
                        Text(ocrError)
                            .font(.system(size: 13))
                            .foregroundStyle(LexTheme.danger)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    } else {
                        TextEditor(text: $state.ocrText)
                            .font(.system(size: 15))
                            .scrollContentBackground(.hidden)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .focused($focused)
                            .onChange(of: state.ocrText) { _ in
                                state.noteOCREdited()
                            }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: LexTheme.wellCorner, style: .continuous)
                        .fill(LexTheme.wellFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: LexTheme.wellCorner, style: .continuous)
                                .strokeBorder(LexTheme.line.opacity(0.7), lineWidth: 1)
                        )
                )
                .padding(12)
            }
            .frame(width: LexTheme.panelWidth, height: LexTheme.ocrHeight)
        }
        .onReceive(NotificationCenter.default.publisher(for: .lexFocusOCRInput)) { _ in
            focused = true
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            LexToolButton(
                systemName: state.ocrPinned ? "pin.fill" : "pin",
                isActive: state.ocrPinned,
                help: state.ocrPinned ? "取消钉住" : "钉住"
            ) {
                state.ocrPinned.toggle()
            }

            Text("OCR")
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.3)

            Spacer(minLength: 8)

            LexServiceBadge(title: settings.currentOCRService.name)

            LexToolButton(systemName: "xmark", help: "关闭") {
                PanelController.shared.hideOCR(force: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(LexToolbarBackground())
    }

    @ViewBuilder
    private var statusText: some View {
        switch state.ocrStatus {
        case .copied:
            Text("已复制")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LexTheme.accent)
        case .dirty:
            Text("已修改")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LexTheme.warn)
        case .idle:
            EmptyView()
        }
    }
}
