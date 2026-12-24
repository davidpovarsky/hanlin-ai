import Foundation
#if canImport(SQLite3)
import SQLite3
#endif

/// Real local Otzaria Torah library provider querying the on-device `seforim.db`
/// SQLite database and shared iTorah App Group container (`group.com.davidpovarsky.itorah`).
public final class OtzariaLibraryProvider: TorahLibraryProvider, TorahLibrarySearchEngine, @unchecked Sendable {
    public let providerID = "otzaria"
    public let displayName = "Otzaria Local Library"

    public let databaseURL: URL?
    private let lock = NSLock()

    #if canImport(SQLite3)
    private var dbHandle: OpaquePointer?
    private var schema: OtzariaSchemaLayout?
    private var contentDecoder: OtzariaLineDecoder?
    #endif

    public static func fileSystemPath(for url: URL) -> String {
        var p = url.path
        if p.hasPrefix("/") && p.count > 2 {
            let secondChar = p[p.index(after: p.startIndex)]
            if secondChar == ":" {
                p = String(p.dropFirst())
            }
        }
        return p
    }

    public init(databaseURL: URL? = nil) {
        self.databaseURL = databaseURL ?? Self.resolveDefaultDatabaseURL()
        #if canImport(SQLite3)
        if let url = self.databaseURL {
            let fsPath = Self.fileSystemPath(for: url)
            if FileManager.default.fileExists(atPath: fsPath) {
                var db: OpaquePointer?
                let status = sqlite3_open_v2(fsPath, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
                if status == SQLITE_OK, let db {
                    self.dbHandle = db
                    self.schema = OtzariaSchemaLayout(database: db)
                    self.contentDecoder = OtzariaLineDecoder(database: db)
                } else {
                    sqlite3_close(db)
                }
            }
        }
        #endif
    }

    deinit {
        #if canImport(SQLite3)
        lock.lock()
        if let db = dbHandle {
            sqlite3_close(db)
        }
        lock.unlock()
        #endif
    }

    public var isAvailable: Bool {
        guard let url = databaseURL else { return false }
        return FileManager.default.fileExists(atPath: Self.fileSystemPath(for: url))
    }

    /// Whether the text can be searched with SQL. The compressed library stores
    /// its lines as zstd frames, which only the separate search index can search.
    /// Reading passages and commentaries works in both layouts.
    public var canSearchText: Bool {
        #if canImport(SQLite3)
        lock.lock()
        defer { lock.unlock() }
        return isAvailable && schema?.hasSearchableContent == true
        #else
        return isAvailable
        #endif
    }

    public static func resolveDefaultDatabaseURL() -> URL? {
        // 1. Environment variable override
        if let envPath = ProcessInfo.processInfo.environment["OTZARIA_DATABASE_PATH"],
           !envPath.isEmpty,
           FileManager.default.fileExists(atPath: envPath) {
            return URL(fileURLWithPath: envPath)
        }

        // 2. Shared App Group container: group.com.davidpovarsky.itorah
        #if os(iOS)
        if let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.davidpovarsky.itorah"
        ) {
            let candidate = containerURL.appendingPathComponent("Otzaria/seforim.db")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        #endif

        // 3. Application Support directory
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let candidate = appSupport.appendingPathComponent("Otzaria/seforim.db")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            let directCandidate = appSupport.appendingPathComponent("seforim.db")
            if FileManager.default.fileExists(atPath: directCandidate.path) {
                return directCandidate
            }
        }

        return nil
    }

    // MARK: - Search Engine Conformance

    public func search(query: String, limit: Int = 10) async throws -> [TorahSearchHit] {
        try await search(anchors: [query], limit: limit)
    }

