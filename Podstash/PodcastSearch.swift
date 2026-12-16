//
//  PodcastSearch.swift
//  Podstash
//
//  Created by Geoff Oliver on 8/10/26.
//

import SwiftUI
import Foundation
import Combine
import SwiftData

struct PodcastSearchResult: Identifiable, Hashable {
    var id: String { feedURL }
    let title: String
    let author: String
    let artworkURL: String?
    let feedURL: String
}

// iTunes Search API - unauthenticated, no API key required.
// https://performance-partners.apple.com/search-api
enum PodcastSearchService {
    private struct Response: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let collectionName: String?
        let artistName: String?
        let feedUrl: String?
        let artworkUrl600: String?
        let artworkUrl100: String?
    }

    static func search(term: String) async throws -> [PodcastSearchResult] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "media", value: "podcast"),
            URLQueryItem(name: "entity", value: "podcast"),
            URLQueryItem(name: "limit", value: "25"),
            URLQueryItem(name: "term", value: term)
        ]

        guard let url = components.url else {
            throw URLError(.badURL)
        }

        let (data, _) = try await URLSession.shared.data(from: url)
        let response = try JSONDecoder().decode(Response.self, from: data)

        // Feed-less results (e.g. some Apple-exclusive shows) can't be subscribed to via RSS,
        // so they're dropped rather than shown as a dead-end "Add" button.
        return response.results.compactMap { item in
            guard let feedUrl = item.feedUrl, !feedUrl.isEmpty else { return nil }
            return PodcastSearchResult(
                title: item.collectionName ?? "Unknown Podcast",
                author: item.artistName ?? "",
                artworkURL: item.artworkUrl600 ?? item.artworkUrl100,
                feedURL: feedUrl
            )
        }
    }
}

@MainActor
class PodcastSearchCoordinator: ObservableObject {
    @Published var isPresented: Bool = false
    @Published var searchTerm: String = ""
    @Published var isSearching: Bool = false
    @Published var results: [PodcastSearchResult] = []
    @Published var errorMessage: String? = nil

    // Keyed by feedURL so each result row can track its own add/remove/error state
    // independently while the list stays visible.
    @Published var addingFeedURL: String? = nil
    @Published var removingFeedURL: String? = nil
    @Published var subscribedFeedURLs: Set<String> = []
    @Published var rowErrorMessages: [String: String] = [:]

    private var modelContext: ModelContext?
    private var searchTask: Task<Void, Never>?

    var triggerRefreshAfterAdding: ((Podcast) -> Void)?

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    func showDialog() {
        searchTerm = ""
        results = []
        errorMessage = nil
        isSearching = false
        addingFeedURL = nil
        removingFeedURL = nil
        subscribedFeedURLs = modelContext.map { SubscriptionManager(modelContext: $0).subscribedFeedURLs() } ?? []
        rowErrorMessages = [:]
        isPresented = true
    }

    func cancel() {
        searchTask?.cancel()
        isPresented = false
    }

    func performSearch() {
        searchTask?.cancel()

        let term = searchTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            results = []
            errorMessage = nil
            isSearching = false
            return
        }

        isSearching = true
        errorMessage = nil

        searchTask = Task {
            do {
                let found = try await PodcastSearchService.search(term: term)
                guard !Task.isCancelled else { return }
                results = found
                isSearching = false
                errorMessage = found.isEmpty ? "No podcasts found." : nil
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                isSearching = false
                errorMessage = "Search failed: \(error.localizedDescription)"
            }
        }
    }

    func addPodcast(_ result: PodcastSearchResult) {
        guard let modelContext = modelContext, addingFeedURL == nil, removingFeedURL == nil else { return }

        rowErrorMessages[result.feedURL] = nil
        addingFeedURL = result.feedURL

        Task {
            let outcome = await PodcastSubscriber.subscribe(feedURLString: result.feedURL, modelContext: modelContext)
            addingFeedURL = nil

            switch outcome {
            case .success(let newPodcast):
                subscribedFeedURLs.insert(result.feedURL)
                triggerRefreshAfterAdding?(newPodcast)

            case .alreadySubscribed:
                subscribedFeedURLs.insert(result.feedURL)
                rowErrorMessages[result.feedURL] = "Already subscribed"

            case .failure(let message):
                rowErrorMessages[result.feedURL] = message
            }
        }
    }

    func removePodcast(_ result: PodcastSearchResult) {
        guard let modelContext = modelContext, addingFeedURL == nil, removingFeedURL == nil else { return }

        rowErrorMessages[result.feedURL] = nil
        removingFeedURL = result.feedURL

        Task {
            let manager = SubscriptionManager(modelContext: modelContext)
            let didUnsubscribe = manager.unsubscribe(feedURL: result.feedURL)
            removingFeedURL = nil

            if didUnsubscribe {
                subscribedFeedURLs.remove(result.feedURL)
            } else {
                rowErrorMessages[result.feedURL] = "Couldn't unsubscribe"
            }
        }
    }
}

