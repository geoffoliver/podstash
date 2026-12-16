//
//  ShareURLPolicy.swift
//  Podstash
//

import Foundation

/// Picks the URL to hand to the share sheet for a podcast or an episode.
enum ShareURLPolicy {
    /// The show's website, falling back to its RSS feed URL (which podcast apps can subscribe to).
    static func podcastShareURL(websiteURL: String?, feedURL: String?) -> URL? {
        webURL(websiteURL) ?? webURL(feedURL)
    }

    /// The episode's web page (the RSS item's <link>), falling back to its media file URL for
    /// feeds that don't give items their own page.
    static func episodeShareURL(webPageURL: String?, audioURL: String?, videoURL: String?) -> URL? {
        webURL(webPageURL) ?? webURL(audioURL) ?? webURL(videoURL)
    }

    /// Only absolute http(s) URLs with a host count as shareable.
    private static func webURL(_ string: String?) -> URL? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.isEmpty == false
        else { return nil }
        return url
    }
}
