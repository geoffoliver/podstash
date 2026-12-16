//
//  EpisodeHighlightPolicyTests.swift
//  PodstashTests
//
//  The currently-playing episode's title is drawn in the accent color - except on a selected
//  row, where the selection highlight is itself the accent color and would swallow the text.
//

import Testing
@testable import Podstash

@Suite("EpisodeHighlightPolicy")
struct EpisodeHighlightPolicyTests {

    @Test("The playing episode is tinted on a normal background")
    func playingOnNormalBackground() {
        #expect(EpisodeHighlightPolicy.usesAccentTitle(isCurrentEpisode: true, isOnSelectionHighlight: false) == true)
    }

    @Test("The playing episode is not tinted on an accent-colored selection highlight")
    func playingOnSelectionHighlight() {
        #expect(EpisodeHighlightPolicy.usesAccentTitle(isCurrentEpisode: true, isOnSelectionHighlight: true) == false)
    }

    @Test("Other episodes are never tinted")
    func notPlaying() {
        #expect(EpisodeHighlightPolicy.usesAccentTitle(isCurrentEpisode: false, isOnSelectionHighlight: false) == false)
        #expect(EpisodeHighlightPolicy.usesAccentTitle(isCurrentEpisode: false, isOnSelectionHighlight: true) == false)
    }
}
