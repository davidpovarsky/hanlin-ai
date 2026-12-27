//
//  AutomaticSearchMigration.swift
//  AI_HLY
//
//  Created for Hanlin AI Automatic Web Search on 2026-10-21.
//

import Foundation
import SwiftData
import HanlinScriptExtensions

/// Manages database bootstrap, migration, and default provider selection for Automatic Web Search.
enum AutomaticSearchMigration {
    static let automaticKeyName = "AUTOMATIC_SEARCH_KEY"
    static let automaticCompany = "AUTOMATIC_KEYLESS"
    static let automaticDefaultURL = "https://api.you.com/v1/agents/search"
    
    /// Creates the standard preloaded SearchKeys model for the automatic provider.
    static func makeAutomaticSearchKey(isUsing: Bool = false) -> SearchKeys {
        return SearchKeys(
            name: automaticKeyName,
            company: automaticCompany,
            key: "",
            requestURL: automaticDefaultURL,
            price: 0.0,
            isUsing: isUsing,
            help: "https://you.com"
        )
    }
    
    private struct Choice: Hashable {
        let id: PersistentIdentifier
        let company: String?
        let name: String?
        let requestURL: String?
        let price: Double?
        let help: String
        let timestamp: Date
        let selected: Bool
        let reference: String?
        let configured: Bool

        init(_ row: SearchKeys) {
            id = row.persistentModelID
            company = row.company
            name = row.name
            requestURL = row.requestURL
            price = row.price
            help = row.help
            timestamp = row.timestamp
            selected = row.isUsing
            let value = row.key ?? ""
            reference = HanlinKeychainCredentialStore.isReference(value) ? value : nil
            configured = HanlinCredentialPresence(value) == .present
        }
    }

    // A request can independently confirm an empty key before the opening probe finishes.
    // Only the run that switched automatic off can supply that fallback.
    @MainActor
    private static var pending: [ObjectIdentifier: (run: UUID, choices: Set<Choice>)] = [:]

    @MainActor
    static func pendingAutomatic(for manual: SearchKeys?) -> SearchKeys? {
        guard let context = manual?.modelContext, let snapshot = pending[ObjectIdentifier(context.container)],
              let rows = unchangedRows(in: context, matching: snapshot.choices) else { return nil }
        return rows.first { $0.company == automaticCompany }
    }

    @MainActor
    private static func unchangedRows(in context: ModelContext, matching choices: Set<Choice>) -> [SearchKeys]? {
        // The UI context may still have the previous generation registered after an external save.
        guard !context.hasChanges else { return nil }
        let reader = ModelContext(context.container)
        let descriptor = FetchDescriptor<SearchKeys>()
        guard let stored = try? reader.fetch(descriptor), Set(stored.map(Choice.init)) == choices,
              let current = try? context.fetch(descriptor), Set(current.map(Choice.init)) == choices
        else { return nil }
        return current
    }

    @MainActor @discardableResult
    static func reconcileDefaultProvider(in context: ModelContext,
                                         read: HanlinCredentialProbe.Read? = nil) -> Task<Void, Never>? {
        do {
            let keys = try context.fetch(FetchDescriptor<SearchKeys>())
            let manual = keys.filter { $0.company != automaticCompany }
            let probe = HanlinCredentialProbe(manual, in: context)
            guard probe.hasReferences else {
                apply(keys, presence: probe.initial, in: context)
                return nil
            }

            let protectedSelection = manual.contains {
                $0.isUsing && HanlinKeychainCredentialStore.isReference($0.key ?? "")
            }
            let disabled = keys.filter { protectedSelection && $0.company == automaticCompany && $0.isUsing }
            for row in disabled { row.isUsing = false }
            try context.save()
            let choices = Set(keys.map(Choice.init))
            let store = ObjectIdentifier(context.container)
            let run = disabled.isEmpty ? nil : UUID()
            if let run { pending[store] = (run, choices) }
            return Task { @MainActor in
                defer {
                    if let run, pending[store]?.run == run { pending[store] = nil }
                }
                guard let result = try? await probe.resolve(read: read), !Task.isCancelled,
                      run == nil || pending[store]?.run == run,
                      let current = unchangedRows(in: context, matching: choices),
                      probe == HanlinCredentialProbe(current.filter { $0.company != automaticCompany }, in: context)
                else { return }
                apply(current, presence: result, in: context, restoreAutomatic: run != nil)
            }
        } catch {
            print("AutomaticSearchMigration reconciliation failed")
            return nil
        }
    }

    @MainActor
    private static func apply(_ allKeys: [SearchKeys], presence: HanlinCredentialProbe.Result,
                              in context: ModelContext, restoreAutomatic: Bool = false) {
        do {
            let automaticKeys = allKeys.filter { $0.company == automaticCompany }
            let manualKeys = allKeys.filter { $0.company != automaticCompany }.map { row in
                let state = presence.presence(of: row, in: context)
                return (row: row, isUsing: row.isUsing, preservesCredentialSelection: state.preservesSelection,
                        unavailable: state == .unavailable)
            }
            guard !manualKeys.contains(where: { $0.unavailable }) else { return }
            let anyAutomaticUsing = automaticKeys.contains { $0.isUsing }
            if automaticKeys.count > 1 {
                for duplicate in automaticKeys.dropFirst() {
                    context.delete(duplicate)
                }
            }
            
            let effectiveAutomatic = automaticKeys.first
            if anyAutomaticUsing {
                effectiveAutomatic?.isUsing = true
            }

            let activeManual = manualKeys.first { $0.isUsing && $0.preservesCredentialSelection }
            if let activeManual = activeManual {
                // User has an explicitly active configured manual provider -> keep it, ensure automatic is off
                if let auto = effectiveAutomatic, auto.isUsing {
                    auto.isUsing = false
                }
                // Enforce single active provider
                for other in manualKeys where other.row.id != activeManual.row.id && other.isUsing {
                    other.row.isUsing = false
                }
            } else if manualKeys.contains(where: { !$0.isUsing && $0.preservesCredentialSelection }) {
                // User has configured manual keys, but NONE are active: user explicitly turned providers off!
                // Do NOT force-enable automatic behind the user's back.
                if let auto = effectiveAutomatic {
                    if auto.isUsing {
                        auto.isUsing = false
                    }
                } else {
                    let auto = makeAutomaticSearchKey(isUsing: false)
                    context.insert(auto)
                }
            } else {
                // No manual keys are configured at all (Fresh install or clean legacy install).
                // Ensure AUTOMATIC_KEYLESS is active as the default out-of-the-box provider.
                if let auto = effectiveAutomatic {
                    if !auto.isUsing && (restoreAutomatic || !manualKeys.contains(where: { $0.isUsing })) {
                        auto.isUsing = true
                    }
                } else {
                    let auto = makeAutomaticSearchKey(isUsing: true)
                    context.insert(auto)
                }
            }
            
            try context.save()
        } catch {
            print("AutomaticSearchMigration reconciliation failed")
        }
    }
}
