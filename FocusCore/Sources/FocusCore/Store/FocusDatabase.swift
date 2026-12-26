import Foundation
import GRDB

/// The database could not be opened. The file is left exactly as it was.
public struct DatabaseOpenError: Error {
    public let url: URL
    public let underlying: any Error
}

public struct FocusDatabase: Sendable {
    public struct NewerVersion: Error {}

    let writer: any DatabaseWriter

    /// Debug builds use their own file, so testing never touches real data.
    public static func fileURL(isDebug: Bool) -> URL {
        URL.applicationSupportDirectory
            .appending(path: "Focus", directoryHint: .isDirectory)
            .appending(path: isDebug ? "focus-dev.sqlite" : "focus.sqlite", directoryHint: .notDirectory)
    }

    /// Opens the database, creating it if there is no file yet. Never replaces an existing file.
    public static func open(at url: URL) throws -> FocusDatabase {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            return try FocusDatabase(DatabaseQueue(path: url.path(percentEncoded: false)))
        } catch {
            throw DatabaseOpenError(url: url, underlying: error)
        }
    }

    static func inMemory() throws -> FocusDatabase {
        try FocusDatabase(DatabaseQueue())
    }

    // GRDB turns foreign keys on for every connection.
    private init(_ writer: any DatabaseWriter) throws {
        let migrator = Self.migrator
        if try writer.read(migrator.hasBeenSuperseded) { throw NewerVersion() }
        try migrator.migrate(writer)
        self.writer = writer
    }
}
