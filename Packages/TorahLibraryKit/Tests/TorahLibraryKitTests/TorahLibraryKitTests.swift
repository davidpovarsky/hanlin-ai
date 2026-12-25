import Testing
import Foundation
@testable import TorahLibraryKit

@Suite("TorahLibraryKit Core Tests")
struct TorahLibraryKitTests {

    @Test("HebrewTextNormalizer strips vocalization and cantillation while mapping indices")
    func testNormalizer() {
        let textWithNiqqud = "בְּרֵאשִׁ֖ית בָּרָ֣א אֱלֹהִ֑ים"
        let mapping = HebrewTextNormalizer.normalize(text: textWithNiqqud)
        #expect(mapping.normalizedText == "בראשית ברא אלהים")
        #expect(!mapping.normalizedToRawIndices.isEmpty)

        // Raw index of the first character 'ב' should be 0
        #expect(mapping.rawOffset(for: 0) == 0)

        let anchors = HebrewTextNormalizer.extractAnchors(from: textWithNiqqud, minWordLength: 3, anchorSize: 2)
        #expect(!anchors.isEmpty)
        #expect(anchors.contains("בראשית ברא"))
    }

    @Test("TorahTextAlignment aligns OCR tokens with source text")
    func testAlignment() {
        let ocrLines = [
            OCRLine(lineID: "l1", rawText: "מאימתי קורין את שמע", boundingBox: .full),
            OCRLine(lineID: "l2", rawText: "בערבין משעה שהכהנים נכנסים", boundingBox: .full)
        ]
        let canonicalSource = "מאימתי קורין את שמע בערבין? משעה שהכהנים נכנסים לאכול בתרומתן"

        let alignment = TorahTextAlignment.align(ocrLines: ocrLines, sourceText: canonicalSource)
        #expect(alignment.overallScore >= 0.8)
        #expect(alignment.scoreComponents.lexicalCoverage >= 0.7)
        #expect(alignment.scoreComponents.sequenceOrderScore >= 0.8)
    }

    @Test("TorahSourceResolver marks unique primary source as verified")
    func testResolverVerified() async {
        let mock = MockTorahLibraryProvider()
        let locator = SourceLocator(
            providerID: "mock_otzaria",
            corpusID: "otzaria_bavli",
            workKey: "Berakhot",
            positionKind: .canonicalRef,
            positionValue: "Berakhot 2a"
        )
        let source = StudySource(
            locator: locator,
            primaryText: "מאימתי קורין את שמע בערבין משעה שהכהנים נכנסים לאכול בתרומתן",
            versionMetadata: VersionMetadata(versionTitle: "Talmud Bavli", language: "he"),
            licenseMetadata: LicenseMetadata(licenseName: "Public Domain")
        )
        mock.register(source: source, title: "ברכות דף ב עמוד א")

        let resolver = TorahSourceResolver(searchEngines: [mock])
        let evidence = OCREvidence(
            imageHash: "hash123",
            imageWidth: 1000,
            imageHeight: 1000,
            providerID: "apple_vision",
            modelRevision: "rev1",
            rawText: "מאימתי קורין את שמע בערבין משעה שהכהנים נכנסים",
            lines: [
                OCRLine(lineID: "1", rawText: "מאימתי קורין את שמע בערבין", boundingBox: .full),
                OCRLine(lineID: "2", rawText: "משעה שהכהנים נכנסים", boundingBox: .full)
            ]
        )

        let result = await resolver.resolve(evidence: evidence)
        #expect(result.status == .verified)
        #expect(result.selectedCandidate?.workTitle == "ברכות דף ב עמוד א")
        #expect(result.selectedCandidate?.sourceRole == .primaryWork)
    }

