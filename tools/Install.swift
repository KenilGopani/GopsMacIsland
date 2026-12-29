import AppKit

let fm = FileManager.default
let source = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("build/GopsMacIsland.app")
let destination = URL(fileURLWithPath: "/Applications/GopsMacIsland.app")
let identifier = "local.kenil.GopsMacIsland"
func require(_ condition: Bool, _ message: String) {
    if !condition { print(message); exit(1) }
}
func run(_ path: String, _ args: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    try process.run()
    process.waitUntilExit()
    require(process.terminationStatus == 0, "Failed to run \(path)")
}
require(Bundle(url: source)?.bundleIdentifier == identifier, "Unexpected build identifier")
let existing = fm.fileExists(atPath: destination.path)
let backup = source.deletingLastPathComponent().appendingPathComponent("previous-\(Int(Date().timeIntervalSince1970)).zip")
if existing {
    require(Bundle(url: destination)?.bundleIdentifier == identifier &&
        (try? destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
        "A different app is already installed at the destination.")
    try run("/usr/bin/ditto", ["-c","-k","--keepParent",destination.path,backup.path])
    print("Previous version saved in \(backup.path)")
}
let stage = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination, create: true)
let staged = stage.appendingPathComponent(destination.lastPathComponent)
try run("/usr/bin/ditto",[source.path,staged.path])
try run("/usr/bin/codesign",["--verify","--strict",staged.path])
for app in NSRunningApplication.runningApplications(withBundleIdentifier:identifier) {
    guard [source.path,destination.path].contains(app.bundleURL?.path ?? "") else { continue }
    _ = app.terminate()
    for _ in 0..<100 where !app.isTerminated {
        RunLoop.current.run(until:Date().addingTimeInterval(0.1))
    }
    require(app.isTerminated,"Quit GopsMacIsland and rerun Update.command.")
}
if existing {
    _ = try fm.replaceItemAt(destination,withItemAt:staged)
} else {
    try fm.moveItem(at:staged,to:destination)
}
try run("/usr/bin/codesign",["--verify","--strict",destination.path])
try run("/usr/bin/open",[destination.path])
print("Installed GopsMacIsland in Applications.")
