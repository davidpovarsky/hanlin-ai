import Foundation
import Testing
@testable import HanlinPresentationKit

private let citationMessage = UUID()
private let sourceA = HanlinSourceReference(id: "A", title: "Original A", url: URL(string: "https://a.example/reference"))
private let sourceB = HanlinSourceReference(id: "B", title: "Original B", url: URL(string: "https://b.example/reference"))

@Test func citationsRequireActualAnchorsAndCompleteSentences() {
    let text = "A supported statement. An unfinished statement"
    let noAnchors = HanlinCitationProjection.make(text: text, messageID: citationMessage, sources: [sourceA], anchors: [])
    #expect(noAnchors.markdown == text && noAnchors.groups.isEmpty)
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage, sources: [sourceA, sourceB], anchors: [
        .init(sourceID: "A", range: 0..<11), .init(sourceID: "B", range: 23..<text.utf16.count),
    ])
    #expect(result.groups.count == 1 && result.groups[0].sources == [sourceA])
    #expect(result.markdown.hasPrefix("A supported statement. [9F742443]"))
    #expect(result.markdown.hasSuffix("An unfinished statement"))
}

@Test func repeatedSentenceSourcesGroupWithoutDuplicatingProviderLinks() {
    let text = "Supported. [one](https://a.example/reference) [two](https://b.example/reference)"
    let value = text as NSString
    let first = value.range(of: "[one](https://a.example/reference)")
    let second = value.range(of: "[two](https://b.example/reference)")
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage, sources: [sourceA, sourceB], anchors: [
        .init(sourceID: "A", range: first.location..<(first.location + first.length)),
        .init(sourceID: "B", range: second.location..<(second.location + second.length)),
        .init(sourceID: "A", range: first.location..<(first.location + first.length)),
    ])
    #expect(result.groups.count == 1)
    #expect(result.groups[0].sources.map(\.id) == ["A", "B"])
    #expect(!result.markdown.contains("[one]") && !result.markdown.contains("[two]"))
    #expect(URLComponents(url: result.groups[0].url, resolvingAgainstBaseURL: false)?.queryItems?.contains(.init(name: "citationTitle", value: "a.example +1")) == true)
}

@Test func rtlEmojiMarkdownAndCodeKeepCorrectCitationBoundaries() {
    let text = "**מקור 😀 מדויק.**\n\n```swift\nlet value = 1.0\n```"
    let value = text as NSString
    let claim = value.range(of: "מקור 😀 מדויק.")
    let code = value.range(of: "value")
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage, sources: [sourceA, sourceB], anchors: [
        .init(sourceID: "A", range: claim.location..<(claim.location + claim.length)),
        .init(sourceID: "B", range: code.location..<(code.location + code.length)),
        .init(sourceID: "B", range: 0..<9999),
    ])
    #expect(result.groups.count == 1)
    #expect(result.markdown.hasPrefix("**מקור 😀 מדויק.** [9F742443]"))
    #expect(result.markdown.hasSuffix("```swift\nlet value = 1.0\n```"))
}

@Test func explicitReturnedSourceLinksWorkWithoutResponsesAnnotations() {
    let text = "A supported sentence. [source](https://a.example/reference) [2](https://b.example/reference) Next sentence."
    let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(text: text, sources: [sourceA, sourceB])
    #expect(anchors.count == 2)
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage,
        sources: [sourceA, sourceB], anchors: anchors)
    #expect(result.groups.count == 1)
    #expect(result.groups[0].sources == [sourceA, sourceB])
    #expect(result.markdown.hasPrefix("A supported sentence. [9F742443]"))
    #expect(!result.markdown.contains("[source]") && !result.markdown.contains("[2]"))
    #expect(result.markdown.hasSuffix("Next sentence."))
}

@Test func admittedURLAliasesGroupAsOneSourceWithoutAdmittingUnknownFragments() {
    let baseURL = URL(string: "https://example.com/reference")!
    let sectionURL = URL(string: "https://example.com/reference#section")!
    let source = HanlinSourceReference(id: "page", title: "Returned page", url: baseURL,
        alternateURLs: [sectionURL])
    let text = "Supported. [source](https://example.com/reference#section) [source](https://example.com/reference) Unknown. [source](https://example.com/reference#unknown)"
    let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(text: text, sources: [source])
    #expect(anchors.count == 2)
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage,
        sources: [source], anchors: anchors)
    #expect(result.groups.count == 1)
    #expect(result.groups[0].sources == [source])
    #expect(result.groups[0].sources[0].url == baseURL)
    #expect(!result.markdown.contains("[source](https://example.com/reference#section)"))
    #expect(!result.markdown.contains("[source](https://example.com/reference)"))
    #expect(result.markdown.hasSuffix("Unknown. [source](https://example.com/reference#unknown)"))
}

