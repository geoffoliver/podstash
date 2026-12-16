//
//  QueueView.swift
//  Podstash
//

import SwiftUI
import SwiftData

struct QueueView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var podcastDirectory: PodcastDirectory
    // Query directly for queued PlaybackRecords instead of filtering all episodes - queue/
    // played state lives on PlaybackRecord now, not Episode (see Models.swift). Joined to local
    // Episode metadata by episodeKey in `queuedEpisodes` below.
    @Query(
        filter: #Predicate<PlaybackRecord> { record in
            record.queuePosition != nil && !record.isPlayed
        },
        sort: \PlaybackRecord.queuePosition
    ) private var queuedRecords: [PlaybackRecord]

    @EnvironmentObject var audioPlayer: AudioPlayerManager
    @EnvironmentObject var playbackProgress: PlaybackProgress
    @State private var multiSelection = Set<UUID>()
    @State private var showingRemoveAlert = false
    @State private var episodeForInfoSheet: Episode?
    @State private var searchText = ""
    @FocusState private var isFocused: Bool
    #if !os(macOS)
    @State private var editMode: EditMode = .inactive
    #endif

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // Joins queuedRecords (the reactive, CloudKit-synced source of truth for order/played) to
    // their local Episode metadata, scoped to just the keys in the queue - never a full-library
    // fetch. Records whose Episode hasn't been locally re-derived from RSS yet (e.g. this device
    // hasn't refreshed that podcast) are simply skipped until it has.
    private var queuedEpisodes: [EpisodeDisplay] {
        guard !queuedRecords.isEmpty else { return [] }
        let keys = Set(queuedRecords.map(\.episodeKey))
        let episodeDescriptor = FetchDescriptor<Episode>(predicate: #Predicate { keys.contains($0.episodeKey) })
        let episodes = (try? modelContext.fetch(episodeDescriptor)) ?? []
        let episodeByKey = PlaybackRecordStore.firstByKey(episodes)

        return queuedRecords.compactMap { record in
            guard let episode = episodeByKey[record.episodeKey] else { return nil }
            return EpisodeDisplay(episode: episode, state: EpisodeState(record: record))
        }
    }

    private func displayedEpisodes(from queuedEpisodes: [EpisodeDisplay]) -> [EpisodeDisplay] {
        guard isSearching else { return queuedEpisodes }
        return queuedEpisodes.filter { item in
            item.episode.title.localizedCaseInsensitiveContains(searchText)
                || (podcastDirectory.podcast(for: item.episode.podcastID)?.title.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    var body: some View {
        // Computed ONCE per body evaluation and reused below - queuedEpisodes does a real
        // SwiftData fetch, and was previously a bare computed property referenced ~4 times per
        // render (directly, and again indirectly through the old displayedEpisodes property),
        // same mistake as PodcastListView/PodcastDetailView's version of this bug.
        let queuedEpisodesList = queuedEpisodes
        let displayedEpisodesList = displayedEpisodes(from: queuedEpisodesList)

        Group {
            #if os(macOS)
            // macOS: Use proper NSTableView for double-click support
            VStack(spacing: 0) {
                if queuedEpisodesList.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "text.line.first.and.arrowtriangle.forward")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)

                        Text("Queue is Empty")
                            .font(.title2)
                            .fontWeight(.semibold)

                        Text("Add episodes to your queue from any podcast")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isSearching && displayedEpisodesList.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("No Results")
                            .font(.title2)
                            .fontWeight(.semibold)
                        Text("No queued episodes match \"\(searchText)\"")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    QueueTableView(
                        episodes: displayedEpisodesList,
                        podcastDirectory: podcastDirectory,
                        podcastDirectoryRevision: podcastDirectory.revision,
                        selection: $multiSelection,
                        onDoubleClick: { episode in
                            audioPlayer.play(episode: episode)
                        },
                        onRemove: { episodes in
                            // Simply remove from queue - no reindexing needed
                            for episode in episodes {
                                PlaybackRecordStore.recordForMutation(episodeKey: episode.episodeKey, in: modelContext).queuePosition = nil
                            }

                            // Single save
                            try? modelContext.save()
                            multiSelection.removeAll()
                        },
                        onMarkPlayed: { episodes in
                            // Mark episodes as played immediately in memory
                            for episode in episodes {
                                let record = PlaybackRecordStore.markPlayed(episode: episode, in: modelContext)
                                record.queuePosition = nil
                                record.playbackPosition = 0
                            }

                            // Clear selection immediately for instant UI feedback
                            multiSelection.removeAll()

                            // Save synchronously - required for SwiftData
                            try? modelContext.save()

                            updatePlayerAfterMarkingPlayed(Set(episodes.map(\.id)))
                        },
                        onMove: { indices, destination in
                            // Reordering during a filtered search would map indices
                            // onto the wrong episodes, so ignore it while searching.
                            guard !isSearching else { return }
                            moveEpisodes(from: indices, to: destination)
                        },
                        onShowInfo: { episode in
                            episodeForInfoSheet = episode
                        },
                        currentlyPlayingID: audioPlayer.currentEpisode?.id,
                        isPlaying: audioPlayer.isPlaying,
                        bottomContentInset: playbackProgress.floatingPlayerBarHeight
                    )
                }
            }
            .navigationTitle("Queue")
            .searchable(text: $searchText, prompt: "Search Queue")
            .focused($isFocused)
            .onAppear {
                isFocused = true
            }
            .onKeyPress(.return) {
                if let selectedID = multiSelection.first,
                   multiSelection.count == 1,
                   let item = queuedEpisodesList.first(where: { $0.episode.id == selectedID }) {
                    audioPlayer.play(episode: item.episode)
                    return .handled
                }
                return .ignored
            }
            .onDeleteCommand {
                if !multiSelection.isEmpty {
                    showingRemoveAlert = true
                }
            }
            .toolbar {
                ToolbarItem {
                    Menu {
                        Button {
                            addAllUnplayedToQueue()
                        } label: {
                            Label("Add All Unplayed", systemImage: "plus.circle")
                        }

                        Button {
                            clearQueue()
                        } label: {
                            Label("Clear Queue", systemImage: "trash")
                        }
                        .disabled(queuedEpisodesList.isEmpty)
                    } label: {
                        Label("Queue Options", systemImage: "ellipsis.circle")
                    }
                }
            }
            #else
            // iOS: Use SwiftUI List
            List(selection: $multiSelection) {
            if queuedEpisodesList.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)

                    Text("Queue is Empty")
                        .font(.title2)
                        .fontWeight(.semibold)

                    Text("Add episodes to your queue from any podcast")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else if isSearching && displayedEpisodesList.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)

                    Text("No Results")
                        .font(.title2)
                        .fontWeight(.semibold)

                    Text("No queued episodes match \"\(searchText)\"")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                ForEach(displayedEpisodesList) { item in
                    QueueEpisodeRow(
                        item: item,
                        actions: QueueRowActions(
                            play: { audioPlayer.play(episode: item.episode) },
                            showInfo: { episodeForInfoSheet = item.episode },
                            markPlayed: { markAsPlayed(item.episode) },
                            remove: { removeFromQueue(item.episode) }
                        ),
                        podcast: podcastDirectory.podcast(for: item.episode.podcastID)
                    )
                        .tag(item.episode.id)
                        .environmentObject(audioPlayer)
                        .simultaneousGesture(
                            TapGesture(count: 2)
                                .onEnded {
                                    audioPlayer.play(episode: item.episode)
                                }
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                removeFromQueue(item.episode)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                markAsPlayed(item.episode)
                            } label: {
                                Label("Mark Played", systemImage: "checkmark.circle.fill")
                            }
                            .tint(.accentColor)
                        }
                        .contextMenu {
                            Button {
                                audioPlayer.play(episode: item.episode)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                            }
                            .disabled(multiSelection.count > 1)

                            Divider()

                            Button {
                                if multiSelection.count > 1 {
                                    // Mark all selected as played
                                    markSelectedAsPlayed()
                                } else {
                                    markAsPlayed(item.episode)
                                }
                            } label: {
                                if multiSelection.count > 1 {
                                    Label("Mark \(multiSelection.count) as Played", systemImage: "checkmark.circle")
                                } else {
                                    Label("Mark as Played", systemImage: "checkmark.circle")
                                }
                            }

                            Button(role: .destructive) {
                                if multiSelection.count > 1 {
                                    // Remove all selected
                                    showingRemoveAlert = true
                                } else {
                                    removeFromQueue(item.episode)
                                }
                            } label: {
                                if multiSelection.count > 1 {
                                    Label("Remove \(multiSelection.count) from Queue", systemImage: "trash")
                                } else {
                                    Label("Remove from Queue", systemImage: "trash")
                                }
                            }
                        }
                }
                .onMove { indices, destination in
                    // Reordering during a filtered search would map indices onto
                    // the wrong episodes, so ignore it while searching.
                    guard !isSearching else { return }
                    moveEpisodes(from: indices, to: destination)
                }
            }
        }
        // .plain: full-width edge-to-edge rows like Podcasts.app, instead of the default
        // inset-grouped "card" that pulls every row in from the screen edges.
        .listStyle(.plain)
        .reservePlayerBarSpace(audioPlayer)
        .navigationTitle("Queue")
        // .navigationBarDrawer placement (rather than automatic): iOS 26 otherwise docks the
        // search field to the bottom of the screen, where it collides with FloatingPlayerBar's
        // safeAreaInset and ends up hidden behind it whenever an episode is playing/paused.
        // displayMode: .automatic (not .always) - .always forces the drawer to stay expanded,
        // which fights .searchToolbarBehavior(.minimize) below and stops it from collapsing.
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search Queue")
        // .minimize: collapses to a small icon in the nav bar until tapped, instead of always
        // reserving a full row below the title that pushes/hides content underneath it.
        .searchToolbarBehavior(.minimize)
        // Matches PodcastDetailView's inline title, which doesn't exhibit the search
        // drawer's visibility getting tied to large-title scroll/collapse state.
        .navigationBarTitleDisplayMode(.inline)
        .focused($isFocused)
        .onAppear {
            isFocused = true
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                EditButton()
            }

            ToolbarItem {
                Menu {
                    Button {
                        addAllUnplayedToQueue()
                    } label: {
                        Label("Add All Unplayed", systemImage: "plus.circle")
                    }

                    Button {
                        clearQueue()
                    } label: {
                        Label("Clear Queue", systemImage: "trash")
                    }
                    .disabled(queuedEpisodesList.isEmpty)
                } label: {
                    Label("Queue Options", systemImage: "ellipsis.circle")
                }
            }
        }
        .environment(\.editMode, $editMode)
        #endif
        }
        // Collapse any PlaybackRecords duplicated by a CloudKit sync race (see
        // PlaybackRecordStore.deduplicate) as soon as the Queue is looked at, rather than only at
        // app launch/refresh. Without this, a duplicate that lands mid-session sits unreachable
        // here until the next launch: recordForMutation resolves ambiguously by episodeKey alone,
        // so remove/mark-played on either duplicate row can only ever affect one of the two
        // records, leaving the other stuck in the queue. onAppear catches a duplicate that
        // already existed when this view opened; onChange catches one that syncs in while it's
        // already on screen. Scoped to the queue's own keys (which still catches a non-queued
        // duplicate of a queued episode, since it shares the key) - the unscoped full-table pass
        // made every switch back to Queue fetch ~13,000+ PlaybackRecords on the main thread.
        .onAppear {
            PlaybackRecordStore.deduplicate(keys: Set(queuedRecords.map(\.episodeKey)), in: modelContext)
        }
        .onChange(of: queuedRecords) { _, newRecords in
            PlaybackRecordStore.deduplicate(keys: Set(newRecords.map(\.episodeKey)), in: modelContext)
        }
        // Shared alert - now applied to Group
        .alert(multiSelection.count == 1 ? "Remove Episode from Queue?" : "Remove \(multiSelection.count) Episodes from Queue?",
               isPresented: $showingRemoveAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Remove", role: .destructive) {
                removeSelectedFromQueue()
            }
        } message: {
            if multiSelection.count == 1 {
                Text("Are you sure you want to remove this episode from the queue?")
            } else {
                Text("Are you sure you want to remove \(multiSelection.count) episodes from the queue?")
            }
        }
        .sheet(item: $episodeForInfoSheet) { episode in
            EpisodeDetailView(episode: episode)
        }
    }

    private func markSelectedAsPlayed() {
        let episodesToMark = queuedEpisodes.filter { multiSelection.contains($0.episode.id) }

        withAnimation {
            for item in episodesToMark {
                let record = PlaybackRecordStore.markPlayed(episode: item.episode, in: modelContext)
                record.queuePosition = nil
                record.playbackPosition = 0
            }

            // Single save - no reindexing
            try? modelContext.save()
        }
        multiSelection.removeAll()

        updatePlayerAfterMarkingPlayed(Set(episodesToMark.map(\.episode.id)))
    }

    private func removeSelectedFromQueue() {
        let episodesToRemove = queuedEpisodes.filter { multiSelection.contains($0.episode.id) }

        for item in episodesToRemove {
            PlaybackRecordStore.recordForMutation(episodeKey: item.episode.episodeKey, in: modelContext).queuePosition = nil
        }

        // Single save - no reindexing
        try? modelContext.save()
        multiSelection.removeAll()
    }

    private func removeFromQueue(_ episode: Episode) {
        PlaybackRecordStore.recordForMutation(episodeKey: episode.episodeKey, in: modelContext).queuePosition = nil
        // Single save - no reindexing
        try? modelContext.save()
    }

    private func markAsPlayed(_ episode: Episode) {
        withAnimation {
            let record = PlaybackRecordStore.markPlayed(episode: episode, in: modelContext)
            record.queuePosition = nil
            record.playbackPosition = 0

            // Single save - no reindexing
            try? modelContext.save()
        }

        updatePlayerAfterMarkingPlayed([episode.id])
    }

    private func moveEpisodes(from source: IndexSet, to destination: Int) {
        var episodes = queuedEpisodes
        episodes.move(fromOffsets: source, toOffset: destination)

        // Reindex all episodes with their new positions
        for (index, item) in episodes.enumerated() {
            PlaybackRecordStore.recordForMutation(episodeKey: item.episode.episodeKey, in: modelContext).queuePosition = index
        }

        try? modelContext.save()
    }

    private func addAllUnplayedToQueue() {
        // Candidates: every not-yet-queued episode, oldest first. Not narrowed to downloaded-only
        // any more - UnplayedEligibilityPolicy also admits a non-downloaded episode newer than its
        // podcast's mostRecentlyPlayedDate. This is a manual, infrequent, user-initiated sweep, so
        // a broader fetch here (rather than the per-podcast bounded fetches used by the reactive
        // sidebar badge) is an acceptable trade for simplicity.
        let queuedKeys = Set(queuedRecords.map(\.episodeKey))
        let descriptor = FetchDescriptor<Episode>(
            predicate: #Predicate { episode in
                !queuedKeys.contains(episode.episodeKey)
            },
            sortBy: [SortDescriptor(\.publishDate)] // Oldest first
        )

        guard let candidateEpisodes = try? modelContext.fetch(descriptor) else { return }

        // Played state lives on PlaybackRecord, not Episode, so this can't be expressed in the
        // predicate above. Scoped to just the candidate episodes' keys rather than fetching every
        // played PlaybackRecord (~13,000+ rows and growing, since PlaybackRecord history is never
        // pruned).
        let candidateKeys = Set(candidateEpisodes.map(\.episodeKey))
        let states = PlaybackRecordStore.states(forKeys: candidateKeys, in: modelContext)

        let eligibleEpisodes = candidateEpisodes.filter { episode in
            let podcast = podcastDirectory.podcast(for: episode.podcastID)
            return UnplayedEligibilityPolicy.isEligible(
                isDownloaded: episode.isDownloaded,
                isPlayed: states[episode.episodeKey]?.isPlayed ?? false,
                publishDate: episode.publishDate,
                mostRecentlyPlayedDate: podcast?.mostRecentlyPlayedDate,
                newestKnownPublishDate: podcast?.newestKnownPublishDate
            )
        }

        var nextPosition = PlaybackRecordStore.nextQueuePosition(in: modelContext)

        for episode in eligibleEpisodes {
            PlaybackRecordStore.recordForMutation(episodeKey: episode.episodeKey, in: modelContext).queuePosition = nextPosition
            nextPosition += 1
        }

        try? modelContext.save()
    }

    private func clearQueue() {
        for record in queuedRecords {
            record.queuePosition = nil
        }
        try? modelContext.save()
    }

    // Only advances to the next episode if the marked one was actually playing - a paused
    // episode stays loaded in the player, and marking it played used to start the next one.
    // See QueueMarkPlayedPolicy.
    private func updatePlayerAfterMarkingPlayed(_ markedIDs: Set<UUID>) {
        let queue = queuedEpisodes
        let action = QueueMarkPlayedPolicy.actionAfterMarkingPlayed(
            markedIDs: markedIDs,
            currentEpisodeID: audioPlayer.currentEpisode?.id,
            isPlaying: audioPlayer.isPlaying,
            queueOrder: queue.map(\.episode.id)
        )
        switch action {
        case .none:
            break
        case .stop:
            audioPlayer.stop()
        case .play(let id):
            if let next = queue.first(where: { $0.episode.id == id }) {
                audioPlayer.play(episode: next.episode)
            }
        }
    }
}

