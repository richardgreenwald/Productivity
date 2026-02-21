import SwiftUI

/// A single task row in Things 3 style — checkbox, title, notes preview, tags, due date.
struct TaskRowView: View {
    let task: UnifiedTask
    let onToggleComplete: () -> Void
    let onTap: () -> Void

    @State private var isHovered = false
    @State private var checkScale: CGFloat = 1.0

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                // Checkbox
                checkboxView
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            checkScale = 0.8
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                checkScale = 1.0
                            }
                            onToggleComplete()
                        }
                    }

                // Content
                VStack(alignment: .leading, spacing: 4) {
                    // Title
                    Text(task.title.isEmpty ? "New Task" : task.title)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(task.isCompleted ? .textTertiary : .textPrimary)
                        .strikethrough(task.isCompleted)
                        .lineLimit(2)

                    // Notes preview
                    if !task.notes.isEmpty {
                        Text(task.notes)
                            .font(.system(size: 13))
                            .foregroundColor(.textSecondary)
                            .lineLimit(1)
                    }

                    // Metadata row: tags, due date, source
                    if !task.tags.isEmpty || task.dueDate != nil || task.source != .local {
                        HStack(spacing: 8) {
                            // Tags
                            ForEach(task.tags.prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.separator)
                                    .cornerRadius(4)
                            }

                            // Due date
                            if let dueDate = task.dueDate {
                                HStack(spacing: 3) {
                                    Image(systemName: "calendar")
                                        .font(.system(size: 10))
                                    Text(dueDate.relativeDescription)
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundColor(dueDate.isOverdue ? .priorityHigh : .textSecondary)
                            }

                            // Source badge
                            if task.source != .local {
                                HStack(spacing: 2) {
                                    Image(systemName: task.source.iconName)
                                        .font(.system(size: 9))
                                    Text(task.source == .appleReminders ? "AR" : "MS")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundColor(task.source.badgeColor)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(task.source.badgeColor.opacity(0.12))
                                .cornerRadius(3)
                            }

                            Spacer()

                            // Priority indicator
                            if task.priority != .none {
                                priorityDot
                            }
                        }
                    }

                    // Checklist progress
                    if !task.checklist.isEmpty {
                        let completed = task.checklist.filter(\.isCompleted).count
                        HStack(spacing: 4) {
                            Image(systemName: "checklist")
                                .font(.system(size: 10))
                            Text("\(completed)/\(task.checklist.count)")
                                .font(.system(size: 11))
                        }
                        .foregroundColor(.textSecondary)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(isHovered ? Color.jeevesLightBlue.opacity(0.3) : Color.clear)
            .cornerRadius(8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }

    // MARK: - Checkbox

    private var checkboxView: some View {
        ZStack {
            Circle()
                .strokeBorder(task.isCompleted ? Color.jeevesBlue : Color.textTertiary, lineWidth: 1.5)
                .frame(width: 22, height: 22)

            if task.isCompleted {
                Circle()
                    .fill(Color.jeevesBlue)
                    .frame(width: 22, height: 22)

                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .scaleEffect(checkScale)
        .padding(.top, 1)
    }

    // MARK: - Priority Dot

    private var priorityDot: some View {
        Circle()
            .fill(priorityColor)
            .frame(width: 8, height: 8)
    }

    private var priorityColor: Color {
        switch task.priority {
        case .high: return .priorityHigh
        case .medium: return .priorityMedium
        case .low: return .priorityLow
        case .none: return .clear
        }
    }
}
