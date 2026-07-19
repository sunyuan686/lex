import AppKit
import SwiftUI

/// Lex visual tokens — restrained utility chrome, single accent, no neon/pill stack.
enum LexTheme {
    static let corner: CGFloat = 12
    static let controlCorner: CGFloat = 6
    static let panelWidth: CGFloat = 420
    static let translateHeight: CGFloat = 460
    static let ocrHeight: CGFloat = 340
    /// Soft inset well for paired panes.
    static let wellCorner: CGFloat = 8
    static let wellFill = Color.primary.opacity(0.045)

    /// Charcoal ink — primary weight, pin active, about mark.
    static let ink = Color(red: 0.11, green: 0.11, blue: 0.12)
    /// Soft fill for chips / hover wells.
    static let soft = Color(nsColor: .quaternaryLabelColor).opacity(0.18)
    /// Structural hairline.
    static let line = Color(nsColor: .separatorColor).opacity(0.55)
    /// Single accent (muted blue, sat < 80%) — focus / recording / status ok.
    static let accent = Color(red: 0.22, green: 0.45, blue: 0.82)
    static let warn = Color(red: 0.72, green: 0.42, blue: 0.12)
    static let danger = Color(red: 0.78, green: 0.22, blue: 0.20)
}

struct LexPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct LexToolButton: View {
    let systemName: String
    var isActive: Bool = false
    var help: String?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? LexTheme.ink : Color.secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: LexTheme.controlCorner, style: .continuous)
                        .fill(hovering || isActive ? LexTheme.soft : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(LexPressButtonStyle())
        .onHover { hovering = $0 }
        .help(help ?? "")
    }
}

struct LexServiceBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: LexTheme.controlCorner, style: .continuous)
                    .fill(LexTheme.soft)
            )
    }
}

struct LexCopyButton: View {
    let text: String
    var onCopy: (() -> Void)? = nil
    @State private var copied = false
    @State private var hovering = false

    var body: some View {
        Button {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if let onCopy {
                onCopy()
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            withAnimation(.easeOut(duration: 0.12)) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                withAnimation(.easeOut(duration: 0.12)) { copied = false }
            }
        } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(copied ? LexTheme.accent : Color.secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: LexTheme.controlCorner, style: .continuous)
                        .fill(
                            copied
                                ? LexTheme.accent.opacity(0.12)
                                : (hovering ? LexTheme.soft : Color.clear)
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(LexPressButtonStyle())
        .onHover { hovering = $0 }
        .help(copied ? "已复制" : "复制")
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}

struct LexPanelChrome<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background {
                ZStack {
                    VisualEffectBackground()
                    Color(nsColor: .windowBackgroundColor).opacity(0.55)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: LexTheme.corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: LexTheme.corner, style: .continuous)
                    .strokeBorder(LexTheme.line, lineWidth: 1)
            )
    }
}

struct LexToolbarBackground: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.03))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(LexTheme.line)
                    .frame(height: 1)
            }
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