    public func search(anchors: [String], limit: Int = 10) async throws -> [TorahSearchHit] {
        guard isAvailable else {
            return []
        }

        #if canImport(SQLite3)
        return performNativeSQLiteSearch(anchors: anchors, limit: limit)
        #else
        var results: [TorahSearchHit] = []
        var seenKeys = Set<String>()
        for anchor in anchors {
            let cleanAnchor = HebrewTextNormalizer.stripNiqqud(from: anchor).trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleanAnchor.count >= 3 else { continue }

            let sql = """
            SELECT l.bookId, b.name as bookTitle, l.lineIndex, l.content, l.heRef
            FROM line l
            JOIN book b ON l.bookId = b.id
            WHERE l.content LIKE ?
            LIMIT ?;
            """
            let rows = executeSQLiteQuery(sql: sql, args: ["%\(cleanAnchor)%", "\(limit)"])
            for row in rows {
                guard let bookId = row["bookId"] as? Int,
                      let bookTitle = row["bookTitle"] as? String,
                      let lineIndex = row["lineIndex"] as? Int,
                      let content = row["content"] as? String else { continue }
                let heRef = (row["heRef"] as? String) ?? "\(bookTitle) line \(lineIndex)"
                let locator = SourceLocator(
                    providerID: providerID,
                    corpusID: "canonical",
                    workKey: "book:\(bookId)",
                    positionKind: .line,
                    positionValue: "\(lineIndex)"
                )
                if !seenKeys.contains(locator.persistenceKey) {
                    seenKeys.insert(locator.persistenceKey)
                    results.append(
                        TorahSearchHit(
                            locator: locator,
                            workTitle: heRef.isEmpty ? bookTitle : "\(bookTitle) (\(heRef))",
                            textSnippet: content,
                            fullText: content,
                            providerScore: 1.0
                        )
                    )
                }
                if results.count >= limit { break }
            }
            if results.count >= limit { break }
        }
        return results
        #endif
    }

    public func fetchSection(locator: SourceLocator) async throws -> String? {
        let sec = try await getSection(locator: locator)
        return sec?.primaryText
    }

    public func getSection(locator: SourceLocator) async throws -> StudySource? {
        guard isAvailable else { return nil }

        #if canImport(SQLite3)
        return try performNativeSQLiteGetSection(locator: locator)
        #else
        let bookId: Int
        if locator.workKey.hasPrefix("book:"),
           let parsed = Int(locator.workKey.dropFirst("book:".count)) {
            bookId = parsed
        } else if let parsed = Int(locator.workKey) {
            bookId = parsed
        } else {
            return nil
        }
        guard let lineIndex = Int(locator.positionValue) else { return nil }

        let sql = """
        SELECT l.content, l.heRef, b.name as bookTitle
        FROM line l
        JOIN book b ON l.bookId = b.id
        WHERE l.bookId = ? AND l.lineIndex = ?
        LIMIT 1;
        """
        let rows = executeSQLiteQuery(sql: sql, args: ["\(bookId)", "\(lineIndex)"])
        if let row = rows.first,
           let content = row["content"] as? String {
            let heRef = row["heRef"] as? String
            let bookTitle = (row["bookTitle"] as? String) ?? locator.workKey
            return StudySource(
                locator: locator,
                primaryText: content,
                contextBefore: nil,
                contextAfter: nil,
                links: [],
                topics: [],
                versionMetadata: VersionMetadata(versionTitle: bookTitle, versionTitleInHebrew: heRef, language: "he"),
                licenseMetadata: LicenseMetadata(licenseName: "Public Domain / CC", copyrightNotice: nil),
                provenance: "otzaria_local_sqlite"
            )
        }
        #endif

        return nil
    }

    /// The commentaries and references that the library itself links to this
    /// line, each with its whole text. Works without a network connection.
    public func getLinks(locator: SourceLocator, type: String? = nil) async throws -> [TorahLinkedSource] {
        guard isAvailable else { return [] }
        #if canImport(SQLite3)
        return try performNativeSQLiteGetLinks(locator: locator)
            .filter { TorahLinkFilter.matches($0, type: type) }
        #else
        return []
        #endif
    }

    public func getTopics(locator: SourceLocator) async throws -> [TorahLinkedTopic] {
        // No fake topics: return empty when local SQLite doesn't have a topics table
        return []
    }

    #if canImport(SQLite3)
    private func performNativeSQLiteSearch(anchors: [String], limit: Int) -> [TorahSearchHit] {
        lock.lock()
        defer { lock.unlock() }

        guard let db = dbHandle, let schema, schema.hasSearchableContent else { return [] }
        var results: [TorahSearchHit] = []
        var seenKeys = Set<String>()

        for anchor in anchors {
            let cleanAnchor = HebrewTextNormalizer.stripNiqqud(from: anchor).trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleanAnchor.count >= 3 else { continue }

            let sql = """
            SELECT l.bookId, b.\(schema.bookTitle), l.lineIndex, l.content, l.heRef
            FROM line l
            JOIN book b ON l.bookId = b.id
            WHERE l.content LIKE ?
            LIMIT ?;
            """

            guard let statement = try? OtzariaStatement(database: db, sql: sql) else { continue }
            statement.bind("%\(cleanAnchor)%", at: 1)
            statement.bind(limit, at: 2)
            while (try? statement.step()) == true {
                let bookId = statement.int(0)
                let bookTitle = statement.string(1) ?? ""
                let lineIndex = statement.int(2)
                let content = statement.string(3) ?? ""
                let heRef = statement.string(4) ?? "\(bookTitle) line \(lineIndex)"
                let locator = Self.locator(providerID: providerID, bookID: bookId, lineIndex: lineIndex)

                if seenKeys.insert(locator.persistenceKey).inserted {
                    results.append(
                        TorahSearchHit(
                            locator: locator,
                            workTitle: heRef.isEmpty ? bookTitle : "\(bookTitle) (\(heRef))",
                            textSnippet: content,
                            fullText: content,
                            providerScore: 1.0
                        )
                    )
                }
                if results.count >= limit { break }
            }
            if results.count >= limit { break }
        }
        return results
    }

