//
//  QueueEpisodeMenuPolicy.swift
//  Podstash
//

import Foundation

/// Single source of truth for the Queue's episode menu. Both the row's "…" menu (SwiftUI) and
/// the macOS right-click menu (AppKit, QueueTableView) render from this, so they stay identical.
enum QueueEpisodeMenuPolicy {
    enum Item: Equatable {
        case play, showDetails, markPlayed, remove, share, separator
    }

    static func items(selectionCount: Int, canShare: Bool) -> [Item] {
        switch selectionCount {
        case 0:
            return []
        case 1:
            var items: [Item] = [.play, .showDetails, .separator, .markPlayed, .remove]
            if canShare {
                items += [.separator, .share]
            }
            return items
        default:
            return [.markPlayed, .remove]
        }
    }

    static func title(for item: Item, selectionCount: Int) -> String {
        switch item {
        case .play: return "Play"
        case .showDetails: return "Show Details"
        case .markPlayed: return selectionCount > 1 ? "Mark \(selectionCount) as Played" : "Mark as Played"
        case .remove: return selectionCount > 1 ? "Remove \(selectionCount) from Queue" : "Remove from Queue"
        case .share: return "Share Episode"
        case .separator: return ""
        }
    }

    static func systemImage(for item: Item) -> String {
        switch item {
        case .play: return "play.fill"
        case .showDetails: return "info.circle"
        case .markPlayed: return "checkmark.circle"
        case .remove: return "trash"
        case .share: return "square.and.arrow.up"
        case .separator: return ""
        }
    }
}
