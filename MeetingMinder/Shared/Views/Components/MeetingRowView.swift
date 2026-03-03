import SwiftUI

// MARK: - Meeting Row View

/// Displays a single meeting in a card-style row with time, title,
/// attendees, and status information.
struct MeetingRowView: View {
    let meeting: Meeting

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: Time + Status
            HStack {
                // Time range
                HStack(spacing: 4) {
                    Text(meeting.startTime.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline.bold())
                    Text("-")
                        .foregroundStyle(.secondary)
                    Text(meeting.endTime.formatted(date: .omitted, time: .shortened))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Status badge
                statusBadge
            }

            // Title
            Text(meeting.title)
                .font(.body.bold())
                .lineLimit(2)

            // Attendees
            HStack(spacing: 4) {
                Image(systemName: "person.2")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                let otherAttendees = meeting.attendees.filter { !$0.isSelf }
                if otherAttendees.count <= 3 {
                    Text(otherAttendees.map { displayName(for: $0) }.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    let firstThree = otherAttendees.prefix(3).map { displayName(for: $0) }.joined(separator: ", ")
                    Text("\(firstThree) +\(otherAttendees.count - 3)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            // Location or Meet link
            if let location = meeting.location, !location.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "location")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(location)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if meeting.meetLink != nil {
                HStack(spacing: 4) {
                    Image(systemName: "video")
                        .font(.caption)
                        .foregroundStyle(.blue)
                    Text("Google Meet")
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
            }

            // Duration
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Text("\(meeting.durationMinutes) minutes")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding()
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Status Badge

    @ViewBuilder
    private var statusBadge: some View {
        if meeting.isInProgress {
            HStack(spacing: 4) {
                Circle()
                    .fill(.red)
                    .frame(width: 6, height: 6)
                Text("In Progress")
                    .font(.caption2.bold())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.red.opacity(0.15), in: Capsule())
            .foregroundStyle(.red)
        } else if meeting.isUpcoming {
            if let timeUntil = meeting.timeUntilStart {
                let minutes = Int(timeUntil / 60)
                if minutes <= 15 {
                    Text("in \(minutes) min")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                } else {
                    Text("Upcoming")
                        .font(.caption2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.blue.opacity(0.1), in: Capsule())
                        .foregroundStyle(.blue)
                }
            }
        }
    }

    // MARK: - Card Background

    private var cardBackground: some ShapeStyle {
        if meeting.isInProgress {
            return AnyShapeStyle(.blue.opacity(0.08))
        }
        return AnyShapeStyle(.background)
    }

    // MARK: - Helpers

    private func displayName(for attendee: Attendee) -> String {
        if let name = attendee.displayName {
            return name.components(separatedBy: " ").first ?? name
        }
        return attendee.email.components(separatedBy: "@").first ?? attendee.email
    }
}
