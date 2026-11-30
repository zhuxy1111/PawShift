import Cocoa

let arguments = CommandLine.arguments
if arguments.contains("--quit") {
    DistributedNotificationCenter.default().postNotificationName(NSNotification.Name("studio.pawshift.desktop.stop"), object: Bundle.main.bundleURL.resolvingSymlinksInPath().path, userInfo: nil, deliverImmediately: true)
} else if arguments.count == 3 && ["--render-preview", "--render-icon", "--export-windows-sprites", "--render-wounded-preview"].contains(arguments[1]) {
    do {
        if arguments[1] == "--render-preview" { try exportPetPreview(to: arguments[2]) }
        else if arguments[1] == "--render-icon" { try exportPetIcon(to: arguments[2]) }
        else if arguments[1] == "--render-wounded-preview" { try exportWoundedPreview(to: arguments[2]) }
        else { try exportWindowsSprites(to: arguments[2]) }
    } catch {
        fputs("Export failed: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
