import Foundation
#if canImport(SQLite3)
import SQLite3
#endif
#if canImport(libzstd)
import libzstd
#endif

public enum OtzariaLibraryError: LocalizedError, Equatable, Sendable {
    case lineNotFound(String)
    case unreadableContent
    case database(String)

    public var errorDescription: String? {
        switch self {
        case .lineNotFound(let key):
            return "The Otzaria library has no line at \(key)."
        case .unreadableContent:
            return "The text of this line in the Otzaria library could not be decoded."
        case .database(let message):
            return "The Otzaria library could not be read: \(message)"
        }
    }
}

/// How a link of the Otzaria library is presented: a commentary on the open
/// line, or the base text when the open line itself belongs to a commentary.
struct OtzariaConnection {
    let category: String
    let type: String

    private static let commentaries: Set<String> = [
        "COMMENTARY", "SUPER_COMMENTARY", "PARSHANUT", "DIBUR_HAMATCHIL", "ELUCIDATION", "EXPLICATION", "FOOTNOTES"
    ]

    init(name: String, pointsToBaseText: Bool, shelf: String?) {
        let shelf = shelf ?? "Other"
        if pointsToBaseText, Self.commentaries.contains(name) {
            category = shelf
            type = "source"
            return
        }
        type = name.lowercased()
        switch name {
        case let name where Self.commentaries.contains(name): category = "Commentary"
        case "TARGUM": category = "Targum"
        case "MIDRASH": category = "Midrash"
        case "EIN_MISHPAT", "SIFREI_MITZVOT": category = "Halakhah"
        default: category = shelf
        }
    }
}

#if canImport(SQLite3)
/// The library is distributed in more than one layout: line text beside the
/// line or in its own table, plain or compressed. The small photo-study fixture
/// also names some columns differently. Read what the file has, never assume.
struct OtzariaSchemaLayout {
    let bookTitle: String
    let bookCategory: String
    let categoryTitle: String
    let isBaseBookExpression: String
    let bookOrderExpression: String
    let hasSplitContent: Bool
    let hasSearchableContent: Bool
    let hasLinks: Bool
    private let hasCategories: Bool

    init?(database: OpaquePointer) {
        let book = Self.columns(of: "book", in: database)
        let line = Self.columns(of: "line", in: database)
        let category = Self.columns(of: "category", in: database)
        guard !book.isEmpty, !line.isEmpty,
              let title = ["title", "name"].first(where: book.contains) else { return nil }
        bookTitle = title
        bookCategory = ["categoryId", "catId"].first(where: book.contains) ?? "id"
        categoryTitle = ["title", "name"].first(where: category.contains) ?? "id"
        hasCategories = book.contains(bookCategory) && bookCategory != "id" && category.contains("parentId")
        isBaseBookExpression = book.contains("isBaseBook") ? "COALESCE(b.isBaseBook, 0)" : "1"
        bookOrderExpression = book.contains("orderIndex") ? "b.orderIndex" : "b.id"
        hasSplitContent = !line.contains("content")
            && !Self.columns(of: "line_content", in: database).isEmpty
        hasSearchableContent = line.contains("content")
            && Self.columns(of: "zstd_dict", in: database).isEmpty
        hasLinks = !Self.columns(of: "link", in: database).isEmpty
            && !Self.columns(of: "connection_type", in: database).isEmpty
    }

    func contentExpression(lineAlias: String) -> String {
        hasSplitContent ? "\(lineAlias)_text.content" : "\(lineAlias).content"
    }

    func contentJoin(lineAlias: String) -> String {
        hasSplitContent ? "LEFT JOIN line_content \(lineAlias)_text ON \(lineAlias)_text.id = \(lineAlias).id" : ""
    }

    /// The top shelf of every category, such as תנ"ך or הלכה.
    func shelves(in database: OpaquePointer) throws -> [Int: String] {
        guard hasCategories else { return [:] }
        let statement = try OtzariaStatement(database: database, sql: """
        WITH RECURSIVE tree(id, shelf) AS (
            SELECT id, \(categoryTitle) FROM category WHERE parentId IS NULL
            UNION
            SELECT c.id, tree.shelf FROM category c JOIN tree ON c.parentId = tree.id
        )
        SELECT id, shelf FROM tree;
        """)
        var shelves: [Int: String] = [:]
        while try statement.step() { shelves[statement.int(0)] = statement.string(1) }
        return shelves
    }