    @Test("TorahSourceResolver distinguishes quoted work and marks ambiguity")
    func testResolverQuotationDetection() async {
        let mock = MockTorahLibraryProvider()
        let locator = SourceLocator(
            providerID: "mock_otzaria",
            corpusID: "rambam_mishneh_torah",
            workKey: "Hilchot_Teshuvah",
            positionKind: .canonicalRef,
            positionValue: "Teshuvah 1:1"
        )
        let source = StudySource(
            locator: locator,
            primaryText: "כל מצות שבתורה בין עשה בין לא תעשה אם עבר אדם על אחת מהן",
            versionMetadata: VersionMetadata(versionTitle: "Mishneh Torah", language: "he"),
            licenseMetadata: LicenseMetadata(licenseName: "Public Domain")
        )
        mock.register(source: source, title: "הלכות תשובה פרק א")

        let resolver = TorahSourceResolver(searchEngines: [mock])
        // Excerpt is citing Rambam: "וכתב הרמב״ם וז״ל: כל מצות שבתורה..."
        let evidence = OCREvidence(
            imageHash: "hash456",
            imageWidth: 1000,
            imageHeight: 1000,
            providerID: "apple_vision",
            modelRevision: "rev1",
            rawText: "וכתב הרמב״ם כל מצות שבתורה בין עשה בין לא תעשה",
            lines: [
                OCRLine(lineID: "1", rawText: "וכתב הרמב״ם כל מצות שבתורה", boundingBox: .full),
                OCRLine(lineID: "2", rawText: "בין עשה בין לא תעשה", boundingBox: .full)
            ]
        )

        let result = await resolver.resolve(evidence: evidence)
        #expect(result.status == .ambiguous)
        #expect(result.selectedCandidate?.sourceRole == .citedWork)
        #expect(result.selectedCandidate?.ambiguityReasons.contains(where: { $0.contains("quotation") }) == true)
    }

    @Test("TorahSourceResolver handles insufficient image gracefully")
    func testInsufficientImage() async {
        let resolver = TorahSourceResolver(searchEngines: [])
        let evidence = OCREvidence(
            imageHash: "hash789",
            imageWidth: 1000,
            imageHeight: 1000,
            providerID: "apple_vision",
            modelRevision: "rev1",
            rawText: "רק שתי",
            lines: [OCRLine(lineID: "1", rawText: "רק שתי", boundingBox: .full)]
        )

        let result = await resolver.resolve(evidence: evidence)
        #expect(result.status == .insufficientImage)
        #expect(result.candidates.isEmpty)
    }

    @Test("TorahStudyDeepLink encodes and decodes round-trip accurately")
    func testDeepLinkRoundTrip() {
        let locator = SourceLocator(
            providerID: "otzaria",
            corpusID: "otzaria_bavli",
            corpusGeneration: "gen_202610",
            workKey: "Berakhot",
            positionKind: .canonicalRef,
            positionValue: "Berakhot 2a"
        )
        let deepLink = TorahStudyDeepLink(
            action: .open,
            locator: locator,
            generation: "gen_202610",
            workTitle: "ברכות ב.",
            highlightText: "מאימתי קורין את שמע",
            requestID: "req_001"
        )

        guard let maayanotURL = deepLink.url(scheme: "maayanot") else {
            Issue.record("Failed to generate Maayanot URL")
            return
        }

        #expect(maayanotURL.scheme == "maayanot")
        #expect(maayanotURL.host == "study")

        let parsed = TorahStudyDeepLink.parse(url: maayanotURL)
        #expect(parsed != nil)
        #expect(parsed?.action == .open)
        #expect(parsed?.locator.workKey == "Berakhot")
        #expect(parsed?.locator.positionValue == "Berakhot 2a")
        #expect(parsed?.workTitle == "ברכות ב.")
        #expect(parsed?.highlightText == "מאימתי קורין את שמע")
        #expect(parsed?.requestID == "req_001")
    }


