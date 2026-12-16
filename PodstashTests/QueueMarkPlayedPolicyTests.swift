//
//  QueueMarkPlayedPolicyTests.swift
//  PodstashTests
//

import Testing
import Foundation
@testable import Podstash

@Suite("QueueMarkPlayedPolicy")
struct QueueMarkPlayedPolicyTests {

    private let a = UUID()
    private let b = UUID()
    private let c = UUID()

    // Regression: a paused episode stays loaded as the player's currentEpisode (typically the
    // first item in the queue, since that's what was last playing). Marking it played used to
    // run "current episode was marked, so play the next one" without checking whether anything
    // was actually playing - starting playback of the next episode out of nowhere.
    @Test("Marking the paused, loaded episode played does not start the next episode")
    func pausedCurrentEpisodeMarkedPlayedDoesNotAutoPlay() {
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: a,
            isPlaying: false,
            queueOrder: [a, b, c]
        )
        #expect(action == .stop)
    }

    @Test("Marking the actively playing episode played advances to the next queued episode")
    func playingCurrentEpisodeMarkedPlayedAdvances() {
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: a,
            isPlaying: true,
            queueOrder: [a, b, c]
        )
        #expect(action == .play(b))
    }

    // The queue list the view passes in can still contain the just-marked rows (the @Query hasn't
    // re-run yet), so the next candidate must skip them rather than "resuming" a played episode.
    @Test("The next episode skips every episode that was just marked played")
    func nextEpisodeSkipsMarkedEpisodes() {
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a, b],
            currentEpisodeID: a,
            isPlaying: true,
            queueOrder: [a, b, c]
        )
        #expect(action == .play(c))
    }

    @Test("Marking the playing episode played with nothing left in the queue stops playback")
    func playingCurrentEpisodeMarkedWithEmptyRemainderStops() {
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: a,
            isPlaying: true,
            queueOrder: [a]
        )
        #expect(action == .stop)
    }

    @Test("Marking an episode that isn't the loaded one leaves the player alone")
    func markingNonCurrentEpisodeDoesNothing() {
        #expect(QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: b,
            isPlaying: true,
            queueOrder: [a, b, c]
        ) == QueueMarkPlayedAction.none)
        #expect(QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: b,
            isPlaying: false,
            queueOrder: [a, b, c]
        ) == QueueMarkPlayedAction.none)
    }

    @Test("Marking an episode with nothing loaded leaves the player alone")
    func markingWithNothingLoadedDoesNothing() {
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: [a],
            currentEpisodeID: nil,
            isPlaying: false,
            queueOrder: [a, b, c]
        )
        #expect(action == QueueMarkPlayedAction.none)
    }
}
