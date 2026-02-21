import SwiftUI

/// Full task detail view — opens like a card in Things 3 style.
struct TaskDetailView: View {
    @Binding var task: UnifiedTask
    let onSave: () -> Void
    let onDelete: () -> Void

    @State private var showingDeleteConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Title
                titleSection

                Divider().padding(.horizontal, 20)

                // Notes
                notesSection

                Divider().padding(.horizontal, 20)

                // Checklist
                checklistSection

                Divider().padding(.horizontal, 20)

                // Metadata fields
                metadataSection

                Spacer(minLength: 40)
            }
        }
        .background(Color.cardBackground)
        .alert("Delete Task", isPresented: $showingDeleteConfirm) {
            Button("Delete", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to delete this task?")
        }
    }

    // MARK: - Title

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                // Completion checkbox
                Button {
                    withAnimation {
                        task.isCompleted.toggle()
                        task.completedDate = task.isCompleted ? Date() : nil
                        onSave()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(task.isCompleted ? Color.jeevesBlue : Color.textTertiary, lineWidth: 2)
                            .frame(width: 26, height: 26)
                        if task.isCompleted {
                            Circle()
                                .fill(Color.jeevesBlue)
                                .frame(width: 26, height: 26)
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
                .buttonStyle(.plain)

                TextField("New Task", text: $task.title)
                    .font(.system(size: 22, weight: .semibold))
                    .textFieldStyle(.plain)
                    .foregroundColor(.textPrimary)
                    .onSubmit { onSave() }
            }

            // Source badge
            if task.source != .local {
                HStack(spacing: 4) {
                    Image(systemName: task.source.iconName)
                        .font(.system(size: 11))
                    Text(task.source.displayName)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(task.source.badgeColor)
                .padding(.leading, 38)
            }
        }
        .padding(20)
    }

    // MARK: - Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Notes", systemImage: "note.text")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.textSecondary)

            TextEditor(text: $task.notes)
                .font(.system(size: 14))
                .foregroundColor(.textPrimary)
                .frame(minHeight: 80)
                .scrollContentBackground(.hidden)
                .onChange(of: task.notes) { _ in onSave() }
        }
        .padding(20)
    }

    // MARK: - Checklist

    private var checklistSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Checklist", systemImage: "checklist")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.textSecondary)

                Spacer()

                Button {
                    let item = ChecklistItem(title: "", sortOrder: task.checklist.count)
                    task.checklist.append(item)
                } label: {
                    Image(systemName: "plus.circle")
                        .foregroundColor(.jeevesBlue)
                }
                .buttonStyle(.plain)
            }

            ForEach($task.checklist) { $item in
                HStack(spacing: 10) {
                    Button {
                        item.isCompleted.toggle()
                        onSave()
                    } label: {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(item.isCompleted ? .jeevesBlue : .textTertiary)
                            .font(.system(size: 16))
                    }
                    .buttonStyle(.plain)

                    TextField("Item", text: $item.title)
                        .font(.system(size: 14))
                        .textFieldStyle(.plain)
                        .strikethrough(item.isCompleted)
                        .foregroundColor(item.isCompleted ? .textTertiary : .textPrimary)
                        .onSubmit { onSave() }

                    Button {
                        task.checklist.removeAll { $0.id == item.id }
                        onSave()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .opacity(0.6)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(20)
    }

    // MARK: - Metadata

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Schedule
            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .foregroundColor(.textTertiary)
                    .frame(width: 20)

                Text("When")
                    .font(.system(size: 13))
                    .foregroundColor(.textSecondary)

                Spacer()

                schedulePicker
            }

            // Due Date
            HStack(spacing: 12) {
                Image(systemName: "flag")
                    .foregroundColor(.textTertiary)
                    .frame(width: 20)

                Text("Deadline")
                    .font(.system(size: 13))
                    .foregroundColor(.textSecondary)

                Spacer()

                dueDatePicker
            }

            // Priority
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundColor(.textTertiary)
                    .frame(width: 20)

                Text("Priority")
                    .font(.system(size: 13))
                    .foregroundColor(.textSecondary)

                Spacer()

                Picker("", selection: $task.priority) {
                    ForEach(TaskPriority.allCases, id: \.self) { priority in
                        Text(priority.label).tag(priority)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 120)
                .onChange(of: task.priority) { _ in onSave() }
            }

            // Tags
            HStack(spacing: 12) {
                Image(systemName: "tag")
                    .foregroundColor(.textTertiary)
                    .frame(width: 20)

                Text("Tags")
                    .font(.system(size: 13))
                    .foregroundColor(.textSecondary)

                Spacer()

                tagEditor
            }

            Divider()

            // Actions
            HStack {
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .foregroundColor(.red)

                Spacer()

                Text("Created \(task.createdDate.relativeDescription)")
                    .font(.system(size: 11))
                    .foregroundColor(.textTertiary)
            }
        }
        .padding(20)
    }

    // MARK: - Schedule Picker

    private var schedulePicker: some View {
        Menu {
            Button("Inbox") {
                task.schedule = .inbox
                onSave()
            }
            Button("Today") {
                task.schedule = .today
                onSave()
            }
            Button("This Evening") {
                task.schedule = .evening
                onSave()
            }
            Button("Anytime") {
                task.schedule = .anytime
                onSave()
            }
            Button("Someday") {
                task.schedule = .someday
                onSave()
            }
        } label: {
            Text(scheduleLabel)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.jeevesBlue)
        }
    }

    private var scheduleLabel: String {
        switch task.schedule {
        case .inbox: return "Inbox"
        case .today: return "Today"
        case .evening: return "This Evening"
        case .upcoming(let date): return date.relativeDescription
        case .anytime: return "Anytime"
        case .someday: return "Someday"
        }
    }

    // MARK: - Due Date Picker

    private var dueDatePicker: some View {
        HStack(spacing: 4) {
            DatePicker(
                "",
                selection: Binding(
                    get: { task.dueDate ?? Date() },
                    set: { task.dueDate = $0; onSave() }
                ),
                displayedComponents: .date
            )
            .labelsHidden()

            if task.dueDate != nil {
                Button {
                    task.dueDate = nil
                    onSave()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Tag Editor

    @State private var newTagText = ""

    private var tagEditor: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(task.tags, id: \.self) { tag in
                    HStack(spacing: 2) {
                        Text(tag)
                            .font(.system(size: 11, weight: .medium))
                        Button {
                            task.tags.removeAll { $0 == tag }
                            onSave()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundColor(.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.separator)
                    .cornerRadius(4)
                }
            }

            HStack(spacing: 4) {
                TextField("Add tag", text: $newTagText)
                    .font(.system(size: 12))
                    .textFieldStyle(.plain)
                    .frame(width: 80)
                    .onSubmit {
                        let tag = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !tag.isEmpty && !task.tags.contains(tag) {
                            task.tags.append(tag)
                            onSave()
                        }
                        newTagText = ""
                    }
            }
        }
    }
}