/// Row-level actions for the Queue row's "…" menu. Closures rather than environment lookups
/// because on macOS the row lives in an isolated NSHostingView (see `podcast` below).
struct QueueRowActions {
    let play: () -> Void
    let showInfo: () -> Void
    let markPlayed: () -> Void
    let remove: () -> Void
}

struct QueueEpisodeRow: View {
    let item: EpisodeDisplay
    let actions: QueueRowActions
    // Passed explicitly rather than resolved via @EnvironmentObject<PodcastDirectory> - on
    // macOS this row is instantiated inside an NSHostingView built directly by
    // QueueTableView.Coordinator (see QueueTableView.swift), which is an isolated SwiftUI root
    // that doesn't inherit the ambient environment from the rest of the view hierarchy. Same
    // reason isCurrentlyPlaying/isPlaying below are passed explicitly on macOS instead of read
    // from an environment object.
    let podcast: Podcast?
    // .increased when the row sits on a selection highlight (macOS NSTableView selection).
    @Environment(\.backgroundProminence) private var backgroundProminence

    private var episode: Episode { item.episode }

    private var titleStyle: AnyShapeStyle {
        EpisodeHighlightPolicy.usesAccentTitle(
            isCurrentEpisode: isCurrentlyPlaying,
            isOnSelectionHighlight: backgroundProminence == .increased
        ) ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
    }

