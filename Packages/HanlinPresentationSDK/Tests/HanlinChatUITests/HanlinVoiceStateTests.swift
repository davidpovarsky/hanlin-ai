import Foundation
import Testing
@testable import HanlinChatUI

struct HanlinVoiceStateTests {
    @Test func disconnectedStatesIgnoreStaleMedia() {
        for (connection, phase) in [
            (HanlinVoiceConnection.idle, HanlinVoicePhase.idle),
            (.connecting, .connecting), (.reconnecting, .reconnecting),
            (.failed, .error), (.ended, .ended)
        ] {
            let snapshot = HanlinVoiceSnapshot(connection: connection, activity: .speaking, speakerLevel: 0.8)
            #expect(snapshot.phase == phase)
            #expect(snapshot.visibleLevel == 0)
        }
    }

    @Test func microphoneLevelRequiresPermissionAndActiveListening() {
        let listening = HanlinVoiceSnapshot(connection: .connected, activity: .listening, permission: .granted, microphoneLevel: 0.42)
        #expect(listening.phase == .listening)
        #expect(listening.visibleLevel == 0.42)
        for permission in [HanlinVoicePermission.unknown, .requesting, .denied, .restricted] {
            let blocked = HanlinVoiceSnapshot(connection: .connected, activity: .listening, permission: permission, microphoneLevel: 0.9)
            #expect(blocked.phase == .ready)
            #expect(blocked.visibleLevel == 0)
        }
    }

    @Test func mutedListeningSuppressesLocalSignalButNotRemoteSpeech() {
        let muted = HanlinVoiceSnapshot(connection: .connected, activity: .listening, permission: .granted, isMuted: true, microphoneLevel: 0.7)
        #expect(muted.phase == .muted)
        #expect(muted.visibleLevel == 0)
        let speaking = HanlinVoiceSnapshot(connection: .connected, activity: .speaking, isMuted: true, speakerLevel: 0.3)
        #expect(speaking.phase == .speaking)
        #expect(speaking.visibleLevel == 0.3)
    }

    @Test func thinkingDoesNotSimulateAudio() {
        let snapshot = HanlinVoiceSnapshot(connection: .connected, activity: .thinking, isMuted: true, microphoneLevel: 1, speakerLevel: 1)
        #expect(snapshot.phase == .thinking)
        #expect(snapshot.visibleLevel == 0)
    }

    @Test func clampsInvalidLevelInputs() {
        for (input, expected) in [(Double.nan, 0.0), (.infinity, 0), (-.infinity, 0), (-1, 0), (2, 1), (0.6, 0.6)] {
            let snapshot = HanlinVoiceSnapshot(connection: .connected, activity: .speaking, speakerLevel: input)
            #expect(snapshot.visibleLevel == expected)
        }
    }

    @Test func transcriptsArePresentationValuesNotPersistentStorage() {
        let entries = [
            HanlinVoiceTranscript(id: "u", speaker: .user, text: "שלום", isFinal: true),
            HanlinVoiceTranscript(id: "a", speaker: .agent, text: "Hello", isFinal: false)
        ]
        let snapshot = HanlinVoiceSnapshot(connection: .connected, transcript: entries)
        #expect(snapshot.transcript == entries)
    }
}

struct HanlinLiveTranscriptTests {
    @Test func twoTurnsReplacePartialsAndRejectLateReplies() {
        var turns = HanlinVoiceTurnTranscript()
        let first = UUID(), second = UUID()
        let partial = turns.displaying("של")
        #expect(turns.entries.isEmpty)
        turns.admit(first, text: "שלום")
        #expect(turns.entries.first?.id == partial.first?.id)
        turns.admit(second, text: "duplicate")
        turns.reply(second, text: "wrong", final: true)
        turns.reply(first, text: "he", final: false)
        turns.reply(first, text: "hell", final: false)
        #expect(turns.entries.count == 2)
        #expect(turns.entries.last?.isFinal == false)
        turns.reply(first, text: "hello", final: true)
        turns.admit(second, text: "again")
        turns.reply(first, text: "late", final: false)
        turns.reply(second, text: "yes", final: true)
        #expect(turns.entries.map(\.text) == ["שלום", "hello", "again", "yes"])
        #expect(Set(turns.entries.map(\.id)).count == 4)
        #expect(turns.entries.allSatisfy { $0.isFinal })
    }

    @Test func interruptedReplyDoesNotLeakIntoNextTurn() {
        var turns = HanlinVoiceTurnTranscript()
        let group = UUID()
        turns.admit(group, text: "one")
        turns.reply(group, text: "unfinished", final: false)
        turns.reply(group, text: "", final: true)
        turns.reply(group, text: "stale", final: true)
        #expect(turns.pending == nil)
        #expect(turns.displaying("שניים").map(\.text) == ["one", "שניים"])
    }
}
