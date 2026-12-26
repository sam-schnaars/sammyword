import Foundation
import Combine

/// Bridges the SwiftUI game and the `MessagesViewController`. The view controller
/// owns one of these, wires up the callbacks, and updates `presentation` /
/// `incoming`; the SwiftUI tree only ever talks to this object (no UIKit/Messages
/// imports leak into the views).
final class GameSession: ObservableObject {
    enum Presentation {
        case compact   // small bar above the keyboard
        case expanded  // full sheet
    }

    /// Current presentation style of the extension.
    @Published var presentation: Presentation = .compact

    /// The result or invite decoded from a tapped bubble, if the extension was
    /// opened from one. `nil` means "start fresh."
    @Published var incoming: ScorePayload?

    /// The tapped bubble was sent from this device (e.g. your own caption).
    @Published var incomingIsMine = false

    /// This chat, as this device knows it (the conversation's local participant
    /// id); nil outside Messages. Keys the friend streak.
    @Published var chatKey: String?

    /// The streak shared with the friend(s) in this chat, once loaded.
    @Published var friendStreak: FriendStreak?

    var friendName: String? { chatKey.flatMap { FriendStreaks.friendName(chat: $0) } }

    /// Reload this chat's streak.
    func refreshFriendStreak() {
        guard let chat = chatKey else { friendStreak = nil; return }
        Task { @MainActor in
            let s = await FriendStreaks.fetch(chat: chat)
            if chatKey == chat { friendStreak = s }
        }
    }

    /// A friend's bubble: take on the chat's shared token and their name.
    func noteFriendBubble(_ payload: ScorePayload) {
        guard let chat = chatKey else { return }
        if let name = payload.senderName, !name.isEmpty { FriendStreaks.setFriendName(name, chat: chat) }
        let before = FriendStreaks.knownToken(chat: chat)
        if let token = payload.pairToken, FriendStreaks.adopt(token, chat: chat) {
            // The token is also this chat's Screenplay room and Book Club:
            // fold anything made under the old one into the shared ones.
            if let before, before != token {
                Task {
                    await ScriptAPI.merge(from: before, into: token)
                    await BookAPI.merge(from: before, into: token)
                }
            }
            if FriendStreaks.lastPlayed(chat: chat) == Daily.number() {
                // Switched tokens after already playing today: count today there too.
                Task { @MainActor in
                    friendStreak = await FriendStreaks.played(chat: chat)
                }
            }
        }
    }

    /// A daily result about to go into this chat carries the chat's token and
    /// the streak it makes, so the friend's phone can join in and show it.
    func stampForChat(_ payload: ScorePayload) -> ScorePayload {
        guard let chat = chatKey, payload.day != nil else { return payload }
        var p = payload
        p.pairToken = FriendStreaks.token(chat: chat)
        p.pairStreak = friendStreak?.afterMyRound
        return p
    }

    /// A daily result went into this chat: count today toward the streak.
    func didSendToChat(_ payload: ScorePayload) {
        guard let chat = chatKey, payload.day != nil else { return }
        Task { @MainActor in
            if let s = await FriendStreaks.played(chat: chat), chatKey == chat { friendStreak = s }
        }
    }

    /// Which game to jump into on expand; `ExpandedView` consumes it on appear.
    var launchMode: Game?

    /// Pick a game from the compact bar: remember it, then expand into it.
    func launch(_ game: Game) {
        launchMode = game
        requestExpand()
    }

    /// Open a link outside Messages (a web game's site in Safari).
    var openURL: (URL) -> Void = { _ in }

    /// Ask the host to grow to the expanded presentation.
    var requestExpand: () -> Void = {}

    /// Ask the host to shrink to the compact bar.
    var requestCollapse: () -> Void = {}

    /// Send a result straight into the conversation with no extra tap where
    /// Messages allows it. `done` reports what really happened: nil = sent;
    /// otherwise a short reason, and the bubble was staged in the input field
    /// instead (one tap on the arrow sends it).
    var sendNow: (_ payload: ScorePayload, _ done: @escaping (String?) -> Void) -> Void = { _, done in done("unavailable") }
}
