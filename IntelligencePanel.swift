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
            }.labelsHidden().pickerStyle(.menu).tint(.secondary)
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
                }.labelsHidden().pickerStyle(.menu).tint(.secondary)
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
    @AppStorage("layoutReader") private var layout = false
    @AppStorage("stayAwake") private var awake = true
    @AppStorage("limitCalls") private var limit = true
    @AppStorage("fullAccess") private var full = false
    @State private var warning = false

    var body: some View {
        VStack(spacing: 12) {
            LabeledContent("Dictation") {
                Picker("Dictation", selection: $dictation) {
                    ForEach(DictationChoice.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }.labelsHidden().pickerStyle(.menu).tint(.secondary)
            }
            if dictation != "apple" {
                Text("Audio sent to OpenAI · API rates apply").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("How Stardive reads the screen").fontWeight(.medium)
                Picker("Screen reading method", selection: $layout) {
                    Text("Screenshot").tag(false)
                    Text("Accessibility").tag(true)
                }.pickerStyle(.segmented)
                Text(layout
                    ? "Uses labels from the app to find controls. Complex screens can time out."
                    : "Reads visible text from an image. Try Accessibility if it misses a button.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Toggle("Keep awake", isOn: $awake)
            Divider()
            Toggle(isOn: $limit) {
                HStack {
                    Text("Limit calls per turn")
                    Spacer()
                    Text(limit ? String(calls) : "Unlimited").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if limit {
                Slider(value: Binding(get: { Double(calls) }, set: { calls = Int($0.rounded()) }), in: 1...100, step: 1)
                    .accessibilityLabel("Max calls per turn")
            } else {
                Text("No automatic cutoff. Charges can accumulate.").font(.caption).foregroundStyle(.orange)
            }
            Divider()
            Toggle("Full Access", isOn: Binding(get: { full }, set: { enabled in
                if enabled { warning = true } else { full = false }
            }))
            .alert("Enable Full Access?", isPresented: $warning) {
                Button("Cancel", role: .cancel) {}
                Button("Enable", role: .destructive) { full = true }
            } message: {
                Text("Stardive will skip its countdown, even for sending messages, purchases and deletions. This stays on until switched off. iOS permissions still apply.")
            }
        }.toggleStyle(.switch).tint(.orange)
    }
}

struct IntelligencePanel: View {
    @AppStorage("commandProvider") private var mode = "local"
    @AppStorage("customDirections") private var directions = ""
    @State private var expanded = false
    @FocusState private var editing: Bool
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
            Picker("Intelligence", selection: $mode) {
                Text("On iPhone").tag("local")
                Text("OpenAI API").tag("luna")
                Text("Free Vision").tag("router")
            }.pickerStyle(.segmented)
            if mode == "local" {
                if !DevicePlanner.ready { Text("Enable Apple Intelligence for multi-step tasks.").font(.caption) }
            } else {
                if luna { OpenAIOptions() } else { Label("OpenRouter \u{00b7} Gemma 4 31B", systemImage: "eye").font(.headline) }
                Text(luna ? "Screens sent to OpenAI · API rates apply" : "Screens sent to OpenRouter providers").font(.caption).foregroundStyle(.secondary)
                if saved {
                    DisclosureGroup {
                    Button("Remove " + provider + " key", role: .destructive) {
                        SecretStore.remove(slot)
                        refresh()
                        if saved { error = "Key could not be removed." }
                    }
                    } label: { Label("API key saved", systemImage: "lock.fill").font(.caption.weight(.medium)).foregroundStyle(.secondary) }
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
                    }.buttonStyle(.bordered)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
        }
        .font(.subheadline)
        .panel()
        .onAppear { refresh() }
        .onChange(of: mode) { _, _ in refresh() }

        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Custom Directions").font(.subheadline.weight(.semibold))
                        Spacer()
                        if editing {
                            Button("Done") { editing = false }.font(.subheadline.weight(.medium)).foregroundStyle(.orange)
                        }
                    }
                    TextField("e.g. Keep answers short and use Maps for directions.", text: $directions, axis: .vertical)
                        .font(.subheadline).lineLimit(2...6).focused($editing)
                        .accessibilityLabel("Custom Directions").privacySensitive()
                        .padding(12).background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
                    if editing {
                        Text("Saved on this iPhone and included with each task.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Divider()
                SessionOptions().font(.subheadline)
            }.padding(.top, 14)
        } label: {
            Label("Additional Options", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
        }.tint(.secondary).panel()
    }
}
