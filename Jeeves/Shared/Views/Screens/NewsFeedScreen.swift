import SwiftUI

// MARK: - News Feed Screen

/// Main screen displaying the daily topic feed, organized by topic clusters.
/// Shows the most popular topics first, with expandable detail for each.
struct NewsFeedScreen: View {
    @ObservedObject var newsStore: NewsFeedStore
    @ObservedObject var scheduler: FeedScheduler

    @State private var selectedFeedIndex: Int = 0
    @State private var showingSettings = false
    @State private var showingFeedHistory = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            header

            if newsStore.status.isActive {
                generatingView
            } else if let feed = displayedFeed {
                feedContent(feed)
            } else {
                emptyState
            }
        }
        .background(Color.surfaceBackground)
    }

    // MARK: - Displayed Feed

    private var displayedFeed: DailyFeed? {
        let sorted = newsStore.dailyFeeds.sorted { $0.date > $1.date }
        guard selectedFeedIndex < sorted.count else { return sorted.first }
        return sorted[selectedFeedIndex]
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Topic Feed")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.textPrimary)

                    if let feed = displayedFeed {
                        Text("\(feed.clusters.count) topics from \(feed.sourcesScanned) sources")
                            .font(.system(size: 13))
                            .foregroundColor(.textSecondary)
                    } else {
                        Text("Your daily curated news digest")
                            .font(.system(size: 13))
                            .foregroundColor(.textSecondary)
                    }
                }

                Spacer()

                // Status indicator
                if newsStore.status.isActive {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text(newsStore.status.displayText)
                            .font(.system(size: 11))
                            .foregroundColor(.textSecondary)
                    }
                }

                // Feed history picker
                if newsStore.dailyFeeds.count > 1 {
                    Menu {
                        let sorted = newsStore.dailyFeeds.sorted { $0.date > $1.date }
                        ForEach(Array(sorted.enumerated()), id: \.element.id) { index, feed in
                            Button {
                                selectedFeedIndex = index
                            } label: {
                                HStack {
                                    Text(feed.date.relativeDescription)
                                    if index == selectedFeedIndex {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 14))
                            .foregroundColor(.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                // Generate / Refresh
                Button {
                    Task { await scheduler.generateNow() }
                } label: {
                    Label(
                        newsStore.hasTodaysFeed ? "Refresh" : "Generate Feed",
                        systemImage: newsStore.hasTodaysFeed ? "arrow.clockwise" : "newspaper"
                    )
                    .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.jeevesBlue)
                .controlSize(.small)
                .disabled(newsStore.status.isActive)

                // Settings
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showingSettings) {
                    NewsFeedSettingsView(newsStore: newsStore, scheduler: scheduler)
                        .frame(width: 400, height: 500)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color.cardBackground)

            Divider()

            // Schedule bar
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 11))
                    .foregroundColor(.textTertiary)
                Text("Auto-generates daily at \(scheduler.scheduledTimeDescription)")
                    .font(.system(size: 11))
                    .foregroundColor(.textTertiary)

                if let next = scheduler.nextScheduledDate {
                    Text("Next: \(next.relativeDescription) \(next.timeDescription)")
                        .font(.system(size: 11))
                        .foregroundColor(.textTertiary)
                }

                Spacer()

                if !newsStore.bookmarkedArticles.isEmpty {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                    Text("\(newsStore.bookmarkedArticles.count) saved")
                        .font(.system(size: 11))
                        .foregroundColor(.textTertiary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .background(Color.surfaceBackground)
        }
    }

    // MARK: - Feed Content

    private func feedContent(_ feed: DailyFeed) -> some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(Array(feed.clusters.enumerated()), id: \.element.id) { index, cluster in
                    TopicClusterView(
                        cluster: cluster,
                        rank: index + 1,
                        articles: newsStore.articles(for: cluster),
                        onToggleExpand: {
                            newsStore.toggleClusterExpanded(cluster.id, in: feed.id)
                        },
                        onArticleTap: { article in
                            newsStore.markArticleRead(article.id)
                            openURL(article.url)
                        },
                        onBookmark: { article in
                            newsStore.toggleBookmark(article.id)
                        }
                    )
                }

                // Fetch errors
                if !newsStore.articles.isEmpty {
                    fetchErrorsSection
                }

                // Footer
                feedFooter(feed)
            }
            .padding(16)
        }
        .onAppear {
            newsStore.markFeedViewed(feed.id)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "newspaper")
                .font(.system(size: 56))
                .foregroundColor(.textTertiary)

            Text("No Feed Generated Yet")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.textPrimary)

            Text("Your daily topic feed scans 12 publications, groups stories\nby topic, and highlights where writers agree and disagree.")
                .font(.system(size: 14))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await scheduler.generateNow() }
            } label: {
                Label("Generate First Feed", systemImage: "newspaper")
                    .font(.system(size: 14, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(.jeevesBlue)
            .controlSize(.regular)

            Text("Feeds auto-generate daily at \(scheduler.scheduledTimeDescription)")
                .font(.system(size: 12))
                .foregroundColor(.textTertiary)

            Spacer()
        }
    }

    // MARK: - Generating View

    private var generatingView: some View {
        VStack(spacing: 20) {
            Spacer()

            ProgressView()
                .controlSize(.large)

            Text(newsStore.status.displayText)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.textPrimary)

            Text("Scanning publications and analyzing topics...")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)

            Spacer()
        }
    }

    // MARK: - Fetch Errors

    @ViewBuilder
    private var fetchErrorsSection: some View {
        let errors = newsStore.articles.isEmpty ? [:] : [String: String]()  // Simplified
        // Show errors from the feed service if any sources failed
        EmptyView()
    }

    // MARK: - Feed Footer

    private func feedFooter(_ feed: DailyFeed) -> some View {
        VStack(spacing: 8) {
            Divider()
            HStack {
                Text("Generated \(feed.generatedAt.relativeDescription) at \(feed.generatedAt.timeDescription)")
                    .font(.system(size: 11))
                    .foregroundColor(.textTertiary)
                Spacer()
                Text("\(feed.totalArticles) articles from \(feed.sourcesScanned) sources")
                    .font(.system(size: 11))
                    .foregroundColor(.textTertiary)
            }
            .padding(.horizontal, 4)
        }
        .padding(.top, 8)
    }

    // MARK: - Helpers

    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
}

