#if canImport(PDFKit)
import Foundation
import PDFKit

/// Edits the dictionaries that PDFKit's incremental writer cannot express.
/// All existing page streams, resources, metadata and annotations remain byte-for-byte in place.
/// Operates on unencrypted, classic-xref data. PDFKit handles encryption and other input encodings.
struct HanlinPDFNavigationWriter {
    private typealias Failure = HanlinApplePDFError
    private struct Ref: Hashable {
        let number: Int
        let generation: Int
        var text: String { "\(number) \(generation) R" }
    }
    private typealias Fields = [String: Data]
    private let original: Data
    private let trailer: Fields
    private let previous: Int
    private let offsets: [Ref: Int]
    private let pages: [Ref]
    private let catalog: Ref
    private var next: Int
    private var edits: [Ref: Data] = [:]

    init(_ bytes: Data, pageCount: Int) throws {
        let error = Failure.outputEncodingFailed
        guard let marker = bytes.range(of: Data("startxref".utf8), options: .backwards) else { throw error }
        var end = Cursor(bytes, at: marker.upperBound)
        let offset = try end.integer()
        var index: [Ref: Int] = [:]
        var newest = Set<Int>(), seenSections = Set<Int>()
        var fields: Fields = [:], section: Int? = offset
        while let position = section {
            try Task.checkCancellation()
            guard seenSections.insert(position).inserted else { throw error }
            var xref = Cursor(bytes, at: position)
            guard try xref.word() == "xref" else { throw error }
            while true {
                let token = try xref.word()
                if token == "trailer" { break }
                guard let start = Int(token), start >= 0 else { throw error }
                let count = try xref.integer()
                guard count <= bytes.count / 8, start <= Int.max - count else { throw error }
                for id in start..<(start + count) {
                    let objectOffset = try xref.integer(), generation = try xref.integer()
                    let flag = try xref.word()
                    guard flag == "f" || (flag == "n" && objectOffset < bytes.count) else { throw error }
                    if newest.insert(id).inserted, flag == "n" {
                        index[Ref(number: id, generation: generation)] = objectOffset
                    }
                }
            }
            let revision = try xref.dictionary()
            guard revision["Encrypt"] == nil, revision["XRefStm"] == nil else { throw error }
            fields.merge(revision) { current, _ in current }
            if let previous = revision["Prev"] {
                var cursor = Cursor(previous)
                section = try cursor.integer()
            } else { section = nil }
        }
        guard let size = fields["Size"], let root = fields["Root"] else { throw error }
        var sizeValue = Cursor(size), rootValue = Cursor(root)
        next = try sizeValue.integer()
        guard next > (index.keys.map(\.number).max() ?? -1) else { throw error }
        catalog = try rootValue.reference()
        self.original = bytes; self.offsets = index; self.trailer = fields; self.previous = offset
        func object(_ ref: Ref) throws -> Cursor {
            guard let at = index[ref] else { throw error }
            return try Cursor.object(bytes, at: at, ref: ref)
        }
        var rootObject = try object(catalog)
        let rootDictionary = try rootObject.dictionary()
        guard let tree = rootDictionary["Pages"] else { throw error }
        var treeValue = Cursor(tree)
        var stack = [try treeValue.reference()], seen = Set<Ref>(), ordered: [Ref] = []
        while let item = stack.popLast() {
            try Task.checkCancellation()
            guard seen.insert(item).inserted else { throw error }
            var node = try object(item)
            let fields = try node.dictionary()
            if fields["Type"] == Data("/Page".utf8) { ordered.append(item); continue }
            guard fields["Type"] == Data("/Pages".utf8), let kids = fields["Kids"] else { throw error }
            var list = Cursor(kids)
            if !list.atArray { list = try object(list.reference()) }
            stack.append(contentsOf: try list.references().reversed())
        }
        guard ordered.count == pageCount else { throw error }
        self.pages = ordered
    }