@Test func sourceRecognitionPreservesProseCodeImagesAndUnverifiedLinks() {
    let text = """
    Read [the original](https://a.example/reference) for details.
    A sentence. [Read more](https://a.example/reference)
    Unknown claim. [source](https://unknown.example/reference)
    Unmapped claim. [1]
    An image. ![source](https://a.example/reference)
    Escaped. \\[source](https://a.example/reference)
    `Code sentence. [source](https://a.example/reference)`
    ``Code ` sentence. [source](https://a.example/reference)``
    ```markdown
    A code sample. [source](https://a.example/reference)
    ```
    """
    #expect(HanlinCitationProjection.explicitSourceLinkAnchors(text: text, sources: [sourceA]).isEmpty)
}

@Test func explicitCitationWaitsForItsSentenceAndDoesNotCrossParagraphs() {
    let unfinished = "Unfinished [source](https://a.example/reference)"
    let separated = "Previous sentence.\n\n[source](https://a.example/reference)"
    #expect(HanlinCitationProjection.explicitSourceLinkAnchors(text: unfinished, sources: [sourceA]).isEmpty)
    #expect(HanlinCitationProjection.explicitSourceLinkAnchors(text: separated, sources: [sourceA]).isEmpty)
    let complete = "**מקור 😀 מדויק.** [source](https://a.example/reference)"
    let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(text: complete, sources: [sourceA])
    let result = HanlinCitationProjection.make(text: complete, messageID: citationMessage,
        sources: [sourceA], anchors: anchors)
    #expect(result.groups.count == 1)
    #expect(result.markdown.hasPrefix("**מקור 😀 מדויק.** [9F742443]"))
}

@Test func explicitSourceLinksSupportParenthesizedAndAngleURLs() {
    let source = HanlinSourceReference(id: "wiki", title: "Exact page",
        url: URL(string: "https://example.com/wiki/Topic_(detail)"))
    for text in ["Supported. [source](https://example.com/wiki/Topic_(detail))",
                 "Supported. [source](<https://example.com/wiki/Topic_(detail)>)"] {
        let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(text: text, sources: [source])
        #expect(anchors.count == 1)
        let result = HanlinCitationProjection.make(text: text, messageID: citationMessage, sources: [source], anchors: anchors)
        #expect(result.groups.count == 1)
        #expect(!result.markdown.contains("[source]"))
    }
}

@Test func orderedPartsWithEqualOffsetsKeepIndependentSourceTargets() {
    let a = HanlinCitationProjection.make(text: "Claim A.", messageID: citationMessage,
        sources: [sourceA], anchors: [.init(sourceID: "A", range: 0..<8)], namespace: "part-A")
    let b = HanlinCitationProjection.make(text: "Claim B.", messageID: citationMessage,
        sources: [sourceB], anchors: [.init(sourceID: "B", range: 0..<8)], namespace: "part-B")
    #expect(a.groups.count == 1 && b.groups.count == 1)
    #expect(a.groups[0].url != b.groups[0].url)
}

@Test func completedQuotedAndUnpunctuatedListSourcesBecomeCitations() {
    let text = """
    מקורות מאומתים:
    1. **Original A** — “Founded in 1815” [source](https://a.example/reference)
    2. **Original B** — סיכום בעברית 😀 [מקור](https://b.example/reference)
    """
    #expect(HanlinCitationProjection.explicitSourceLinkAnchors(text: text, sources: [sourceA, sourceB]).isEmpty)
    let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(
        text: text, sources: [sourceA, sourceB], isComplete: true)
    #expect(anchors.count == 2)
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage,
        sources: [sourceA, sourceB], anchors: anchors, isComplete: true)
    #expect(result.groups.map { $0.sources.map(\.id) } == [["A"], ["B"]])
    #expect(result.markdown.contains("“Founded in 1815” [9F742443]"))
    #expect(result.markdown.contains("סיכום בעברית 😀 [9F742443]"))
    #expect(!result.markdown.contains("[source]") && !result.markdown.contains("[מקור]"))
}

