import Foundation

/// Launched for the App Store screenshots (`-AlarmieScreenshots`, passed by the Simulator workflow):
/// nothing asks for permission. The sample data is App/Services/ScreenshotDemo.swift.
enum ScreenshotMode {
    static let launchArgument = "-AlarmieScreenshots"
    static var isActive: Bool { ProcessInfo.processInfo.arguments.contains(launchArgument) }
    /// `-AlarmieFree`: the app without Extra Tabs.
    static var showsFreeApp: Bool { ProcessInfo.processInfo.arguments.contains("-AlarmieFree") }
}
