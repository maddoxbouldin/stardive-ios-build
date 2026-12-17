import SwiftUI

struct IntelligencePanel: View {
    @AppStorage(FreeMode.setting) private var cloud = false
    @State private var key = ""
    @State private var saved = SecretStore.get(.openrouter) != nil
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Intelligence", selection: $cloud) {
                Text("On iPhone").tag(false)
                Text("Free Vision").tag(true)
            }.pickerStyle(.segmented)
            if cloud {
                Label("Gemma 4 31B · Nemotron backup", systemImage: "eye")
                    .font(.headline)
                Text("Sends screenshots, visible text, commands and task history to OpenRouter and its providers. Avoid private screens. Free models only, subject to rate limits.")
                if saved {
                    Button("Remove OpenRouter key", role: .destructive) {
                        SecretStore.remove(.openrouter)
                        saved = SecretStore.get(.openrouter) != nil
                        cloud = false
                    }
                } else {
                    Link("Create an OpenRouter key", destination: URL(string: "https://openrouter.ai/settings/keys")!)
                    SecureField("Paste key on this iPhone", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                    Button("Save to Keychain") {
                        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard value.hasPrefix("sk-or-"), value.count > 16 else {
                            error = "Check your OpenRouter key."
                            return
                        }
                        saved = SecretStore.set(value, for: .openrouter)
                        error = saved ? "" : "Keychain could not save the key."
                        key = ""
                    }
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }
            } else {
                Label(DevicePlanner.ready ? "Apple Intelligence" : "Basic commands available", systemImage: "iphone")
                    .font(.headline)
                Text(DevicePlanner.ready ? "Uses visible control labels and recent steps on this phone. No API key needed." : "For multi-step tasks, enable Apple Intelligence in Settings and let its model download.")
                Text("Try “Open Calculator” or “Tap a button” using its exact name.")
            }
            Divider()
            Label("On-device speech · English (US)", systemImage: "mic")
            Text("Open iCTRL first. On first use, press and hold its pairing notification and choose Allow for Stardive.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .onChange(of: cloud) { _, _ in key = ""; error = "" }
    }
}