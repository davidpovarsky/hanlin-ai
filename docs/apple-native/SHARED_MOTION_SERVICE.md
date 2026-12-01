# Shared Core Motion service

Source unit: PRO-02, branch `hanlin/pro02-apple-hardware`, based on
`dad0d8d8746e53b7c33b2e31716a9ce160684241`.

This implements the Core Motion portion of Apple Native Tools v1.2 wave 4
(Asana `1221037366220771`). It does not declare the remaining HealthKit,
HomeKit, Bluetooth, NFC, AR/RoomPlan, screen capture or CloudKit work complete.

## Public contract

The original `HanlinScriptDeviceServices` product exports:

```swift
public struct HanlinAppleMotionService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinMotionProgress) async -> Void
    public init()
    @MainActor public func execute(
        _ request: HanlinMotionRequest,
        progress: ProgressHandler? = nil
    ) async throws -> HanlinMotionResult
    @MainActor public static func capabilities() -> HanlinMotionCapabilities
}
```

`HanlinMotionRequest` has `init(operation:)`, mutable typed optional parameters,
`decode(_:)`, and `validate()`. The operation-specific schema is generated from
`HanlinAppleCapabilityCatalog+Motion.swift`, including response definitions.
`HanlinAppleCapabilityCatalog.typeScriptDeclarations()` is the original strict
TypeScript generator; no parallel schema generator or operation registry is added.

| Operation | Required parameters | Actual native work |
|---|---|---|
| `motion.capabilities` | None | Nonprompt native sensor/metric availability, attitude frames, permission state and actual host usage-description presence |
| `motion.authorization_status` | None | The same nonprompt capability snapshot; authorization is reported per native service |
| `motion.query_pedometer` | `startDate`, `endDate`, `timeoutSeconds` | `CMPedometer.queryPedometerData(from:to:withHandler:)` |
| `motion.capture` | `sensor`, `durationSeconds`, `intervalSeconds` | Finite native updates from the selected sensor |

Capture accepts `accelerometer`, `gyroscope`, `magnetometer`, `deviceMotion`,
`relativeAltitude`, `absoluteAltitude` and `pedometer`. Optional parameters are
`maximumSampleCount`, `includeSamples` (default true) and `referenceFrame`
(device motion only, default `xArbitraryZVertical`). Dates require explicit ISO
8601 time zones on the wire. Start must precede end. Unknown, wrong-operation
and explicit null parameters fail before native access. Swift and wire callers
receive the same validation.

Timing must be positive, finite, and representable as native `UInt64`
nanoseconds. The optional sample count must be a positive exact JavaScript
integer. These are transport/runtime representation bounds; the service adds
no product duration, sample-count, or concurrent-job quota.

## Native lifetime, concurrency and backpressure

One `CMMotionManager` owns the four raw/device-motion channels. Each invocation
has its own lease, deadline, observations and result. A channel requests the
fastest interval among its current leases; removing a lease restores the
remaining interval and the last lease stops the native channel. One native
device-motion channel cannot simultaneously use two attitude frames; that
specific conflict is an explicit typed error. There is no unrelated job limit.

Each native callback immediately copies scalar values into a bounded latest
sample buffer. Per-channel operation queues are distinct because Apple may
cancel queued operations when stopping updates. No callback waits for UI or
creates a task for every sensor sample. Each invocation samples current native
values at its requested observation interval, deduplicating measurement times.
This is an observation API, not a lossless sensor recorder. `includeSamples:false`
retains statistics and the latest sample while progress can receive observations.

A separate finite deadline stops the native lease even while its progress
consumer is slow. Cancellation and foreground-to-background transitions also
release native resources; no capture silently restarts after returning to the
foreground. Progress callbacks must return and cooperate with cancellation for
their own task to finish. An uncooperative callback cannot prolong the native
deadline, but cannot be forcibly removed from the caller's Swift task.

Altimeter and pedometer capture use native invocation-owned managers and
bounded callback handoffs. Every start is balanced by the corresponding stop,
including native errors. Late callbacks cannot mutate completed results.

Historical pedometer queries are different: Apple offers no history-query
cancellation handle. A caller timeout or cancellation completes the waiter
once and ignores late values. The query retains its actual native manager until
Apple calls its completion. The service never calls `stopUpdates()` and claims
that it cancelled an unrelated historical query.

## Availability and permission

Only the installed public Core Motion APIs are used. The installed iOS 27.0 and
macOS 27.0 headers were read on the authorized Scaleway Mac; no compiler, native
test or simulator was started as part of that read.

The SDK marks `CMMotionManager` and `CMAltimeter` unavailable on macOS. This
service reports `unsupportedByPlatform` there and throws a typed error for data
operations. An iOS simulator without a sensor reports `unavailable`; it does
not receive synthesized samples. Catalyst uses the actual iOS API's reported
hardware availability. watchOS/visionOS are not claimed by this implementation.

