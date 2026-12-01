import Foundation

/// These IDs select native factories. Caller strings are never passed to HKUnit's parser.
public enum HanlinHealthUnitID: String, Codable, CaseIterable, Hashable, Sendable {
    case preferred, count, percent
    case gram, milligram, microgram, kilogram, ounce, pound, stone
    case meter, centimeter, millimeter, kilometer, inch, foot, yard, mile
    case liter, milliliter, fluidOunceUS, fluidOunceImperial, cupUS, cupImperial
    case second, millisecond, minute, hour, day
    case joule, kilojoule, kilocalorie
    case celsius, fahrenheit, kelvin
    case pascal, millimeterOfMercury, centimeterOfWater, atmosphere
    case siemen, microsiemen, internationalUnit, decibelAWeightedSoundPressureLevel, decibelHearingLevel
    case hertz, watt, volt, millivolt, diopter, prismDiopter, radian, degree, lux, appleEffortScore
    case countPerSecond, countPerMinute, meterPerSecond, kilometerPerHour, milePerHour
    case literPerMinute, milliliterPerKilogramMinute, milligramPerDeciliter, millimolePerLiterGlucose
    case kilocaloriePerKilogramHour
}

#if os(iOS)
import HealthKit

enum HanlinAppleHealthUnits {
    static func native(_ id: HanlinHealthUnitID) throws -> HKUnit {
        switch id {
        case .preferred: throw HanlinAppleHealthError.invalidRequest("preferred_unit_requires_native_store_lookup")
        case .count: .count()
        case .percent: .percent()
        case .gram: .gram()
        case .milligram: .gramUnit(with: .milli)
        case .microgram: .gramUnit(with: .micro)
        case .kilogram: .gramUnit(with: .kilo)
        case .ounce: .ounce()
        case .pound: .pound()
        case .stone: .stone()
        case .meter: .meter()
        case .centimeter: .meterUnit(with: .centi)
        case .millimeter: .meterUnit(with: .milli)
        case .kilometer: .meterUnit(with: .kilo)
        case .inch: .inch()
        case .foot: .foot()
        case .yard: .yard()
        case .mile: .mile()
        case .liter: .liter()
        case .milliliter: .literUnit(with: .milli)
        case .fluidOunceUS: .fluidOunceUS()
        case .fluidOunceImperial: .fluidOunceImperial()
        case .cupUS: .cupUS()
        case .cupImperial: .cupImperial()
        case .second: .second()
        case .millisecond: .secondUnit(with: .milli)
        case .minute: .minute()
        case .hour: .hour()
        case .day: .day()
        case .joule: .joule()
        case .kilojoule: .jouleUnit(with: .kilo)
        case .kilocalorie: .kilocalorie()
        case .celsius: .degreeCelsius()
        case .fahrenheit: .degreeFahrenheit()
        case .kelvin: .kelvin()
        case .pascal: .pascal()
        case .millimeterOfMercury: .millimeterOfMercury()
        case .centimeterOfWater: .centimeterOfWater()
        case .atmosphere: .atmosphere()
        case .siemen: .siemen()
        case .microsiemen: .siemenUnit(with: .micro)
        case .internationalUnit: .internationalUnit()
        case .decibelAWeightedSoundPressureLevel: .decibelAWeightedSoundPressureLevel()
        case .decibelHearingLevel: .decibelHearingLevel()
        case .hertz: .hertz()
        case .watt: .watt()
        case .volt: .volt()
        case .millivolt: .voltUnit(with: .milli)
        case .diopter: .diopter()
        case .prismDiopter: .prismDiopter()
        case .radian: .radianAngle()
        case .degree: .degreeAngle()
        case .lux: .lux()
        case .appleEffortScore: .appleEffortScore()
        case .countPerSecond: HKUnit.count().unitDivided(by: .second())
        case .countPerMinute: HKUnit.count().unitDivided(by: .minute())
        case .meterPerSecond: HKUnit.meter().unitDivided(by: .second())
        case .kilometerPerHour: HKUnit.meterUnit(with: .kilo).unitDivided(by: .hour())
        case .milePerHour: HKUnit.mile().unitDivided(by: .hour())
        case .literPerMinute: HKUnit.liter().unitDivided(by: .minute())
        case .milliliterPerKilogramMinute:
            HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))
        case .milligramPerDeciliter:
            HKUnit.gramUnit(with: .milli).unitDivided(by: .literUnit(with: .deci))
        case .millimolePerLiterGlucose:
            HKUnit.moleUnit(with: .milli, molarMass: HKUnitMolarMassBloodGlucose).unitDivided(by: .liter())
        case .kilocaloriePerKilogramHour:
            HKUnit.kilocalorie().unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .hour()))
        }
    }

    static func compatible(with type: HKQuantityType) throws -> [HanlinHealthUnitDescriptor] {
        try HanlinHealthUnitID.allCases.filter { $0 != .preferred }.compactMap { id in
            let unit = try native(id)
            return type.is(compatibleWith: unit) ? .init(id: id, nativeUnit: unit.unitString) : nil
        }
    }

    static func value(_ quantity: HKQuantity?, in unit: HKUnit) throws -> HanlinHealthQuantity? {
        guard let quantity else { return nil }
        guard quantity.is(compatibleWith: unit) else {
            throw HanlinAppleHealthError.unsupportedUnit(unit.unitString)
        }
        let value = quantity.doubleValue(for: unit)
        guard value.isFinite else { throw HanlinAppleHealthError.nativeValue("nonfinite_quantity") }
        return .init(value: value, unit: unit.unitString)
    }

    static func options(_ values: [HanlinHealthStatistic], type: HKQuantityType,
                        unit: HKUnit, separateBySource: Bool) throws -> HKStatisticsOptions {
        try validateStatistics(values, type: type)
        guard type.is(compatibleWith: unit) else { throw HanlinAppleHealthError.unsupportedUnit(unit.unitString) }
        var result: HKStatisticsOptions = []
        for value in values {
            switch value {
            case .sum: result.insert(.cumulativeSum)
            case .average: result.insert(.discreteAverage)
            case .minimum: result.insert(.discreteMin)
            case .maximum: result.insert(.discreteMax)
            }
        }
        if separateBySource { result.insert(.separateBySource) }
        return result
    }

    static func validateStatistics(_ values: [HanlinHealthStatistic], type: HKQuantityType) throws {
        guard !values.isEmpty, Set(values).count == values.count else {
            throw HanlinAppleHealthError.invalidRequest("distinct_statistics_required")
        }
        let cumulative = type.aggregationStyle == .cumulative
        guard cumulative ? values == [.sum] : !values.contains(.sum) else {
            throw HanlinAppleHealthError.invalidRequest("statistics_incompatible_with_native_aggregation_style")
        }
    }
}
#endif
