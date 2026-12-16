//
//  ShareURLPolicyTests.swift
//  PodstashTests
//

import Testing
import Foundation
@testable import Podstash

@Suite("ShareURLPolicy")
struct ShareURLPolicyTests {

    // MARK: - Podcasts

    @Test("A podcast shares its website URL")
    func podcastSharesWebsite() {
        let url = ShareURLPolicy.podcastShareURL(websiteURL: "https://example.com/show", feedURL: "https://example.com/feed.xml")
        #expect(url == URL(string: "https://example.com/show"))
    }

    @Test("A podcast with no website falls back to its feed URL")
    func podcastFallsBackToFeed() {
        #expect(ShareURLPolicy.podcastShareURL(websiteURL: nil, feedURL: "https://example.com/feed.xml") == URL(string: "https://example.com/feed.xml"))
        #expect(ShareURLPolicy.podcastShareURL(websiteURL: "   ", feedURL: "https://example.com/feed.xml") == URL(string: "https://example.com/feed.xml"))
    }

    @Test("A non-web website value is ignored in favor of the feed URL")
    func podcastIgnoresNonWebWebsite() {
        #expect(ShareURLPolicy.podcastShareURL(websiteURL: "not a url", feedURL: "https://example.com/feed.xml") == URL(string: "https://example.com/feed.xml"))
    }

    @Test("A podcast with no usable URL at all has nothing to share")
    func podcastWithNothingShareable() {
        #expect(ShareURLPolicy.podcastShareURL(websiteURL: nil, feedURL: "") == nil)
    }

    @Test("Surrounding whitespace is trimmed")
    func trimsWhitespace() {
        #expect(ShareURLPolicy.podcastShareURL(websiteURL: "\n  https://example.com/show \n", feedURL: "") == URL(string: "https://example.com/show"))
    }

    // MARK: - Episodes

    @Test("An episode shares its web page link")
    func episodeSharesWebPage() {
        let url = ShareURLPolicy.episodeShareURL(webPageURL: "https://example.com/ep1", audioURL: "https://cdn.example.com/ep1.mp3", videoURL: nil)
        #expect(url == URL(string: "https://example.com/ep1"))
    }

    @Test("An episode with no web page falls back to its audio, then video, file URL")
    func episodeFallsBackToMedia() {
        #expect(ShareURLPolicy.episodeShareURL(webPageURL: nil, audioURL: "https://cdn.example.com/ep1.mp3", videoURL: "https://cdn.example.com/ep1.mp4") == URL(string: "https://cdn.example.com/ep1.mp3"))
        #expect(ShareURLPolicy.episodeShareURL(webPageURL: "", audioURL: nil, videoURL: "https://cdn.example.com/ep1.mp4") == URL(string: "https://cdn.example.com/ep1.mp4"))
    }

    @Test("An episode with no usable URL has nothing to share")
    func episodeWithNothingShareable() {
        #expect(ShareURLPolicy.episodeShareURL(webPageURL: nil, audioURL: nil, videoURL: nil) == nil)
        // Legacy rows stored "" for audioURL under the old non-optional schema.
        #expect(ShareURLPolicy.episodeShareURL(webPageURL: nil, audioURL: "", videoURL: nil) == nil)
    }
}
