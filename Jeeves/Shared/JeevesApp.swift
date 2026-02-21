import SwiftUI

@main
struct JeevesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 700)
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Task") {
                    NotificationCenter.default.post(name: .newTaskShortcut, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Quick Add to Inbox") {
                    NotificationCenter.default.post(name: .quickAddShortcut, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandGroup(after: .sidebar) {
                Button("Sync All") {
                    NotificationCenter.default.post(name: .syncAllShortcut, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        #endif

        #if os(macOS)
        Settings {
            Text("Use in-app settings (gear icon) to configure Jeeves.")
                .padding(40)
        }
        #endif
    }
}

// MARK: - Notification Names for Keyboard Shortcuts

extension Notification.Name {
    static let newTaskShortcut = Notification.Name("com.jeeves.newTask")
    static let quickAddShortcut = Notification.Name("com.jeeves.quickAdd")
    static let syncAllShortcut = Notification.Name("com.jeeves.syncAll")
}
