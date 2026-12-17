import Foundation

@main struct Checks {
    static func main() {
        precondition(MicCommand.mutedState("Mute!") == true)
        precondition(MicCommand.mutedState("Un mute.") == false)
        precondition(MicCommand.mutedState("unmute") == false)
        precondition(MicCommand.mutedState("mute this video") == nil)
        var gate = SpeechClips()
        let quiet = Data(count: 3200)
        let sound = Data(repeating: 9, count: 3200)
        for _ in 0..<15 { precondition(gate.push(quiet) == nil) }
        for _ in 0..<7 { _ = gate.push(sound) }
        for _ in 0..<9 { precondition(gate.push(quiet) == nil) }
        guard case .audio(let pcm) = gate.push(quiet) else { fatalError("No clip") }
        let file = TranscriptionAPI.wav(pcm)
        precondition(file.count == 44 + pcm.count && file.starts(with: Data("RIFF".utf8)))
        for model in DictationChoice.allCases where model != .apple {
            let r = TranscriptionAPI.request(pcm, model: model, key: "test")
            precondition(r.url?.path == "/v1/audio/transcriptions" && r.httpMethod == "POST")
            let body = r.httpBody!
            precondition(body.range(of: file) != nil && body.range(of: Data(model.rawValue.utf8)) != nil)
        }
    }
}
