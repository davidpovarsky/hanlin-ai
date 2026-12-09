// GENERATED from iTorahShortcutsKit/HostIntegration/HostBindings.swift.template.
// Compile this file into the APPLICATION target, not the package module.
import Foundation
import AppIntents
import GeoToolbox
import iTorahShortcutsKit

public enum iTorahHostBridge {
    public static func submit(_ draft:BridgeSubmission,files:[IntentFile]=[]) async throws -> BridgeRequest {
        try await iTorahBridge.shared.submit(draft,files:files) { id in
            EntityIdentifier(for:TriggerRequestEntity.self,identifier:id)
        }
    }
}


public struct iTorahObjectEntity:AppEntity {
    public static let typeDisplayRepresentation:TypeDisplayRepresentation="iTorah Object"
    public static let defaultQuery=iTorahObjectQuery()
    public let id:String
    @Property(title:"Object ID") public var objectID:String
    @Property(title:"Kind") public var kind:String
    @Property(title:"Title") public var name:String
    @Property(title:"Notes") public var notes:String
    @Property(title:"Parent ID") public var parentID:String?
    @Property(title:"JSON") public var json:String?
    @Property(title:"Due or start date") public var due:Date?
    @Property(title:"End date") public var end:Date?
    @Property(title:"Email") public var email:String?
    @Property(title:"Latitude") public var latitude:Double?
    @Property(title:"Longitude") public var longitude:Double?
    @Property(title:"Completed") public var completed:Bool?
    public var displayRepresentation:DisplayRepresentation { DisplayRepresentation(title:"\(name)",subtitle:"\(kind)") }
    public init(requestID:String,side:String,object:BridgeObject) {
        id=requestID+"#"+side+"#"+object.id
        objectID=object.id;kind=object.kind;name=object.title;notes=object.notes;parentID=object.parentID;json=object.json;due=object.due;end=object.end;email=object.email;latitude=object.latitude;longitude=object.longitude;completed=object.completed
    }
    internal var parts:(String,String,String)? {
        let p=id.split(separator:"#",omittingEmptySubsequences:false)
        guard p.count==3,["input","result"].contains(String(p[1])) else{return nil}
        return (String(p[0]),String(p[1]),String(p[2]))
    }
    @DeferredProperty(title:"Children") public var children:[iTorahObjectEntity] {
        get async throws {
            guard let (requestID,side,objectID)=parts else{throw BridgeFailure.invalidRequest}
            let row=try await iTorahBridge.shared.request(requestID)
            let payload=side=="result" ? row.result:row.payload
            return (payload?.objects ?? []).filter{$0.parentID==objectID}.map{iTorahObjectEntity(requestID:requestID,side:side,object:$0)}
        }
    }
}
public struct iTorahObjectQuery:EntityQuery {
    public init(){}
    public func entities(for identifiers:[String])async throws->[iTorahObjectEntity] {
        var values:[iTorahObjectEntity]=[]
        for id in identifiers {
            let parts=id.split(separator:"#",omittingEmptySubsequences:false)
            guard parts.count==3,["input","result"].contains(String(parts[1])) else{continue}
            guard let row=try? await iTorahBridge.shared.request(String(parts[0])) else{continue}
            let payload=parts[1]=="result" ? row.result:row.payload
            if let object=payload?.objects.first(where:{$0.id==String(parts[2])}) {
                values.append(.init(requestID:row.id,side:String(parts[1]),object:object))
            }
        }
        return values
    }
    public func suggestedEntities()async throws->[iTorahObjectEntity]{[]}
}

@UnionValue
public enum BridgeShortcutValue: Sendable {
    case request(TriggerRequestEntity)
    case text(String)
    case richText(AttributedString)
    case integer(Int)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)
    case duration(Duration)
    case urls([URL])
    case contacts([IntentPerson])
    case locations([PlaceDescriptor])
    case files([IntentFile])
    case objects([iTorahObjectEntity])
    public static let typeDisplayRepresentation:TypeDisplayRepresentation="Shortcut input"
    public static let caseDisplayRepresentations:[Cases:DisplayRepresentation]=[
        .request:"Entire request",.text:"Text",.richText:"Rich text",.integer:"Integer",.decimal:"Decimal",.boolean:"Boolean",.date:"Date",.duration:"Duration",.urls:"URLs",.contacts:"Contacts",.locations:"Locations",.files:"All files",.objects:"Objects"
    ]
}