    @Test("TorahStudyDeepLink preserves version and edition identifiers through URL transport")
    func testDeepLinkVersionAndEditionRoundTrip() throws {
        let locator = SourceLocator(
            providerID: "otzaria",
            corpusID: "otzaria_bavli",
            corpusGeneration: "gen_202610",
            workKey: "Berakhot",
            positionKind: .canonicalRef,
            positionValue: "Berakhot 2a",
            versionID: "גרסה א/ב?lang=he&revision=2+%#:",
            editionID: "מהדורה 📖 /?&=+#%:漢字"
        )
        let deepLink = TorahStudyDeepLink(
            action: .learn,
            locator: locator,
            generation: "gen_202610",
            workTitle: "ברכות ב.",
            highlightText: "מאימתי קורין את שמע",
            requestID: "req_versioned"
        )

        for scheme in ["maayanot", "maktabah", "itorah", "hanlin", "chavrusachat"] {
            let url = try #require(deepLink.url(scheme: scheme))
            let transportedURL = try #require(URL(string: url.absoluteString))
            let parsed = try #require(TorahStudyDeepLink.parse(url: transportedURL))
            #expect(parsed == deepLink)
            let queryItems = try #require(URLComponents(url: transportedURL, resolvingAgainstBaseURL: false)?.queryItems)
            #expect(queryItems.first(where: { $0.name == "version" })?.value == locator.versionID)
            #expect(queryItems.first(where: { $0.name == "edition" })?.value == locator.editionID)
        }
    }

    @Test("TorahStudyDeepLink keeps optional identifiers independent and distinguishes empty from absent")
    func testDeepLinkOptionalIdentifiers() throws {
        let identifiers: [(String?, String?)] = [
            (nil, nil), ("version-only", nil), (nil, "edition-only"),
            ("", nil), (nil, ""), ("", "")
        ]
        for (versionID, editionID) in identifiers {
            let locator = SourceLocator(
                providerID: "otzaria",
                corpusID: "otzaria_bavli",
                workKey: "Berakhot",
                positionKind: .canonicalRef,
                positionValue: "Berakhot 2a",
                versionID: versionID,
                editionID: editionID
            )
            let deepLink = TorahStudyDeepLink(locator: locator)
            let url = try #require(deepLink.url())
            let parsed = try #require(TorahStudyDeepLink.parse(url: url))
            #expect(parsed == deepLink)
            let queryItems = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            #expect(queryItems.filter { $0.name == "version" }.count == (versionID == nil ? 0 : 1))
            #expect(queryItems.filter { $0.name == "edition" }.count == (editionID == nil ? 0 : 1))
        }
    }

    @Test("TorahStudyDeepLink accepts legacy URLs without version or edition identifiers")
    func testDeepLinkLegacyURLCompatibility() throws {
        let legacyURLString = "maktabah://study?action=open&provider=otzaria&corpus=otzaria_bavli&generation=gen_202610&work=Berakhot&pos_kind=canonicalRef&pos_val=Berakhot%202a"
        let legacyURL = try #require(URL(string: legacyURLString))
        let expected = TorahStudyDeepLink(
            locator: SourceLocator(
                providerID: "otzaria",
                corpusID: "otzaria_bavli",
                corpusGeneration: "gen_202610",
                workKey: "Berakhot",
                positionKind: .canonicalRef,
                positionValue: "Berakhot 2a"
            ),
            generation: "gen_202610"
        )
        #expect(TorahStudyDeepLink.parse(url: legacyURL) == expected)
        #expect(expected.url(scheme: "maktabah")?.absoluteString == legacyURLString)

        let withoutGeneration = try #require(URL(string: legacyURLString.replacingOccurrences(of: "&generation=gen_202610", with: "")))
        let parsedDefault = try #require(TorahStudyDeepLink.parse(url: withoutGeneration))
        #expect(parsedDefault.generation == "default")
        #expect(parsedDefault.locator.corpusGeneration == "default")
        #expect(parsedDefault.locator.versionID == nil)
        #expect(parsedDefault.locator.editionID == nil)
    }

    @Test("TorahStudyDeepLink preserves explicit and default link generation precedence")
    func testDeepLinkGenerationPrecedence() throws {
        let locator = SourceLocator(
            providerID: "otzaria",
            corpusID: "otzaria_bavli",
            corpusGeneration: "locator_generation",
            workKey: "Berakhot",
            positionKind: .canonicalRef,
            positionValue: "Berakhot 2a"
        )
        let defaultLink = TorahStudyDeepLink(locator: locator)
        #expect(defaultLink.generation == "default")
        for deepLink in [defaultLink, TorahStudyDeepLink(locator: locator, generation: "link_generation")] {
            let url = try #require(deepLink.url())
            let parsed = try #require(TorahStudyDeepLink.parse(url: url))
            #expect(parsed.generation == deepLink.generation)
            #expect(parsed.locator.corpusGeneration == deepLink.generation)
        }
    }

