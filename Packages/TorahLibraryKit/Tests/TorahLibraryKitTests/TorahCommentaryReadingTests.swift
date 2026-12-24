import Foundation
import Testing
#if canImport(SQLite3)
import SQLite3
#endif
#if canImport(libzstd)
import libzstd
#endif
@testable import TorahLibraryKit

@Suite("Commentaries are read whole, also without a network")
struct TorahCommentaryReadingTests {
    private func link(_ name: String, _ text: String, ref: String = "1") -> TorahLinkedSource {
        TorahLinkedSource(sourceRef: "\(name) \(ref)", category: "Commentary", type: "commentary",
                          hebrewCollectiveTitle: name, hebrewText: text)
    }

    @Test func aLongCommentaryIsReadToItsEndAcrossPages() throws {
        let rashi = String(repeating: "אבגד ", count: 1_000)
        let links = [link("רש\"י", rashi), link("רמב״ן", "פירוש קצר")]
        var cursor: String?
        var texts: [String: String] = [:]
        var pages = 0
        repeat {
            let page = try TorahLinkedTextPage(links: links, cursor: cursor, maximumCharacters: 1_500)
            #expect(page.commentators.map(\.name) == ["רש\"י", "רמב״ן"])
            for entry in page.entries { texts[entry.link.commentatorName, default: ""] += entry.text }
            #expect(page.modelText(for: "x").contains("Not the whole text") == page.entries.contains { !$0.reachesEnd })
            cursor = page.nextCursor
            pages += 1
        } while cursor != nil && pages < 20
        #expect(cursor == nil)
        #expect(texts["רש\"י"] == rashi)
        #expect(texts["רמב״ן"] == "פירוש קצר")
    }

    @Test func aTextThatFitsOnItsOwnPageIsNotSplit() throws {
        let links = [link("א", String(repeating: "א", count: 700)), link("ב", String(repeating: "ב", count: 700))]
        let first = try TorahLinkedTextPage(links: links, maximumCharacters: 1_000)
        #expect(first.entries.map(\.link.commentatorName) == ["א"])
        let second = try TorahLinkedTextPage(links: links, cursor: first.nextCursor, maximumCharacters: 1_000)
        #expect(second.entries.map(\.text.count) == [700])
        #expect(second.nextCursor == nil)
    }

    @Test func commentatorsAreFoundWithoutQuotationMarksOrVowels() throws {
        let links = [link("רש״י", "ראשון"), link("תוספות", "שני")]
        let page = try TorahLinkedTextPage(links: links, commentators: ["רש\"י"])
        #expect(page.entries.map(\.text) == ["ראשון"])
        #expect(page.commentators.count == 2)
        #expect(try TorahLinkedTextPage(links: links, commentators: ["רמב\"ם"]).entries.isEmpty)
    }