    private static func columns(of table: String, in database: OpaquePointer) -> Set<String> {
        guard let statement = try? OtzariaStatement(database: database, sql: "PRAGMA table_info(\(table));") else {
            return []
        }
        var columns = Set<String>()
        while (try? statement.step()) == true {
            if let name = statement.string(1) { columns.insert(name) }
        }
        return columns
    }
}

/// One prepared statement; it is finalized when it goes out of scope.
final class OtzariaStatement {
    private let database: OpaquePointer
    private var statement: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(database: OpaquePointer, sql: String) throws {
        self.database = database
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw OtzariaLibraryError.database(String(cString: sqlite3_errmsg(database)))
        }
    }

    deinit { sqlite3_finalize(statement) }

    func bind(_ value: Int, at index: Int32) { sqlite3_bind_int64(statement, index, Int64(value)) }
    func bind(_ value: String, at index: Int32) { sqlite3_bind_text(statement, index, value, -1, Self.transient) }

    func step() throws -> Bool {
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw OtzariaLibraryError.database(String(cString: sqlite3_errmsg(database)))
        }
    }

    func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }

    func string(_ column: Int32) -> String? {
        sqlite3_column_text(statement, column).map { String(cString: $0) }
    }

    /// The bytes of a BLOB value; nil for text and NULL.
    func blob(_ column: Int32) -> Data? {
        guard sqlite3_column_type(statement, column) == SQLITE_BLOB else { return nil }
        guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }
}

/// Decodes the zstd frames of the compressed library with its own dictionaries.
/// Callers serialize access: a decompression context is not thread safe.
final class OtzariaLineDecoder {
    #if canImport(libzstd)
    private static let maximumLineBytes: UInt64 = 16 * 1024 * 1024
    private let context: OpaquePointer
    private var dictionaries: [UInt32: OpaquePointer] = [:]

    /// Nil when the library is not compressed.
    init?(database: OpaquePointer) {
        guard let statement = try? OtzariaStatement(database: database, sql: "SELECT dict FROM zstd_dict;"),
              let context = ZSTD_createDCtx() else { return nil }
        self.context = context
        while (try? statement.step()) == true {
            guard let bytes = statement.blob(0),
                  let dictionary = bytes.withUnsafeBytes({ ZSTD_createDDict($0.baseAddress, $0.count) }) else { continue }
            if let previous = dictionaries.updateValue(dictionary, forKey: ZSTD_getDictID_fromDDict(dictionary)) {
                ZSTD_freeDDict(previous)
            }
        }
    }

    deinit {
        ZSTD_freeDCtx(context)
        dictionaries.values.forEach { ZSTD_freeDDict($0) }
    }

    func decode(_ frame: Data) throws -> String {
        let (size, dictionaryID) = frame.withUnsafeBytes {
            (ZSTD_getFrameContentSize($0.baseAddress, $0.count), ZSTD_getDictID_fromFrame($0.baseAddress, $0.count))
        }
        // The two error values of the size are also above this limit.
        guard size <= Self.maximumLineBytes, let dictionary = dictionaries[dictionaryID] else {
            throw OtzariaLibraryError.unreadableContent
        }
        var output = Data(count: Int(size))
        let written = output.withUnsafeMutableBytes { target in
            frame.withUnsafeBytes { source in
                ZSTD_decompress_usingDDict(context, target.baseAddress, target.count,
                                           source.baseAddress, source.count, dictionary)
            }
        }
        guard ZSTD_isError(written) == 0, written == Int(size),
              let text = String(data: output, encoding: .utf8) else {
            throw OtzariaLibraryError.unreadableContent
        }
        return text
    }
    #else
    init?(database: OpaquePointer) { return nil }
    func decode(_ frame: Data) throws -> String { throw OtzariaLibraryError.unreadableContent }
    #endif
}
#endif
