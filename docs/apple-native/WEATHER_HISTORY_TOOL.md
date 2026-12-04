# Original Weather history Tool presentation

The existing `AppleNativeTool(kind: .weather)` now presents the four historical
WeatherKit operations returned by the original shared service: `dailySummary`,
`hourlyStatistics`, `dailyStatistics` and `monthlyStatistics`. The original
forecast, current conditions, alerts, availability, Apple attribution, legal
link and copy response paths remain in the same card.

## Native dataset semantics

Temperature and precipitation stay separate. Each dataset keeps its actual
source order, returned rows, units, total count and truncation flag. Repeated
dates or indices remain separate display occurrences. A card reports the
number of returned rows, while a native total or truncation flag appears only
when the service supplied it. Empty datasets remain explicit; missing
historical payloads do not create a dataset or synthetic records.

Daily summaries show their native dates. Hourly and daily statistics show
Apple's UTC hour-of-year and day-of-year indices. Monthly statistics show the
native Gregorian month index. The UI never infers an observation date from
these indices. Temperature and precipitation retain their own baseline dates
and metadata. Percentile measurements, average temperatures, precipitation,
snowfall and precipitation probabilities keep the actual numeric values and
units; probabilities are labeled on the original zero-to-one scale.

The helper creates only the existing `NativeUIBlock`/`NativeUIListItem`
presentation values. It issues no service request, action grant, weather URL,
provider identity or new rendering engine. The original legal-attribution
action and raw result remain authoritative. Display occurrence IDs identify
the dataset and original array position; they are not resource handles.

## Original transport

Only the Weather Broker return path changes from the legacy generic
`JSONEncoder.dateEncodingStrategy = .iso8601` to the existing
`HanlinAppleJSONValueTransport.encodedDTOData`. This preserves represented
fractional native dates through the original shared formatter. The history
card decodes with the matching original `decodedDTOData` and formats dates
with that same production codec. Other families retain their own routes.
No second temporal parser or provider is introduced.

## Verification boundaries

The new App suite has 10 methods / 30 planned executions covering independent
datasets and repeated occurrences, eight existing forecast operations, native
period indices, separate fractional baselines, dataset-specific metadata and
paging, explicit false/true flags, missing values, empty arrays and unchanged
original DTO bytes. These are explicit projection fixtures, not live weather
observations. They invoke no network, WeatherKit account operation or grant.

The original Weather leaf `9f7c8257990a8a61335de3b3bdb360deca001d36` retains
its six Swift/test blobs from `00edb88a4ca2dd84d58d651e1573abccffb91f1a`:
actual iOS 13 methods / 50 executions PASS, original iOS build-for-testing
PASS and original generated schema/TypeScript checks PASS. Those gates are
source-specific and are not rerun or relabeled as App presentation acceptance.

This new UI source is subject to grammar and peer review. Its 30 App cases,
mounted UI and live entitled WeatherKit/provider acceptance remain NOT_RUN
until their original owners execute the applicable gates. Thirty new EN/HE
catalog entries preserve all 634 earlier objects; final native localization
verification is recorded separately against the frozen resulting catalog.
