import AVFAudio
import Foundation

enum TableSound: String, CaseIterable {
  case chip, begin, check, fold, call, raise, allin, deal, flop, reveal, payout, undo

  // Only public transitions make a sound. A check and a call share the same
  // engine action, and a digital action can also turn over community cards.
  static func cues(for action: Action, before: GameView, after: GameView) -> [Self] {
    let primary: Self
    switch action {
    case .call(let seat):
      if before.turn?.call == 0 {
        primary = .check
      } else {
        primary = after.players[seat].stack == 0 ? .allin : .call
      }
    case .raise(let seat, _): primary = after.players[seat].stack == 0 ? .allin : .raise
    case .fold: primary = .fold
    case .show: primary = .reveal
    case .pay: primary = .payout
    case .deal: return [before.street == 0 ? .flop : .deal]
    }
    guard after.street > before.street else { return [primary] }
    return [primary, before.street == 0 ? .flop : .deal]
  }
}

@MainActor protocol TableSoundOutput: AnyObject {
  func play(_ cues: [TableSound])
  func stop()
}

/// One reusable voice per effect. A second cue can be scheduled on the
/// audio clock without delaying the table or replaying a private action.
@MainActor final class TableAudio: TableSoundOutput {
  private var voices: [TableSound: AVAudioPlayer] = [:]
  private let folder: URL?
  private var followUp: AVAudioPlayer?

  init(folder: URL? = Bundle.main.resourceURL?.appending(path: "sounds")) {
    self.folder = folder
  }

  func play(_ cues: [TableSound]) {
    guard let folder, !cues.isEmpty else { return }
    #if os(iOS)
      let session = AVAudioSession.sharedInstance()
      if session.category != .playback || !session.categoryOptions.contains(.mixWithOthers) {
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      }
      try? session.setActive(true)
    #endif
    followUp?.stop()
    followUp = nil
    var delay: TimeInterval = 0
    for cue in cues {
      let voice: AVAudioPlayer
      if let cached = voices[cue] {
        voice = cached
      } else {
        guard
          let player = try? AVAudioPlayer(contentsOf: folder.appending(path: cue.rawValue + ".wav"))
        else { continue }
        voices[cue] = player
        voice = player
      }
      voice.currentTime = 0
      if delay > 0 {
        followUp = voice
        voice.prepareToPlay()
        voice.play(atTime: voice.deviceCurrentTime + delay)
      } else {
        voice.play()
      }
      delay += max(0.09, voice.duration - 0.105)
    }
  }

  func stop() {
    followUp = nil
    for voice in voices.values { voice.stop() }
    #if os(iOS)
      if !voices.isEmpty { try? AVAudioSession.sharedInstance().setActive(false) }
    #endif
  }
}
