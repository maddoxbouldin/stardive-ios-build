import SwiftUI

enum GPTChoice: String, CaseIterable, Identifiable {
    case luna = "gpt-6-luna"
    case terra = "gpt-6.1-terra"
    case sol = "gpt-6.2-sol"
    case astra62 = "gpt-6.2-astra"
    case astra = "gpt-6.3-astra"
    case mini = "gpt-5.4-mini"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .luna: "GPT-6 Luna"
        case .terra: "GPT-6.1 Terra"
        case .sol: "GPT-6.2 Sol"
        case .astra62: "GPT-6.2 Astra"
        case .astra: "GPT-6.3 Astra"
        case .mini: "GPT-5.4 mini"
        }
    }
    var levels: [String] {
        var choices = ["low", "medium", "high", "xhigh"]
        if self == .luna || self == .terra || self == .mini { choices.insert("none", at: 0) }
        if self != .mini { choices.append("max") }
        return choices
    }
    var preference: String { "openAI.effort." + rawValue }
    var effort: String {
        let saved = UserDefaults.standard.string(forKey: preference) ?? "low"
        return levels.contains(saved) ? saved : "low"
    }
    static var selected: GPTChoice {
        GPTChoice(rawValue: UserDefaults.standard.string(forKey: "openAI.model") ?? "") ?? .luna
    }
    static func display(_ value: String) -> String {
        value == "xhigh" ? "Extra high" : value.capitalized
    }
}

private struct ReasoningMenu: View {
    let choice: GPTChoice
    @AppStorage private var effort: String

    init(choice: GPTChoice) {
        self.choice = choice
        _effort = AppStorage(wrappedValue: "low", choice.preference)
    }

    var body: some View {
        LabeledContent("Reasoning") {
            Picker("Reasoning", selection: $effort) {
                ForEach(choice.levels, id: \.self) { level in
                    Text(GPTChoice.display(level)).tag(level)
                }
            }.labelsHidden().pickerStyle(.menu)
        }
    }
}

private struct OpenAIOptions: View {
    @AppStorage("openAI.model") private var model = GPTChoice.luna.rawValue
    private var choice: GPTChoice { GPTChoice(rawValue: model) ?? .luna }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Model") {
                Picker("Model", selection: $model) {
                    ForEach(GPTChoice.allCases) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }.labelsHidden().pickerStyle(.menu)
            }
            Divider()
            ReasoningMenu(choice: choice).id(model)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.primary)

    }
}

private struct SessionOptions: View {
    @AppStorage("dictationID") private var dictation = "apple"
    @AppStorage("planningCalls") private var calls = 24
    @AppStorage("stayAwake") private var awake = true
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Dictation") {
                Picker("Dictation", selection: $dictation) {
                    ForEach(DictationChoice.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }.labelsHidden().pickerStyle(.menu)
            }
            if dictation != "apple" {
                Text("Talk sends detected audio, including possible background speech, to OpenAI for paid transcription. Use a quiet room. Pause for a second between commands.").font(.caption)
                Text("Uses the key saved under OpenAI API, even with a different planning model.").font(.caption)
            }
            Divider()
            HStack {
                Text("Max calls per turn").font(.subheadline.weight(.medium))
                Spacer()
                Text(String(calls)).monospacedDigit().font(.headline)
                    .foregroundStyle(.mint).padding(.horizontal, 12).padding(.vertical, 4)
                    .background(.mint.opacity(0.12), in: Capsule())
            }
            Slider(value: Binding(get: { Double(calls) }, set: { calls = Int($0.rounded()) }), in: 1...100, step: 1)
                .accessibilityLabel("Max calls per turn")
            HStack {
                Text("1")
                Spacer()
                Button("Reset to 24") { calls = 24 }.disabled(calls == 24)
                Spacer()
                Text("100")
            }.font(.caption.monospacedDigit())
            Text("Each correction resets the limit. More calls can increase cost.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Keep awake during Talk", isOn: $awake)
            Text("Applies while Stardive is on screen. Other apps use iPhone Auto-Lock.").font(.caption)
        }.foregroundStyle(.primary)
    }
}

struct IntelligencePanel: View {
    @AppStorage("commandProvider") private var mode = "local"
    @State private var key = ""
    @State private var saved = false
    @State private var error = ""
    private var luna: Bool { mode == "luna" }
    private var provider: String { luna ? "OpenAI" : "OpenRouter" }
    private var slot: SecretStore.Name { luna ? .openai : .openrouter }

    private func refresh() {
        key = ""
        error = ""
        saved = mode != "local" && SecretStore.get(slot) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Intelligence", systemImage: "sparkles").font(.headline)
            Picker("Intelligence", selection: $mode) {
                Text("On iPhone").tag("local")
                Text("OpenAI API").tag("luna")
                Text("Free Vision").tag("router")
            }.pickerStyle(.segmented)
            if mode == "local" {
                Label(DevicePlanner.ready ? "Apple Intelligence" : "Basic commands", systemImage: "iphone").font(.headline)
                Text(DevicePlanner.ready ? "Uses visible labels and recent steps on this phone." : "Turn on Apple Intelligence for multi-step tasks.")
            } else {
                if luna { OpenAIOptions() } else { Label("OpenRouter \u{00b7} Gemma 4 31B", systemImage: "eye").font(.headline) }
                Text(luna ? "Billed to your API account. Higher reasoning can cost more." : "Free models only · Nemotron backup").font(.caption).foregroundStyle(.secondary)
                Text("Screenshots and task history go to " + (luna ? "OpenAI." : "OpenRouter and its providers.")).font(.caption).foregroundStyle(.secondary)
                if saved {
                    DisclosureGroup {
                    Button("Remove " + provider + " key", role: .destructive) {
                        SecretStore.remove(slot)
                        refresh()
                        if saved { error = "Key could not be removed." }
                    }
                    } label: { Label("Key saved on this iPhone", systemImage: "lock.fill").font(.caption.weight(.medium)).foregroundStyle(.mint) }
                } else {
                    Link("Create " + provider + " key", destination: URL(string: luna ? "https://platform.openai.com/api-keys" : "https://openrouter.ai/settings/keys")!)
                    SecureField(provider + " API key", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder).privacySensitive()
                    Button("Save to Keychain") {
                        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard value.hasPrefix("sk-"), value.hasPrefix("sk-or-") != luna, value.count > 16, !value.contains(where: { $0.isWhitespace }) else {
                            error = "Check your " + provider + " API key."
                            return
                        }
                        saved = SecretStore.set(value, for: slot)
                        error = saved ? "" : "Keychain could not save this key."
                        key = ""
                    }.buttonStyle(.borderedProminent)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
        }
        .font(.subheadline)
        .diveCard()
        .onAppear { refresh() }
        .onChange(of: mode) { _, _ in refresh() }

        VStack(alignment: .leading, spacing: 12) {
            Label("Voice & controls", systemImage: "waveform").font(.headline)
            SessionOptions().font(.subheadline)
        }.diveCard()
    }
}