    @Test func aCursorOfAnotherListIsRefused() throws {
        let long = String(repeating: "א", count: 900)
        let cursor = try TorahLinkedTextPage(links: [link("א", long)], maximumCharacters: 300).nextCursor
        #expect(cursor != nil)
        #expect(throws: TorahLinkedTextError.staleCursor) {
            try TorahLinkedTextPage(links: [link("ב", long)], cursor: cursor, maximumCharacters: 300)
        }
        #expect(throws: TorahLinkedTextError.staleCursor) {
            try TorahLinkedTextPage(links: [link("א", long)], cursor: "nonsense")
        }
    }

    @Test func aReaderSeesTheTextWithoutItsMarkup() {
        #expect(TorahDisplayText.plain("(א) <big>בְּ</big>רֵאשִׁית") == "(א) בְּרֵאשִׁית")
        #expect(TorahDisplayText.plain("אֲשֶׁר&thinsp;<b>׀</b> לֹא<span class=\"mam-implicit-maqaf\">־</span>הָאִישׁ")
            == "אֲשֶׁר\u{2009}׀ לֹא־הָאִישׁ")
        #expect(TorahDisplayText.plain("יתגבר<i data-commentator=\"Magen Avraham\" data-order=\"1\"></i> כארי") == "יתגבר כארי")
        #expect(TorahDisplayText.plain("א<br/>ב<h2>ג</h2>") == "א\nבג")
        #expect(TorahDisplayText.plain("&amp;lt; &#1488;&#x5D1; & 1 < 2") == "&lt; אב & 1 < 2")
    }

    @Test func aLineNumberIsNotShownAsAReference() {
        func source(_ kind: PositionKind, _ value: String, reference: String?) -> StudySource {
            StudySource(locator: SourceLocator(providerID: "otzaria", corpusID: "canonical", workKey: "book:1",
                                               positionKind: kind, positionValue: value),
                        primaryText: "", versionMetadata: VersionMetadata(versionTitle: "בראשית", versionTitleInHebrew: reference),
                        licenseMetadata: LicenseMetadata(licenseName: ""))
        }
        #expect(source(.line, "2", reference: "בראשית, א, א").displayReference == "בראשית, א, א")
        #expect(source(.line, "2", reference: nil).displayReference == nil)
        #expect(source(.canonicalRef, "Genesis 1:1", reference: "מהדורה").displayReference == "Genesis 1:1")
    }

    @Test func linksAreNamedInHebrewWithTheirPlaceAndListedOnce() {
        func link(_ ref: String, _ type: String, _ category: String, _ place: String?) -> TorahLinkedSource {
            TorahLinkedSource(sourceRef: ref, sourceHebrewRef: place, category: category, type: type,
                              hebrewCollectiveTitle: "מסילת ישרים", provenance: "otzaria_local_sqlite")
        }
        let links = [link("a", "linker", "מוסר", "מסילת ישרים,  ה, כו"), link("a", "other", "מוסר", "מסילת ישרים, ה, כו"),
                     link("b", "other", "מוסר", "מסילת ישרים 17"), link("b", "quotation", "מוסר", "מסילת ישרים 17"),
                     link("c", "commentary", "Commentary", "ה, כו")].withoutRepeatedPassages()
        #expect(links.map(\.sourceRef) == ["a", "b", "c"])
        #expect(links.map(\.typeLabel) == ["קישור", "ציטוט", "פירוש"])
        #expect(links.map(\.displayReference) == ["מסילת ישרים, ה, כו", "מסילת ישרים", "מסילת ישרים, ה, כו"])
        #expect(links.map(\.categoryLabel) == ["מוסר", "מוסר", nil])
    }

    @Test func sefariaKeepsTextsGivenAsListsAndTheAllFilterKeepsEverything() async throws {
        let body = #"""
        [{"ref":"Rashi on Genesis 1:1","category":"Commentary","type":"commentary",
          "collectiveTitle":{"en":"Rashi","he":"רש\"י"},"he":["חלק א",["חלק ב"]],"text":""},
         {"ref":"Shulchan Arukh 1:1","category":"Halakhah","type":"related","he":"סעיף","text":""}]
        """#
        let provider = SefariaLibraryProvider(transport: { _ in Data(body.utf8) })
        let locator = SourceLocator(providerID: "sefaria", corpusID: "canonical", workKey: "Genesis",
                                    positionKind: .canonicalRef, positionValue: "Genesis 1:1")
        let all = try await provider.getLinks(locator: locator, type: "all")
        #expect(all.map(\.primaryText) == ["חלק א\nחלק ב", "סעיף"])
        #expect(try await provider.getLinks(locator: locator, type: "Halakhah").count == 1)
    }

    #if canImport(SQLite3)
    private static let rashi = "<b>בראשית.</b> " + String(repeating: "אמר רבי יצחק ", count: 60)

    /// The layout of the real library, not of the photo-study fixture.
    private func library(compressed: Bool) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("otzaria-\(UUID().uuidString).db")
        var sql = """
        CREATE TABLE category(id INTEGER PRIMARY KEY, parentId INTEGER, title TEXT, level INTEGER, orderIndex INTEGER);
        INSERT INTO category VALUES(1,NULL,'תנ״ך',0,0),(2,1,'מפרשים',1,0);
        CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT, categoryId INTEGER, orderIndex INTEGER, isBaseBook INTEGER);
        INSERT INTO book VALUES(1,'בראשית',1,0,1),(2,'רש״י על בראשית',2,1,0),(3,'שמות',1,2,1);
        CREATE TABLE connection_type(id INTEGER PRIMARY KEY, name TEXT);
        INSERT INTO connection_type VALUES(1,'COMMENTARY'),(2,'REFERENCE');
        CREATE TABLE link(id INTEGER PRIMARY KEY, sourceLineId INTEGER, targetLineId INTEGER,
                          sourceBookId INTEGER, targetBookId INTEGER, connectionTypeId INTEGER);
        INSERT INTO link VALUES(1,10,20,1,2,1),(2,10,30,1,3,2);
        """
        if compressed {
            sql += """
            CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT);
            INSERT INTO line VALUES(10,1,0,'בראשית א, א'),(20,2,0,'רש״י א, א'),(30,3,0,'שמות א, א');
            CREATE TABLE zstd_dict(dict BLOB);
            INSERT INTO zstd_dict VALUES(X'7261772d666978747572652d64696374696f6e617279');
            CREATE TABLE line_content(id INTEGER PRIMARY KEY, content BLOB);
            INSERT INTO line_content VALUES(10,'בראשית ברא'),(20,X'\(try frame(Self.rashi))'),(30,'ואלה שמות');
            """
        } else {
            sql += """
            CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT, content TEXT);
            INSERT INTO line VALUES(10,1,0,'בראשית א, א','בראשית ברא'),(20,2,0,'רש״י א, א','\(Self.rashi)'),
                                   (30,3,0,'שמות א, א','ואלה שמות');
            """
        }
        var database: OpaquePointer?
        #expect(sqlite3_open(url.path, &database) == SQLITE_OK)
        defer { sqlite3_close(database) }
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
        return url
    }

    private func frame(_ text: String) throws -> String {
        let source = Data(text.utf8), dictionary = Data("raw-fixture-dictionary".utf8)
        var output = Data(count: ZSTD_compressBound(source.count))
        let context = try #require(ZSTD_createCCtx())
        defer { ZSTD_freeCCtx(context) }
        let written = output.withUnsafeMutableBytes { target in source.withUnsafeBytes { bytes in
            dictionary.withUnsafeBytes {
                ZSTD_compress_usingDict(context, target.baseAddress, target.count, bytes.baseAddress, bytes.count,
                                        $0.baseAddress, $0.count, 3)
            }
        } }
        try #require(ZSTD_isError(written) == 0)
        return output.prefix(written).map { String(format: "%02x", $0) }.joined()
    }

    private func line(_ work: String, _ index: String = "0") -> SourceLocator {
        SourceLocator(providerID: "otzaria", corpusID: "canonical", workKey: work, positionKind: .line, positionValue: index)
    }

    @Test(arguments: [false, true])
    func theOfflineLibraryGivesWholeCommentaries(compressed: Bool) async throws {
        let url = try library(compressed: compressed)
        defer { try? FileManager.default.removeItem(at: url) }
        let provider = OtzariaLibraryProvider(databaseURL: url)

        let links = try await provider.getLinks(locator: line("book:1"))
        #expect(links.map(\.commentatorName) == ["רש״י על בראשית", "שמות"])
        #expect(links.first?.primaryText == Self.rashi)
        #expect(links.map(\.category) == ["Commentary", "תנ״ך"])
        #expect(try await provider.getLinks(locator: line("book:1"), type: "Commentary").count == 1)

        // The address of a commentary opens it, and leads back to its source.
        let rashi = try #require(SourceLocator.parse(persistenceKey: links[0].sourceRef))
        #expect(try await provider.getSection(locator: rashi)?.primaryText == Self.rashi)
        let back = try await provider.getLinks(locator: rashi)
        #expect(back.map(\.commentatorName) == ["בראשית"])
        #expect(back.first?.type == "source")

        #expect(provider.canSearchText == !compressed)
        #expect(try await provider.search(query: "ואלה שמות").count == (compressed ? 0 : 1))
    }

    @Test func anUnknownBookNeverOpensAnotherOne() async throws {
        let url = try library(compressed: false)
        defer { try? FileManager.default.removeItem(at: url) }
        let provider = OtzariaLibraryProvider(databaseURL: url)
        #expect(try await provider.getSection(locator: line("בראשית"))?.primaryText == "בראשית ברא")
        #expect(try await provider.getSection(locator: line("ספר שאינו קיים")) == nil)
        #expect(try await provider.getSection(locator: line("book:1", "לא מספר")) == nil)
        await #expect(throws: OtzariaLibraryError.self) { try await provider.getLinks(locator: line("book:9")) }
    }
    #endif
}
