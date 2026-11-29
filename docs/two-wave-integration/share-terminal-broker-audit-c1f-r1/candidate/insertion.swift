
                    func terminalAuditOutcome(_ value: String) -> String {
                        switch value {
                        case "payload_too_large", "route_not_found", "capability_mismatch", "unauthorized",
                             "response_too_large", "success", "cancelled", "routeNotFound",
                             "capabilityMismatch", "payloadTooLarge", "responseTooLarge", "timedOut":
                            return value
                        default:
                            return value.hasPrefix("failure: ") ? "other-handler-error" : "unrecognized-audit-outcome"
                        }
                    }
                    let auditReadBeganAt = Date().timeIntervalSince1970
                    let brokerAudit = await HanlinMiniAppHost.shared.requestBroker.auditEvents()
                    let auditReadReturnedAt = Date().timeIntervalSince1970
                    let matchingAudit = brokerAudit.filter { $0.requestID == receipt.invocationID }
                    let auditRows: [[String: Any]] = matchingAudit.prefix(8).map { event in
                        [
                            "timestamp": event.timestamp.timeIntervalSince1970,
                            "requestID": event.requestID.uuidString.lowercased(),
                            "allowed": event.allowed, "payloadBytes": event.payloadBytes,
                            "callerMatches": event.caller.rawValue == "hanlin.host",
                            "targetMatches": event.target.rawValue == appID,
                            "actionMatches": event.action == target.actionID,
                            "finiteOutcome": terminalAuditOutcome(event.outcome)
                        ]
                    }
                    let auditFields: [String: Any] = [
                        "schemaVersion": 1,
                        "test": "AI_HLYTests/HanlinUnifiedHostServicesE2ETests/actualOwnedShareDispatchWaitsForTheVMAndPreservesResultsAcrossTwoSessions()",
                        "phase": "terminal-broker-audit",
                        "processID": ProcessInfo.processInfo.processIdentifier, "iteration": iteration,
                        "invocationID": receipt.invocationID.uuidString.lowercased(),
                        "receiptStatus": receipt.status.rawValue, "receiptAttempt": receipt.attempt,
                        "receiptFailure": receipt.failure?.rawValue ?? "",
                        "receiptHasResult": receipt.value != nil, "callbackPhase": observedCallbackPhase(),
                        "auditRetentionCount": brokerAudit.count, "auditMatchingCount": matchingAudit.count,
                        "auditRowsTruncated": matchingAudit.count - auditRows.count,
                        "readBeganAt": auditReadBeganAt, "readReturnedAt": auditReadReturnedAt,
                        "rows": auditRows
                    ]
                    let auditPrefix = "HANLIN_SHARE_TERMINAL_BROKER_AUDIT "
                    if let data = try? JSONSerialization.data(withJSONObject: auditFields, options: [.sortedKeys]),
                       data.count + auditPrefix.utf8.count + 1 <= 16_384 {
                        print(auditPrefix + String(decoding: data, as: UTF8.self))
                    } else {
                        print(auditPrefix + "encoding_unavailable")
                    }