    #if os(macOS)
    // On macOS: Pass these explicitly to avoid environment object issues
    let isCurrentlyPlaying: Bool
    let isPlaying: Bool
    private let artworkSize: CGFloat = 48
    private let titleLineLimit = 1
    #else
    // On iOS: Use environment object as normal
    @EnvironmentObject var audioPlayer: AudioPlayerManager

    var isCurrentlyPlaying: Bool {
        audioPlayer.currentEpisode?.id == episode.id
    }

    var isPlaying: Bool {
        audioPlayer.isPlaying
    }
    private let artworkSize: CGFloat = 56
    private let titleLineLimit = 2
    #endif

    var body: some View {
        #if os(macOS)
        // On macOS: selection and double-click are handled by NSTableView; only the "…" menu
        // inside the row is interactive.
        rowContent
            .padding(.horizontal, 16)
        #else
        // On iOS: tap the row to play. A gesture rather than a wrapping Button, since a Button
        // label can't contain the row's own "…" menu button.
        rowContent
            .contentShape(Rectangle())
            .onTapGesture {
                actions.play()
            }
        #endif
    }

    private var shareURL: URL? {
        ShareURLPolicy.episodeShareURL(
            webPageURL: episode.webPageURL,
            audioURL: episode.audioURL,
            videoURL: episode.videoURL
        )
    }

