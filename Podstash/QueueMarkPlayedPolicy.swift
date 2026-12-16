//
//  QueueMarkPlayedPolicy.swift
//  Podstash
//

import Foundation

enum QueueMarkPlayedAction: Equatable {
    /// The loaded episode wasn't among those marked; leave the player as it is.
    case none
    /// Unload the player: the loaded episode is now played and nothing should take its place.
    case stop
    /// Start playing this episode next.
    case play(UUID)
}

/// What the player should do after one or more queue items are marked played. Pure, so it's
/// testable without SwiftUI or AVPlayer.
enum QueueMarkPlayedPolicy {
    /// - Parameters:
    ///   - markedIDs: Episodes just marked played.
    ///   - currentEpisodeID: The episode loaded in the player, playing or paused (nil if none).
    ///   - isPlaying: Whether the player is actually playing right now.
    ///   - queueOrder: Queue episode IDs in order. May still include the just-marked episodes
    ///     (the view's @Query hasn't re-run yet), so they're skipped when choosing what's next.
    static func actionAfterMarkingPlayed(
        markedIDs: Set<UUID>,
        currentEpisodeID: UUID?,
        isPlaying: Bool,
        queueOrder: [UUID]
    ) -> QueueMarkPlayedAction {
        guard let currentEpisodeID, markedIDs.contains(currentEpisodeID) else { return .none }
        // A paused episode stays loaded as the player's current episode. Marking it played must
        // not start the next one; that only makes sense when something was actually playing.
        guard isPlaying else { return .stop }
        guard let next = queueOrder.first(where: { !markedIDs.contains($0) }) else { return .stop }
        return .play(next)
    }
}