    private static func locator(providerID: String, bookID: Int, lineIndex: Int) -> SourceLocator {
        SourceLocator(
            providerID: providerID,
            corpusID: "canonical",
            workKey: "book:\(bookID)",
            positionKind: .line,
            positionValue: "\(lineIndex)"
        )
    }

    private struct Line {
        let id: Int
        let bookID: Int
        let bookTitle: String
        let content: String
        let heRef: String?
    }

    /// The exact line at this address. An unknown book or a malformed position
    /// has no line: another book's text must never be returned in its place.
    private func line(at locator: SourceLocator, database: OpaquePointer, schema: OtzariaSchemaLayout) throws -> Line? {
        let bookID: Int
        if locator.workKey.hasPrefix("book:"),
           let parsed = Int(locator.workKey.dropFirst("book:".count)) {
            bookID = parsed
        } else if let parsed = Int(locator.workKey) {
            bookID = parsed
        } else if let resolved = try resolveBookId(title: locator.workKey, db: database, schema: schema) {
            bookID = resolved
        } else {
            return nil
        }
        guard let lineIndex = Int(locator.positionValue) else { return nil }

        let statement = try OtzariaStatement(database: database, sql: """
        SELECT l.id, \(schema.contentExpression(lineAlias: "l")), l.heRef, b.\(schema.bookTitle)
        FROM line l
        \(schema.contentJoin(lineAlias: "l"))
        JOIN book b ON l.bookId = b.id
        WHERE l.bookId = ? AND l.lineIndex = ?
        LIMIT 1;
        """)
        statement.bind(bookID, at: 1)
        statement.bind(lineIndex, at: 2)
        guard try statement.step() else { return nil }
        return Line(
            id: statement.int(0),
            bookID: bookID,
            bookTitle: statement.string(3) ?? locator.workKey,
            content: try text(of: statement, at: 1),
            heRef: statement.string(2)
        )
    }

    private func text(of statement: OtzariaStatement, at column: Int32) throws -> String {
        if let frame = statement.blob(column) {
            guard let contentDecoder else { throw OtzariaLibraryError.unreadableContent }
            return try contentDecoder.decode(frame)
        }
        return statement.string(column) ?? ""
    }

    private func performNativeSQLiteGetSection(locator: SourceLocator) throws -> StudySource? {
        lock.lock()
        defer { lock.unlock() }

        guard let db = dbHandle, let schema,
              let line = try line(at: locator, database: db, schema: schema) else { return nil }
        return StudySource(
            locator: locator,
            primaryText: line.content,
            contextBefore: nil,
            contextAfter: nil,
            links: [],
            topics: [],
            versionMetadata: VersionMetadata(versionTitle: line.bookTitle, versionTitleInHebrew: line.heRef, language: "he"),
            licenseMetadata: LicenseMetadata(licenseName: "Public Domain / CC", copyrightNotice: nil),
            provenance: "otzaria_local_sqlite"
        )
    }