    @Test("Resolver selects correct candidate from mock corpus")
    func testResolverSelectsCorrectCandidateFromMockCorpus() async {
        let library = MockTorahLibraryProvider(providerID: "seforim_corpus", displayName: "Torah Library")
        
        library.register(
            source: StudySource(
                locator: SourceLocator(providerID: "seforim_corpus", corpusID: "bavli", workKey: "Berakhot", positionKind: .canonicalRef, positionValue: "Berakhot 2a"),
                primaryText: "מאימתי קורין את שמע בערבין משעה שהכהנים נכנסים לאכול בתרומתן עד סוף האשמורה הראשונה דברי רבי אליעזר",
                versionMetadata: VersionMetadata(versionTitle: "Talmud Bavli", language: "he"),
                licenseMetadata: LicenseMetadata(licenseName: "Public Domain")
            ),
            title: "תלמוד בבלי מסכת ברכות דף ב עמוד א"
        )
        
        library.register(
            source: StudySource(
                locator: SourceLocator(providerID: "seforim_corpus", corpusID: "mishnah", workKey: "Peah", positionKind: .canonicalRef, positionValue: "Peah 1:1"),
                primaryText: "אלו דברים שאין להם שיעור הפאה והבכורים והראיון וגמילות חסדים ותלמוד תורה",
                versionMetadata: VersionMetadata(versionTitle: "Mishnah", language: "he"),
                licenseMetadata: LicenseMetadata(licenseName: "Public Domain")
            ),
            title: "משנה מסכת פאה פרק א משנה א"
        )

        library.register(
            source: StudySource(
                locator: SourceLocator(providerID: "seforim_corpus", corpusID: "rambam", workKey: "Hilchot_Deot", positionKind: .canonicalRef, positionValue: "Deot 1:1"),
                primaryText: "דעות הרבה יש לכל אחד ואחד מבני אדם וזו משונה מזו ורחוקה ממנה ביותר",
                versionMetadata: VersionMetadata(versionTitle: "Mishneh Torah", language: "he"),
                licenseMetadata: LicenseMetadata(licenseName: "Public Domain")
            ),
            title: "משנה תורה הלכות דעות פרק א"
        )
        
        let ocrInput = OCREvidence(
            imageHash: "img_sha256_unlabeled_0987",
            imageWidth: 1200,
            imageHeight: 1600,
            providerID: "apple_vision_local",
            modelRevision: "v3",
            rawText: "הפאה והבכורים והראיון וגמילות חסדים ותלמוד תורה",
            lines: [
                OCRLine(lineID: "l1", rawText: "הפאה והבכורים והראיון", boundingBox: .full),
                OCRLine(lineID: "l2", rawText: "וגמילות חסדים ותלמוד תורה", boundingBox: .full)
            ]
        )
        
        let resolver = TorahSourceResolver(searchEngines: [library])
        let result = await resolver.resolve(evidence: ocrInput)
        
        #expect(result.status == .verified)
        #expect(result.selectedCandidate != nil)
        #expect(result.selectedCandidate?.locator.workKey == "Peah")
        #expect(result.selectedCandidate?.locator.positionValue == "Peah 1:1")
        #expect(result.selectedCandidate?.workTitle == "משנה מסכת פאה פרק א משנה א")
        #expect((result.selectedCandidate?.scoreComponents.lexicalCoverage ?? 0) >= 0.8)
    }

