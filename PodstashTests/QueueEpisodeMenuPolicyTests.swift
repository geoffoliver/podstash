//
//  QueueEpisodeMenuPolicyTests.swift
//  PodstashTests
//
//  The Queue's "…" row menu and the macOS right-click menu are both built from this policy, so
//  they can't drift apart.
//

import Testing
@testable import Podstash

@Suite("QueueEpisodeMenuPolicy")
struct QueueEpisodeMenuPolicyTests {

    @Test("A single shareable episode gets the full menu, ending with Share")
    func singleShareable() {
        #expect(QueueEpisodeMenuPolicy.items(selectionCount: 1, canShare: true) == [
            .play, .showDetails, .separator, .markPlayed, .remove, .separator, .share
        ])
    }

    @Test("A single episode with nothing to share omits Share and its separator")
    func singleNotShareable() {
        #expect(QueueEpisodeMenuPolicy.items(selectionCount: 1, canShare: false) == [
            .play, .showDetails, .separator, .markPlayed, .remove
        ])
    }

    @Test("A multi-selection only offers the bulk actions")
    func multiSelection() {
        #expect(QueueEpisodeMenuPolicy.items(selectionCount: 3, canShare: true) == [
            .markPlayed, .remove
        ])
    }

    @Test("Nothing selected means no menu")
    func emptySelection() {
        #expect(QueueEpisodeMenuPolicy.items(selectionCount: 0, canShare: true).isEmpty)
    }

    @Test("Titles match the show-detail menu wording, and count bulk actions")
    func titles() {
        #expect(QueueEpisodeMenuPolicy.title(for: .play, selectionCount: 1) == "Play")
        #expect(QueueEpisodeMenuPolicy.title(for: .showDetails, selectionCount: 1) == "Show Details")
        #expect(QueueEpisodeMenuPolicy.title(for: .markPlayed, selectionCount: 1) == "Mark as Played")
        #expect(QueueEpisodeMenuPolicy.title(for: .markPlayed, selectionCount: 3) == "Mark 3 as Played")
        #expect(QueueEpisodeMenuPolicy.title(for: .remove, selectionCount: 1) == "Remove from Queue")
        #expect(QueueEpisodeMenuPolicy.title(for: .remove, selectionCount: 3) == "Remove 3 from Queue")
        #expect(QueueEpisodeMenuPolicy.title(for: .share, selectionCount: 1) == "Share Episode")
    }
}
