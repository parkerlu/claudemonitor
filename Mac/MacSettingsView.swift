import SwiftUI

/// The Mac keeps its own copy of the settings — it cannot share an App Group
/// with the iPhone, so the key is entered once here too.
struct MacSettingsView: View {
    @State private var settings = SettingsStore.load()
    @State private var testResult: String?
    @State private var isTesting = false

    var body: some View {
        Form {
            Section("翻译服务") {
                Picker("服务商", selection: $settings.provider) {
                    ForEach(ProviderKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .onChange(of: settings.provider) { _, _ in
                    settings.applyProviderDefaults()
                }
                TextField("Base URL", text: $settings.baseURL)
                TextField("Model", text: $settings.model)
                SecureField("API Key", text: $settings.apiKey)
                Text("Key 只保存在这台 Mac 上，不会发到别处。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if settings.apiKey.isEmpty, settings.provider == .deepseek {
                    // 每个人用自己的 key，所以第一次打开的人需要知道去哪拿。
                    Link("去 DeepSeek 申请一个 API key →",
                         destination: URL(string: "https://platform.deepseek.com/api_keys")!)
                        .font(.caption)
                }
            }

            Section("测试") {
                HStack {
                    Button("试翻一句") { runTest() }
                        .disabled(!settings.isConfigured || isTesting)
                    if isTesting { ProgressView().controlSize(.small) }
                }
                if let testResult {
                    Text(testResult)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Section("行为") {
                Picker("语气", selection: $settings.defaultTone) {
                    ForEach(Tone.allCases) { tone in
                        Text(tone.label).tag(tone)
                    }
                }
                Toggle("显示回译校验", isOn: $settings.showBackTranslation)
                Stepper(
                    "停顿 \(settings.debounceMilliseconds) ms 后翻译",
                    value: $settings.debounceMilliseconds,
                    in: 150...1500,
                    step: 50
                )
                Text("语气记的是你在浮窗里最后选的那个，两边是同一个值。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("读取选中内容") {
                Toggle("唤出时带入当前选中的文字", isOn: $settings.readsSelection)
                Text("在 Excel、表格或任何文本里选中一段中文，按 ⌥Space 就直接带进输入框，省掉复制粘贴。优先走辅助功能接口；读不到的应用（比如 Excel 的单元格）会退回模拟一次 ⌘C，之后把剪贴板原样还回去。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("快捷键") {
                LabeledContent("唤出浮窗", value: "⌥Space")
                Text("浮窗里：⌘1–4 切语气，⌘↩ 插入，Esc 收起。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 560)
        .onChange(of: settings) { _, newValue in
            SettingsStore.save(newValue)
        }
    }

    private func runTest() {
        isTesting = true
        testResult = nil
        let current = settings
        Task {
            let provider = OpenAICompatibleProvider(settings: current)
            let messages = PromptBuilder.translation(
                text: "这个 bug 我已经 fix 了，等会儿 push 上去，麻烦你再 review 一下。",
                tone: current.defaultTone,
                glossary: current.glossary,
                context: nil
            )
            do {
                let result = try await provider.complete(messages)
                await MainActor.run {
                    testResult = result
                    isTesting = false
                }
            } catch {
                await MainActor.run {
                    testResult = (error as? TranslationError)?.localizedDescription
                        ?? error.localizedDescription
                    isTesting = false
                }
            }
        }
    }
}