public struct TriggerRequestEntity:AppEntity {
    public static let typeDisplayRepresentation:TypeDisplayRepresentation="iTorah Request"
    public static let defaultQuery=TriggerRequestQuery()
    public let id:String
    @Property(title:"Request ID") public var requestID:String
    @Property(title:"Source App") public var sourceApp:String
    @Property(title:"Protocol version") public var protocolVersion:Int
    @Property(title:"Agent") public var agent:String?
    @Property(title:"Action") public var action:String
    @Property(title:"Title") public var title:String
    @Property(title:"Description") public var detail:String
    @Property(title:"Created at") public var created:Date
    @Property(title:"Due at") public var due:Date
    @Property(title:"Expires at") public var expiry:Date
    @Property(title:"Status") public var status:String
    @Property(title:"Notification cleanup") public var cleanup:String
    @Property(title:"Error") public var error:String?
    @Property(title:"File count") public var fileCount:Int
    @Property(title:"Object count") public var objectCount:Int
    @Property(title:"Target shortcut name") public var shortcutName:String?
    @Property(title:"Shortcut input type") public var shortcutInputKind:BridgeShortcutInputKind?
    @Property(title:"Has shortcut target") public var hasShortcutTarget:Bool
    // Non-persistent, non-notification sentinel for Send / explicit-ID recovery.
    // It never corresponds to a stored request and cannot acknowledge anything.
    public static let unboundID = "itorah.bridge.unbound.v1"
    public static var unbound: Self { Self(unboundID:unboundID) }
    private init(unboundID:String) {
        id=unboundID;requestID=unboundID;sourceApp=Bundle.main.bundleIdentifier ?? "";protocolVersion=1;agent=nil
        action=String(localized:"New request / explicit ID")
        title=action;detail="";created=Date(timeIntervalSince1970:0);due=created;expiry=created;status="unbound";cleanup="not applicable";error=nil
        fileCount=0;objectCount=0;shortcutName=nil;shortcutInputKind=nil;hasShortcutTarget=false;durationSeconds=nil;dateValue=nil;boolean=nil;decimal=nil;integer=nil
    }
    public init(_ row:BridgeRequest) {
        id=row.id;requestID=row.id;sourceApp=row.sourceApp;protocolVersion=row.protocolVersion;agent=row.agent
        action=row.action;title=row.title;detail=row.body;created=row.createdAt;due=row.dueAt;expiry=row.expiresAt;status=row.status;cleanup=row.cleanup;error=row.error
        fileCount=row.files.count;objectCount=row.payload.objects.count;shortcutName=row.shortcutRoute?.name;shortcutInputKind=row.shortcutRoute?.input;hasShortcutTarget=row.shortcutRoute != nil;durationSeconds=row.payload.durationSeconds;dateValue=row.payload.date;boolean=row.payload.boolean;decimal=row.payload.decimal;integer=row.payload.integer
    }
    public var displayRepresentation:DisplayRepresentation {
        if id==Self.unboundID {return DisplayRepresentation(title:"\(action)")}
        return DisplayRepresentation(title:"\(action)",subtitle:"\(iTorahBridge.reference(id))")
    }
    private func data()async throws->BridgePayload {try await iTorahBridge.shared.request(id).payload}
    @DeferredProperty(title:"Text") public var text: String? { get async throws { let p=try await data();return p.text } }
    @DeferredProperty(title:"Rich Text") public var richText: AttributedString? { get async throws { let p=try await data();return p.richText } }
    @DeferredProperty(title:"JSON / Dictionary") public var json: String? { get async throws { let p=try await data();return p.json } }
    @Property(title:"Integer") public var integer:Int?
    @Property(title:"Decimal") public var decimal:Double?
    @Property(title:"Boolean") public var boolean:Bool?
    @Property(title:"Date") public var dateValue:Date?
    @DeferredProperty(title:"Duration") public var duration: Duration? { get async throws { let p=try await data();return p.durationSeconds.map { Duration.seconds($0) } } }
    @Property(title:"Duration seconds") public var durationSeconds:Double?
    @DeferredProperty(title:"URLs") public var urls: [URL] { get async throws { let p=try await data();return p.urls } }
    @DeferredProperty(title:"Contacts") public var contacts: [IntentPerson] { get async throws { let p=try await data();return p.contacts } }
    @DeferredProperty(title:"Locations") public var locations: [PlaceDescriptor] { get async throws { let p=try await data();return p.locations } }
    @DeferredProperty(title:"All Files") public var files: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:false) } }
    @DeferredProperty(title:"Images") public var images: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:false,kind:.image) } }
    @DeferredProperty(title:"Documents") public var documents: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:false,excludeMedia:true) } }
    @DeferredProperty(title:"Audio") public var audio: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:false,kind:.audio) } }
    @DeferredProperty(title:"Video") public var video: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:false,kind:.movie) } }
    @DeferredProperty(title:"Objects") public var objects: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{_ in true}.map{iTorahObjectEntity(requestID:requestID,side:"input",object:$0)} } }
    @DeferredProperty(title:"Tasks") public var tasks: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{$0.kind == "task"}.map{iTorahObjectEntity(requestID:requestID,side:"input",object:$0)} } }
    @DeferredProperty(title:"Events") public var events: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{$0.kind == "event"}.map{iTorahObjectEntity(requestID:requestID,side:"input",object:$0)} } }
    @DeferredProperty(title:"Nested objects") public var nestedObjects: [iTorahObjectEntity] { get async throws { let p=try await data();let parents=Set(p.objects.compactMap(\.parentID));return p.objects.filter{parents.contains($0.id)}.map{iTorahObjectEntity(requestID:requestID,side:"input",object:$0)} } }
    @DeferredProperty(title:"Object collection") public var objectCollection:EntityCollection<iTorahObjectEntity> { get async throws { EntityCollection(entities:try await objects) } }

    @DeferredProperty(title:"Shortcut input") public var shortcutInput:BridgeShortcutValue? {
        get async throws {
            let row=try await iTorahBridge.shared.request(id)
            guard let route=row.shortcutRoute else{return nil}
            switch route.input {
            case .none:return nil
            case .request:return .request(TriggerRequestEntity(row))
            case .text:return row.payload.text.map{.text($0)}
            case .richText:return row.payload.richText.map{.richText($0)}
            case .json:return row.payload.json.map{.text($0)}
            case .integer:return row.payload.integer.map{.integer($0)}
            case .decimal:return row.payload.decimal.map{.decimal($0)}
            case .boolean:return row.payload.boolean.map{.boolean($0)}
            case .date:return row.payload.date.map{.date($0)}
            case .duration:return row.payload.durationSeconds.map{.duration(.seconds($0))}
            case .urls:return .urls(row.payload.urls)
            case .contacts:return .contacts(row.payload.contacts)
            case .locations:return .locations(row.payload.locations)
            case .files:return .files(try await files)
            case .images:return .files(try await images)
            case .documents:return .files(try await documents)
            case .audio:return .files(try await audio)
            case .video:return .files(try await video)
            case .objects:return .objects(try await objects)
            case .tasks:return .objects(try await tasks)
            case .events:return .objects(try await events)
            case .nestedObjects:return .objects(try await nestedObjects)
            }
        }
    }


    @DeferredProperty(title:"Result") public var result:iTorahResultEntity? {
        get async throws {let row=try await iTorahBridge.shared.request(id);return row.result == nil ? nil:iTorahResultEntity(row)}
    }
    @DeferredProperty(title:"Result text") public var resultText:String? {get async throws{try await iTorahBridge.shared.request(id).result?.text}}
    @DeferredProperty(title:"Result JSON") public var resultJSON:String? {get async throws{try await iTorahBridge.shared.request(id).result?.json}}
    @DeferredProperty(title:"Returned files") public var returnedFiles:[IntentFile] {get async throws{try await iTorahBridge.shared.files(id:id,result:true)}}
}
public struct TriggerRequestQuery:EntityQuery {
    public init(){}
    public func entities(for identifiers:[String])async throws->[TriggerRequestEntity] {
        await iTorahBridge.shared.recordDiagnostic("HOST entity query identifiers="+identifiers.joined(separator:","))
        var rows:[TriggerRequestEntity]=[]
        for id in identifiers {
            if id==TriggerRequestEntity.unboundID {rows.append(.unbound);continue}
            if let row=try? await iTorahBridge.shared.request(id){rows.append(.init(row))}
        }
        await iTorahBridge.shared.recordDiagnostic("HOST entity query resolved="+rows.map(\.id).joined(separator:","))
        return rows
    }
    public func suggestedEntities()async throws->[TriggerRequestEntity] {
        // No automatic suggestion of a real request. Only deliberate exact binding
        // can receive or remove a notification.
        [.unbound]
    }
}
public struct iTorahResultEntity:AppEntity {
    public static let typeDisplayRepresentation:TypeDisplayRepresentation="iTorah Result"
    public static let defaultQuery=iTorahResultQuery()
    public let id:String
    @Property(title:"Request ID") public var requestID:String
    @Property(title:"File count") public var fileCount:Int
    @Property(title:"Completed at") public var completedAt:Date?
    public var displayRepresentation:DisplayRepresentation {DisplayRepresentation(title:"iTorah Result",subtitle:"\(iTorahBridge.reference(requestID))")}
    public init(_ row:BridgeRequest){id=row.id+"#result";requestID=row.id;fileCount=row.resultFiles.count;completedAt=row.finishedAt}
    private func data()async throws->BridgePayload {
        guard let result=try await iTorahBridge.shared.request(requestID).result else{throw BridgeFailure.invalidState}
        return result
    }
    @DeferredProperty(title:"Text") public var text: String? { get async throws { let p=try await data();return p.text } }
    @DeferredProperty(title:"Rich Text") public var richText: AttributedString? { get async throws { let p=try await data();return p.richText } }
    @DeferredProperty(title:"JSON / Dictionary") public var json: String? { get async throws { let p=try await data();return p.json } }
    @DeferredProperty(title:"Integer") public var integer: Int? { get async throws { let p=try await data();return p.integer } }
    @DeferredProperty(title:"Decimal") public var decimal: Double? { get async throws { let p=try await data();return p.decimal } }
    @DeferredProperty(title:"Boolean") public var boolean: Bool? { get async throws { let p=try await data();return p.boolean } }
    @DeferredProperty(title:"Date") public var dateValue: Date? { get async throws { let p=try await data();return p.date } }
    @DeferredProperty(title:"Duration") public var duration: Duration? { get async throws { let p=try await data();return p.durationSeconds.map { Duration.seconds($0) } } }
    @DeferredProperty(title:"Duration seconds") public var durationSeconds: Double? { get async throws { let p=try await data();return p.durationSeconds } }
    @DeferredProperty(title:"URLs") public var urls: [URL] { get async throws { let p=try await data();return p.urls } }
    @DeferredProperty(title:"Contacts") public var contacts: [IntentPerson] { get async throws { let p=try await data();return p.contacts } }
    @DeferredProperty(title:"Locations") public var locations: [PlaceDescriptor] { get async throws { let p=try await data();return p.locations } }
    @DeferredProperty(title:"All Files") public var files: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:true) } }
    @DeferredProperty(title:"Images") public var images: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:true,kind:.image) } }
    @DeferredProperty(title:"Documents") public var documents: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:true,excludeMedia:true) } }
    @DeferredProperty(title:"Audio") public var audio: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:true,kind:.audio) } }
    @DeferredProperty(title:"Video") public var video: [IntentFile] { get async throws { try await iTorahBridge.shared.files(id:requestID,result:true,kind:.movie) } }
    @DeferredProperty(title:"Objects") public var objects: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{_ in true}.map{iTorahObjectEntity(requestID:requestID,side:"result",object:$0)} } }
    @DeferredProperty(title:"Tasks") public var tasks: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{$0.kind == "task"}.map{iTorahObjectEntity(requestID:requestID,side:"result",object:$0)} } }
    @DeferredProperty(title:"Events") public var events: [iTorahObjectEntity] { get async throws { let p=try await data();return p.objects.filter{$0.kind == "event"}.map{iTorahObjectEntity(requestID:requestID,side:"result",object:$0)} } }
    @DeferredProperty(title:"Nested objects") public var nestedObjects: [iTorahObjectEntity] { get async throws { let p=try await data();let parents=Set(p.objects.compactMap(\.parentID));return p.objects.filter{parents.contains($0.id)}.map{iTorahObjectEntity(requestID:requestID,side:"result",object:$0)} } }
    @DeferredProperty(title:"Object collection") public var objectCollection:EntityCollection<iTorahObjectEntity> { get async throws { EntityCollection(entities:try await objects) } }
}
public struct iTorahResultQuery:EntityQuery {
    public init(){}
    public func entities(for identifiers:[String])async throws->[iTorahResultEntity] {
        var results:[iTorahResultEntity]=[]
        for id in identifiers where id.hasSuffix("#result") {
            if let row=try? await iTorahBridge.shared.request(String(id.dropLast(7))),row.result != nil {results.append(.init(row))}
        }
        return results
    }
    public func suggestedEntities()async throws->[iTorahResultEntity]{[]}
}




