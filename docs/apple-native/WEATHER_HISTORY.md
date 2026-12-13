# Original WeatherKit summaries and historical statistics

## Source scope

This continuation extends the existing HanlinWeatherOperationRequest, HanlinAppleWeatherService.execute, native unit converter, pagination helper and Weather family catalog. It does not create a weather provider, cache, forecast reconstruction, location permission flow, Host grant or renderer. The original eight forecast/attribution operations keep their request keys and defaults. Their responses omit the four new optional history fields.

Base: 373ced423e112c76eba83b122d10eb3103d1a94a. Isolated branch: hanlin/completion-weather-history-a88b616f. Ownership proof: personal-next-weather/SEVEN-PATH-ALLOCATION-PROOF-01.json, SHA256 d06b84a744fdf0ffdebef7c471018fe4dc56d23fd6565fdd90466b0a8d9c919d.

## Four operations

| Operation ID | Native query | Native datasets and periods |
| --- | --- | --- |
| weather.dailySummary | WeatherService.dailySummary | Temperature high/low and precipitation/snowfall observations with their actual native dates |
| weather.hourlyStatistics | WeatherService.hourlyStatistics | Temperature p10/p50/p90; native UTC hour-of-year indices |
| weather.dailyStatistics | WeatherService.dailyStatistics | Temperature high/low averages and precipitation probability/amount/snowfall; native UTC day-of-year indices |
| weather.monthlyStatistics | WeatherService.monthlyStatistics | Temperature and precipitation statistics; native Gregorian month indices |

The public request remains HanlinWeatherOperationRequest. Each history operation accepts operation, coordinate, units, startDate, endDate, limit and offset. Coordinate is mandatory. Units default to metric through the original implementation. Dates are either both absent or a finite, strictly ordered pair; JSON timestamps require explicit time zones. The schema expresses the paired fields with dependentRequired, and the original decoder independently enforces them.

When dates are present, the exact DateInterval is passed to the corresponding native forDaysIn, forHoursIn or forMonthsIn overload. With no dates, the native default overload is called. Hanlin does not turn a forecast into historical data or invent an interval. Apple currently documents default summaries for the last 30 days including today; daily statistics from 30 days ago through 10 days ahead; hourly statistics for the current day's 24 hours; and monthly statistics for all 12 months. These are provider defaults, not locally synthesized records. Apple documents one-year interval caps for daily summaries, daily statistics and monthly statistics. Actual provider errors, horizons, regional/account restrictions and entitlements remain authoritative.

## Results and provenance

The existing result adds one optional typed field per operation: dailySummary, hourlyStatistics, dailyStatistics or monthlyStatistics. Temperature and precipitation remain separate arrays in their native order. Missing days or months are not joined, padded, interpolated or replaced. A wrapped monthly order such as December, January, February remains in that order.

Each statistics dataset retains its own baselineStartDate. Daily/monthly containers name temperatureBaselineStartDate and precipitationBaselineStartDate separately because they must not be assumed equal. Hourly temperature retains baselineStartDate. The UTC day/hour index and Gregorian month are copied directly from the public WeatherKit values; neither dates nor a local time zone are inferred from them.

The original temperature and precipitation amount converters supply explicit metric/imperial unit identifiers. Probability is preserved as the native fraction. Native WeatherMetadata is projected by the existing metadata converter for every dataset. Existing metadata, totalCounts and truncated dictionaries use these keys:

- dailySummary.temperature and dailySummary.precipitation
- hourlyStatistics.temperature
- dailyStatistics.temperature and dailyStatistics.precipitation
- monthlyStatistics.temperature and monthlyStatistics.precipitation

The original limit/offset helper is applied independently to each native array. Totals describe native records received, and truncated describes caller paging over those records. It does not assert that Apple's provider covered all requested history. Omitted limit returns the received native array; large offsets produce an empty page with the native total.

Every real service response uses the original WeatherService.attribution call and retains its service name, marks and legal attribution. Live authorization/quota/entitlement errors propagate; no fallback values are substituted. Cancellation is checked before validation/provider work, after attribution, after each new native query and before return.

## Catalog and consumer integration

The existing weatherOperations family array supplies the four descriptors to the original global catalog. Only the per-family source is edited. The original Host dynamically routes weather.* through the existing typed decoder and service; Host authority, required operation grants and capability scope remain unchanged.

Native DTOs retain Date values. Canonical serialization is verified through the existing HanlinAppleJSONValueTransport.encodedDTOData / decodedDTOData functions. At this leaf's base, the generic Host appleJSON helper still uses JSONEncoder.iso8601 and can lose subsecond precision. Root owns the narrow Weather Host adoption of the original canonical codec; native DTO/source validation is not evidence of that future integration.

Weather changes and historical comparisons remain outside this four-operation continuation. No exact-item Weather-app URL is invented. Physical UI, live signed-account service requests, deployed consumers and full App acceptance are separate gates.

## Focused verification

The new HanlinAppleWeatherHistoryTests contains 13 methods / 50 planned iOS executions:

