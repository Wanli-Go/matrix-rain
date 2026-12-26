import Cocoa

// `MatrixRain --make-icon Resources/Assets.xcassets/AppIcon.appiconset` redraws the icon PNGs after editing Artwork.icon.
if let i = CommandLine.arguments.firstIndex(of: "--make-icon"), i + 1 < CommandLine.arguments.count {
    Artwork.writeIconset(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