    mutating func setBookmarks(_ entries: [HanlinApplePDFBookmark], document: PDFDocument) throws {
        var fields = try dictionary(catalog)
        if entries.isEmpty { fields.removeValue(forKey: "Outlines") }
        else {
            let root = try allocate()
            // Allocate siblings together to form their doubly linked lists; process
            // descendants in reverse order to calculate the signed open counts.
            struct Level {
                let entries: [HanlinApplePDFBookmark]
                let ids: [Ref]
                let parent: Ref
                let open: Bool
            }
            var nodes: [Ref: Fields] = [root: ["Type": Data("/Outlines".utf8)]]
            var pending = [Level(entries: entries, ids: try entries.map { _ in try allocate() }, parent: root, open: true)]
            var levels: [Level] = []
            while let level = pending.popLast() {
                try Task.checkCancellation()
                levels.append(level)
                for (i, entry) in level.entries.enumerated() {
                    let id = level.ids[i]
                    let title = entry.title.utf16.map { String(format: "%04X", $0) }.joined()
                    var node: Fields = ["Title": Data("<FEFF\(title)>".utf8), "Parent": Data(level.parent.text.utf8)]
                    if i > 0 { node["Prev"] = Data(level.ids[i - 1].text.utf8) }
                    if i + 1 < level.ids.count { node["Next"] = Data(level.ids[i + 1].text.utf8) }
                    if let page = entry.pageNumber {
                        node["Dest"] = try destination(page: page, x: entry.x, y: entry.y, document: document)
                    }
                    nodes[id] = node
                    if !entry.children.isEmpty {
                        pending.append(Level(entries: entry.children, ids: try entry.children.map { _ in try allocate() },
                                             parent: id, open: entry.isOpen))
                    }
                }
            }
            var counts: [Ref: Int] = [:]
            for level in levels.reversed() {
                let visible = level.ids.reduce(level.ids.count) { $0 + (counts[$1] ?? 0) }
                counts[level.parent] = level.open ? visible : 0
                nodes[level.parent]?["First"] = Data(level.ids[0].text.utf8)
                nodes[level.parent]?["Last"] = Data(level.ids[level.ids.count - 1].text.utf8)
                nodes[level.parent]?["Count"] = Data(String(level.open ? visible : -visible).utf8)
            }
            for (id, node) in nodes { edits[id] = Self.encode(node) }
            fields["Outlines"] = Data(root.text.utf8)
        }
        edits[catalog] = Self.encode(fields)
    }

    mutating func setLink(_ target: HanlinApplePDFAnnotationReference, to value: HanlinApplePDFDestination,
                          document: PDFDocument) throws {
        let id = try annotation(target)
        var fields = try dictionary(id)
        let dest = try destination(page: value.pageNumber, x: value.x, y: value.y, document: document)
        if fields["Subtype"] == Data("/Widget".utf8) {
            fields["A"] = Data("<< /S /GoTo /D ".utf8) + dest + Data(" >>".utf8)
            fields.removeValue(forKey: "Dest")
        } else {
            guard fields["Subtype"] == Data("/Link".utf8) else { throw Failure.outputEncodingFailed }
            fields["Dest"] = dest; fields.removeValue(forKey: "A")
        }
        edits[id] = Self.encode(fields)
    }

    private func annotation(_ target: HanlinApplePDFAnnotationReference) throws -> Ref {
        guard pages.indices.contains(target.pageNumber - 1),
              let annotations = try dictionary(pages[target.pageNumber - 1])["Annots"] else { throw Failure.outputEncodingFailed }
        var array = Cursor(annotations)
        if !array.atArray { array = try object(array.reference()) }
        let ids = try array.references()
        guard ids.indices.contains(target.annotationIndex - 1) else { throw Failure.outputEncodingFailed }
        return ids[target.annotationIndex - 1]
    }