The app must supply nonempty `NSMotionUsageDescription`. PRO-03 owns the Hanlin
and MiniApps plist/build integration; this source unit edits neither plist.
The service rejects a missing key before calling an API that can terminate a
misconfigured host. Discovery does not prompt. Explicit data operations may
trigger Apple's normal first-use permission flow. Already denied/restricted
states are returned explicitly. Capture and a first-use permission prompt
require the foreground application; authorized history queries can be used
from an app-intent context as allowed by Apple.

`CMMotionManager` exposes no public authorization-status getter. Its status is
`notExposedByNativeAPI`, never a guessed copy of pedometer/altimeter authorization.
Hardware availability, app capability policy, OS authorization and executed
operations are separate facts. True-north attitude requires native magnetometer
and location availability; native movement/true-north failures are preserved.
This service does not start a location session or change system settings.

## Results and errors

Every result contains the operation, completion status and a samples array.
Optional `capabilities`, `pedometer`, `capture`, `latestSample` and `failure`
carry the applicable typed result.

| Status | Meaning |
|---|---|
| `completed` | The finite request completed, or the caller's sample count was reached |
| `noData` | The native operation produced no observed data; no zero-valued measurement is invented |
| `partial` | A native error followed actual observations; NSError domain/code/description and only observed data are retained |
| `cancelled` | The task was cancelled after observations; before any observations it throws `CancellationError` |
| `interrupted` | The application entered the background and its native capture was stopped |

Missing native optional metrics remain absent. Counts use decimal strings,
including steps/floors, to avoid JavaScript integer rounding. Vector units are
g, radians/second and microteslas; attitude angles are radians, heading degrees,
altitude meters, pressure kilopascals, pace seconds/meter and cadence steps/second.
Native negative heading/accuracy sentinels are preserved and documented as invalid.

Sensor time is the unchanged `CMLogItem.timestamp`. Pedometer values retain the
actual native date interval and numeric start/end timestamps in seconds since
1970 so an ISO8601 second-resolution host encoder cannot erase subsecond data.
`observedAt` is separate wall-clock receipt time.
Statistics report configured native intervals separately from observed native
timestamp cadence. Pedometer/altimeter native delivery cadence is controlled by
Apple, not by the observation interval. `nativeStopRequested` records that the
native stop API was called or this lease released; it is not a fabricated
asynchronous acknowledgment from the OS.

The original `HanlinSystemServicesBroker` enforces its existing operation and
capability scope, forwards progress and encodes the same result. Family and
capability ID are `motion`; the original tool catalog registers `apple_motion`
through `AppleNativeTool.Kind.allCases`. The original direct-agent/free-code,
Swift, Expo and NativeScript adapters reach `apple.invoke` with the same operation
ID and schema revision. The service adds no second host store or dispatcher.

## Presentation contract

PRO-02 supplies typed result/progress forwarding through the original tool
presentation contracts and result retention. PRO-01 owns dedicated visual and
composer interactions. A dedicated motion composer remains absent in this unit;
the complete request parameters are available through the catalog and tool schema.
No public standalone Core Motion app deep link exists in this contract. Native
results can be inspected or copied through the existing result presentation.

## Evidence and remaining gates

At source development time, native build, simulator, hardware and consumer-E2E
gates are **NOT_RUN**. Static review does not satisfy them. PRO-03 admits each
immutable source selection to the existing Mac queue and owns manifest/plist
integration. Simulator capability/unavailable/cancellation results must not be
reported as positive accelerometer, pedometer or altimeter evidence.

Required physical acceptance includes actual sensor samples and timestamps,
real pedometer history/capture, relative and supported absolute altitude,
permission allow/deny/revocation, finite deadline and count termination, parallel
lease cancellation without stopping another consumer, reference-frame conflict,
background interruption, slow progress/backpressure and each original caller
route. Missing hardware leaves these gates open without blocking source work.

Primary API references:

- https://developer.apple.com/documentation/coremotion/cmmotionmanager
- https://developer.apple.com/documentation/coremotion/cmpedometer
- https://developer.apple.com/documentation/coremotion/cmaltimeter
- https://developer.apple.com/documentation/coremotion/getting-processed-device-motion-data
- https://developer.apple.com/documentation/coremotion/cmattitudereferenceframe/xtruenorthzvertical
- https://developer.apple.com/documentation/bundleresources/information-property-list/nsmotionusagedescription
- Installed Xcode 27.0 SDK CoreMotion headers: `CMMotionManager.h`, `CMPedometer.h`,
  `CMAltimeter.h`, `CMDeviceMotion.h`, `CMLogItem.h`, `CMAltitude.h`,
  `CMAbsoluteAltitude.h`, `CMAttitude.h`, `CMAuthorization.h` and `CMError.h`.