    @ViewBuilder
    private func menuEntry(_ menuItem: QueueEpisodeMenuPolicy.Item) -> some View {
        let title = QueueEpisodeMenuPolicy.title(for: menuItem, selectionCount: 1)
        let image = QueueEpisodeMenuPolicy.systemImage(for: menuItem)
        switch menuItem {
        case .separator:
            Divider()
        case .share:
            if let shareURL {
                ShareLink(item: shareURL, subject: Text(episode.title)) {
                    Label(title, systemImage: image)
                }
            }
        case .remove:
            Button(role: .destructive, action: actions.remove) {
                Label(title, systemImage: image)
            }
        case .play, .showDetails, .markPlayed:
            Button {
                switch menuItem {
                case .play: actions.play()
                case .showDetails: actions.showInfo()
                default: actions.markPlayed()
                }
            } label: {
                Label(title, systemImage: image)
            }
        }
    }

    private var metadataLine: String {
        let date = EpisodeRowFormatPolicy.relativeDate(episode.publishDate)
        guard let podcast else { return date }
        return "\(podcast.title) · \(date)"
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            EpisodeThumbnail(artworkURLString: podcast?.artworkURL, videoURL: episode.videoURL) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.gray.opacity(0.2))
                    .overlay(
                        Image(systemName: "music.note")
                            .foregroundStyle(.secondary)
                    )
            }
            .frame(width: artworkSize, height: artworkSize)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                Text(metadataLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(episode.title)
                    .font(.headline)
                    .lineLimit(titleLineLimit)
                    .truncationMode(.tail)
                    .foregroundStyle(titleStyle)

                HStack(spacing: 4) {
                    if isCurrentlyPlaying && isPlaying {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(titleStyle)
                    }
                    if let timeLabel = EpisodeRowFormatPolicy.playButtonLabel(duration: episode.duration, position: item.state.playbackPosition) {
                        Text(timeLabel)
                            .monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            EpisodeActionsMenu {
                ForEach(Array(QueueEpisodeMenuPolicy.items(selectionCount: 1, canShare: shareURL != nil).enumerated()), id: \.offset) { _, menuItem in
                    menuEntry(menuItem)
                }
            }
        }
        .padding(.vertical, 6)
    }
}