- Native-default requests and explicit zoned intervals across all four operations.
- Sixteen invalid requests rejected by the original typed decoder.
- Original global discovery and closed operation-specific response schemas; coupled date fields.
- Four fractional-date cases through the original canonical DTO codec, with unequal baselines and independent arrays.
- Absence of new optional fields on an unrelated original result.
- Actual Apple Codable DayTemperatureSummary, DayPrecipitationSummary, DayTemperatureStatistics, DayPrecipitationStatistics, HourTemperatureStatistics and monthly values, projected in both unit systems.
- Native leap-year day/hour indices, percentiles, probabilities, wrapped month order and original independent pagination including Int.max offset.
- Cancellation before attribution or native WeatherKit requests for each new operation.
- Export of the original generated TypeScript, eight request/response schemas, sixteen valid native-projection/request fixtures and twenty-four invalid fixtures. The TypeScript fixture additionally requires eight malformed/missing responses to fail compilation.

The public WeatherKit Codable test values are explicit fixtures, not live provider observations. The original native framework is imported and decoded; no replacement WeatherKit types or alternate service are introduced. No existing forecast suite is modified or selected again. Initial grammar checks are not native typechecking or runtime proof. Exact source-bound build/test and cross-runtime evidence is recorded separately under weather-history.

## Primary references checked on 2026-12-04

- Installed Xcode 27 iPhoneOS WeatherKit swiftinterface, SHA256 86999413e56006623862577e7e26b4d760ebf35d18dd2ea90b21765fbe9a2383. The history APIs are public from iOS 18; this existing Hanlin component and catalog retain their iOS 27 deployment floor.
- https://developer.apple.com/documentation/weatherkit/weatherservice
- https://developer.apple.com/documentation/weatherkit/weatherservice/dailysummary(for:fordaysin:including:)
- https://developer.apple.com/documentation/weatherkit/weatherservice/dailystatistics(for:fordaysin:including:)
- https://developer.apple.com/documentation/weatherkit/weatherservice/hourlystatistics(for:forhoursin:including:)
- https://developer.apple.com/documentation/weatherkit/weatherservice/monthlystatistics(for:formonthsin:including:)
- https://developer.apple.com/videos/play/wwdc2024/10067/


## Verified component evidence — 2026-12-04

Native source SHA: 00edb88a4ca2dd84d58d651e1573abccffb91f1a. The later documentation-only handoff does not change any Swift source or test blob.

| Gate | Actual result | Evidence |
| --- | --- | --- |
| Original four-module iOS 27 arm64 build-for-testing | PASS, 208 source/profile files unchanged, 0 runtime tests | BFT-RESULT-01.json; job_147248c1e2a4 |
| New Weather history suite on an explicitly released, already-booted iOS 27 simulator | PASS, 13 methods / 50 executions, 0 failures; no recompile | RUNTIME-RESULT-02.json; job_e7ba96d3d5d4 |
| Actual native-emitted request/response schemas | 8 schemas, 16 valid fixtures accepted and 24 malformed fixtures rejected | CROSS-RUNTIME-00ED-01.json |
| Original installed Expo and NativeScript TypeScript compilers | Both strict compilations PASS, including 8 expected negative assertions; input/compiler hashes unchanged | Same cross-runtime receipt |

The native runtime log is SHA256 f535d1a84a7c83b154f44fb9a212d3727072f61c832b221731e6e0d5fcd37920. The runtime result is SHA256 49fd4e58cf74cf575b1e86f2e4c596f152ebe48a48b6212ea196dc13ea65fb41. The cross-runtime result is SHA256 350f516ce9e050e4a8fcfb49e344acf1bea59462fb345eadfd3c4e3a98abb38d. The frozen source manifest is SHA256 ee640e55d2bcc9f5463aefec9a4f1037a33eb03b62a27f8c2cf4ee583a591c41.

Actual Expo package metadata is 6.0.2 while its installed executable reports 6.0.3; both are recorded separately. NativeScript metadata and executable both report 5.9.3. Nothing was installed or patched for the compiler checks. The checks execute the existing compilers under Node, not a runtime bridge invocation.

The first runtime attempt is retained as BOOT_FAILED_ZERO_TESTS: the dedicated personal simulator could not boot because CoreSimulator's process buffer was insufficient. No source or assertion changed. After a fresh owner/lease/process check, the existing Vision simulator's owner explicitly released it; the identical built product then passed all 50 cases. Neither OS limits nor other owners' simulators were changed. At 10:33:15 UTC, the test driver and supervisor were gone, the existing workspace/job locks were independently verified released, and the borrowed simulator was released again with its Booted state preserved.

GCP evidence root: /mnt/development/projects/evidence/hanlin-completion-a88b616f/weather-history. Exact native logs, generated artifacts, failure receipts and resource observations are in native-readback-00ed. These results validate original native value projection, request admission, canonical DTO encoding and schema/type contracts. They do not establish live signed-account WeatherKit responses, physical UI, full App acceptance or the root-owned future Weather Host canonical-date integration.
