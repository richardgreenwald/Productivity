// swift-tools-version: 5.9
// Alternative Swift Package Manager configuration for Jeeves.
// The primary build system is the Xcode project (Jeeves.xcodeproj).

import PackageDescription

let package = Package(
    name: "Jeeves",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "JeevesCore",
            targets: ["JeevesCore"]
        )
    ],
    targets: [
        .target(
            name: "JeevesCore",
            path: "Shared",
            exclude: ["Assets.xcassets"],
            sources: [
                "Models/UnifiedTask.swift",
                "Services/AppleRemindersService.swift",
                "Services/MicrosoftToDoService.swift",
                "Services/TaskStore.swift",
                "Services/SyncEngine.swift",
                "CalendarExport/ICSExporter.swift",
                "CalendarExport/CalendarServer.swift",
                "Extensions/Color+Theme.swift",
                "Extensions/Date+Helpers.swift",
                "Views/ContentView.swift",
                "Views/Components/TaskRowView.swift",
                "Views/Components/TaskDetailView.swift",
                "Views/Components/SidebarView.swift",
                "Views/Components/QuickAddView.swift",
                "Views/Screens/TaskListScreen.swift",
                "Views/Screens/ProjectScreen.swift",
                "Views/Screens/SettingsScreen.swift",
                "JeevesApp.swift"
            ]
        )
    ]
)
