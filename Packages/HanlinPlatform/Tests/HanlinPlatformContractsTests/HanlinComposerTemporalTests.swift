import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Native composer temporal contracts")
struct HanlinComposerTemporalTests {
    @Test func civilDatesDoNotMoveAcrossTimeZones() throws {
        for zone in ["Pacific/Kiritimati", "Pacific/Honolulu", "Asia/Jerusalem"] {
            let timeZone = try #require(TimeZone(identifier: zone))
            let date = try #require(HanlinComposerTemporalValue.date(
                from: .string("2028-02-29"), kind: .date, timeZone: timeZone
            ))
            #expect(HanlinComposerTemporalValue.value(from: date, kind: .date, timeZone: timeZone)
                == .string("2028-02-29"))
        }
    }

    @Test func calendarValidationRejectsNormalizationAndTrailingData() {
        for raw in ["2026-02-29", "1500-02-29", "1900-02-29", "2026-04-31", "2026-13-01", "0000-01-01",
                    "2026-1-01", "2026-01-01\n", "2026-01-01T00:00:00Z"] {
            #expect(!HanlinComposerTemporalValue.isValidDate(raw), "\(raw)")
        }
        #expect(HanlinComposerTemporalValue.isValidDate("2028-02-29"))
        for raw in ["24:00:00", "12:60:00", "12:00:60", "1:00:00", "12:00:00\n"] {
            #expect(!HanlinComposerTemporalValue.isValidTime(raw), "\(raw)")
        }
        #expect(HanlinComposerTemporalValue.isValidTime("23:59:59"))
    }

    @Test func timestampsRequireOffsetsAndRangesOrderActualInstants() throws {
        let start = try #require(HanlinComposerTemporalValue.dateTime("2026-12-01T10:00:00+02:00"))
        let equivalent = try #require(HanlinComposerTemporalValue.dateTime("2026-12-01T08:00:00Z"))
        #expect(start == equivalent)
        #expect(HanlinComposerTemporalValue.dateTime("2026-12-01T08:00:00") == nil)
        #expect(HanlinComposerTemporalValue.dateTime("2026-02-30T08:00:00Z") == nil)
        #expect(HanlinComposerTemporalValue.dateTime("2026-12-01T08:00:00+24:00") == nil)
        #expect(HanlinComposerTemporalValue.dateTime("2026-12-01T08:00:00Z\n") == nil)
        let field = HanlinComposerField(key: "window", title: "Window", kind: .dateRange, required: true)
        let valid: HanlinJSONValue = .object([
            "start": .string("2026-12-01T10:00:00+02:00"),
            "end": .string("2026-12-01T09:00:00Z")
        ])
        #expect(field.validationIssues(for: valid).isEmpty)
        #expect(!field.validationIssues(for: .object([
            "start": .string("2026-12-01T08:00:00.123456789Z"),
            "end": .string("2026-12-01T08:00:00.123456788Z")
        ])).isEmpty)
        #expect(!field.validationIssues(for: .object([
            "start": .string("2026-12-01T09:00:00Z"),
            "end": .string("2026-12-01T10:00:00+02:00")
        ])).isEmpty)
        #expect(!field.validationIssues(for: .object([
            "start": .string("2026-12-01T08:00:00Z")
        ])).isEmpty)
        #expect(!field.validationIssues(for: .object([
            "start": .string("2026-12-01T08:00:00Z"),
            "end": .string("2026-12-01T09:00:00Z"), "unexpected": .bool(true)
        ])).isEmpty)
    }

    @Test func durationKeepsFractionalSecondsAndOnlyCallerBounds() {
        let unbounded = HanlinComposerField(key: "duration", title: "Duration", kind: .duration)
        #expect(unbounded.validationIssues(for: .number(0.125)).isEmpty)
        #expect(unbounded.validationIssues(for: .number(1_000_000_000)).isEmpty)
        #expect(unbounded.validationIssues(for: .integer(0)).isEmpty)
        let invalidValues: [HanlinJSONValue] = [.number(-0.1), .number(.infinity), .bool(true), .string("60")]
        for invalid in invalidValues {
            #expect(!unbounded.validationIssues(for: invalid).isEmpty)
        }
        let bounded = HanlinComposerField(key: "duration", title: "Duration", kind: .duration,
            minimum: 5, maximum: 10)
        #expect(bounded.validationIssues(for: .number(7.5)).isEmpty)
        #expect(!bounded.validationIssues(for: .integer(11)).isEmpty)
        #expect(!bounded.validationIssues(for: .integer(4)).isEmpty)
    }

    @Test func nativeTemporalFieldsRoundTripThroughAuthorManifestAndDraft() throws {
        let raw = Data(#"""
        {"panels":[{"id":"schedule","title":"תזמון","fields":[
          {"key":"day","title":"יום","kind":"date","defaultValue":"2028-02-29"},
          {"key":"time","title":"שעה","kind":"time","defaultValue":"23:59:59"},
          {"key":"at","title":"מועד","kind":"dateTime","defaultValue":"2026-12-01T09:30:00+02:00"},
          {"key":"range","title":"טווח","kind":"dateRange","defaultValue":{"start":"2026-12-01T08:00:00Z","end":"2026-12-01T09:00:00Z"}},
          {"key":"delay","title":"משך","kind":"duration","defaultValue":0.5}
        ]}]}
        """#.utf8)
        let config = try JSONDecoder().decode(HanlinComposerConfiguration.self, from: raw)
        try config.validateDefinition()
        #expect(config.validationIssues(for: config.defaultValues).isEmpty)
        #expect(try JSONDecoder().decode(HanlinComposerConfiguration.self,
            from: JSONEncoder().encode(config)) == config)
        let required = HanlinComposerField(key: "date", title: "Date", kind: .date, required: true)
        #expect(!required.validationIssues(for: nil).isEmpty)
        #expect(!required.validationIssues(for: .null).isEmpty)
        #expect(!required.validationIssues(for: .number(0)).isEmpty)
        #expect(HanlinComposerTemporalValue.date(from: nil, kind: .dateTime) == nil)
    }
}
