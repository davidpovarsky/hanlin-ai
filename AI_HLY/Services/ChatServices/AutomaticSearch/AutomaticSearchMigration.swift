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
        let selected: Bool
        let reference: String?
        let configured: Bool

        init(_ row: SearchKeys) {
            id = row.persistentModelID
            company = row.company
            selected = row.isUsing
            let value = row.key ?? ""
            reference = HanlinKeychainCredentialStore.isReference(value) ? value : nil
            configured = HanlinCredentialPresence(value) == .present
        }
    }

    /// Evaluates current SearchKeys state in the given model context and ensures:
    /// 1. Fresh / unconfigured install -> AUTOMATIC_KEYLESS is enabled and active by default.
    /// 2. Existing install with a valid explicitly chosen manual provider -> preserved untouched.
    /// 3. Explicit manual disable (user configured a key but turned it off) -> preserved as inactive.
    /// 4. Invariant: At most one provider is active at any time.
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

            // Resolve an existing double selection in favor of the explicit manual
            // choice independently of Keychain availability. Finish seeding now.
            let chosen = manual.filter(\.isUsing)
            if chosen.count == 1, let row = chosen.first,
               HanlinKeychainCredentialStore.isReference(row.key ?? "") {
                for key in keys where key.company == automaticCompany && key.isUsing { key.isUsing = false }
            }
            try context.save()
            let choices = Set(keys.map(Choice.init))
            return Task { @MainActor in
                guard let result = try? await probe.resolve(read: read), !Task.isCancelled,
                      !context.hasChanges else { return }
                // The UI context may still have the previous generation registered after an external save.
                let reader = ModelContext(context.container)
                let descriptor = FetchDescriptor<SearchKeys>()
                guard let stored = try? reader.fetch(descriptor), Set(stored.map(Choice.init)) == choices,
                      let current = try? context.fetch(descriptor), Set(current.map(Choice.init)) == choices,
                      probe == HanlinCredentialProbe(current.filter { $0.company != automaticCompany }, in: context)
                else { return }
                apply(current, presence: result, in: context)
            }
        } catch {
            print("AutomaticSearchMigration reconciliation failed")
            return nil
        }
    }

    @MainActor
    private static func apply(_ allKeys: [SearchKeys], presence: HanlinCredentialProbe.Result,
                              in context: ModelContext) {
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
                    if !auto.isUsing && !manualKeys.contains(where: { $0.isUsing }) {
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
