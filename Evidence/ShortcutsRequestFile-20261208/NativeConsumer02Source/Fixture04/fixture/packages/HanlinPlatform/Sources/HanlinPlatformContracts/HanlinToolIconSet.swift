import Foundation

/// Provider-declared artwork is presentation only. It carries no tool identity,
/// permission, source evidence or executable content.
public struct HanlinToolIcon: Codable, Hashable, Sendable {
    public enum Theme: String, Codable, Hashable, Sendable {
        case light, dark
    }

    public let url: URL
    public let theme: Theme?

    public init?(source: String, theme: Theme? = nil) {
        guard let url = Self.safeURL(source) else { return nil }
        self.url = url
        self.theme = theme
    }

    private enum CodingKeys: String, CodingKey { case url, theme }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let source = try values.decode(String.self, forKey: .url)
        let rawTheme = try values.decodeIfPresent(String.self, forKey: .theme)
        let theme = rawTheme.flatMap(Theme.init(rawValue:))
        guard rawTheme == nil || theme != nil,
              let icon = Self(source: source, theme: theme) else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: values,
                debugDescription: "Unusable tool icon metadata")
        }
        self = icon
    }

    public static func safeURL(_ source: String) -> URL? {
        guard source.utf8.count <= 8_192,
              !source.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              var components = URLComponents(string: source),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        components.scheme = "https"
        guard let url = components.url, url.absoluteString.utf8.count <= 8_192 else { return nil }
        return url
    }
}

/// Keep the tool and server tiers separate so theme matching and failed image
/// loads can fall back without borrowing another tool's or server's artwork.
public struct HanlinToolIconSet: Codable, Hashable, Sendable {
    public let tool: [HanlinToolIcon]
    public let server: [HanlinToolIcon]

    public let asset: String?
    public let bundleID: String?
    // Only a live host holding the package root can authorize local reads.
    // Neither path is Codable. Recheck containment at the time of the read.
    private var localFile: URL? = nil
    private var localRoot: URL? = nil

    public var packageFile: URL? {
        guard let localFile, let localRoot, localFile.isFileURL, localRoot.isFileURL else { return nil }
        let root = localRoot.standardizedFileURL.resolvingSymlinksInPath()
        let file = localFile.standardizedFileURL.resolvingSymlinksInPath()
        guard root.path != "/", file.path.hasPrefix(root.path + "/") else { return nil }
        return file
    }

    /// Asset catalog names are not paths. Hosts may name a loaded bundle or
    /// pass their package's Bundle directly to the presentation view.
    public static func assetName(_ name: String?) -> String? {
        guard let name, !name.isEmpty, name.utf8.count <= 180,
              !name.contains("/"), !name.contains("\\"), !name.contains(".."),
              name.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return name
    }

    public static func declared(url: URL?, asset: String? = nil, bundleID: String? = nil,
                                packageFile: URL? = nil, packageRoot: URL? = nil) -> Self? {
        let icons = url.flatMap { HanlinToolIcon(source: $0.absoluteString) }.map { [$0] } ?? []
        return Self(tool: icons, server: [], asset: asset, bundleID: bundleID,
                    packageFile: packageFile, packageRoot: packageRoot)
    }

    public init?(tool: [HanlinToolIcon], server: [HanlinToolIcon],
                 asset: String? = nil, bundleID: String? = nil,
                 packageFile: URL? = nil, packageRoot: URL? = nil) {
        self.localFile = packageFile
        self.localRoot = packageRoot?.standardizedFileURL.resolvingSymlinksInPath()
        self.asset = Self.assetName(asset)
        self.bundleID = self.asset == nil ? nil : bundleID
        self.tool = Self.bounded(tool)
        self.server = Self.bounded(server)
        guard self.packageFile != nil || self.asset != nil || !self.tool.isEmpty || !self.server.isEmpty else { return nil }
    }

    private enum CodingKeys: String, CodingKey { case tool, server, asset, bundleID }

