import CoreGraphics
import Foundation

// displaymode              — prints the main display's mode: <id> <looks WxH> <pixels WxH> <scale>x
// displaymode hidpi        — prints the id of the 2x mode with the same pixel size as the current one, or nothing
// displaymode set <id>     — switches the main display to that mode for the login session
//
// A 1x display with a HiDPI mode (macmini's LG DualUp: 2880x2560 native, or
// "looks like 1440x1280" at 2x) can still shoot a 2x batch: the loop
// switches for the run and switches back on exit. Nothing here needs a grant.
let display = CGMainDisplayID()
guard let current = CGDisplayCopyDisplayMode(display) else { exit(1) }
let args = Array(CommandLine.arguments.dropFirst())

func describe(_ m: CGDisplayMode) -> String {
    "\(m.ioDisplayModeID) \(m.width)x\(m.height) \(m.pixelWidth)x\(m.pixelHeight) \(m.pixelWidth / max(m.width, 1))x"
}
func allModes() -> [CGDisplayMode] {
    let opts = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue!] as CFDictionary
    return (CGDisplayCopyAllDisplayModes(display, opts) as? [CGDisplayMode]) ?? []
}

switch args.first {
case nil:
    print(describe(current))
case "hidpi":
    let match = allModes().filter {
        $0.isUsableForDesktopGUI()
            && $0.pixelWidth == current.pixelWidth && $0.pixelHeight == current.pixelHeight
            && $0.pixelWidth / max($0.width, 1) == 2
    }.sorted { $0.refreshRate > $1.refreshRate }
    if let m = match.first { print(m.ioDisplayModeID) }
case "set":
    guard args.count == 2, let id = Int32(args[1]),
          let mode = allModes().first(where: { $0.ioDisplayModeID == id }) else {
        FileHandle.standardError.write("usage: displaymode set <id>\n".data(using: .utf8)!); exit(2)
    }
    var config: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&config) == .success,
          CGConfigureDisplayWithDisplayMode(config, display, mode, nil) == .success,
          CGCompleteDisplayConfiguration(config, .forSession) == .success else {
        FileHandle.standardError.write("displaymode: the switch to mode \(id) failed\n".data(using: .utf8)!); exit(1)
    }
    print(describe(mode))
default:
    FileHandle.standardError.write("usage: displaymode [hidpi | set <id>]\n".data(using: .utf8)!); exit(2)
}