@Test func completedCitationNormalizationStillRequiresReturnedTrailingClaimSources() {
    let untouched = [
        "[source](https://a.example/reference)",
        "Earlier paragraph.\n\n[source](https://a.example/reference)",
        "Find the [source](https://a.example/reference) in the catalog",
        "Quoted claim [source](https://unknown.example/reference)",
        "Quoted claim [read more](https://a.example/reference)",
        "- [source](https://a.example/reference)",
        "`Quoted claim [source](https://a.example/reference)`",
        "~~~markdown\nQuoted claim [source](https://a.example/reference)\n~~~",
    ]
    for text in untouched {
        let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(
            text: text, sources: [sourceA], isComplete: true)
        #expect(anchors.isEmpty)
    }
}

@Test func completedTrailingSourceGroupKeepsOneBoundaryAndOriginalProse() {
    let text = "“A quoted claim” [source](https://a.example/reference) [2](https://b.example/reference)\n\nNext paragraph"
    let anchors = HanlinCitationProjection.explicitSourceLinkAnchors(
        text: text, sources: [sourceA, sourceB], isComplete: true)
    let result = HanlinCitationProjection.make(text: text, messageID: citationMessage,
        sources: [sourceA, sourceB], anchors: anchors, isComplete: true)
    #expect(result.groups.count == 1)
    #expect(result.groups.first?.sources == [sourceA, sourceB])
    #expect(result.markdown.hasPrefix("“A quoted claim” [9F742443]"))
    #expect(result.markdown.hasSuffix("\n\nNext paragraph"))
}

@Test func sourceDisplayAddressOmitsCredentialsQueryAndFragmentWithoutChangingDestination() throws {
    let destination = try #require(URL(string: "https://alice:private%20password@docs.example:8443/guide/chapter?access_token=private-query&sig=A%2FB#private-fragment"))
    let alias = try #require(URL(string: "https://docs.example/alias?signature=retained"))
    let icon = try #require(URL(string: "https://assets.example/icon.png?signature=retained"))
    let source = HanlinSourceReference(id: "exact-source", title: "Original title",
        url: destination, iconURL: icon, alternateURLs: [alias])
    let before = source

    #expect(source.displayAddress == "https://docs.example:8443/guide/chapter")
    #expect(source == before)
    #expect(source.url?.absoluteString == destination.absoluteString)
    #expect(source.iconURL == icon && source.alternateURLs == [alias])
}

@Test func sourceDisplayAddressesDistinguishPathsWithoutMergingQueryOnlySources() throws {
    let urls = try [
        "https://example.org/first?signature=first-secret",
        "https://example.org/second?signature=second-secret",
        "https://example.org/first?signature=third-secret#private"
    ].map { try #require(URL(string: $0)) }
    let sources = urls.enumerated().map {
        HanlinSourceReference(id: "source-\($0.offset)", title: "Same title", url: $0.element)
    }
    let before = sources
    let groups = HanlinSourceDomainGroup.make(from: sources)
    let group = try #require(groups.first)

    #expect(groups.count == 1 && group.sources == sources)
    #expect(group.sources.map(\.displayAddress) == [
        "https://example.org/first", "https://example.org/second", "https://example.org/first"
    ])
    #expect(group.sources.compactMap(\.url) == urls)
    #expect(group.sources.map(\.id) == ["source-0", "source-1", "source-2"])
    #expect(sources == before, "A display address never becomes source identity or a navigation destination")
}

@Test func sourceDisplayAddressDoesNotExposeUnsupportedOrMissingDestinations() {
    for raw in [nil, "file:///private/document", "javascript:alert(1)",
                "mailto:private@example.org", "/relative/document"] as [String?] {
        let source = HanlinSourceReference(id: "original", title: "Original",
            url: raw.flatMap { URL(string: $0) })
        let before = source
        #expect(source.displayAddress == nil)
        #expect(source == before, "Display eligibility does not rewrite the supplied source or its open action")
    }
}

@Test func sourceDisplayAddressPreservesInternationalHostPathAndExplicitPort() throws {
    let destination = try #require(URL(string: "https://bücher.example:9443/מסמך/😀?token=private-query#private-fragment"))
    let source = HanlinSourceReference(id: "unicode", title: "מקור 😀", url: destination)
    let display = try #require(source.displayAddress)
    let displayedURL = try #require(URL(string: display))

    #expect(displayedURL.scheme == destination.scheme)
    #expect(displayedURL.host(percentEncoded: false) == destination.host(percentEncoded: false))
    #expect(displayedURL.path(percentEncoded: false) == destination.path(percentEncoded: false))
    #expect(displayedURL.port == 9443)
    #expect(displayedURL.user() == nil && displayedURL.password() == nil)
    #expect(displayedURL.query() == nil && displayedURL.fragment() == nil)
    #expect(source.url?.absoluteString == destination.absoluteString)
    #expect(source.title == "מקור 😀")
}
