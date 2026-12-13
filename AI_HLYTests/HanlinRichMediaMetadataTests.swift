#if canImport(UIKit)
import Foundation
import Testing
@testable import HanlinA2UI

@Suite("Original rich-media link metadata")
struct HanlinRichMediaMetadataTests {
    @Test("Fetched site name preserves Unicode and decoded entities")
    func fetchedSiteNamePreservesUnicodeAndEntities() async throws {
        let source = try #require(URL(string: "https://news.example.com/article?signature=opaque%2Bvalue&v=1"))
        let html = """
        <html><head>
        <title>Original title</title>
        <meta property="og:site_name" content="  אתר &amp; ספרים &lt;בית&gt;  ">
        <meta property="og:description" content="Original summary">
        <meta property="og:image" content="/cover.png">
        </head></html>
        """
        let result = try await HanlinRichMediaStore.parseMetadata(Data(html.utf8), source: source)

        #expect(result.siteName == "אתר & ספרים <בית>")
        #expect(result.title == "Original title")
        #expect(result.summary == "Original summary")
        #expect(result.thumbnail?.absoluteString == "https://news.example.com/cover.png")
        #expect(result.source.absoluteString == source.absoluteString)
    }

    @Test("Missing or blank site name never falls back to other attribution")
    func absentSiteNameDoesNotInventAttribution() async throws {
        let source = try #require(URL(string: "https://news.example.com/article"))
        let alternatives = """
        <title>Title is not a site name</title>
        <meta name="author" content="Named author">
        <meta name="publisher" content="Unverified publisher">
        <meta name="twitter:site" content="@different">
        <meta property="og:title" content="Another title">
        """
        for declaration in [
            "",
            #"<meta property="og:site_name">"#,
            #"<meta property="og:site_name" content="">"#,
            "<meta property=\"og:site_name\" content=\" &#x20;\n\t &#xA0; \">"
        ] {
            let html = "<html><head>\(alternatives)\(declaration)</head></html>"
            let result = try await HanlinRichMediaStore.parseMetadata(Data(html.utf8), source: source)

            #expect(result.siteName == nil)
            #expect(result.source == source)
        }
    }

    @Test("Site display metadata is bounded without splitting characters")
    func siteNameHasCharacterBound() async throws {
        let source = try #require(URL(string: "https://news.example.com/article"))
        let grapheme = "א\u{05B8}👩🏽‍💻"
        let name = String(repeating: grapheme, count: 200)
        let html = #"<html><head><meta property="og:site_name" content=""#
            + name + #""></head></html>"#
        let result = try await HanlinRichMediaStore.parseMetadata(Data(html.utf8), source: source)
        let siteName = try #require(result.siteName)

        #expect(siteName == String(name.prefix(256)))
        #expect(siteName.count == 256)
        #expect(siteName.utf8.count > siteName.count)
        #expect(result.source == source)
    }

    @Test("Untrusted metadata stays text and cannot replace the approved source")
    func siteNameCannotSupplantApprovedSource() async throws {
        let source = try #require(URL(string: "https://news.example.com/article?original=1"))
        let html = """
        <html><head>
        <meta property="og:site_name" content="&lt;b&gt;Publisher&lt;/b&gt; &amp; [link](https://other.example.com)">
        <meta property="og:url" content="https://other.example.com/claimed-source">
        <link rel="canonical" href="https://other.example.com/claimed-source">
        <meta property="og:image" content="javascript:alert('image')">
        <script>throw new Error('Parser must not run scripts')</script>
        </head></html>
        """
        let result = try await HanlinRichMediaStore.parseMetadata(Data(html.utf8), source: source)

        #expect(result.siteName == "<b>Publisher</b> & [link](https://other.example.com)")
        #expect(result.source.absoluteString == "https://news.example.com/article?original=1")
        #expect(result.thumbnail == nil)
        #expect(result.title == "news.example.com")
    }
}
#endif
