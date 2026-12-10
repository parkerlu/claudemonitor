import SwiftUI

/// The floating composer.
///
/// Keyboard-driven, because on a Mac your hands are already there: ⌘↩ sends,
/// ⌘1–4 switch tone, Esc puts it away. Everything reachable by key is also a
/// button, since the panel is often used with the pointer while reading a
/// conversation in another window.
struct ComposerView: View {
    @ObservedObject var viewModel: ComposeViewModel
    @ObservedObject var ui: ComposerUIState

    var onInsert: (String) -> Void
    var onDismiss: () -> Void

    @FocusState private var chineseFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if ui.isSideBySide {
                HStack(alignment: .top, spacing: 12) {
                    chineseField.frame(maxWidth: .infinity)
                    englishCard.frame(maxWidth: .infinity)
                }
            } else {
                englishCard
                chineseField
            }

            if let error = viewModel.errorMessage {
                errorRow(error)
            }
            toneChips
            footer
        }
        .padding(14)
        .frame(minWidth: 440, maxWidth: .infinity,
               minHeight: 300, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { takeFocus() }
        .onChange(of: ui.focusTick) { _, _ in takeFocus() }
        .onExitCommand { onDismiss() }
    }

    // MARK: Header

    /// Sits to the right of the window's close button, which the panel keeps
    /// even with its title hidden.
    private var header: some View {
        HStack(spacing: 10) {
            Spacer()

            Button {
                ui.isSideBySide.toggle()
            } label: {
                Image(systemName: ui.isSideBySide
                      ? "rectangle.split.1x2" : "rectangle.split.2x1")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(ui.isSideBySide ? "改为上下排列" : "改为左右排列（窗口变宽）")

            Button {
                ui.isPinned.toggle()
            } label: {
                Image(systemName: ui.isPinned ? "pin.fill" : "pin")
            }
            .buttonStyle(.plain)
            .foregroundStyle(ui.isPinned ? Color.accentColor : .secondary)
            .help(ui.isPinned
                  ? "已钉住：点窗外不收起，发送后也留在屏幕上"
                  : "钉住：点窗外不收起，发送后也不消失")
        }
    }

    // MARK: English

    private var englishCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(viewModel.isInstructionMode ? "英文 · 按指令生成" : "英文")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(viewModel.isInstructionMode ? Color.accentColor : .secondary)
                if viewModel.isTranslating {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }

            // 随内容长高，到上限后内部滚动。少了 fixedSize，Text 在高度不够时
            // 会截断成一行加省略号，而不是换行 —— 长句子根本读不到。
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(viewModel.english.isEmpty ? " " : viewModel.english)
                        .font(.title3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { insert() }

                    if !viewModel.backTranslation.isEmpty {
                        Divider()
                        Text(viewModel.backTranslation)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            // 吃掉窗口多出来的高度。原来这里是「量内容多高、封顶 260」，
            // 那是窗口还不能缩放时的权宜之计 —— 现在能拉了，封顶只会在底部留死白。
            .frame(maxHeight: .infinity)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.accentColor.opacity(viewModel.canInsert ? 0.12 : 0.05))
        )
    }

    // MARK: Tone

    private var toneChips: some View {
        HStack(spacing: 6) {
            ForEach(Array(Tone.allCases.enumerated()), id: \.element.id) { index, tone in
                Button {
                    viewModel.tone = tone
                } label: {
                    Text(tone.label)
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(
                                viewModel.tone == tone
                                    ? Color.accentColor.opacity(0.22)
                                    : Color.secondary.opacity(0.12)
                            )
                        )
                        .foregroundStyle(viewModel.tone == tone ? Color.accentColor : .primary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Spacer()
        }
    }

    // MARK: Chinese

    private var chineseField: some View {
        ZStack(alignment: .topLeading) {
            if viewModel.chinese.isEmpty {
                Text("用中文说 · # 开头让 AI 按要求写")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $viewModel.chinese)
                .focused($chineseFocused)
                .font(.title3)
                .frame(minHeight: 60, maxHeight: .infinity)
                .scrollContentBackground(.hidden)
        }
        .frame(maxHeight: .infinity)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.10)))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.context.isEmpty ? viewModel.pasteContext() : viewModel.clearContext()
            } label: {
                Label(
                    viewModel.context.isEmpty ? "粘贴对方的话" : "清除上下文",
                    systemImage: viewModel.context.isEmpty ? "doc.on.clipboard" : "xmark.circle"
                )
                .font(.footnote)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            if !viewModel.context.isEmpty {
                Text(viewModel.context)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            Text("Esc 收起")
                .font(.caption)
                .foregroundStyle(.tertiary)

            // Carries ⌘↩ as well, so the shortcut and the button can never drift
            // apart. It pastes into whatever you were typing in; the actual send
            // is still your keystroke over there.
            Button("发送  ⌘↩") { insert() }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canInsert)
        }
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("重试") { viewModel.retry() }
                .font(.footnote)
                .buttonStyle(.plain)
        }
    }

    private func insert() {
        guard viewModel.canInsert else { return }
        onInsert(viewModel.english)
    }

    /// 先置 false 再置 true。如果只置 true，而状态本来就是 true、实际却没拿到
    /// first responder，SwiftUI 会当成没变化而什么都不做 —— 那正是这个 bug 的样子。
    private func takeFocus() {
        chineseFocused = false
        DispatchQueue.main.async { chineseFocused = true }
    }
}