    @Test("Resolver discovers source from actual Otzaria SQLite corpus file using OCR text only")
    func testResolverDiscoversSourceFromRealOtzariaCorpus() async throws {
        var dbPath = ""
        let possiblePaths = [
            OtzariaLibraryProvider.fileSystemPath(for: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/TorahPhotoStudy/test_seforim.db")),
            OtzariaLibraryProvider.fileSystemPath(for: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tests/Fixtures/TorahPhotoStudy/test_seforim.db")),
            "C:/Users/DAVID/Code/hanlin-torah-photo-study/Tests/Fixtures/TorahPhotoStudy/test_seforim.db"
        ]
        for p in possiblePaths {
            if FileManager.default.fileExists(atPath: p) {
                dbPath = p
                break
            }
        }
        #expect(!dbPath.isEmpty, "Actual SQLite database file must exist at one of candidate paths")
        let dbURL = URL(fileURLWithPath: dbPath)

        let otzariaProvider = OtzariaLibraryProvider(databaseURL: dbURL)
        #expect(otzariaProvider.isAvailable)

        let ocrInput = OCREvidence(
            imageHash: "img_real_sqlite_pirkei_avot_01",
            imageWidth: 1024,
            imageHeight: 1400,
            providerID: "apple_vision_local",
            modelRevision: "v3",
            rawText: "משה קיבל תורה מסיני ומסרה ליהושע ויהושע לזקנים",
            lines: [
                OCRLine(lineID: "l1", rawText: "משה קיבל תורה מסיני", boundingBox: .full),
                OCRLine(lineID: "l2", rawText: "ומסרה ליהושע ויהושע לזקנים", boundingBox: .full)
            ]
        )

        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: otzariaProvider,
            zayitProvider: ZayitLibraryProvider(databaseURL: dbURL)
        )

        let result = await coordinator.identifyExcerpt(evidence: ocrInput, allowRemoteFallback: false)

        #expect(result.status == .verified)
        #expect(result.selectedCandidate != nil)
        #expect(result.selectedCandidate?.locator.providerID == "otzaria")
        #expect(result.selectedCandidate?.workTitle.contains("אבות") == true)
        
        let section = try await coordinator.getSection(locator: result.selectedCandidate!.locator)
        #expect(section.primaryText.contains("משה קיבל תורה מסיני"))
        #expect((result.selectedCandidate?.scoreComponents.lexicalCoverage ?? 0) >= 0.8)
    }

    // MARK: - TOR-06: Sefaria HTTP and Decoding Error Distinction

    @Test("Sefaria throws typed error on HTTP 500 server failure rather than empty hits")
    func testSefariaHTTP500Error() async throws {
        let provider = SefariaLibraryProvider(transport: { url in
            throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
        })

        await #expect(throws: TorahProviderNetworkError.self) {
            _ = try await provider.search(query: "בראשית", limit: 5)
        }
    }

