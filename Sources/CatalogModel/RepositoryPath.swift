import Foundation

/// The catalog stores canonical repository-relative paths. Host tools resolve
/// user-supplied and compiler-emitted file paths against the same repository.
public enum RepositoryPath {
    public static func isCanonical(_ path: String) -> Bool {
        !path.isEmpty && !path.contains("\\") &&
            !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) &&
            path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
                !$0.isEmpty && $0 != "." && $0 != ".."
            }
    }

    public static func relative(_ path: String, to repository: URL) throws -> String {
        guard !path.split(separator: "/").contains(".."), !path.contains("\\"),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw Catalog.Problem("Invalid source path: \(path)")
        }
        let root = repository.standardizedFileURL.resolvingSymlinksInPath()
        let supplied = path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path)
        let file = supplied.standardizedFileURL.resolvingSymlinksInPath()
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard file.path.hasPrefix(prefix) else {
            throw Catalog.Problem("Source path is outside the repository: \(path)")
        }
        let relative = String(file.path.dropFirst(prefix.count))
        guard isCanonical(relative) else { throw Catalog.Problem("Invalid repository-relative source path: \(path)") }
        return relative
    }
}
