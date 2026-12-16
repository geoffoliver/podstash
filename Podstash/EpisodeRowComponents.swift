//
//  EpisodeRowComponents.swift
//  Podstash
//
//  Building blocks shared by the show-detail and Queue episode rows, modeled on Podcasts.app:
//  a tinted capsule play button carrying the time label, and a trailing "…" actions menu.
//

import SwiftUI

struct EpisodePlayCapsule: View {
    /// "1h 5m" / "40m left"; nil when the duration is unknown (icon only).
    let timeLabel: String?
    /// This row's episode is the one currently playing (and not paused).
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.caption)
                if let timeLabel {
                    Text(timeLabel)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(.tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            .contentShape(Capsule())
        }
        // .borderless, not the default style: inside an iOS List row, a default-styled Button
        // makes the whole row its tap target, so every button in the row would fire at once.
        .buttonStyle(.borderless)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
        .help(isPlaying ? "Pause" : "Play")
    }
}

struct EpisodeActionsMenu<Items: View>: View {
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu {
            items()
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        // iOS draws a Menu's label in the tint, overriding .secondary above; keep it grey
        // (as on macOS and in Podcasts.app) so the "…" doesn't compete with the play capsule.
        .tint(.secondary)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
        .help("More")
    }
}