/// The only discoverable custom action shipped by this package. All modes have the same typed output.
public struct iTorahBridgeIntent:AppIntent {
    public static let title:LocalizedStringResource="iTorah Bridge"
    public static let description=IntentDescription("Receive, read, return results, send, fail, cancel or remove a local iTorah request. For notification automations, select Associated Content. The notification body is independent of the request. The returned request exposes typed data and lazy file properties.")
    public static let supportedModes:IntentModes=[.background]
    @Parameter(title:"Operation",default:.receive) public var operation:BridgeOperation
    @Parameter(title:"Request",inputConnectionBehavior:.connectToPreviousIntentResult) public var request:TriggerRequestEntity
    @Parameter(title:"Exact request ID (optional)",inputConnectionBehavior:.never) public var reference:String?
    @Parameter(title:"Remove notification",default:true) public var removeNotification:Bool
    @Parameter(title:"Action",default:"Shortcut request") public var action:String
    @Parameter(title:"Title",default:"iTorah Bridge") public var notificationTitle:String
    @Parameter(title:"Subtitle") public var notificationSubtitle:String?
    @Parameter(title:"Notification body") public var notificationBody:String?
    @Parameter(title:"Delivery",default:.silent) public var delivery:BridgeDelivery
    @Parameter(title:"Play sound",default:false) public var sound:Bool
    @Parameter(title:"Delay seconds",default:1) public var delay:Double
    @Parameter(title:"Agent name") public var agent:String?
    @Parameter(title:"Agent image") public var avatarImage:IntentFile?
    @Parameter(title:"Attach preview",default:false) public var preview:Bool
    @Parameter(title:"Target shortcut name",description:"Optional. Leave empty to use the sender's target.",inputConnectionBehavior:.never) public var shortcutName:String?
    @Parameter(title:"Shortcut input type",description:"Optional. Select which data from the request is forwarded. The default is the whole request.",inputConnectionBehavior:.never) public var shortcutInputKind:BridgeShortcutInputKind?
    @Parameter(title:"Text",inputConnectionBehavior:.never) public var text:String?
    @Parameter(title:"Rich text",inputConnectionBehavior:.never) public var richText:AttributedString?
    @Parameter(title:"JSON",inputConnectionBehavior:.never) public var json:String?
    @Parameter(title:"Integer",inputConnectionBehavior:.never) public var integer:Int?
    @Parameter(title:"Decimal",inputConnectionBehavior:.never) public var decimal:Double?
    @Parameter(title:"Boolean",inputConnectionBehavior:.never) public var boolean:Bool?
    @Parameter(title:"Date",inputConnectionBehavior:.never) public var dateValue:Date?
    @Parameter(title:"Duration",inputConnectionBehavior:.never) public var duration:Duration?
    @Parameter(title:"URLs",inputConnectionBehavior:.never) public var urls:[URL]?
    @Parameter(title:"Contacts",inputConnectionBehavior:.never) public var contacts:[IntentPerson]?
    @Parameter(title:"Locations",inputConnectionBehavior:.never) public var locations:[PlaceDescriptor]?
    @Parameter(title:"Objects",inputConnectionBehavior:.never) public var objects:[iTorahObjectEntity]?
    @Parameter(title:"Files",inputConnectionBehavior:.never) public var files:[IntentFile]?
    @Parameter(title:"Failure reason") public var reason:String?
    public init(){}
    public static var parameterSummary:some ParameterSummary {
        Switch(\.$operation) {
            Case(.receive) {
                Summary("\(\.$operation) \(\.$request)") { \.$removeNotification; \.$shortcutName; \.$shortcutInputKind }
            }
            Case(.read) {
                Summary("\(\.$operation) \(\.$request)") { \.$reference }
            }
            Case(.complete) {
                Summary("\(\.$operation) \(\.$request) with \(\.$text)") {
                    \.$reference; \.$files; \.$richText; \.$json; \.$integer; \.$decimal; \.$boolean; \.$dateValue; \.$duration; \.$urls; \.$contacts; \.$locations; \.$objects
                }
            }
            Case(.send) {
                Summary("\(\.$operation): \(\.$action)") {
                    \.$request; \.$notificationTitle; \.$notificationSubtitle; \.$notificationBody; \.$delivery; \.$sound; \.$delay; \.$agent; \.$avatarImage; \.$preview; \.$shortcutName; \.$shortcutInputKind
                    \.$text; \.$files; \.$richText; \.$json; \.$integer; \.$decimal; \.$boolean; \.$dateValue; \.$duration; \.$urls; \.$contacts; \.$locations; \.$objects
                }
            }
            Case(.fail) {
                Summary("\(\.$operation) \(\.$request): \(\.$reason)") { \.$reference }
            }
            Case(.cancel) {
                Summary("\(\.$operation) \(\.$request)") { \.$reference }
            }
            DefaultCase {
                Summary("\(\.$operation) \(\.$request)") { \.$reference }
            }
        }
    }
    private func selected()async throws->BridgeRequest {
        let bridge=iTorahBridge.shared
        let ref=operation == .receive ? "" : (reference ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        let actual = request.id != TriggerRequestEntity.unboundID
        await bridge.recordDiagnostic("HOST perform operation="+operation.rawValue+" requestID="+request.id+" explicitID="+String(!ref.isEmpty))
        if actual {
            let row=try await bridge.request(request.id)
            guard row.sourceApp==request.sourceApp else{throw BridgeFailure.invalidRequest}
            if !ref.isEmpty {
                let other=try await bridge.resolve(ref)
                guard other.id==row.id else{throw BridgeFailure.invalidInput}
            }
            await bridge.recordDiagnostic("Resolved native entity "+row.id)
            return row
        }
        // Compatibility/manual recovery only: a deliberate explicit ID with the
        // unbound sentinel. Never infer identity from notification text or timing.
        if !ref.isEmpty {
            let row=try await bridge.resolve(ref)
            await bridge.recordDiagnostic("Resolved explicit reference "+row.id)
            return row
        }
        await bridge.recordDiagnostic("Missing native entity; no notification removed")
        throw BridgeFailure.missingLinkedContent
    }
    private func envelope()async throws->BridgePayload {
        var p=BridgePayload();p.text=text;p.richText=richText;p.json=json;p.integer=integer;p.decimal=decimal;p.boolean=boolean;p.date=dateValue
        if let duration{let c=duration.components;p.durationSeconds=Double(c.seconds)+Double(c.attoseconds)/1e18}
        p.urls=urls ?? [];p.contacts=contacts ?? [];p.locations=locations ?? []
        let supplied=objects ?? []
        var ids:[String:String]=[:]
        for e in supplied {guard ids[e.id]==nil else{throw BridgeFailure.invalidPayload};ids[e.id]=UUID().uuidString}
        for e in supplied {
            guard let (requestID,side,objectID)=e.parts,let newID=ids[e.id] else{throw BridgeFailure.invalidRequest}
            let row=try await iTorahBridge.shared.request(requestID)
            let source=side=="result" ? row.result:row.payload
            guard var obj=source?.objects.first(where:{$0.id==objectID}) else{throw BridgeFailure.invalidRequest}
            obj.id=newID
            obj.parentID=obj.parentID.flatMap{ids[requestID+"#"+side+"#"+$0]}
            p.objects.append(obj)
        }
        try p.validate();return p
    }
    public func perform()async throws->some IntentResult & ReturnsValue<TriggerRequestEntity> {
        let b=iTorahBridge.shared
        let row:BridgeRequest
        switch operation {
        case .send:
            let payload=try await envelope()
            let avatar=agent.map{BridgeAvatar(name:$0,identifier:"itorah.agent."+$0,image:avatarImage?.data)}
            if avatarImage != nil && avatar==nil {throw BridgeFailure.invalidPayload}
            row=try await iTorahHostBridge.submit(.init(action:action,title:notificationTitle,subtitle:notificationSubtitle ?? "",body:notificationBody ?? "",agent:agent,delivery:delivery,sound:sound,delay:delay,avatar:avatar,allowOrdinaryFallback:false,shortcutRoute:try BridgeShortcutRoute.resolved(existing:nil,name:shortcutName,input:shortcutInputKind),attachPreview:preview,payload:payload),files:files ?? [])
        case .receive:
            row=try await b.receive(id:try await selected().id,remove:removeNotification,shortcutName:shortcutName,shortcutInputKind:shortcutInputKind)
        case .read:
            row=try await selected()
        case .complete:
            row=try await b.complete(id:try await selected().id,payload:try await envelope(),files:files ?? [])
        case .fail:
            row=try await b.fail(id:try await selected().id,reason:reason ?? "Shortcut reported failure")
        case .cancel:
            row=try await b.cancel(id:try await selected().id)
        case .remove:
            let id=try await selected().id
            try await b.removeNotification(id);row=try await b.request(id)
        }
        return .result(value:TriggerRequestEntity(row))
    }
}

