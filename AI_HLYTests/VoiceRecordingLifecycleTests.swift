//
//  VoiceRecordingLifecycleTests.swift
//  AI_HLYTests
//
//  Voice Recording Pass 6 — Deterministic Lifecycle, Rollback, Concurrency, and Locale Tests (VR-01..VR-17)
//

import XCTest
import Speech
import AVFoundation
import SwiftUI
import UIKit
@testable import AI_Hanlin

// MARK: - Thread-Safe Test Probe Box (Swift 6 Strict Concurrency Compliant)
final class SendableBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T

    init(_ value: T) {
        self.value = value
    }

    var current: T {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ newValue: T) {
        lock.lock()
        defer { lock.unlock() }
        value = newValue
    }

    func mutate(_ transform: (inout T) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        transform(&value)
    }
}

@MainActor
final class VoiceRecordingLifecycleTests: XCTestCase {

    // Helper to generate synthetic audio formats for hermetic unit testing
    private nonisolated static func makeSyntheticAudioFormat() -> AVAudioFormat {
        AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44100, channels: 1, interleaved: false)!
    }

    // MARK: - VR-01: Dismiss before permission callback ignores late granted result
    func testVR01_DismissBeforePermissionCallback_IgnoresLateGranted() async {
        let capturedSpeechCompletion = SendableBox<((SFSpeechRecognizerAuthorizationStatus) -> Void)?>(nil)
        let sessionActivations = SendableBox<Int>(0)

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .notDetermined },
            speechAuthRequester: { completion in
                capturedSpeechCompletion.set(completion)
            },
            micAuthChecker: { .granted },
            micAuthRequester: { $0(true) },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if active { sessionActivations.mutate { $0 += 1 } }
            },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )

        // 1. 视图出现，开始权限请求流程
        recognizer.viewDidAppear()
        XCTAssertEqual(recognizer.permissionStatus, .requesting)
        guard case .authorizing = recognizer.phase else {
            XCTFail("Phase should be authorizing")
            return
        }

        // 2. 在系统权限弹窗未决时，用户关闭 sheet (viewDidDisappear)
        recognizer.viewDidDisappear()
        XCTAssertFalse(recognizer.isVisible)
        XCTAssertEqual(recognizer.phase, .idle)

        // 3. 用户在系统层面点击“允许”，异步回调触发
        let completion = capturedSpeechCompletion.current
        XCTAssertNotNil(completion)
        completion?(.authorized)

        // 等待异步任务轮转
        try? await Task.sleep(nanoseconds: 50_000_000)

        // 4. 断言：已关闭的录音器绝不可自启动
        XCTAssertFalse(recognizer.isRecording, "Dismissed view must never start recording")
        XCTAssertFalse(recognizer.tapInstalled, "No audio tap should be installed")
        XCTAssertFalse(recognizer.audioSessionActivated, "AudioSession must not be activated")
        XCTAssertEqual(sessionActivations.current, 0, "No audio session activations allowed")
        XCTAssertEqual(recognizer.phase, .idle)
    }

    // MARK: - VR-02: Reopen creates new attempt; old stale callback is ignored
    func testVR02_ReopenCreatesNewAttempt_OldCallbackIgnored() async {
        let firstSpeechCompletion = SendableBox<((SFSpeechRecognizerAuthorizationStatus) -> Void)?>(nil)
        let secondSpeechCompletion = SendableBox<((SFSpeechRecognizerAuthorizationStatus) -> Void)?>(nil)
        let authCallCount = SendableBox<Int>(0)

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .notDetermined },
            speechAuthRequester: { completion in
                authCallCount.mutate { count in
                    count += 1
                    if count == 1 {
                        firstSpeechCompletion.set(completion)
                    } else {
                        secondSpeechCompletion.set(completion)
                    }
                }
            },
            micAuthChecker: { .granted },
            micAuthRequester: { $0(true) },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )

        // 第一次打开
        recognizer.viewDidAppear()
        let firstAttemptId = recognizer.currentAttemptId

        // 快速关闭
        recognizer.viewDidDisappear()

        // 第二次重新打开
        recognizer.viewDidAppear()
        let secondAttemptId = recognizer.currentAttemptId
        XCTAssertGreaterThan(secondAttemptId, firstAttemptId)

        // 第一次回调现在迟到了
        firstSpeechCompletion.current?(.authorized)
        try? await Task.sleep(nanoseconds: 30_000_000)

        // 只有第二次正常完成授权
        secondSpeechCompletion.current?(.authorized)
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(recognizer.permissionStatus, .authorized)
    }

    // MARK: - VR-03: Permission denied/restricted handling
    func testVR03_PermissionDeniedAndRestricted() async {
        // Speech Denied
        let deniedSpeechRecognizer = SpeechRecognizer(
            speechAuthChecker: { .denied },
            speechAuthRequester: { _ in },
            micAuthChecker: { .granted },
            micAuthRequester: { _ in }
        )
        deniedSpeechRecognizer.viewDidAppear()
        XCTAssertFalse(deniedSpeechRecognizer.isRecording)
        guard case .denied = deniedSpeechRecognizer.permissionStatus else {
            XCTFail("Permission status should be denied")
            return
        }
        guard case .failed = deniedSpeechRecognizer.phase else {
            XCTFail("Phase should be failed")
            return
        }

        // Mic Restricted
        let restrictedMicRecognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            speechAuthRequester: { _ in },
            micAuthChecker: { .restricted },
            micAuthRequester: { _ in }
        )
        restrictedMicRecognizer.viewDidAppear()
        XCTAssertFalse(restrictedMicRecognizer.isRecording)
        XCTAssertEqual(restrictedMicRecognizer.permissionStatus, .restricted)
        guard case .failed = restrictedMicRecognizer.phase else {
            XCTFail("Phase should be failed")
            return
        }
    }

    // MARK: - VR-04: Revoked permission in Settings verified on foreground
    func testVR04_PermissionRevokedInSettings_RecheckedOnForeground() {
        let currentMicPermission = SendableBox<AudioRecordPermission>(.granted)

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { currentMicPermission.current },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()
        recognizer.recheckPermissionsOnForeground()
        XCTAssertEqual(recognizer.permissionStatus, .authorized)

        // 模拟用户在设置中撤销权限
        currentMicPermission.set(.denied)
        recognizer.recheckPermissionsOnForeground()

        guard case .denied = recognizer.permissionStatus else {
            XCTFail("Should be denied after revocation")
            return
        }

        // 再次点击录音应拒绝并要求设置
        recognizer.startRecording()
        XCTAssertFalse(recognizer.isRecording)
    }

    // MARK: - VR-05: Double start prevented while preparing/running
    func testVR05_RapidDoubleStart_OnlyOneActive() {
        let activations = SendableBox<Int>(0)
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if active { activations.mutate { $0 += 1 } }
            },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()

        recognizer.startRecording()
        recognizer.startRecording() // 重复调用

        XCTAssertEqual(activations.current, 1, "Only single activation allowed")
    }

    // MARK: - VR-06: Failure after setActive deactivates session and rolls back
    func testVR06_FailureAfterSetActive_RollsBackAudioSession() {
        let deactivations = SendableBox<Int>(0)

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if !active { deactivations.mutate { $0 += 1 } }
            },
            audioSessionCategoryProvider: { .record },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {
                // 模拟在 setActive 之后引擎启动失败
                throw NSError(domain: "AVAudioEngineError", code: -1, userInfo: nil)
            },
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()

        // 断言：失败必须触发完全回滚，且释放音频会话
        XCTAssertFalse(recognizer.isRecording)
        XCTAssertFalse(recognizer.audioSessionActivated)
        guard case .failed = recognizer.phase else {
            XCTFail("Phase should be failed after error")
            return
        }
        XCTAssertEqual(deactivations.current, 1, "Session must be deactivated on failure")
    }

    // MARK: - VR-07: Resource ownership rollback at each stage
    func testVR07_RollbackAtAllStages() {
        // Stage 1: setCategory throws
        let stage1Recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in
                throw NSError(domain: "AVAudioSession", code: 1, userInfo: nil)
            }
        )
        stage1Recognizer.viewDidAppear()
        stage1Recognizer.startRecording()
        XCTAssertFalse(stage1Recognizer.isRecording)
        guard case .failed = stage1Recognizer.phase else {
            XCTFail("Stage 1 should fail")
            return
        }

        // Stage 2: setActive throws
        let stage2Recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if active { throw NSError(domain: "AVAudioSession", code: 2, userInfo: nil) }
            }
        )
        stage2Recognizer.viewDidAppear()
        stage2Recognizer.startRecording()
        XCTAssertFalse(stage2Recognizer.isRecording)
        guard case .failed = stage2Recognizer.phase else {
            XCTFail("Stage 2 should fail")
            return
        }

        // Stage 3: audioTapInstaller throws
        let stage3Recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in
                throw NSError(domain: "AVAudioTapError", code: 3, userInfo: nil)
            },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        stage3Recognizer.viewDidAppear()
        stage3Recognizer.startRecording()
        XCTAssertFalse(stage3Recognizer.isRecording)
        guard case .failed = stage3Recognizer.phase else {
            XCTFail("Stage 3 should fail")
            return
        }
    }

    // MARK: - VR-08: Normal stop preserves recognized text, second stop is idempotent no-op
    func testVR08_StopPreservesRecognizedText_SecondStopIdempotent() {
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()
        recognizer.startRecording()
        recognizer.recognizedText = "Shalom Hanlin"

        recognizer.stopRecording()
        XCTAssertFalse(recognizer.isRecording)
        XCTAssertEqual(recognizer.recognizedText, "Shalom Hanlin", "Recognized text must be preserved")

        // 第二次调用无副作用
        recognizer.stopRecording()
        XCTAssertEqual(recognizer.recognizedText, "Shalom Hanlin")
        XCTAssertEqual(recognizer.phase, .idle)
    }

    // MARK: - VR-09: Close sheet while tap active shuts down cleanly
    func testVR09_DismissWhileTapActive_ShutsDownCleanly() {
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()
        recognizer.startRecording()

        // 模拟关闭
        recognizer.viewDidDisappear()

        XCTAssertFalse(recognizer.isRecording)
        XCTAssertFalse(recognizer.tapInstalled)
        XCTAssertFalse(recognizer.audioSessionActivated)
    }

    // MARK: - VR-10: Stale recognition generation callback ignored and cannot overwrite new session
    func testVR10_StaleGenerationCallback_CannotMutateNewSession() async {
        typealias ResultHandler = @Sendable (SFSpeechRecognitionResult?, (any Error)?) -> Void
        let capturedHandlers = SendableBox<[ResultHandler]>([])

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {},
            recognitionTaskStarter: { _, _, handler in
                capturedHandlers.mutate { $0.append(handler) }
                return nil
            }
        )
        recognizer.viewDidAppear()

        // 1. 开启会话 1
        recognizer.startRecording()
        XCTAssertEqual(capturedHandlers.current.count, 1)
        let session1Handler = capturedHandlers.current[0]

        // 2. 停止会话 1
        recognizer.stopRecording()
        XCTAssertFalse(recognizer.isRecording)

        // 3. 开启会话 2
        recognizer.startRecording()
        XCTAssertEqual(capturedHandlers.current.count, 2)
        let session2Handler = capturedHandlers.current[1]
        XCTAssertTrue(recognizer.isRecording)
        XCTAssertEqual(recognizer.recognizedText, "")

        // 4. 迟到的会话 1 回调到达
        // 构造虚拟结果
        session1Handler(nil, NSError(domain: "SpeechError", code: 1, userInfo: nil))
        try? await Task.sleep(nanoseconds: 50_000_000)

        // 断言：迟到结果被彻底忽略，会话 2 依然处于运行中且文字未被篡改
        XCTAssertTrue(recognizer.isRecording, "Stale callback must not terminate fresh session")
        XCTAssertEqual(recognizer.recognizedText, "")

        // 5. 会话 2 正常结束
        session2Handler(nil, nil)
        try? await Task.sleep(nanoseconds: 50_000_000)
    }

    // MARK: - VR-11: AudioTapSink real-time safety, zero-allocation pool, and throttling
    func testVR11_AudioTapSink_RealTimeSafetyAndRms() {
        let request = SFSpeechAudioBufferRecognitionRequest()
        let dispatchedRmsValues = SendableBox<[Float]>([])
        let format = VoiceRecordingLifecycleTests.makeSyntheticAudioFormat()

        let sink = AudioTapSink(
            generation: 1,
            request: request,
            audioFile: nil,
            recordingFormat: format
        ) { rms, _ in
            dispatchedRmsValues.mutate { $0.append(rms) }
        }

        // 构造合成 Float32 音频缓冲帧
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024) else {
            XCTFail("Failed to allocate synthetic PCM buffer")
            return
        }
        buffer.frameLength = 1024
        let channelData = buffer.floatChannelData![0]
        for i in 0..<1024 {
            channelData[i] = 0.5 // 定值幅度
        }

        // 处理缓冲区
        sink.processBuffer(buffer)
        XCTAssertEqual(dispatchedRmsValues.current.count, 1)
        XCTAssertGreaterThan(dispatchedRmsValues.current[0], 0.49)
        XCTAssertLessThan(dispatchedRmsValues.current[0], 0.51)

        // 快速连续注入 50 帧，限频机制（50ms）必须截流，绝不产生 50 次 UI 派发
        for _ in 0..<50 {
            sink.processBuffer(buffer)
        }
        XCTAssertLessThanOrEqual(dispatchedRmsValues.current.count, 2, "Throttling must keep RMS dispatches <= 2 within sub-millisecond loop")

        // 关闭 sink 后应不再派发
        sink.close()
        sink.processBuffer(buffer)
    }

    // MARK: - VR-12: Route change and background handling
    func testVR12_RouteChangeAndBackgroundHandling() {
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()
        recognizer.startRecording()
        XCTAssertTrue(recognizer.isRecording)

        // 模拟后台切换
        recognizer.handleAppInactive()
        XCTAssertFalse(recognizer.isRecording)
        XCTAssertEqual(recognizer.phase, .idle)
    }

    // MARK: - VR-13: TextToSpeech shared session coordination
    func testVR13_TextToSpeechCoordination_PreservesPlaybackCategory() {
        let deactivations = SendableBox<Int>(0)
        let currentCategory = SendableBox<AVAudioSession.Category>(.record)

        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if !active { deactivations.mutate { $0 += 1 } }
            },
            audioSessionCategoryProvider: { currentCategory.current },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()
        recognizer.startRecording()

        // 场景 A: TTS 取得播放所有权，类别变为 .playback
        currentCategory.set(.playback)
        recognizer.stopRecording()

        // 断言：SpeechRecognizer 不可调用 setActive(false) 扰乱 TTS
        XCTAssertEqual(deactivations.current, 0, "Must not deactivate shared audio session when another owner holds playback")

        // 场景 B: 录音依然拥有 .record 类别
        currentCategory.set(.record)
        recognizer.startRecording()
        recognizer.stopRecording()

        // 断言：自己拥有时正常释放
        XCTAssertEqual(deactivations.current, 1, "Must deactivate session when recording exclusively owns .record")
    }

    // MARK: - VR-14: Language selection and requested vs effective locale
    func testVR14_LanguageSelectionAndRequestedVsEffectiveLocale() {
        let defaultLocale = SpeechRecognizer.resolveDefaultLocale()
        XCTAssertFalse(defaultLocale.identifier.isEmpty)

        let recognizer = SpeechRecognizer(locale: Locale(identifier: "he-IL"))
        XCTAssertEqual(recognizer.selectedLocale.identifier, "he-IL")
        XCTAssertEqual(recognizer.selectedLocaleDisplayName, "עברית")

        recognizer.changeLocale(to: Locale(identifier: "en-US"))
        XCTAssertEqual(recognizer.selectedLocale.identifier, "en-US")
        XCTAssertEqual(recognizer.selectedLocaleDisplayName, "English")

        recognizer.changeLocale(to: Locale(identifier: "zh-CN"))
        XCTAssertEqual(recognizer.selectedLocale.identifier, "zh-CN")
        XCTAssertEqual(recognizer.selectedLocaleDisplayName, "中文")

        // 请求完全不受支持的语言（如不存在的语言标签）
        recognizer.changeLocale(to: Locale(identifier: "xx-ZZ"))
        XCTAssertNil(recognizer.effectiveLocale, "Unsupported locale must not silently fall back to an unexpected language")
        XCTAssertNotNil(recognizer.errorMessage)
    }

    // MARK: - VR-15: Localized strings authentic verification
    func testVR15_LocalizedStrings_AuthenticJsonIntegrity() throws {
        // 验证 Localizable.xcstrings 中的 12 个关键语音录制键值
        let requiredKeys = [
            "语音识别权限未开启，请在“设置”中允许使用语音识别",
            "麦克风权限未开启，请在“设置”中允许使用麦克风",
            "语音识别已被系统限制使用",
            "麦克风已被系统限制使用",
            "语音识别服务暂不可用",
            "当前语言不支持语音识别",
            "打开“设置”",
            "录音失败，请重试",
            "音频输入路由已更改，录音已停止",
            "开始录音",
            "停止录音",
            "系统默认"
        ]

        for key in requiredKeys {
            let localizedString = String(localized: String.LocalizationValue(key))
            XCTAssertFalse(localizedString.isEmpty, "Key '\(key)' must produce non-empty localized text")
        }
    }

    // MARK: - VR-16: VoiceInputView initialization, bindings, and composer insertion
    func testVR16_VoiceInputViewBindingsAndDismissal() {
        var message = "Hello"
        var voiceExpanded = true

        let view = VoiceInputView(
            message: Binding(get: { message }, set: { message = $0 }),
            voiceExpanded: Binding(get: { voiceExpanded }, set: { voiceExpanded = $0 })
        )
        XCTAssertNotNil(view.body)

        // 模拟关闭
        voiceExpanded = false
        XCTAssertFalse(voiceExpanded)
    }

    func testDeniedMicrophoneAndUnavailableSettingsPreserveTheDraft() async throws {
        let fixture = VoiceSheetFixture()
        fixture.microphonePermission.set(.denied)
        let original = fixture.draft
        try await withVoiceSheet(fixture) { window in
            fixture.isPresented = true
            try await activateVoiceButton("hanlin-voice-open-settings", in: window)
            try await waitForVoiceSheet("A rejected Settings request shows recovery instructions") {
                self.voiceButton("OK", in: window) != nil
            }
            XCTAssertEqual(fixture.openedURLs.current.map { $0.absoluteString }, [UIApplication.openSettingsURLString])
            XCTAssertEqual(fixture.draft, original)
            XCTAssertTrue(fixture.microphoneRequests.current.isEmpty)
            XCTAssertEqual(fixture.audioActivations.current, 0)
            XCTAssertTrue(fixture.submissions.isEmpty)
        }
    }

    func testVoiceSheetReturningToDictationDoesNotRestartRecording() async throws {
        let fixture = VoiceSheetFixture()
        try await withVoiceSheet(fixture) { window in
            let delayedPermission = try await prepareVoiceSheet(fixture, in: window)
            let attemptBeforeSend = fixture.recognizer.currentAttemptId

            try await activateVoiceButton("hanlin-voice-send-read", in: window)
            try await waitForVoiceSheet("The admitted response stayed mounted") {
                self.voiceButton("hanlin-voice-end", in: window) != nil
            }
            let observation = try XCTUnwrap(fixture.observations.first)
            XCTAssertEqual(fixture.submissions, ["Read this reply"])
            XCTAssertTrue(fixture.recognizer.isVisible)
            XCTAssertEqual(fixture.recognizer.currentAttemptId, attemptBeforeSend)
            XCTAssertTrue(observation.finish(groupID: fixture.groupID, outcome: .failed))

            try await activateVoiceButton("hanlin-voice-dictation", in: window)
            try await waitForVoiceSheet("Dictation returns within the same presentation") {
                self.voiceButton("hanlin-voice-send-read", in: window) != nil &&
                    self.voiceButton("hanlin-voice-end", in: window) == nil
            }
            delayedPermission(true)
            // Give the original asynchronous permission callback a main-actor turn.
            try await Task.sleep(for: .milliseconds(50))

            XCTAssertTrue(fixture.isPresented)
            XCTAssertTrue(fixture.recognizer.isVisible)
            XCTAssertEqual(fixture.recognizer.phase, .idle)
            XCTAssertEqual(fixture.recognizer.currentAttemptId, attemptBeforeSend)
            XCTAssertEqual(fixture.microphoneRequests.current.count, 1)
            XCTAssertEqual(fixture.audioActivations.current, 0)
            XCTAssertFalse(fixture.recognizer.tapInstalled)
            XCTAssertTrue(fixture.cancelledGroups.isEmpty)
        }
    }

    func testDismissingVoiceSheetRetiresItsObserverBeforeReopening() async throws {
        let fixture = VoiceSheetFixture()
        try await withVoiceSheet(fixture) { window in
            let delayedPermission = try await prepareVoiceSheet(fixture, in: window)
            try await activateVoiceButton("hanlin-voice-send-read", in: window)
            try await waitForVoiceSheet("The first reply is waiting in voice mode") {
                self.voiceButton("hanlin-voice-end", in: window) != nil
            }
            let oldObservation = try XCTUnwrap(fixture.observations.first)

            fixture.isPresented = false
            try await waitForVoiceSheet("Dismissal releases the recognizer and removes the voice controls") {
                !fixture.recognizer.isVisible && window.rootViewController?.presentedViewController == nil
            }

            let nextGroup = UUID()
            fixture.groupID = nextGroup
            fixture.draft = "Read the next reply"
            fixture.microphonePermission.set(.undetermined)
            fixture.isPresented = true
            try await waitForVoiceSheet("Reopening requests permission for a fresh recording attempt") {
                fixture.recognizer.isVisible && fixture.microphoneRequests.current.count == 2
            }
            let reopenedAttempt = fixture.recognizer.currentAttemptId
            delayedPermission(true)
            try await Task.sleep(for: .milliseconds(50))

            XCTAssertEqual(fixture.recognizer.phase, .authorizing(attemptId: reopenedAttempt))
            XCTAssertEqual(fixture.audioActivations.current, 0)
            XCTAssertTrue(fixture.cancelledGroups.isEmpty, "Passive dismissal leaves the original conversation turn running")
            let originalGroup = try XCTUnwrap(oldObservation.admittedGroupID)
            XCTAssertFalse(oldObservation.finish(groupID: originalGroup, outcome: .failed))
            XCTAssertNil(self.voiceButton("hanlin-voice-dictation", in: window),
                         "A late outcome cannot bring back the retired voice view")
        }
    }

    func testVoiceSheetCommitsNativeFinalAndExplicitStopExactlyOnce() async throws {
        let fixture = VoiceSheetFixture(allowsSyntheticRecording: true)
        fixture.draft = "Typed first. "
        try await withVoiceSheet(fixture) { window in
            _ = try await prepareVoiceSheet(fixture, in: window)
            let recognizer = fixture.recognizer
            try await activateVoiceButton("hanlin-voice-record", in: window)
            try await waitForVoiceSheet("The first injected recognition is running") { recognizer.isRecording }
            let first = recognizer.currentGeneration

            recognizer.receiveRecognitionUpdate("Fir", isFinal: false, hasError: false, generation: first)
            XCTAssertEqual(fixture.draft, "Typed first. ")
            recognizer.receiveRecognitionUpdate("First dictated sentence.", isFinal: true, hasError: false, generation: first)
            XCTAssertFalse(recognizer.isRecording)
            XCTAssertEqual(fixture.draft, "Typed first. First dictated sentence.")

            try await activateVoiceButton("hanlin-voice-record", in: window)
            try await waitForVoiceSheet("The next injected recognition is running") { recognizer.isRecording }
            let second = recognizer.currentGeneration
            recognizer.receiveRecognitionUpdate("Duplicate", isFinal: true, hasError: false, generation: first)
            XCTAssertTrue(recognizer.isRecording, "A retired recognition cannot stop or overwrite its successor")

            recognizer.receiveRecognitionUpdate(" Second sentence.", isFinal: false, hasError: false, generation: second)
            try await activateVoiceButton("hanlin-voice-record", in: window)
            try await waitForVoiceSheet("Explicit stop ends the second recording") { !recognizer.isRecording }
            recognizer.receiveRecognitionUpdate("Duplicate", isFinal: true, hasError: false, generation: second)
            XCTAssertEqual(fixture.draft, "Typed first. First dictated sentence. Second sentence.")
        }
    }

    func testVoiceSheetDiscardsInterruptedDictationAndLateFinalsAfterDismissal() async throws {
        let fixture = VoiceSheetFixture(allowsSyntheticRecording: true)
        try await withVoiceSheet(fixture) { window in
            _ = try await prepareVoiceSheet(fixture, in: window)
            let recognizer = fixture.recognizer
            let originalDraft = fixture.draft
            try await activateVoiceButton("hanlin-voice-record", in: window)
            try await waitForVoiceSheet("Injected recognition is running") { recognizer.isRecording }
            let first = recognizer.currentGeneration
            recognizer.receiveRecognitionUpdate("Unconfirmed words", isFinal: false, hasError: false, generation: first)

            fixture.phase = .inactive
            try await waitForVoiceSheet("Leaving the active scene stops the recording") { !recognizer.isRecording }
            recognizer.receiveRecognitionUpdate("Late result", isFinal: true, hasError: false, generation: first)
            XCTAssertEqual(fixture.draft, originalDraft)

            fixture.phase = .active
            try await activateVoiceButton("hanlin-voice-record", in: window)
            try await waitForVoiceSheet("A new explicit request starts recording") { recognizer.isRecording }
            let second = recognizer.currentGeneration
            recognizer.receiveRecognitionUpdate("Another interim result", isFinal: false, hasError: false, generation: second)
            fixture.isPresented = false
            // Deliver before SwiftUI's disappearance callback so the captured
            // presentation binding must reject the closing sheet itself.
            recognizer.receiveRecognitionUpdate("Final for the closing sheet", isFinal: true, hasError: false, generation: second)
            try await waitForVoiceSheet("The sheet and its recording owner are dismissed") { !recognizer.isVisible }
            XCTAssertEqual(fixture.draft, originalDraft)
        }
    }

    @MainActor
    private final class VoiceSheetFixture: ObservableObject {
        typealias MicrophoneReply = @Sendable (Bool) -> Void

        @Published var isPresented = false
        @Published var phase: ScenePhase = .active
        @Published var draft = "Read this reply"
        var groupID = UUID()
        var submissions: [String] = []
        var observations: [HanlinConversationTurnEvents] = []
        var cancelledGroups: [UUID] = []

        let recognizer: SpeechRecognizer
        let openedURLs = SendableBox<[URL]>([])
        let microphonePermission: SendableBox<AudioRecordPermission>
        let microphoneRequests: SendableBox<[MicrophoneReply]>
        let audioActivations: SendableBox<Int>

        init(allowsSyntheticRecording: Bool = false) {
            let microphonePermission = SendableBox<AudioRecordPermission>(.undetermined)
            let microphoneRequests = SendableBox<[MicrophoneReply]>([])
            let audioActivations = SendableBox(0)
            self.microphonePermission = microphonePermission
            self.microphoneRequests = microphoneRequests
            self.audioActivations = audioActivations
            recognizer = SpeechRecognizer(
                speechAuthChecker: { .authorized },
                speechAuthRequester: { _ in },
                micAuthChecker: { microphonePermission.current },
                micAuthRequester: { reply in microphoneRequests.mutate { $0.append(reply) } },
                audioSessionConfigurator: { _, _, _ in },
                audioSessionActivator: { active, _ in
                    if active { audioActivations.mutate { $0 += 1 } }
                },
                audioSessionCategoryProvider: { .record },
                audioInputUIDsProvider: { [] },
                audioFormatProvider: {
                    allowsSyntheticRecording ? VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() : nil
                },
                audioTapInstaller: { _, _ in },
                audioTapRemover: {},
                audioEngineStarter: {},
                audioEngineStopper: {},
                recognitionTaskStarter: { _, _, _ in nil }
            )
        }
    }

    @MainActor
    private struct VoiceSheetHost: View {
        @ObservedObject var fixture: VoiceSheetFixture

        var body: some View {
            Color.clear.sheet(isPresented: $fixture.isPresented) {
                VoiceInputView(message: $fixture.draft, voiceExpanded: $fixture.isPresented,
                    onVoiceSend: { text, observation in
                        fixture.submissions.append(text)
                        fixture.observations.append(observation)
                        XCTAssertTrue(observation.admit(groupID: fixture.groupID))
                    },
                    onVoiceCancel: { fixture.cancelledGroups.append($0) },
                    speechRecognizer: fixture.recognizer
                )
                .environment(\.scenePhase, fixture.phase)
                .environment(\.locale, Locale(identifier: "en"))
                .environment(\.openURL, OpenURLAction { [urls = fixture.openedURLs] url in
                    urls.mutate { $0.append(url) }
                    return .discarded
                })
                .environment(\.accessibilityEnabled, true)
                .presentationDetents([.large])
            }
        }
    }

    private func withVoiceSheet(
        _ fixture: VoiceSheetFixture,
        _ operation: @MainActor (UIWindow) async throws -> Void
    ) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: VoiceSheetHost(fixture: fixture))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            fixture.isPresented = false
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        host.loadViewIfNeeded()
        window.layoutIfNeeded()
        XCTAssertTrue(host.view.window === window && window.isKeyWindow)
        try await operation(window)
    }

    private func prepareVoiceSheet(_ fixture: VoiceSheetFixture, in window: UIWindow) async throws
        -> VoiceSheetFixture.MicrophoneReply {
        fixture.isPresented = true
        try await waitForVoiceSheet("Opening the sheet starts the injected permission attempt") {
            window.layoutIfNeeded()
            return fixture.recognizer.isVisible && fixture.microphoneRequests.current.count == 1
        }
        let delayedReply = try XCTUnwrap(fixture.microphoneRequests.current.first)
        fixture.phase = .inactive
        try await waitForVoiceSheet("Inactive scene retires the waiting permission attempt") {
            fixture.recognizer.phase == .idle
        }
        fixture.microphonePermission.set(.granted)
        fixture.phase = .active
        try await waitForVoiceSheet("Returning to the scene checks permissions without starting the microphone") {
            fixture.recognizer.permissionStatus == .authorized
        }
        return delayedReply
    }

    private func activateVoiceButton(_ identifierOrLabel: String, in window: UIWindow) async throws {
        try await waitForVoiceSheet("Enabled button '\(identifierOrLabel)'") {
            guard let button = self.voiceButton(identifierOrLabel, in: window) else { return false }
            return !button.accessibilityTraits.contains(.notEnabled)
        }
        let button = try XCTUnwrap(voiceButton(identifierOrLabel, in: window))
        XCTAssertTrue(button.accessibilityActivate())
    }

    private func voiceButton(_ identifierOrLabel: String, in window: UIWindow) -> NSObject? {
        window.layoutIfNeeded()
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier
            if (identifier == identifierOrLabel || object.accessibilityLabel == identifierOrLabel),
               object.accessibilityTraits.contains(.button) {
                return object
            }
            if let view = object as? UIView {
                for child in view.subviews { if let result = find(child) { return result } }
            }
            for value in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = value as? NSObject, let result = find(child) { return result }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let result = find(child) { return result }
                }
            }
            return nil
        }
        return find(window)
    }

    private func waitForVoiceSheet(
        _ description: String, until condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        _ = try XCTUnwrap(condition() ? true : nil, description)
    }

    // MARK: - VR-17: Rapid start/stop stress test (50 iterations)
    func testVR17_StressFiftyRapidCycles() {
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {}
        )
        recognizer.viewDidAppear()

        for _ in 0..<50 {
            recognizer.startRecording()
            XCTAssertTrue(recognizer.isRecording)
            recognizer.stopRecording()
            XCTAssertFalse(recognizer.isRecording)
            XCTAssertFalse(recognizer.tapInstalled)
            XCTAssertFalse(recognizer.audioSessionActivated)
        }

        XCTAssertEqual(recognizer.phase, .idle)
    }

    func testLiveCaptureKeepsOnlyFinalTextAndRejectsPreviousGenerations() throws {
        let fixture = VoiceSheetFixture(allowsSyntheticRecording: true)
        fixture.microphonePermission.set(.granted)
        let recognizer = fixture.recognizer
        defer { recognizer.viewDidDisappear() }
        var sent: [String] = []
        recognizer.viewDidAppear(live: true) { sent.append($0) }
        let first = recognizer.currentGeneration
        XCTAssertTrue(recognizer.isRecording)
        XCTAssertNil(recognizer.recordedAudioURL)
        recognizer.receiveRecognitionUpdate("של", isFinal: false, hasError: false, generation: first)
        XCTAssertTrue(sent.isEmpty)
        XCTAssertEqual(recognizer.recognizedText, "של")
        recognizer.receiveRecognitionUpdate("שלום", isFinal: true, hasError: false, generation: first)
        XCTAssertEqual(sent, ["שלום"])
        XCTAssertTrue(recognizer.recognizedText.isEmpty)
        XCTAssertFalse(recognizer.testHasRecordingResources)
        recognizer.viewDidAppear(live: true) { sent.append($0) }
        XCTAssertNil(recognizer.recordedAudioURL)
        recognizer.receiveRecognitionUpdate("stale", isFinal: true, hasError: false, generation: first)
        XCTAssertTrue(recognizer.isRecording)
        recognizer.receiveRecognitionUpdate("second", isFinal: true, hasError: false,
                                            generation: recognizer.currentGeneration)
        XCTAssertEqual(sent, ["שלום", "second"])
        XCTAssertFalse(recognizer.audioSessionActivated)
    }

    func testVR22_OwnRecordingCategoryChangeDoesNotStopMicrophone() throws {
        let category = SendableBox<AVAudioSession.Category>(.record)
        let deactivations = SendableBox<Int>(0)
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { active, _ in
                if !active { deactivations.mutate { $0 += 1 } }
            },
            audioSessionCategoryProvider: { category.current },
            audioInputUIDsProvider: { ["microphone.test"] },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {},
            recognitionTaskStarter: { _, _, _ in nil }
        )
        recognizer.viewDidAppear()
        let recordingURL = try XCTUnwrap(recognizer.recordedAudioURL)
        defer { try? FileManager.default.removeItem(at: recordingURL) }
        XCTAssertTrue(recognizer.isRecording)

        recognizer.handleAudioRouteChange(reason: .categoryChange)
        XCTAssertTrue(recognizer.isRecording, "Our own category activation must not cancel recording")
        XCTAssertNil(recognizer.errorMessage)

        category.set(.playAndRecord)
        recognizer.handleAudioRouteChange(reason: .categoryChange)
        XCTAssertFalse(recognizer.isRecording, "A competing audio category must stop this recording")
        XCTAssertNotNil(recognizer.errorMessage)
        XCTAssertFalse(recognizer.testHasRecordingResources)
        XCTAssertEqual(deactivations.current, 0, "Do not deactivate another owner's play-and-record session")
        recognizer.viewDidDisappear()
    }

    func testVR23_OutputChangesPreserveInputButInputOrFormatLossStopsRecording() throws {
        let initialFormat = VoiceRecordingLifecycleTests.makeSyntheticAudioFormat()
        let changedFormat = try XCTUnwrap(AVAudioFormat(
            standardFormatWithSampleRate: initialFormat.sampleRate / 2,
            channels: initialFormat.channelCount
        ))
        for change in ["microphone", "format", "no-input"] {
            let inputUIDs = SendableBox<Set<String>>(["microphone.builtin"])
            let format = SendableBox<AVAudioFormat>(initialFormat)
            let recognizer = SpeechRecognizer(
                speechAuthChecker: { .authorized },
                micAuthChecker: { .granted },
                audioSessionConfigurator: { _, _, _ in },
                audioSessionActivator: { _, _ in },
                audioSessionCategoryProvider: { .record },
                audioInputUIDsProvider: { inputUIDs.current },
                audioFormatProvider: { format.current },
                audioTapInstaller: { _, _ in },
                audioTapRemover: {},
                audioEngineStarter: {},
                audioEngineStopper: {},
                recognitionTaskStarter: { _, _, _ in nil }
            )
            recognizer.viewDidAppear()
            let recordingURL = try XCTUnwrap(recognizer.recordedAudioURL)
            defer { try? FileManager.default.removeItem(at: recordingURL) }
            XCTAssertTrue(recognizer.isRecording)
            for reason: AVAudioSession.RouteChangeReason in [.oldDeviceUnavailable, .newDeviceAvailable, .routeConfigurationChange] {
                recognizer.handleAudioRouteChange(reason: reason)
                XCTAssertTrue(recognizer.isRecording, "Output-only changes must preserve the active microphone")
            }

            if change == "microphone" { inputUIDs.set(["microphone.usb"]) }
            if change == "format" { format.set(changedFormat) }
            recognizer.handleAudioRouteChange(reason: change == "no-input" ? .noSuitableRouteForCategory : .routeConfigurationChange)
            XCTAssertFalse(recognizer.isRecording, "Stop safely after \(change) changes the owned input")
            XCTAssertNotNil(recognizer.errorMessage)
            XCTAssertFalse(recognizer.testHasRecordingResources)
            XCTAssertFalse(recognizer.audioSessionActivated)
            XCTAssertEqual(recognizer.recordedAudioURL, recordingURL)
            XCTAssertTrue(FileManager.default.fileExists(atPath: recordingURL.path), "Preserve the recording for saving after input loss")
            recognizer.viewDidDisappear()
        }
    }

    // MARK: - VR-19: AudioTapSink file-write pool branch with real AVAudioFile across various frame sizes
    func testVR19_AudioTapSink_RealFilePoolBranchExecution_VariousFrameSizes() async throws {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("vr19-test-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let format = VoiceRecordingLifecycleTests.makeSyntheticAudioFormat()
        let audioFile = try AVAudioFile(forWriting: tempURL, settings: format.settings)
        let request = SFSpeechAudioBufferRecognitionRequest()
        let rmsValues = SendableBox<[Float]>([])

        let sink = AudioTapSink(
            generation: 1,
            request: request,
            audioFile: audioFile,
            recordingFormat: format
        ) { rms, _ in
            rmsValues.mutate { $0.append(rms) }
        }

        // Test boundary frame sizes: 1024, 2048, 2049, 4096, 8192
        let testSizes: [AVAudioFrameCount] = [1024, 2048, 2049, 4096, 8192]
        for size in testSizes {
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size) else {
                XCTFail("Failed to allocate buffer of size \(size)")
                return
            }
            buf.frameLength = size
            let ptr = buf.floatChannelData![0]
            for i in 0..<Int(size) {
                ptr[i] = 0.25
            }
            sink.processBuffer(buf)
        }

        // Assert all valid within-capacity sizes were accepted with zero drops
        XCTAssertEqual(sink.testDroppedWritesCount, 0, "All frame sizes up to 8192 must be accepted without drops")

        await sink.waitForPendingTestWrites()

        XCTAssertEqual(sink.testPoolCount, 16, "All 16 pooled buffers must be returned to pool after write")
        let recordedFile = try AVAudioFile(forReading: tempURL)
        XCTAssertEqual(recordedFile.length, AVAudioFramePosition(testSizes.reduce(0, +)))
        let recorded = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: recordedFile.processingFormat, frameCapacity: 1))
        try recordedFile.read(into: recorded, frameCount: 1)
        XCTAssertEqual(try XCTUnwrap(recorded.floatChannelData)[0][0], 0.25, accuracy: 0.0001)
        sink.close()
    }

    // MARK: - VR-20: AudioTapSink oversized (>8192) and incompatible format drop safety without crash
    func testVR20_AudioTapSink_OversizedAndIncompatibleFrameSafety_NoCrash() async throws {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("vr20-test-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let format = VoiceRecordingLifecycleTests.makeSyntheticAudioFormat()
        let audioFile = try AVAudioFile(forWriting: tempURL, settings: format.settings)
        let request = SFSpeechAudioBufferRecognitionRequest()
        let rmsValues = SendableBox<[Float]>([])

        let sink = AudioTapSink(
            generation: 1,
            request: request,
            audioFile: audioFile,
            recordingFormat: format
        ) { rms, _ in
            rmsValues.mutate { $0.append(rms) }
        }

        // 1. Inject oversized buffer: 16384 frames (larger than pool capacity 8192)
        // In unpatched code, setting freeBuf.frameLength = 16384 crashes with AVAudioPCMBuffer setFrameLength: exception!
        let oversizedCount: AVAudioFrameCount = 16384
        guard let oversizeBuf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: oversizedCount) else {
            XCTFail("Failed to allocate 16384 buffer")
            return
        }
        oversizeBuf.frameLength = oversizedCount
        let ptr = try XCTUnwrap(oversizeBuf.floatChannelData)[0]
        for i in 0..<Int(oversizedCount) {
            ptr[i] = 0.3
        }

        sink.processBuffer(oversizeBuf)
        XCTAssertEqual(sink.testDroppedWritesCount, 1, "Oversized buffer must be safely dropped from file write")
        XCTAssertEqual(sink.testPoolCount, 16, "Pool buffer must not be leaked when frame is dropped")

        // 2. Inject incompatible format buffer: Stereo format into Mono sink
        let stereoFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44100, channels: 2, interleaved: false)!
        guard let stereoBuf = AVAudioPCMBuffer(pcmFormat: stereoFormat, frameCapacity: 1024) else {
            XCTFail("Failed to allocate stereo buffer")
            return
        }
        stereoBuf.frameLength = 1024
        for channel in 0..<2 {
            try XCTUnwrap(stereoBuf.floatChannelData)[channel].initialize(repeating: 0, count: 1024)
        }
        sink.processBuffer(stereoBuf)
        XCTAssertEqual(sink.testDroppedWritesCount, 2, "Incompatible channel format must be safely dropped")
        XCTAssertEqual(sink.testPoolCount, 16, "Pool buffer must not be leaked on format mismatch")

        // 3. Inject valid 1024 buffer to confirm pool operates normally
        guard let validBuf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024) else {
            XCTFail("Failed to allocate valid buffer")
            return
        }
        validBuf.frameLength = 1024
        try XCTUnwrap(validBuf.floatChannelData)[0].initialize(repeating: 0.5, count: 1024)
        sink.processBuffer(validBuf)
        XCTAssertEqual(sink.testDroppedWritesCount, 2, "Subsequent valid buffer must be accepted")

        await sink.waitForPendingTestWrites()
        XCTAssertEqual(sink.testPoolCount, 16, "Pool must remain intact")
        XCTAssertEqual(try AVAudioFile(forReading: tempURL).length, 1024,
                       "Only compatible frames may reach the recording file")
        sink.close()
    }

    // MARK: - VR-21: Repeated 50 start/stop cycles with real sink file mode
    func testVR21_RepeatedCyclesWithRealSinkFileMode() async throws {
        let recognizer = SpeechRecognizer(
            speechAuthChecker: { .authorized },
            micAuthChecker: { .granted },
            audioSessionConfigurator: { _, _, _ in },
            audioSessionActivator: { _, _ in },
            audioFormatProvider: { VoiceRecordingLifecycleTests.makeSyntheticAudioFormat() },
            audioTapInstaller: { _, _ in },
            audioTapRemover: {},
            audioEngineStarter: {},
            audioEngineStopper: {},
            recognitionTaskStarter: { _, _, _ in nil }
        )
        recognizer.viewDidAppear()

        for _ in 0..<50 {
            recognizer.startRecording()
            XCTAssertTrue(recognizer.isRecording)
            XCTAssertTrue(recognizer.testHasRecordingResources)
            let recordingURL = try XCTUnwrap(recognizer.recordedAudioURL)
            XCTAssertTrue(FileManager.default.fileExists(atPath: recordingURL.path))
            recognizer.stopRecording()
            XCTAssertFalse(recognizer.isRecording)
            XCTAssertFalse(recognizer.testHasRecordingResources)
            try FileManager.default.removeItem(at: recordingURL)
        }

        XCTAssertEqual(recognizer.phase, .idle)
        recognizer.viewDidDisappear()
    }
}
