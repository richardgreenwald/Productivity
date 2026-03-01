import SwiftUI

// MARK: - Topic Cluster View

/// Displays a single topic cluster as an expandable card showing the topic,
/// summary, agreement/disagreement analysis, and constituent articles.
struct TopicClusterView: View {
    let cluster: TopicCluster
    let rank: Int
    let articles: [NewsArticle]
    let onToggleExpand: () -> Void
    let onArticleTap: (NewsArticle) -> Void
    let onBookmark: (NewsArticle) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Topic header (always visible)
            topicHeader

            if cluster.isExpanded {
                Divider()
                    .padding(.horizontal, 16)

                expandedContent
            }
        }
        .background(Color.cardBackground)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
    }

    // MARK: - Topic Header

    private var topicHeader: some View {
        Button(action: onToggleExpand) {
            HStack(alignment: .top, spacing: 12) {
                // Rank badge
                Text("#\(rank)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 24)
                    .background(rankColor)
                    .cornerRadius(6)

                VStack(alignment: .leading, spacing: 4) {
                    Text(cluster.topic)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 12) {
                        Label("\(cluster.sourceCount) sources", systemImage: "building.2")
                            .font(.system(size: 11))
                            .foregroundColor(.textSecondary)

                        Label("\(cluster.articleIDs.count) articles", systemImage: "doc.text")
                            .font(.system(size: 11))
                            .foregroundColor(.textSecondary)

                        if !cluster.pointsOfDisagreement.isEmpty {
                            Label("Debate", systemImage: "arrow.left.arrow.right")
                                .font(.system(size: 11))
                                .foregroundColor(.priorityMedium)
                        }
                    }

                    // Key themes chips
                    if !cluster.keyThemes.isEmpty {
                        FlowLayout(spacing: 4) {
                            ForEach(cluster.keyThemes.prefix(6), id: \.self) { theme in
                                Text(theme)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.jeevesBlue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.jeevesLightBlue)
                                    .cornerRadius(4)
                            }
                        }
                    }
                }

                Spacer()

                Image(systemName: cluster.isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.textTertiary)
            }
            .padding(16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rank Color

    private var rankColor: Color {
        switch rank {
        case 1: return Color(red: 0.90, green: 0.30, blue: 0.30)
        case 2: return Color(red: 0.95, green: 0.55, blue: 0.20)
        case 3: return Color(red: 0.95, green: 0.77, blue: 0.06)
        default: return Color.textSecondary
        }
    }

    // MARK: - Expanded Content

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Summary
            Text(cluster.summary)
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .lineSpacing(3)

            // Agreement section
            if !cluster.pointsOfAgreement.isEmpty {
                analysisSection(
                    title: "Where Writers Agree",
                    icon: "checkmark.circle",
                    color: .sidebarLogbook,
                    points: cluster.pointsOfAgreement
                )
            }

            // Disagreement section
            if !cluster.pointsOfDisagreement.isEmpty {
                analysisSection(
                    title: "Where Writers Disagree",
                    icon: "arrow.left.arrow.right.circle",
                    color: .priorityMedium,
                    points: cluster.pointsOfDisagreement
                )
            }

            // Articles list
            VStack(alignment: .leading, spacing: 2) {
                Text("Articles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.textSecondary)
                    .textCase(.uppercase)
                    .padding(.bottom, 4)

                ForEach(articles.sorted(by: { $0.publishedDate > $1.publishedDate })) { article in
                    NewsArticleRowView(
                        article: article,
                        onTap: { onArticleTap(article) },
                        onBookmark: { onBookmark(article) }
                    )
                }
            }
        }
        .padding(16)
    }

    // MARK: - Analysis Section

    private func analysisSection(title: String, icon: String, color: Color, points: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(color)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.textPrimary)
                    .textCase(.uppercase)
            }

            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(color.opacity(0.5))
                        .frame(width: 5, height: 5)
                        .padding(.top, 5)

                    Text(point)
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)
                        .lineSpacing(2)
                }
            }
        }
        .padding(12)
        .background(color.opacity(0.06))
        .cornerRadius(8)
    }
}

// MARK: - News Article Row View

/// Displays a single article within a topic cluster.
struct NewsArticleRowView: View {
    let article: NewsArticle
    let onTap: () -> Void
    let onBookmark: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Source badge
            Text(article.sourceName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(sourceColor)
                .cornerRadius(4)
                .frame(width: 90, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(article.title)
                    .font(.system(size: 13, weight: article.isRead ? .regular : .medium))
                    .foregroundColor(article.isRead ? .textSecondary : .textPrimary)
                    .lineLimit(2)

                if !article.articleDescription.isEmpty {
                    Text(article.articleDescription)
                        .font(.system(size: 11))
                        .foregroundColor(.textTertiary)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    if !article.author.isEmpty {
                        Text(article.author)
                            .font(.system(size: 10))
                            .foregroundColor(.textTertiary)
                    }
                    Text(article.publishedDate.relativeDescription)
                        .font(.system(size: 10))
                        .foregroundColor(.textTertiary)
                }
            }

            Spacer()

            // Bookmark button
            Button(action: onBookmark) {
                Image(systemName: article.isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 12))
                    .foregroundColor(article.isBookmarked ? .orange : .textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.surfaceBackground.opacity(0.5))
        )
    }

    private var sourceColor: Color {
        // Hash the source ID to get a consistent color
        let hash = abs(article.sourceID.hashValue)
        let colors: [Color] = [
            Color(red: 0.20, green: 0.48, blue: 0.96),  // blue
            Color(red: 0.90, green: 0.30, blue: 0.30),  // red
            Color(red: 0.30, green: 0.72, blue: 0.35),  // green
            Color(red: 0.60, green: 0.30, blue: 0.80),  // purple
            Color(red: 0.95, green: 0.55, blue: 0.20),  // orange
            Color(red: 0.30, green: 0.75, blue: 0.70),  // teal
        ]
        return colors[hash % colors.count]
    }
}

// MARK: - Flow Layout

/// A simple flow layout that wraps items onto the next line when they don't fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layout(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private struct LayoutResult {
        var size: CGSize
        var positions: [CGPoint]
    }

    private func layout(proposal: ProposedViewSize, subviews: Subviews) -> LayoutResult {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }

            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
            totalHeight = currentY + lineHeight
        }

        return LayoutResult(
            size: CGSize(width: totalWidth, height: totalHeight),
            positions: positions
        )
    }
}
