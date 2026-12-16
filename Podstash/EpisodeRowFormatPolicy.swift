//
//  EpisodeRowFormatPolicy.swift
//  Podstash
//

import Foundation

/// Compact, Podcasts.app-style labels for episode list rows: "3d ago" over the title, and
/// "1h 5m" / "40m left" inside the capsule play button.
enum EpisodeRowFormatPolicy {
    static func compactDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(Int((seconds / 60).rounded()), 1)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }

    static func playButtonLabel(duration: TimeInterval?, position: TimeInterval) -> String? {
        guard let duration, duration > 0 else { return nil }
        guard position > 0 else { return compactDuration(duration) }
        return compactDuration(max(duration - position, 0)) + " left"
    }

    static func relativeDate(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let elapsed = now.timeIntervalSince(date)
        if elapsed < 60 { return "Now" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m ago" }
        if elapsed < 86_400 { return "\(Int(elapsed / 3600))h ago" }

        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days < 7 { return "\(max(days, 1))d ago" }

        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .month(.abbreviated).day()
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return date.formatted(style)
    }
}

/// Whether the Search Podcasts sheet's Search button should be enabled.
enum PodcastSearchPolicy {
    static func canSearch(_ term: String) -> Bool {
        !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Whether an episode title gets the accent color. The playing episode is tinted to stand out,
/// except on a selected row: the selection highlight is itself the accent color, so tinted text
/// on it is invisible - there it falls back to primary, which flips to white like the rest.
enum EpisodeHighlightPolicy {
    static func usesAccentTitle(isCurrentEpisode: Bool, isOnSelectionHighlight: Bool) -> Bool {
        isCurrentEpisode && !isOnSelectionHighlight
    }
}