struct PodcastSearchSheet: View {
    @ObservedObject var coordinator: PodcastSearchCoordinator
    @FocusState private var isFieldFocused: Bool

    private var canSearch: Bool {
        PodcastSearchPolicy.canSearch(coordinator.searchTerm) && !coordinator.isSearching
    }

    var body: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: 12) {
            Text("Search Podcasts")
                .font(.headline)

            Text("Search Apple Podcasts to find and subscribe to a show.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField("Search", text: $coordinator.searchTerm, prompt: Text("Search by name…"))
                .textFieldStyle(.roundedBorder)
                .focused($isFieldFocused)
                .onSubmit { if canSearch { coordinator.performSearch() } }

            resultsArea

            HStack {
                Button("Close") {
                    coordinator.cancel()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Search") {
                    coordinator.performSearch()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSearch)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 480)
        .onAppear(perform: focusField)
        #else
        NavigationStack {
            List {
                Section {
                    TextField("Search by name…", text: $coordinator.searchTerm)
                        .focused($isFieldFocused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { if canSearch { coordinator.performSearch() } }
                } footer: {
                    Text("Search Apple Podcasts to find and subscribe to a show.")
                }

                if coordinator.isSearching {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                } else if let errorMessage = coordinator.errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                } else if !coordinator.results.isEmpty {
                    Section {
                        ForEach(coordinator.results) { result in
                            PodcastSearchResultRow(result: result, coordinator: coordinator)
                        }
                    }
                }
            }
            .navigationTitle("Search Podcasts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        coordinator.cancel()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Search") {
                        isFieldFocused = false
                        coordinator.performSearch()
                    }
                    .disabled(!canSearch)
                }
            }
        }
        .onAppear(perform: focusField)
        #endif
    }

    // Deferred a runloop turn: setting focus synchronously in onAppear is dropped while the
    // sheet's presentation transition is still installing the hosting view.
    private func focusField() {
        DispatchQueue.main.async {
            isFieldFocused = true
        }
    }

    #if os(macOS)
    @ViewBuilder
    private var resultsArea: some View {
        if coordinator.isSearching {
            HStack {
                Spacer()
                ProgressView()
                    .controlSize(.small)
                Spacer()
            }
            .padding(.vertical, 12)
        } else if let errorMessage = coordinator.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        } else if !coordinator.results.isEmpty {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(coordinator.results) { result in
                        PodcastSearchResultRow(result: result, coordinator: coordinator)
                        if result.id != coordinator.results.last?.id {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }
            }
            .frame(height: 360)
        }
    }
    #endif
}

private struct PodcastSearchResultRow: View {
    let result: PodcastSearchResult
    @ObservedObject var coordinator: PodcastSearchCoordinator
    @State private var showingUnsubscribeAlert = false

    private var rowState: PodcastSearchRowState {
        PodcastSearchRowStatePolicy.state(
            forFeedURL: result.feedURL,
            subscribedFeedURLs: coordinator.subscribedFeedURLs,
            addingFeedURL: coordinator.addingFeedURL,
            removingFeedURL: coordinator.removingFeedURL
        )
    }

    private var isBusy: Bool {
        coordinator.addingFeedURL != nil || coordinator.removingFeedURL != nil
    }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let artworkURL = result.artworkURL, let url = URL(string: artworkURL) {
                    AsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.primary.opacity(0.06)
                    }
                } else {
                    Color.primary.opacity(0.06)
                }
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 1) {
                Text(result.title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                if !result.author.isEmpty {
                    Text(result.author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let message = coordinator.rowErrorMessages[result.feedURL] {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }

            Spacer(minLength: 4)

            Group {
                switch rowState {
                case .adding, .removing:
                    ProgressView()
                        .controlSize(.small)
                case .subscribed:
                    // Checkmark = "you're subscribed"; clicking it offers to unsubscribe, like
                    // the subscribed state of Podcasts.app's follow button.
                    Button {
                        showingUnsubscribeAlert = true
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    .help("Subscribed - click to unsubscribe")
                    .accessibilityLabel("Unsubscribe")
                    .disabled(isBusy)
                case .notSubscribed:
                    Button {
                        coordinator.addPodcast(result)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .help("Subscribe")
                    .accessibilityLabel("Subscribe")
                    .disabled(isBusy)
                }
            }
            .buttonStyle(.borderless)
            .font(.title2)
            .frame(width: 28)
        }
        .padding(.vertical, 6)
        .alert("Unsubscribe from Podcast?", isPresented: $showingUnsubscribeAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Unsubscribe", role: .destructive) {
                coordinator.removePodcast(result)
            }
        } message: {
            Text("Are you sure you want to unsubscribe from \"\(result.title)\"? This will delete all downloaded episodes and playback history for this show.")
        }
    }
}
