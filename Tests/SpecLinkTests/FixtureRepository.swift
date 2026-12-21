import Foundation

// The Host manifest includes the original source trees through repository-relative links.
let fixtureRepository = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