    mutating func setButton(_ field: HanlinApplePDFFormField, creating: Bool) throws {
        let id = try annotation(field.reference)
        var fields = try dictionary(id)
        guard fields["Subtype"] == Data("/Widget".utf8), let name = field.buttonOnValue, !name.isEmpty else {
            throw Failure.outputEncodingFailed
        }
        // A button's V and AS are PDF names. Its N appearance dictionary uses
        // the same on-state name even when the current state is Off.
        let encoded = name.utf8.map { byte -> String in
            if (33...126).contains(byte), !Array("()<>[]{}/%#".utf8).contains(byte) { return String(UnicodeScalar(byte)) }
            return String(format: "#%02X", byte)
        }.joined()
        if creating {
            guard let appearance = fields["AP"] else { throw Failure.outputEncodingFailed }
            var ap = Cursor(appearance)
            if ap.current != 60 { ap = try object(ap.reference()) }
            var states = try ap.dictionary()
            guard let off = states["N"] else { throw Failure.outputEncodingFailed }
            var existing = Cursor(off)
            let offRef = try existing.reference()
            let on = try allocate()
            let width = field.bounds.width, height = field.bounds.height
            let side = min(width, height), x = (width - side) / 2, y = (height - side) / 2
            let shape = field.controlType == "radioButton"
                ? "0.76 0.50 m 0.76 0.64 0.64 0.76 0.50 0.76 c 0.36 0.76 0.24 0.64 0.24 0.50 c 0.24 0.36 0.36 0.24 0.50 0.24 c 0.64 0.24 0.76 0.36 0.76 0.50 c f"
                : "0.085 w 1 J 1 j 0.17 0.51 m 0.39 0.28 l 0.83 0.74 l S"
            let paint = "q /Base Do Q q \(side) 0 0 \(side) \(x) \(y) cm 0 g 0 G \(shape) Q"
            let stream = "<< /Type /XObject /Subtype /Form /BBox [0 0 \(width) \(height)] /Resources << /XObject << /Base \(offRef.text) >> >> /Length \(paint.utf8.count) >>\nstream\n\(paint)\nendstream"
            edits[on] = Data(stream.utf8)
            states["N"] = Data("<< /Off \(offRef.text) /\(encoded) \(on.text) >>".utf8)
            fields["AP"] = Self.encode(states)
        }
        let state = Data((field.buttonState == "on" ? "/" + encoded : "/Off").utf8)
        fields["AS"] = state
        if fields["T"] == nil, let parent = fields["Parent"] {
            var parentValue = Cursor(parent)
            let owner = try parentValue.reference()
            var group = try dictionary(owner)
            group["V"] = state
            edits[owner] = Self.encode(group)
            fields.removeValue(forKey: "V")
        } else { fields["V"] = state }
        edits[id] = Self.encode(fields)
    }

    mutating func setMultipleSelection(_ field: HanlinApplePDFFormField) throws {
        let id = try annotation(field.reference)
        var fields = try dictionary(id)
        guard let values = field.selectedValues, values.count > 1 else { throw Failure.outputEncodingFailed }
        let strings = values.map { text in "<FEFF" + text.utf16.map { String(format: "%04X", $0) }.joined() + ">" }
        let array = Data(("[ " + strings.joined(separator: " ") + " ]").utf8)
        if fields["T"] == nil, let parent = fields["Parent"] {
            var reference = Cursor(parent)
            let owner = try reference.reference()
            var group = try dictionary(owner)
            group["V"] = array
            edits[owner] = Self.encode(group)
            fields.removeValue(forKey: "V")
        } else { fields["V"] = array }
        edits[id] = Self.encode(fields)
    }

    private func destination(page: Int, x: Double?, y: Double?, document: PDFDocument) throws -> Data {
        guard page > 0, pages.indices.contains(page - 1), let native = document.page(at: page - 1) else {
            throw Failure.outputEncodingFailed
        }
        let box = native.bounds(for: .cropBox)
        let x = NSDecimalNumber(value: x ?? box.minX).stringValue
        let y = NSDecimalNumber(value: y ?? box.maxY).stringValue
        return Data("[\(pages[page - 1].text) /XYZ \(x) \(y) null]".utf8)
    }

    func finish() throws -> Data {
        guard !edits.isEmpty else { return original }
        var output = original
        output.append(10)
        var table = Data("xref\n".utf8)
        for ref in edits.keys.sorted(by: { $0.number < $1.number }) {
            try Task.checkCancellation()
            guard output.count < 10_000_000_000, ref.generation <= 65535 else { throw Failure.outputEncodingFailed }
            table.append(Data("\(ref.number) 1\n".utf8))
            table.append(Data(String(format: "%010lld %05lld n \n", Int64(output.count), Int64(ref.generation)).utf8))
            output.append(Data("\(ref.number) \(ref.generation) obj\n".utf8))
            output.append(edits[ref]!)
            output.append(Data("\nendobj\n".utf8))
        }
        let start = output.count
        output.append(table)
        var fields = trailer
        fields["Prev"] = Data(String(previous).utf8); fields["Size"] = Data(String(next).utf8)
        output.append(Data("trailer\n".utf8)); output.append(Self.encode(fields))
        output.append(Data("\nstartxref\n\(start)\n%%EOF\n".utf8))
        return output
    }

    private func object(_ ref: Ref) throws -> Cursor {
        guard let at = offsets[ref] else { throw Failure.outputEncodingFailed }
        return try Cursor.object(original, at: at, ref: ref)
    }
    private func dictionary(_ ref: Ref) throws -> Fields {
        if let data = edits[ref] {
            var cursor = Cursor(data)
            return try cursor.dictionary()
        }
        var cursor = try object(ref)
        return try cursor.dictionary()
    }
    private mutating func allocate() throws -> Ref {
        guard next < Int.max else { throw Failure.outputEncodingFailed }
        defer { next += 1 }
        return Ref(number: next, generation: 0)
    }
    private static func encode(_ fields: Fields) -> Data {
        var result = Data("<< ".utf8)
        for key in fields.keys.sorted() {
            result.append(Data("/\(key) ".utf8)); result.append(fields[key]!); result.append(10)
        }
        result.append(Data(">>".utf8)); return result
    }