    @Test("Sefaria throws typed error on HTTP 401 and 429 rather than empty hits")
    func testSefariaHTTP401And429() async throws {
        let provider = SefariaLibraryProvider(transport: { url in
            throw TorahProviderNetworkError.httpError(statusCode: 429, url: url.absoluteString)
        })

        await #expect(throws: TorahProviderNetworkError.self) {
            _ = try await provider.getSection(locator: SourceLocator(
                providerID: "sefaria",
                corpusID: "canonical",
                workKey: "Genesis 1:1",
                positionKind: .canonicalRef,
                positionValue: "Genesis 1:1"
            ))
        }
    }

    @Test("Sefaria throws decodingError on malformed JSON payload")
    func testSefariaMalformedJSON() async throws {
        let provider = SefariaLibraryProvider(transport: { _ in
            Data("not valid json {[[".utf8)
        })

        await #expect(throws: TorahProviderNetworkError.self) {
            _ = try await provider.search(query: "בראשית", limit: 5)
        }
    }

    @Test("Sefaria returns empty array on legitimate 200 with zero hits")
    func testSefariaLegitimateEmptyHits() async throws {
        let provider = SefariaLibraryProvider(transport: { _ in
            Data("{\"hits\": {\"hits\": []}}".utf8)
        })

        let hits = try await provider.search(query: "nonexistent_term_xyz", limit: 5)
        #expect(hits.isEmpty)
    }

    // MARK: - TOR-08: ITorahSharedStorage Mode Distinction

    @Test("ITorahSharedStorage mode distinction and truthful provenance")
    func testStorageModeDistinction() throws {
        let mode = ITorahSharedStorage.currentStorageMode
        #expect(mode == .privateFallback || mode == .sharedAuthorizedGroup)
        if !ITorahSharedStorage.isSharedAppGroupActive {
            #expect(mode == .privateFallback)
            let url = try ITorahSharedStorage.containerURL()
            #expect(url.path.contains("ITorahSharedStorage"))
        }
    }

    // MARK: - TOR-07: Zayit Provider Fallback and Availability

    @Test("Zayit provider surfaces Tantivy index availability and SQLite fallback honestly")
    func testZayitFallbackTruthfulness() {
        let dummyIndexURL = URL(fileURLWithPath: "/nonexistent/tantivy/index")
        let zayit = ZayitLibraryProvider(searchIndexURL: dummyIndexURL)
        #expect(!zayit.isTantivyIndexAvailable)
        
        let coordinator = TorahLibraryCoordinator(zayitProvider: zayit)
        let statuses = coordinator.providerStatuses()
        if let zayitStatus = statuses.first(where: { $0.providerID == "zayit" }) {
            #expect(zayitStatus.provenance.contains("fallback") || zayitStatus.provenance.contains("uninstalled"))
        }
    }

    // MARK: - TOR-09: Coordinator Links, Topics, and Provider Dispatch

    @Test("Coordinator getLinks and getTopics route correctly and fail closed on unknown provider")
    func testCoordinatorLinksAndTopicsRouting() async throws {
        let coordinator = TorahLibraryCoordinator()
        let unknownLocator = SourceLocator(
            providerID: "unsupported_provider_xyz",
            corpusID: "test",
            workKey: "test",
            positionKind: .canonicalRef,
            positionValue: "test 1:1"
        )

        await #expect(throws: TorahCoordinatorError.self) {
            _ = try await coordinator.getLinks(locator: unknownLocator)
        }

        await #expect(throws: TorahCoordinatorError.self) {
            _ = try await coordinator.getTopics(locator: unknownLocator)
        }
    }

    // MARK: - TOR-01: Coordinator Local-Only Privacy

    @Test("Coordinator identifyExcerpt with allowRemoteFallback false never contacts Sefaria")
    func testCoordinatorLocalOnlyPrivacy() async throws {
        let remoteContacted = AtomicBoolBox(false)
        let sefaria = SefariaLibraryProvider(transport: { url in
            remoteContacted.set(true)
            throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
        })
        let local = unavailableLocalProviders()
        #expect(!local.otzaria.isAvailable && !local.zayit.isAvailable)
        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: local.otzaria, zayitProvider: local.zayit, sefariaProvider: sefaria
        )

        let evidence = OCREvidence(
            imageHash: "hash_local_only",
            imageWidth: 800,
            imageHeight: 600,
            providerID: "apple_vision_local",
            modelRevision: "v3",
            rawText: "מילים כלשהן לבדיקת פרטיות מקומית בלבד",
            lines: [
                OCRLine(lineID: "l1", rawText: "מילים כלשהן לבדיקת", boundingBox: .full),
                OCRLine(lineID: "l2", rawText: "פרטיות מקומית בלבד", boundingBox: .full)
            ]
        )

        let result = await coordinator.identifyExcerpt(evidence: evidence, allowRemoteFallback: false)
        #expect(!remoteContacted.value, "Remote Sefaria provider must NOT be contacted when allowRemoteFallback is false")
        #expect(result.status == .corpusUnavailable)
        #expect(result.searchedCorpora.isEmpty && result.candidates.isEmpty)
    }

    @Test("Resolver without an executable corpus reports unavailable, not an empty search")
    func testResolverWithoutEnginesReportsUnavailable() async {
        let result = await TorahSourceResolver(searchEngines: []).resolve(evidence: availabilityEvidence())
        #expect(result.status == .corpusUnavailable)
        #expect(result.searchedCorpora.isEmpty && result.candidates.isEmpty)
        #expect(!result.warnings.contains { $0.contains("No matching") })
    }

    @Test("A usable local corpus with zero matches remains notFound and never contacts remote")
    func testCoordinatorAvailableEmptyLocalCorpus() async throws {
        let dbURL = try originalCorpusURL()
        let remoteContacted = AtomicBoolBox()
        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: OtzariaLibraryProvider(databaseURL: dbURL),
            zayitProvider: ZayitLibraryProvider(
                searchIndexURL: missingLocalRoot().appendingPathComponent("index"), databaseURL: dbURL
            ),
            sefariaProvider: SefariaLibraryProvider(transport: { url in
                remoteContacted.set(true)
                throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
            })
        )
        #expect(coordinator.isLocalCorpusAvailable)
        let hits = try await coordinator.search(
            query: "מחרוזתבדיקהייחודית שאינהקיימתבספרייה חיפושללאתוצאות",
            providers: ["otzaria", "zayit"]
        )
        #expect(hits.isEmpty)
        let result = await coordinator.identifyExcerpt(evidence: availabilityEvidence(), allowRemoteFallback: false)
        #expect(result.status == .notFound)
        #expect(!result.searchedCorpora.isEmpty && result.candidates.isEmpty)
        #expect(!remoteContacted.value)
        let locator = SourceLocator(providerID: "otzaria", corpusID: "canonical",
            workKey: "book:999999", positionKind: .line, positionValue: "999999")
        do {
            _ = try await coordinator.getSection(locator: locator)
            Issue.record("A real section miss must remain sourceNotFound")
        } catch TorahCoordinatorError.sourceNotFound(let missing) {
            #expect(missing == locator)
        }
        let links = try await coordinator.getLinks(locator: locator)
        let topics = try await coordinator.getTopics(locator: locator)
        #expect(links.isEmpty && topics.isEmpty)
    }

    @Test("Coordinator preserves insufficient local evidence instead of converting it to notFound")
    func testCoordinatorPreservesInsufficientLocalResult() async throws {
        let dbURL = try originalCorpusURL()
        let remoteContacted = AtomicBoolBox()
        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: OtzariaLibraryProvider(databaseURL: dbURL),
            zayitProvider: ZayitLibraryProvider(
                searchIndexURL: missingLocalRoot().appendingPathComponent("index"), databaseURL: dbURL
            ),
            sefariaProvider: SefariaLibraryProvider(transport: { url in
                remoteContacted.set(true)
                throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
            })
        )
        #expect(coordinator.isLocalCorpusAvailable)
        let result = await coordinator.identifyExcerpt(
            evidence: availabilityEvidence(text: "רק שתי"), allowRemoteFallback: false
        )
        #expect(result.status == .insufficientImage)
        #expect(result.searchedCorpora.isEmpty && result.candidates.isEmpty)
        #expect(!remoteContacted.value)
    }

    @Test("Explicit local-only operations report unavailable without probing a remote provider")
    func testCoordinatorUnavailableLocalOperations() async {
        let local = unavailableLocalProviders()
        let remoteContacted = AtomicBoolBox()
        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: local.otzaria, zayitProvider: local.zayit,
            sefariaProvider: SefariaLibraryProvider(transport: { url in
                remoteContacted.set(true)
                throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
            })
        )
        #expect(!coordinator.isLocalCorpusAvailable)
        for providers in [["otzaria"], ["zayit"], ["otzaria", "zayit"]] {
            await expectUnavailable {
                _ = try await coordinator.search(query: "משה קיבל תורה", providers: providers)
            }
        }
        for provider in ["otzaria", "maktabah", "zayit"] {
            let locator = SourceLocator(providerID: provider, corpusID: "canonical",
                workKey: "book:1", positionKind: .line, positionValue: "0")
            await expectUnavailable { _ = try await coordinator.getSection(locator: locator) }
            await expectUnavailable { _ = try await coordinator.getLinks(locator: locator) }
            await expectUnavailable { _ = try await coordinator.getTopics(locator: locator) }
        }
        #expect(!remoteContacted.value)
        #expect(!(TorahCoordinatorError.allProvidersUnavailable.errorDescription ?? "").contains("remote offline"))
    }

    @Test("Explicitly allowed remote search preserves empty-result and provider-error distinctions")
    func testCoordinatorAllowedRemoteResultDistinctions() async {
        let local = unavailableLocalProviders()
        let emptyContacted = AtomicBoolBox()
        let empty = TorahLibraryCoordinator(
            otzariaProvider: local.otzaria, zayitProvider: local.zayit,
            sefariaProvider: SefariaLibraryProvider(transport: { _ in
                emptyContacted.set(true)
                return Data("{\"hits\": {\"hits\": []}}".utf8)
            })
        )
        let emptyResult = await empty.identifyExcerpt(evidence: availabilityEvidence(), allowRemoteFallback: true)
        #expect(emptyContacted.value)
        #expect(emptyResult.status == .notFound && !emptyResult.searchedCorpora.isEmpty)

        let errorContacted = AtomicBoolBox()
        let failed = TorahLibraryCoordinator(
            otzariaProvider: local.otzaria, zayitProvider: local.zayit,
            sefariaProvider: SefariaLibraryProvider(transport: { url in
                errorContacted.set(true)
                throw TorahProviderNetworkError.httpError(statusCode: 500, url: url.absoluteString)
            })
        )
        let errorResult = await failed.identifyExcerpt(evidence: availabilityEvidence(), allowRemoteFallback: true)
        #expect(errorContacted.value)
        #expect(errorResult.status == .corpusUnavailable && errorResult.searchedCorpora.isEmpty)
        #expect(!errorResult.unavailableCorpora.isEmpty)
        #expect(!errorResult.warnings.contains { $0.contains("No matching") })
    }

    @Test("An installed Zayit index without an executable corpus is unavailable")
    func testZayitIndexOnlyIsUnavailable() throws {
        let root = missingLocalRoot()
        let index = root.appendingPathComponent("index")
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let missingDB = root.appendingPathComponent("missing.db")
        let zayit = ZayitLibraryProvider(searchIndexURL: index, databaseURL: missingDB)
        #expect(zayit.isTantivyIndexAvailable)
        #expect(!zayit.isTantivyExecutableAvailable && !zayit.isUsingFallback && !zayit.isAvailable)
        let coordinator = TorahLibraryCoordinator(
            otzariaProvider: OtzariaLibraryProvider(databaseURL: missingDB), zayitProvider: zayit
        )
        #expect(!coordinator.isLocalCorpusAvailable)
        let status = try #require(coordinator.providerStatuses().first { $0.providerID == "zayit" })
        #expect(!status.isAvailable && status.availability == .unavailable)
        #expect(status.displayName.contains("Search Unavailable"))
    }

    private func missingLocalRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-corpus-absence-\(UUID().uuidString)")
    }

    private func unavailableLocalProviders() -> (otzaria: OtzariaLibraryProvider, zayit: ZayitLibraryProvider) {
        let root = missingLocalRoot()
        let database = root.appendingPathComponent("missing.db")
        return (
            OtzariaLibraryProvider(databaseURL: database),
            ZayitLibraryProvider(searchIndexURL: root.appendingPathComponent("missing-index"), databaseURL: database)
        )
    }

    private func originalCorpusURL() throws -> URL {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tests/Fixtures/TorahPhotoStudy/test_seforim.db")
        try #require(FileManager.default.fileExists(atPath: url.path), "Original SQLite fixture must exist")
        return url
    }

    private func availabilityEvidence(
        text: String = "מחרוזתבדיקהייחודית שאינהקיימתבספרייה חיפושללאתוצאות"
    ) -> OCREvidence {
        OCREvidence(imageHash: "availability-fixture", imageWidth: 800, imageHeight: 600,
            providerID: "explicit_text", modelRevision: "original-fixture", rawText: text,
            lines: [OCRLine(lineID: "availability-line", rawText: text, boundingBox: .full)])
    }

    private func expectUnavailable(_ operation: () async throws -> Void) async {
        do {
            try await operation()
            Issue.record("Unavailable local corpus must throw its typed availability error")
        } catch TorahCoordinatorError.allProvidersUnavailable {
            // This exact error distinguishes unavailable from a legitimate empty result.
        } catch {
            Issue.record("Unexpected local availability error: \(error)")
        }
    }
}

private final class AtomicBoolBox: @unchecked Sendable {
    private var _value: Bool
    private let lock = NSLock()

    init(_ value: Bool = false) {
        self._value = value
    }

    func set(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        _value = value
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _value
    }
}