// MARK: - News Feed Settings View

/// Settings popover for configuring feed sources and schedule.
struct NewsFeedSettingsView: View {
    @ObservedObject var newsStore: NewsFeedStore
    @ObservedObject var scheduler: FeedScheduler

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Feed Settings")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.textPrimary)

                // Schedule
                scheduleSection

                Divider()

                // Sources
                sourcesSection
            }
            .padding(20)
        }
        .background(Color.surfaceBackground)
    }

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Schedule")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.textPrimary)

            Toggle(isOn: Binding(
                get: { scheduler.isAutoScheduleEnabled },
                set: { _ in scheduler.toggleAutoSchedule() }
            )) {
                Text("Auto-generate daily")
                    .font(.system(size: 13))
            }

            if scheduler.isAutoScheduleEnabled {
                HStack(spacing: 12) {
                    Text("Time:")
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)

                    Picker("Hour", selection: Binding(
                        get: { scheduler.scheduledHour },
                        set: { scheduler.updateSchedule(hour: $0, minute: scheduler.scheduledMinute) }
                    )) {
                        ForEach(0..<24, id: \.self) { hour in
                            let display = hour == 0 ? "12 AM" : hour < 12 ? "\(hour) AM" : hour == 12 ? "12 PM" : "\(hour - 12) PM"
                            Text(display).tag(hour)
                        }
                    }
                    .frame(width: 100)

                    Picker("Minute", selection: Binding(
                        get: { scheduler.scheduledMinute },
                        set: { scheduler.updateSchedule(hour: scheduler.scheduledHour, minute: $0) }
                    )) {
                        ForEach([0, 15, 30, 45], id: \.self) { minute in
                            Text(String(format: ":%02d", minute)).tag(minute)
                        }
                    }
                    .frame(width: 70)
                }
            }
        }
    }

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sources")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.textPrimary)
                Spacer()
                Text("\(newsStore.sources.filter({ $0.isEnabled }).count) enabled")
                    .font(.system(size: 12))
                    .foregroundColor(.textSecondary)
            }

            ForEach(newsStore.sources) { source in
                HStack(spacing: 10) {
                    Toggle(isOn: Binding(
                        get: { source.isEnabled },
                        set: { _ in newsStore.toggleSource(source.id) }
                    )) {
                        EmptyView()
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(source.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(source.isEnabled ? .textPrimary : .textTertiary)
                        Text(source.websiteURL)
                            .font(.system(size: 10))
                            .foregroundColor(.textTertiary)
                    }

                    Spacer()
                }
                .padding(.vertical, 2)
            }
        }
    }
}