#Preview {
    QueueView()
        .environmentObject(AudioPlayerManager())
}
#if os(macOS)
import AppKit

struct TableRowDoubleClickHandler<Content: View>: NSViewRepresentable {
    @Binding var selection: Set<UUID>
    let onDoubleClick: (UUID) -> Void
    let content: () -> Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let hostingView = NSHostingView(rootView: content())

        // Find the NSTableView in the view hierarchy
        DispatchQueue.main.async {
            if let tableView = findTableView(in: hostingView) {
                tableView.doubleAction = #selector(context.coordinator.handleDoubleClick(_:))
                tableView.target = context.coordinator
                context.coordinator.tableView = tableView
            }
        }

        return hostingView
    }

    func updateNSView(_ nsView: NSHostingView<Content>, context: Context) {
        nsView.rootView = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection, onDoubleClick: onDoubleClick)
    }

    private func findTableView(in view: NSView) -> NSTableView? {
        if let tableView = view as? NSTableView {
            return tableView
        }

        for subview in view.subviews {
            if let tableView = findTableView(in: subview) {
                return tableView
            }
        }

        return nil
    }

    class Coordinator: NSObject {
        @Binding var selection: Set<UUID>
        let onDoubleClick: (UUID) -> Void
        weak var tableView: NSTableView?

        init(selection: Binding<Set<UUID>>, onDoubleClick: @escaping (UUID) -> Void) {
            self._selection = selection
            self.onDoubleClick = onDoubleClick
        }

        @objc func handleDoubleClick(_ sender: Any?) {
            guard let tableView = tableView,
                  tableView.clickedRow >= 0 else { return }

            // Get the first selected item (or clicked item if no selection)
            if let selectedID = selection.first {
                onDoubleClick(selectedID)
            }
        }

        // This is what NSTableView actually calls
        @objc func onAction(_ sender: Any?) {
            handleDoubleClick(sender)
        }
    }
}
#endif