    private struct Cursor {
        let data: Data
        var offset: Int
        init(_ data: Data, at offset: Int = 0) { self.data = data; self.offset = offset }
        var current: UInt8? { data.indices.contains(offset) ? data[offset] : nil }
        var atArray: Bool { current == 91 }
        private static func white(_ c: UInt8) -> Bool { [0, 9, 10, 12, 13, 32].contains(c) }
        private static func delimiter(_ c: UInt8) -> Bool { white(c) || [40,41,60,62,91,93,47,37].contains(c) }
        mutating func skip() {
            while let c = current {
                if Self.white(c) { offset += 1 }
                else if c == 37 { while let c = current, c != 10 && c != 13 { offset += 1 } }
                else { return }
            }
        }
        mutating func word() throws -> String {
            skip(); let begin = offset
            while let c = current, !Self.delimiter(c) { offset += 1 }
            guard offset > begin, let s = String(data: data[begin..<offset], encoding: .ascii) else { throw Failure.outputEncodingFailed }
            return s
        }
        mutating func integer() throws -> Int {
            let token = try word()
            guard let n = Int(token), n >= 0 else { throw Failure.outputEncodingFailed }
            return n
        }
        mutating func reference() throws -> Ref {
            let r = try Ref(number: integer(), generation: integer())
            guard try word() == "R" else { throw Failure.outputEncodingFailed }
            return r
        }
        static func object(_ data: Data, at offset: Int, ref: Ref) throws -> Cursor {
            var c = Cursor(data, at: offset)
            guard try c.integer() == ref.number, try c.integer() == ref.generation, try c.word() == "obj" else { throw Failure.outputEncodingFailed }
            c.skip(); return c
        }
        mutating func references() throws -> [Ref] {
            skip(); guard current == 91 else { throw Failure.outputEncodingFailed }
            offset += 1; skip()
            var refs: [Ref] = []
            while current != 93 { refs.append(try reference()); skip() }
            offset += 1; return refs
        }
        mutating func dictionary() throws -> Fields {
            skip(); guard current == 60 else { throw Failure.outputEncodingFailed }; offset += 1
            guard current == 60 else { throw Failure.outputEncodingFailed }; offset += 1
            var result: Fields = [:]
            skip()
            while current == 47 {
                offset += 1
                let name = try word()
                guard !name.contains("#"), result[name] == nil else { throw Failure.outputEncodingFailed }
                skip(); let begin = offset
                try consume(depth: 0)
                result[name] = data.subdata(in: begin..<offset)
                skip()
            }
            guard current == 62 else { throw Failure.outputEncodingFailed }; offset += 1
            guard current == 62 else { throw Failure.outputEncodingFailed }; offset += 1
            return result
        }
        mutating func consume(depth: Int) throws {
            guard depth < 128, let c = current else { throw Failure.outputEncodingFailed }
            offset += 1
            switch c {
            case 40:
                var nesting = 1
                while let b = current {
                    offset += 1
                    if b == 92 { guard current != nil else { break }; offset += 1 }
                    else if b == 40 { nesting += 1 }
                    else if b == 41 { nesting -= 1; if nesting == 0 { return } }
                }
                throw Failure.outputEncodingFailed
            case 60 where current != 60:
                while let b = current { offset += 1; if b == 62 { return } }
                throw Failure.outputEncodingFailed
            case 91, 60:
                if c == 60 { offset += 1 }
                let closer: UInt8 = c == 91 ? 93 : 62
                skip()
                while current != closer { try consume(depth: depth + 1); skip() }
                offset += 1
                if c == 60 {
                    guard current == 62 else { throw Failure.outputEncodingFailed }
                    offset += 1
                }
            case 47:
                while let b = current, !Self.delimiter(b) { offset += 1 }
            case 93, 41, 62: throw Failure.outputEncodingFailed
            default:
                offset -= 1
                let token = try word()
                if Int(token) != nil {
                    var candidate = self
                    if (try? candidate.integer()) != nil, (try? candidate.word()) == "R" { self = candidate }
                }
            }
        }
    }
}
#endif
