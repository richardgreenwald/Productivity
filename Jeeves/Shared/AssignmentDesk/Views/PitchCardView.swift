import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A single pitch, collapsed to headline + publications by default, expandable to full detail.
struct PitchCardView: View {
    let pitch: Pitch
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            if isExpanded {
                Divider().padding(.top, 12)
                expandedBody
            }
        }
        .padding(16)
        .background(Color.cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.separator, lineWidth: 1)
        )
        .cornerRadius(12)
    }

    private var headerRow: some View {
        Button(action: onToggle) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    rankBadge
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pitch.topic)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.textPrimary)
                            .multilineTextAlignment(.leading)
                        Text(pitch.subject)
                            .font(.system(size: 13))
                            .foregroundColor(.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.textTertiary)
                }
                publicationRow
            }
        }
        .buttonStyle(.plain)
    }

    private var rankBadge: some View {
        Text("\(pitch.rank)")
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 24, height: 24)
            .background(Color.jeevesBlue)
            .clipShape(Circle())
    }

    private var publicationRow: some View {
        HStack(spacing: 8) {
            ForEach(pitch.publications.sorted(by: { $0.probabilityPercent > $1.probabilityPercent })) { pub in
                pubBadge(pub)
            }
        }
    }

    private func pubBadge(_ pub: PitchPublication) -> some View {
        HStack(spacing: 4) {
            Text(pub.name)
                .font(.system(size: 11, weight: .medium))
            Text("\(pub.probabilityPercent)%")
                .font(.system(size: 11))
                .foregroundColor(.textSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.jeevesLightBlue.opacity(0.4))
        .cornerRadius(6)
    }

    // MARK: - Expanded

    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            section(title: "Why it's on the list") {
                Text(pitch.whyOnList)
                    .font(.system(size: 13))
                    .foregroundColor(.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            section(title: "Publications") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(pitch.publications.sorted(by: { $0.probabilityPercent > $1.probabilityPercent })) { pub in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(pub.name).font(.system(size: 13, weight: .semibold))
                                Spacer()
                                Text("\(pub.probabilityPercent)%").font(.system(size: 12, weight: .medium)).foregroundColor(.textSecondary)
                            }
                            Text(pub.rationale)
                                .font(.system(size: 12))
                                .foregroundColor(.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .background(Color.surfaceBackground)
                        .cornerRadius(6)
                    }
                }
            }

            section(title: "Email pitch — \(pitch.emailPitch.targetPublication)") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Subject: \(pitch.emailPitch.subjectLine)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.textSecondary)
                        Spacer()
                        copyButton(text: formattedEmail, label: "Copy email")
                    }
                    Text(pitch.emailPitch.body)
                        .font(.system(size: 13))
                        .foregroundColor(.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .background(Color.surfaceBackground)
                        .cornerRadius(6)
                }
            }

            section(title: "Sources (\(pitch.sources.count))") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(pitch.sources) { src in
                        sourceRow(src)
                    }
                    copyButton(text: formattedSources, label: "Copy all links")
                        .padding(.top, 4)
                }
            }

            Text("Target: \(pitch.wordCountLow)–\(pitch.wordCountHigh) words")
                .font(.system(size: 11))
                .foregroundColor(.textTertiary)
        }
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.textTertiary)
            content()
        }
    }

    private func sourceRow(_ src: PitchSource) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "link")
                .font(.system(size: 10))
                .foregroundColor(.textTertiary)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Link(src.title, destination: src.url)
                    .font(.system(size: 12))
                    .foregroundColor(.jeevesBlue)
                HStack(spacing: 4) {
                    if let publisher = src.publisher {
                        Text(publisher)
                            .font(.system(size: 10))
                            .foregroundColor(.textSecondary)
                    }
                    if let date = src.publishedDate {
                        Text("·").foregroundColor(.textTertiary)
                        Text(date.formatted(date: .abbreviated, time: .omitted))
                            .font(.system(size: 10))
                            .foregroundColor(.textTertiary)
                    }
                }
            }
        }
    }

    // MARK: - Copy

    private var formattedEmail: String {
        """
        To: [Editor] at \(pitch.emailPitch.targetPublication)
        Subject: \(pitch.emailPitch.subjectLine)

        \(pitch.emailPitch.body)
        """
    }

    private var formattedSources: String {
        pitch.sources.enumerated().map { index, src in
            "\(index + 1). \(src.title) — \(src.url.absoluteString)"
        }.joined(separator: "\n")
    }

    private func copyButton(text: String, label: String) -> some View {
        Button {
            copyToClipboard(text)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.doc")
                Text(label)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.jeevesBlue)
        }
        .buttonStyle(.plain)
    }

    private func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}
