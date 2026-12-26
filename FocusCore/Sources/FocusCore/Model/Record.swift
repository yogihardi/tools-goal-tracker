import GRDB

/// A row whose Swift names are the camelCase form of its snake_case columns.
/// Times are Unix seconds in UTC; days are local dates as `YYYY-MM-DD`.
public protocol Record: Codable, Equatable, Sendable, FetchableRecord, MutablePersistableRecord {}

extension Record {
    public static var databaseColumnDecodingStrategy: DatabaseColumnDecodingStrategy { .convertFromSnakeCase }
    public static var databaseColumnEncodingStrategy: DatabaseColumnEncodingStrategy { .convertToSnakeCase }
}