    public init(from decoder: Decoder) throws {
        guard let values = try? decoder.container(keyedBy: CodingKeys.self) else {
            tool = []; server = []; asset = nil; bundleID = nil; return
        }
        func admitted(_ key: CodingKeys) -> [HanlinToolIcon] {
            guard var items = try? values.nestedUnkeyedContainer(forKey: key) else { return [] }
            var icons: [HanlinToolIcon] = []
            for _ in 0..<8 where !items.isAtEnd {
                // A bad URL, future theme or malformed decorative entry must
                // not make the surrounding historical conversation unreadable.
                guard let item = try? items.superDecoder() else { break }
                if let icon = try? HanlinToolIcon(from: item) { icons.append(icon) }
            }
            return Self.bounded(icons)
        }
        asset = Self.assetName(try? values.decode(String.self, forKey: .asset))
        bundleID = asset == nil ? nil : try? values.decode(String.self, forKey: .bundleID)
        tool = admitted(.tool)
        server = admitted(.server)
    }

    public func candidateURLs(for theme: HanlinToolIcon.Theme) -> [URL] {
        var urls: [URL] = []
        var seen = Set<URL>()
        for tier in [Self.bounded(tool), Self.bounded(server)] {
            // A declared opposite-theme icon may be invisible on this surface.
            // Prefer the current theme, then an explicitly theme-neutral icon.
            let themes: [HanlinToolIcon.Theme?] = [theme, nil]
            var tierCount = 0
            for requestedTheme in themes {
                for icon in tier where icon.theme == requestedTheme {
                    guard tierCount < 2,
                          let url = HanlinToolIcon.safeURL(icon.url.absoluteString),
                          seen.insert(url).inserted else { continue }
                    urls.append(url)
                    tierCount += 1
                }
            }
        }
        return urls
    }

    private static func bounded(_ icons: [HanlinToolIcon]) -> [HanlinToolIcon] {
        var seen = Set<HanlinToolIcon>()
        // Admission and replay use the same bound. Revalidate decoded metadata;
        // Codable must not turn an old or malformed URL into a fetch target.
        return icons.prefix(8).compactMap { icon in
            guard let safe = HanlinToolIcon(source: icon.url.absoluteString, theme: icon.theme),
                  seen.insert(safe).inserted else { return nil }
            return safe
        }
    }
}

/// Presentation keys are independent of localized names, aliases and revisions.
/// A tool-specific MCP choice can inherit its server's appearance.
public enum HanlinToolIdentityKey {
    public static func tool(_ name: String) -> String { "tool:" + name }
    public static func skill(_ id: String) -> String { "skill:" + id }
    public static func mcp(_ serverID: String) -> String { "mcp:" + serverID.lowercased() }
    public static func mcpTool(_ serverID: String, _ name: String) -> String { mcp(serverID) + "/" + name }
    public static func miniApp(_ id: String) -> String { "miniApp:" + id }
    public static func agent(_ id: String) -> String { "agent:" + (UUID(uuidString: id)?.uuidString.lowercased() ?? id) }

    /// Older transcripts carry generic activity glyphs. Resolve those visual
    /// defaults at display time without changing the stored execution descriptor.
    public static func displaySymbol(for key: String, declared: String) -> String {
        switch (key, declared) {
        case ("tool:search_knowledge_bag", "magnifyingglass"),
             ("tool:create_knowledge_document", "square.and.pencil"):
            return "backpack"
        case ("tool:create_canvas", "square.and.pencil"), ("tool:edit_canvas", "square.and.pencil"):
            return "pencil.and.outline"
        case ("tool:fetch_step_details", "sparkles"), ("tool:fetch_energy_details", "sparkles"),
             ("tool:fetch_nutrition_details", "sparkles"), ("tool:make_nutrition_data", "square.and.pencil"):
            return "heart"
        default:
            return declared
        }
    }

    public static func serverFallback(for key: String) -> String? {
        guard key.hasPrefix("mcp:"), let slash = key.firstIndex(of: "/") else { return nil }
        return String(key[..<slash])
    }

    public static func capability(_ reference: HanlinCapabilityReference) -> String {
        switch reference.kind {
        case .tool: tool(reference.capabilityID)
        case .skill: skill(reference.capabilityID)
        case .miniApp: miniApp(reference.sourceID)
        case .mcp: reference.capabilityID == "*" ? mcp(reference.sourceID)
            : mcpTool(reference.sourceID, reference.capabilityID)
        }
    }
}
