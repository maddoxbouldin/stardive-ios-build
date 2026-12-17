import Foundation

enum DictationChoice: String, CaseIterable, Identifiable {
    case apple = "apple"
    case standard = "gpt-transcribe"
    case mini = "gpt-4o-mini-transcribe"
    case full = "gpt-4o-transcribe"
    case whisper = "whisper-1"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .apple: "On iPhone (US English)"
        case .standard: "GPT Transcribe"
        case .mini: "GPT-4o mini Transcribe"
        case .full: "GPT-4o Transcribe"
        case .whisper: "Whisper 1"
        }
    }
    static var selected: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: "dictationID") ?? "") ?? .apple
    }
}

// MicCapture supplies signed little-endian 16 kHz mono. Keep 300 ms of initial audio.
struct SpeechClips {
    private var lead = Data()
    private var clip = Data()
    private var voiced = 0
    private var quiet = 0
    private var floor = 90.0
    private var overflow = false
    enum Event { case audio(Data), tooLong, started }

    mutating func push(_ data: Data) -> Event? {
        guard data.count >= 2 else { return nil }
        let rms = data.withUnsafeBytes { raw -> Double in
            let samples = raw.bindMemory(to: Int16.self)
            var power = 0.0
            for value in samples { power += Double(value) * Double(value) }
            return sqrt(power / Double(samples.count))
        }
        let active = rms > max(190, floor * (clip.isEmpty ? 3.0 : 1.9))
        if !active { floor = 0.96 * floor + 0.04 * min(600, rms) }
        if clip.isEmpty && !active {
            lead.append(data)
            if lead.count > 9600 { lead.removeFirst(lead.count - 9600) }
            return nil
        }
        if clip.isEmpty { clip = lead; lead = Data() }
        if !overflow { clip.append(data) }
        let previous = voiced
        if active { voiced += data.count; quiet = 0 } else { quiet += data.count }
        if clip.count > 32_000 * 45 && !overflow {
            overflow = true
            return .tooLong
        }
        if previous < 8000 && voiced >= 8000 { return .started }
        guard quiet >= 32_000 else { return nil }
        defer { clip = Data(); voiced = 0; quiet = 0; overflow = false }
        guard !overflow, voiced >= 8000 else { return nil }
        return .audio(clip)
    }
}

enum TranscriptionAPI {
    static func wav(_ pcm: Data) -> Data {
        var file = Data()
        func append<T: FixedWidthInteger>(_ n: T) {
            var value = n.littleEndian
            withUnsafeBytes(of: &value) { file.append(contentsOf: $0) }
        }
        file.append(Data("RIFF".utf8)); append(UInt32(pcm.count + 36))
        file.append(Data("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1)); append(UInt32(16000)); append(UInt32(32000))
        append(UInt16(2)); append(UInt16(16))
        file.append(Data("data".utf8)); append(UInt32(pcm.count)); file.append(pcm)
        return file
    }
    static func request(_ pcm: Data, model: DictationChoice, key: String) -> URLRequest {
        let b = UUID().uuidString
        var req = URLRequest(url: URL(string: "https://api.openai.com/v1/audio/transcriptions")!, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(b)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
        line("--\(b)")
        line("Content-Disposition: form-data; name=\"model\"")
        line(""); line(model.rawValue)
        line("--\(b)")
        line("Content-Disposition: form-data; name=\"file\"; filename=\"command.wav\"")
        line("Content-Type: audio/wav"); line("")
        body.append(wav(pcm)); line(""); line("--\(b)--")
        req.httpBody = body
        return req
    }
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
    struct Reply: Decodable { let text: String }
    static func run(_ pcm: Data, model: DictationChoice, key: String) async throws -> String {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request(pcm, model: model, key: key))
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 401, 403, 404: throw Failure(message: "Check your OpenAI key and transcription model access.")
        case 429: throw Failure(message: "OpenAI dictation limit reached. Check credits or try later.")
        case let code: throw Failure(message: "Dictation failed (HTTP \(code)). Try another model.")
        }
        let text = try JSONDecoder().decode(Reply.self, from: data).text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Failure(message: "No speech detected. Try again.") }
        return text
    }
}


enum MicCommand {
    static func mutedState(_ text: String) -> Bool? {
        let words = text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        switch words {
        case "mute", "mute mic", "mute microphone": return true
        case "unmute", "un mute", "unmute mic", "unmute microphone": return false
        default: return nil
        }
    }
}
