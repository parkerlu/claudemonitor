import SwiftUI

/// Panel-shape state: not settings, just how the window happens to be arranged
/// right now.
@MainActor
final class ComposerUIState: ObservableObject {

    /// Pinned: clicking away does not put the panel back, and inserting leaves
    /// it open so you can write the next line straight after.
    @Published var isPinned = false

    /// Chinese and English side by side in a wider window, rather than stacked.
    ///
    /// Deliberately not persisted — this is a per-moment choice, like resizing a
    /// window, not a preference worth remembering. Tone is the opposite and is
    /// stored; see `ComposeViewModel.tone`.
    @Published var isSideBySide = false

    /// 每次唤出 +1，视图据此重新抢焦点。
    ///
    /// 不能只靠 `.onAppear` —— 它只在视图第一次出现时触发一次，而面板是复用的
    /// （收起只是 orderOut，没销毁）。平时看起来正常，是因为输入框还留着上一次的
    /// first responder 状态；从 Terminal 这类会接管键盘焦点的 App 唤出时，那个状态
    /// 已经掉了，于是光标不在输入框里。
    @Published var focusTick = 0

    var windowSize: NSSize {
        isSideBySide ? NSSize(width: 880, height: 380)
                     : NSSize(width: 480, height: 420)
    }
}
