// GENERATED from iTorahShortcutsKit/HostIntegration/Pickers.swift.template
import AppIntents
import Foundation
import iTorahShortcutsActions

// AppEntity metadata must be generated in the consuming host module.
struct iTorahRichItem: AppEntity, Sendable {
    static let typeDisplayRepresentation:TypeDisplayRepresentation = "iTorah Rich Item"
    static let defaultQuery = iTorahRichItemQuery()
    let id:String
    @Property(title:"Original ID") var originalID:String
    @Property(title:"Title") var name:String
    @Property(title:"Subtitle") var subtitle:String
    @Property(title:"Category") var category:String
    @Property(title:"Source") var source:String
    @Property(title:"Details") var details:String
    @Property(title:"Tags") var tags:String
    @Property(title:"JSON") var json:String
    let thumbnail:Data?
    init(id:String,record:NativePickerRecord) {
        self.id=id;thumbnail=record.iconPNG;originalID=record.originalID;name=record.title;subtitle=record.subtitle
        category=record.category;source=record.source;details=record.details;tags=record.tags;json=record.json
    }
    var displayRepresentation:DisplayRepresentation {
        .init(title:"\(name)",subtitle:"\(subtitle)",image:thumbnail.map{.init(data:$0,isTemplate:false,displayStyle:.default)} ?? .init(systemName:"doc.richtext"))
    }
}
struct iTorahRichItemQuery:EntityStringQuery {
    func entities(for identifiers:[String]) async throws -> [iTorahRichItem] {
        let catalog = try NativePickerCatalog.resolve(identifiers)
        let transient = PickerEngine.resolve(identifiers).filter{$0.1.kind == .richObject}
        var byID:[String:NativePickerRecord] = [:]
        for (id,record) in catalog+transient { byID[id]=record }
        return identifiers.compactMap { id in byID[id].map{iTorahRichItem(id:id,record:$0)} }
    }
    func suggestedEntities() async throws -> [iTorahRichItem] {
        try NativePickerCatalog.records().prefix(7).map{iTorahRichItem(id:NativePickerCatalog.identifier($0),record:$0)}
    }
    func entities(matching string:String) async throws -> [iTorahRichItem] {
        try PickerEngine.matching(NativePickerCatalog.records(),query:string).prefix(80).map{iTorahRichItem(id:NativePickerCatalog.identifier($0),record:$0)}
    }
}
struct iTorahMenuItem:AppEntity, Sendable {
    static let typeDisplayRepresentation:TypeDisplayRepresentation = "iTorah Menu Item"
    static let defaultQuery = iTorahMenuItemQuery()
    let id:String
    @Property(title:"Original ID") var originalID:String
    @Property(title:"Title") var name:String
    @Property(title:"Subtitle") var subtitle:String
    @Property(title:"JSON") var json:String
    let thumbnail:Data?
    init(id:String,record:NativePickerRecord) {
        self.id=id;thumbnail=record.iconPNG;originalID=record.originalID;name=record.title;subtitle=record.subtitle;json=record.json
    }
    var displayRepresentation:DisplayRepresentation {
        .init(title:"\(name)",subtitle:"\(subtitle)",image:thumbnail.map{.init(data:$0,isTemplate:false,displayStyle:.default)} ?? .init(systemName:"square.grid.2x2.fill"))
    }
}
struct iTorahMenuItemQuery:EntityQuery {
    func entities(for identifiers:[String]) async throws -> [iTorahMenuItem] {
        PickerEngine.resolve(identifiers).filter{$0.1.kind == .menu || $0.1.kind == .vcard}.map{iTorahMenuItem(id:$0.0,record:$0.1)}
    }
    func suggestedEntities() async throws -> [iTorahMenuItem] { [] }
}
@UnionValue
enum iTorahUnifiedPickerValue {
    case rich(iTorahRichItem)
    case contact(IntentPerson)
    case menu(iTorahMenuItem)
    static let typeDisplayRepresentation:TypeDisplayRepresentation = "iTorah Native Item"
    static let caseDisplayRepresentations:[Cases:DisplayRepresentation] = [.rich:"Rich Item",.contact:"Contact",.menu:"Menu Item"]
}
@UnionValue
enum iTorahMixedMenuValue {
    case rich(iTorahMenuItem)
    case vcard(IntentFile)
    static let typeDisplayRepresentation:TypeDisplayRepresentation = "iTorah Menu Entry"
    static let caseDisplayRepresentations:[Cases:DisplayRepresentation] = [.rich:"Rich Menu Item",.vcard:"vCard File"]
}
enum iTorahPickerBindings {
    static func unified(_ json:String) async throws -> (UUID,[NativePickerRecord],[iTorahUnifiedPickerValue]) {
        let records = try await PickerEngine.unified(json)
        let session = try PickerEngine.save(records)
        let items:[iTorahUnifiedPickerValue] = records.enumerated().map{ index,record in
            let id = "\(session.uuidString):\(index)"
            switch record.kind {
            case .richObject:return .rich(iTorahRichItem(id:id,record:record))
            case .contact:return .contact(PickerEngine.person(record,id:id))
            case .menu,.vcard:return .menu(iTorahMenuItem(id:id,record:record))
            }
        }
        return (session,records,items)
    }
    static func matches(_ value:iTorahUnifiedPickerValue,session:UUID,records:[NativePickerRecord]) -> Bool {
        let id:String;let kind:NativePickerRecord.Kind
        switch value {
        case let .rich(e):id=e.id;kind = .richObject
        case let .menu(e):id=e.id;kind = .menu
        case let .contact(p):
            guard case let .applicationDefined(value)=p.identifier else{return false}
            id=value;kind = .contact
        }
        let parts=id.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count==2,UUID(uuidString:String(parts[0]))==session,
              let i=Int(parts[1]),id=="\(session.uuidString):\(i)",records.indices.contains(i) else{return false}
        return records[i].kind==kind
    }
}
struct iTorahShowMixedMenuIntent:AppIntent {
    static let title:LocalizedStringResource = "Show Mixed Menu"
    static let description = IntentDescription("Choose an item from caller-provided JSON and return the exact selected JSON.")
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Menu JSON") var json:String
    @Parameter(title:"Selected Item") var selectedItem:iTorahMenuItem?
    static var parameterSummary:some ParameterSummary { Summary("Show menu from \(\.$json)") }
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let records=try await PickerEngine.mixed(json)
        let session=try PickerEngine.save(records)
        let values=records.enumerated().map{iTorahMenuItem(id:"\(session.uuidString):\($0.offset)",record:$0.element)}
        let selection=try await $selectedItem.requestDisambiguation(among:values,dialog:"Choose an item")
        guard let i=values.firstIndex(where:{$0.id==selection.id}) else{throw ActionKitError.invalidIdentifier}
        return .result(value:records[i].json)
    }
}
struct iTorahCreateMixedMenuIntent:AppIntent {
    static let title:LocalizedStringResource = "Create Mixed Menu Items"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Menu JSON") var json:String
    static var parameterSummary:some ParameterSummary { Summary("Create menu items from \(\.$json)") }
    func perform() async throws -> some IntentResult & ReturnsValue<[iTorahMixedMenuValue]> {
        let records=try await PickerEngine.mixed(json)
        let session=try PickerEngine.save(records)
        let values:[iTorahMixedMenuValue]=records.enumerated().map{ i,record in
            if record.kind == .vcard {return .vcard(PickerEngine.vCard(record))}
            return .rich(iTorahMenuItem(id:"\(session.uuidString):\(i)",record:record))
        }
        return .result(value:values)
    }
}
struct iTorahCreateUnifiedItemsIntent:AppIntent {
    static let title:LocalizedStringResource = "Create Unified Native Items"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Items JSON") var json:String
    static var parameterSummary:some ParameterSummary { Summary("Create native items from \(\.$json)") }
    func perform() async throws -> some IntentResult & ReturnsValue<[iTorahUnifiedPickerValue]> {
        let (_,_,values)=try await iTorahPickerBindings.unified(json)
        return .result(value:values)
    }
}
struct iTorahUnifiedPickerIntent:AppIntent {
    static let title:LocalizedStringResource = "Unified JSON Picker"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Items JSON") var json:String
    @Parameter(title:"Selected Item") var selectedItem:iTorahUnifiedPickerValue?
    static var parameterSummary:some ParameterSummary { Summary("Choose native item from \(\.$json)") }
    func perform() async throws -> some IntentResult & ReturnsValue<iTorahUnifiedPickerValue> {
        let (session,records,values)=try await iTorahPickerBindings.unified(json)
        let selection=try await $selectedItem.requestDisambiguation(among:values,dialog:"Choose an item")
        guard iTorahPickerBindings.matches(selection,session:session,records:records) else{throw ActionKitError.invalidIdentifier}
        return .result(value:selection)
    }
}
struct iTorahSelectRichItemIntent:AppIntent {
    static let title:LocalizedStringResource = "Searchable Rich Objects"
    static let supportedModes:IntentModes = .background
    @Parameter(title:"Rich Item",requestValueDialog:"Choose an item") var item:iTorahRichItem
    static var parameterSummary:some ParameterSummary { Summary("Choose \(\.$item)") }
    func perform() async throws -> some IntentResult & ReturnsValue<iTorahRichItem> {
        guard let fresh = try await iTorahRichItemQuery().entities(for:[item.id]).first else {throw ActionKitError.missingRecord}
        return .result(value:fresh)
    }
}