    private func performNativeSQLiteGetLinks(locator: SourceLocator) throws -> [TorahLinkedSource] {
        lock.lock()
        defer { lock.unlock() }

        // A reduced copy of the library, such as the photo-study one, has no links.
        guard let db = dbHandle, let schema, schema.hasLinks else { return [] }
        guard let line = try line(at: locator, database: db, schema: schema) else {
            throw OtzariaLibraryError.lineNotFound(locator.persistenceKey)
        }
        let shelves = try schema.shelves(in: db)

        // One link names two lines. "isTarget" says that the open line is the
        // second one, which is how a commentary points back to its base text.
        let statement = try OtzariaStatement(database: db, sql: """
        WITH resolved AS (
            SELECT ct.name AS connectionType,
                   CASE WHEN l.sourceLineId = ?1 THEN l.targetLineId ELSE l.sourceLineId END AS linkedLineId,
                   CASE WHEN l.sourceLineId = ?1 THEN 0 ELSE 1 END AS isTarget
            FROM link l
            JOIN connection_type ct ON ct.id = l.connectionTypeId
            WHERE l.sourceLineId = ?1 OR l.targetLineId = ?1
        )
        SELECT r.connectionType, MIN(r.isTarget), ln.bookId, ln.lineIndex, b.\(schema.bookTitle),
               \(schema.isBaseBookExpression), b.\(schema.bookCategory), ln.heRef,
               \(schema.contentExpression(lineAlias: "ln"))
        FROM resolved r
        JOIN line ln ON ln.id = r.linkedLineId
        \(schema.contentJoin(lineAlias: "ln"))
        JOIN book b ON b.id = ln.bookId
        GROUP BY r.connectionType, r.linkedLineId
        ORDER BY CASE r.connectionType
                     WHEN 'COMMENTARY' THEN 1 WHEN 'TARGUM' THEN 2 WHEN 'REFERENCE' THEN 3
                     WHEN 'SOURCE' THEN 4 ELSE 5 END,
                 \(schema.bookOrderExpression), ln.bookId, ln.lineIndex;
        """)
        statement.bind(line.id, at: 1)

        var links: [TorahLinkedSource] = []
        while try statement.step() {
            let connection = (statement.string(0) ?? "OTHER").uppercased()
            let pointsToBaseText = statement.int(1) == 1 && statement.int(5) == 1
            let bookTitle = statement.string(4) ?? ""
            let lineIndex = statement.int(3)
            let source = Self.locator(providerID: providerID, bookID: statement.int(2), lineIndex: lineIndex)
            let relation = OtzariaConnection(
                name: connection, pointsToBaseText: pointsToBaseText,
                shelf: shelves[statement.int(6)]
            )
            links.append(
                TorahLinkedSource(
                    sourceRef: source.persistenceKey,
                    sourceHebrewRef: statement.string(7) ?? "\(bookTitle) \(lineIndex)",
                    category: relation.category,
                    type: relation.type,
                    collectiveTitle: bookTitle,
                    hebrewCollectiveTitle: bookTitle,
                    hebrewText: try text(of: statement, at: 8),
                    provenance: "otzaria_local_sqlite"
                )
            )
        }
        return links
    }

    private func resolveBookId(title: String, db: OpaquePointer, schema: OtzariaSchemaLayout) throws -> Int? {
        let statement = try OtzariaStatement(
            database: db, sql: "SELECT id FROM book WHERE \(schema.bookTitle) = ? LIMIT 1;")
        statement.bind(title, at: 1)
        return try statement.step() ? statement.int(0) : nil
    }
    #else
    private func executeSQLiteQuery(sql: String, args: [String]) -> [[String: Any]] {
        guard let url = databaseURL else { return [] }
        let fsPath = Self.fileSystemPath(for: url)

        let queryPayload: [String: Any] = [
            "db": fsPath,
            "sql": sql,
            "args": args
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: queryPayload) else { return [] }

        let pyScript = "import sqlite3, json, sys; sys.stdin.reconfigure(encoding='utf-8'); sys.stdout.reconfigure(encoding='utf-8'); req = json.loads(sys.stdin.read()); conn = sqlite3.connect(req['db']); cur = conn.cursor(); cur.execute(req['sql'], tuple(req['args'])); cols = [d[0] for d in cur.description] if cur.description else []; rows = [dict(zip(cols, r)) for r in cur.fetchall()]; print(json.dumps(rows, ensure_ascii=False))"

        let pythonPath: String = {
            let candidates = [
                "C:\\Users\\DAVID\\AppData\\Local\\Programs\\Python\\Python312\\python.exe",
                "C:\\Users\\DAVID\\AppData\\Local\\Programs\\Python\\Python310\\python.exe"
            ]
            for c in candidates {
                if FileManager.default.fileExists(atPath: c) { return c }
            }
            return "C:\\Windows\\py.exe"
        }()

        let p = Process()
        p.executableURL = URL(fileURLWithPath: pythonPath)
        p.arguments = ["-c", pyScript]
        var env = ProcessInfo.processInfo.environment
        env["PYTHONIOENCODING"] = "utf-8"
        env["PYTHONUTF8"] = "1"
        p.environment = env

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        p.standardInput = inputPipe
        p.standardOutput = outputPipe
        do {
            try p.run()
            inputPipe.fileHandleForWriting.write(jsonData)
            try? inputPipe.fileHandleForWriting.close()
            p.waitUntilExit()
            let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
            if let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                return array
            }
        } catch {
            return []
        }
        return []
    }
    #endif
}
