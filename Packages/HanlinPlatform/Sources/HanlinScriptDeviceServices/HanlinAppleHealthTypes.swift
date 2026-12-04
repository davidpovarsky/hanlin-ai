#if os(iOS)
import Foundation
import HealthKit

/// Known public type constants from the installed iPhoneOS27.0 SDK. Untrusted
/// identifiers must match this table before a nonfailable native constructor runs.
/// This is a type map inside the original Health service, not another API catalog.
enum HanlinAppleHealthTypes {
    struct Definition: Sendable {
        let type: HKObjectType
        let kind: HanlinHealthTypeKind
        let categoryValues: [HanlinHealthCategoryValue]
    }

    static let quantityIdentifiers: [HKQuantityTypeIdentifier] = [
        .appleSleepingWristTemperature,
        .bodyFatPercentage,
        .bodyMass,
        .bodyMassIndex,
        .electrodermalActivity,
        .height,
        .leanBodyMass,
        .waistCircumference,
        .activeEnergyBurned,
        .appleExerciseTime,
        .appleMoveTime,
        .appleStandTime,
        .basalEnergyBurned,
        .crossCountrySkiingSpeed,
        .cyclingCadence,
        .cyclingFunctionalThresholdPower,
        .cyclingPower,
        .cyclingSpeed,
        .distanceCrossCountrySkiing,
        .distanceCycling,
        .distanceDownhillSnowSports,
        .distancePaddleSports,
        .distanceRowing,
        .distanceSkatingSports,
        .distanceSwimming,
        .distanceWalkingRunning,
        .distanceWheelchair,
        .estimatedWorkoutEffortScore,
        .flightsClimbed,
        .nikeFuel,
        .paddleSportsSpeed,
        .physicalEffort,
        .pushCount,
        .rowingSpeed,
        .runningPower,
        .runningSpeed,
        .stepCount,
        .swimmingStrokeCount,
        .underwaterDepth,
        .workoutEffortScore,
        .environmentalAudioExposure,
        .environmentalSoundReduction,
        .headphoneAudioExposure,
        .atrialFibrillationBurden,
        .heartRate,
        .heartRateRecoveryOneMinute,
        .heartRateVariabilityRMSSD,
        .heartRateVariabilitySDNN,
        .peripheralPerfusionIndex,
        .restingHeartRate,
        .vo2Max,
        .walkingHeartRateAverage,
        .appleWalkingSteadiness,
        .runningGroundContactTime,
        .runningStrideLength,
        .runningVerticalOscillation,
        .sixMinuteWalkTestDistance,
        .stairAscentSpeed,
        .stairDescentSpeed,
        .walkingAsymmetryPercentage,
        .walkingDoubleSupportPercentage,
        .walkingSpeed,
        .walkingStepLength,
        .dietaryBiotin,
        .dietaryCaffeine,
        .dietaryCalcium,
        .dietaryCarbohydrates,
        .dietaryChloride,
        .dietaryCholesterol,
        .dietaryChromium,
        .dietaryCopper,
        .dietaryEnergyConsumed,
        .dietaryFatMonounsaturated,
        .dietaryFatPolyunsaturated,
        .dietaryFatSaturated,
        .dietaryFatTotal,
        .dietaryFiber,
        .dietaryFolate,
        .dietaryIodine,
        .dietaryIron,
        .dietaryMagnesium,
        .dietaryManganese,
        .dietaryMolybdenum,
        .dietaryNiacin,
        .dietaryPantothenicAcid,
        .dietaryPhosphorus,
        .dietaryPotassium,
        .dietaryProtein,
        .dietaryRiboflavin,
        .dietarySelenium,
        .dietarySodium,
        .dietarySugar,
        .dietaryThiamin,
        .dietaryVitaminA,
        .dietaryVitaminB12,
        .dietaryVitaminB6,
        .dietaryVitaminC,
        .dietaryVitaminD,
        .dietaryVitaminE,
        .dietaryVitaminK,
        .dietaryWater,
        .dietaryZinc,
        .bloodAlcoholContent,
        .bloodPressureDiastolic,
        .bloodPressureSystolic,
        .insulinDelivery,
        .numberOfAlcoholicBeverages,
        .numberOfTimesFallen,
        .timeInDaylight,
        .uvExposure,
        .waterTemperature,
        .basalBodyTemperature,
        .appleSleepingBreathingDisturbances,
        .forcedExpiratoryVolume1,
        .forcedVitalCapacity,
        .inhalerUsage,
        .oxygenSaturation,
        .peakExpiratoryFlowRate,
        .respiratoryRate,
        .bloodGlucose,
        .bodyTemperature,
    ]

    static let categoryIdentifiers: [HKCategoryTypeIdentifier] = [
        .appleStandHour,
        .environmentalAudioExposureEvent,
        .headphoneAudioExposureEvent,
        .highHeartRateEvent,
        .hypertensionEvent,
        .irregularHeartRhythmEvent,
        .lowCardioFitnessEvent,
        .lowHeartRateEvent,
        .mindfulSession,
        .appleWalkingSteadinessEvent,
        .handwashingEvent,
        .toothbrushingEvent,
        .bleedingAfterMenopause,
        .bleedingAfterPregnancy,
        .bleedingDuringPregnancy,
        .cervicalMucusQuality,
        .contraceptive,
        .infrequentMenstrualCycles,
        .intermenstrualBleeding,
        .irregularMenstrualCycles,
        .lactation,
        .menopausalState,
        .menstrualFlow,
        .ovulationTestResult,
        .persistentIntermenstrualBleeding,
        .pregnancy,
        .pregnancyTestResult,
        .progesteroneTestResult,
        .prolongedMenstrualPeriods,
        .sexualActivity,
        .sleepApneaEvent,
        .sleepAnalysis,
        .abdominalCramps,
        .acne,
        .appetiteChanges,
        .bladderIncontinence,
        .bloating,
        .breastPain,
        .chestTightnessOrPain,
        .chills,
        .constipation,
        .coughing,
        .diarrhea,
        .dizziness,
        .drySkin,
        .fainting,
        .fatigue,
        .fever,
        .generalizedBodyAche,
        .hairLoss,
        .headache,
        .heartburn,
        .hotFlashes,
        .lossOfSmell,
        .lossOfTaste,
        .lowerBackPain,
        .memoryLapse,
        .moodChanges,
        .nausea,
        .nightSweats,
        .pelvicPain,
        .rapidPoundingOrFlutteringHeartbeat,
        .runnyNose,
        .shortnessOfBreath,
        .sinusCongestion,
        .skippedHeartbeat,
        .sleepChanges,
        .soreThroat,
        .vaginalDryness,
        .vomiting,
        .wheezing,
    ]

    static let characteristicIdentifiers: [HKCharacteristicTypeIdentifier] = [
        .activityMoveMode,
        .biologicalSex,
        .bloodType,
        .dateOfBirth,
        .fitzpatrickSkinType,
        .wheelchairUse,
    ]

    static let definitions: [Definition] = {
        var values = quantityIdentifiers.map { Definition(type: HKQuantityType($0), kind: .quantity, categoryValues: []) }
        values += categoryIdentifiers.map { Definition(type: HKCategoryType($0), kind: .category, categoryValues: categoryValues($0)) }
        values += characteristicIdentifiers.map { Definition(type: HKCharacteristicType($0), kind: .characteristic, categoryValues: []) }
        values.append(.init(type: HKObjectType.workoutType(), kind: .workout, categoryValues: []))
        values.append(.init(type: HKObjectType.activitySummaryType(), kind: .activitySummary, categoryValues: []))
        return values.sorted { $0.type.identifier < $1.type.identifier }
    }()

    static func definition(_ identifier: String) throws -> Definition {
        guard let value = definitions.first(where: { $0.type.identifier == identifier }) else {
            throw HanlinAppleHealthError.unsupportedType(identifier)
        }
        return value
    }

    // Explicit public ordinary sample types for this mutation unit. This is
    // implementation support, never a declaration that sharing was granted.
    static let writableQuantityIdentifiers: Set<HKQuantityTypeIdentifier> = [
        .stepCount, .distanceWalkingRunning, .activeEnergyBurned, .basalEnergyBurned, .heartRate,
        .height, .bodyMass, .bodyFatPercentage, .leanBodyMass, .bodyMassIndex,
        .dietaryBiotin,
        .dietaryCaffeine,
        .dietaryCalcium,
        .dietaryCarbohydrates,
        .dietaryChloride,
        .dietaryCholesterol,
        .dietaryChromium,
        .dietaryCopper,
        .dietaryEnergyConsumed,
        .dietaryFatMonounsaturated,
        .dietaryFatPolyunsaturated,
        .dietaryFatSaturated,
        .dietaryFatTotal,
        .dietaryFiber,
        .dietaryFolate,
        .dietaryIodine,
        .dietaryIron,
        .dietaryMagnesium,
        .dietaryManganese,
        .dietaryMolybdenum,
        .dietaryNiacin,
        .dietaryPantothenicAcid,
        .dietaryPhosphorus,
        .dietaryPotassium,
        .dietaryProtein,
        .dietaryRiboflavin,
        .dietarySelenium,
        .dietarySodium,
        .dietarySugar,
        .dietaryThiamin,
        .dietaryVitaminA,
        .dietaryVitaminB12,
        .dietaryVitaminB6,
        .dietaryVitaminC,
        .dietaryVitaminD,
        .dietaryVitaminE,
        .dietaryVitaminK,
        .dietaryWater,
        .dietaryZinc,
    ]
    static let writableCategoryIdentifiers: Set<HKCategoryTypeIdentifier> = [.sleepAnalysis, .mindfulSession]

    static func writableDefinition(_ identifier: String) throws -> Definition {
        let value = try definition(identifier)
        let supported = value.kind == .quantity && writableQuantityIdentifiers.contains(.init(rawValue: identifier))
            || value.kind == .category && writableCategoryIdentifiers.contains(.init(rawValue: identifier))
        guard supported else { throw HanlinAppleHealthError.invalidRequest("unsupported_health_mutation_type_" + identifier) }
        return value
    }

    static func sampleType(_ identifier: String) throws -> HKSampleType {
        guard let value = try definition(identifier).type as? HKSampleType else {
            throw HanlinAppleHealthError.invalidRequest("sample_type_required")
        }
        return value
    }

    static func quantityType(_ identifier: String) throws -> HKQuantityType {
        guard let value = try definition(identifier).type as? HKQuantityType else {
            throw HanlinAppleHealthError.invalidRequest("quantity_type_required")
        }
        return value
    }

    static func descriptor(_ definition: Definition) throws -> HanlinHealthTypeDescriptor {
        var operations = ["health.authorization_status", "health.request_authorization"]
        switch definition.kind {
        case .quantity:
            operations += ["health.query_samples", "health.query_changes", "health.query_statistics",
                "health.query_statistics_collection", "health.sources", "health.units"]
        case .category: operations += ["health.query_samples", "health.query_changes", "health.sources"]
        case .characteristic: operations += ["health.read_characteristics"]
        case .workout: operations += ["health.query_samples", "health.query_changes", "health.sources", "health.workouts"]
        case .activitySummary: operations += ["health.activity_summaries"]
        }
        let mutationImplemented = (try? writableDefinition(definition.type.identifier)) != nil
        if mutationImplemented { operations += ["health.write_samples", "health.delete_own_samples"] }
        let sample = definition.type as? HKSampleType
        let quantity = definition.type as? HKQuantityType
        let aggregation: String?
        if let quantity {
            switch quantity.aggregationStyle {
            case .cumulative: aggregation = "cumulative"
            case .discreteArithmetic: aggregation = "discreteArithmetic"
            case .discreteTemporallyWeighted: aggregation = "discreteTemporallyWeighted"
            case .discreteEquivalentContinuousLevel: aggregation = "discreteEquivalentContinuousLevel"
            @unknown default: aggregation = "unknown:" + String(quantity.aggregationStyle.rawValue)
            }
        } else { aggregation = nil }
        return .init(identifier: definition.type.identifier, kind: definition.kind,
            aggregationStyle: aggregation,
            compatibleUnitIDs: try quantity.map { try HanlinAppleHealthUnits.compatible(with: $0).map(\.id) } ?? [],
            categoryValues: definition.categoryValues, supportedOperations: operations,
            writesImplemented: mutationImplemented, deletionsImplemented: mutationImplemented,
            minimumDurationSeconds: sample.flatMap { $0.isMinimumDurationRestricted ? $0.minimumAllowedDuration : nil },
            maximumDurationSeconds: sample.flatMap { $0.isMaximumDurationRestricted ? $0.maximumAllowedDuration : nil })
    }

    private static func categoryValues(_ identifier: HKCategoryTypeIdentifier) -> [HanlinHealthCategoryValue] {
        switch identifier {
        case .highHeartRateEvent, .hypertensionEvent, .irregularHeartRhythmEvent, .lowHeartRateEvent, .mindfulSession, .handwashingEvent, .toothbrushingEvent, .infrequentMenstrualCycles, .intermenstrualBleeding, .irregularMenstrualCycles, .lactation, .persistentIntermenstrualBleeding, .pregnancy, .prolongedMenstrualPeriods, .sexualActivity, .sleepApneaEvent:
            return [
                .init(value: HKCategoryValue.notApplicable.rawValue, nativeName: "HKCategoryValueNotApplicable"),
            ]
        case .appetiteChanges:
            return [
                .init(value: HKCategoryValueAppetiteChanges.unspecified.rawValue, nativeName: "HKCategoryValueAppetiteChangesUnspecified"),
                .init(value: HKCategoryValueAppetiteChanges.noChange.rawValue, nativeName: "HKCategoryValueAppetiteChangesNoChange"),
                .init(value: HKCategoryValueAppetiteChanges.decreased.rawValue, nativeName: "HKCategoryValueAppetiteChangesDecreased"),
                .init(value: HKCategoryValueAppetiteChanges.increased.rawValue, nativeName: "HKCategoryValueAppetiteChangesIncreased"),
            ]
        case .appleStandHour:
            return [
                .init(value: HKCategoryValueAppleStandHour.stood.rawValue, nativeName: "HKCategoryValueAppleStandHourStood"),
                .init(value: HKCategoryValueAppleStandHour.idle.rawValue, nativeName: "HKCategoryValueAppleStandHourIdle"),
            ]
        case .appleWalkingSteadinessEvent:
            return [
                .init(value: HKCategoryValueAppleWalkingSteadinessEvent.initialLow.rawValue, nativeName: "HKCategoryValueAppleWalkingSteadinessEventInitialLow"),
                .init(value: HKCategoryValueAppleWalkingSteadinessEvent.initialVeryLow.rawValue, nativeName: "HKCategoryValueAppleWalkingSteadinessEventInitialVeryLow"),
                .init(value: HKCategoryValueAppleWalkingSteadinessEvent.repeatLow.rawValue, nativeName: "HKCategoryValueAppleWalkingSteadinessEventRepeatLow"),
                .init(value: HKCategoryValueAppleWalkingSteadinessEvent.repeatVeryLow.rawValue, nativeName: "HKCategoryValueAppleWalkingSteadinessEventRepeatVeryLow"),
            ]
        case .cervicalMucusQuality:
            return [
                .init(value: HKCategoryValueCervicalMucusQuality.dry.rawValue, nativeName: "HKCategoryValueCervicalMucusQualityDry"),
                .init(value: HKCategoryValueCervicalMucusQuality.sticky.rawValue, nativeName: "HKCategoryValueCervicalMucusQualitySticky"),
                .init(value: HKCategoryValueCervicalMucusQuality.creamy.rawValue, nativeName: "HKCategoryValueCervicalMucusQualityCreamy"),
                .init(value: HKCategoryValueCervicalMucusQuality.watery.rawValue, nativeName: "HKCategoryValueCervicalMucusQualityWatery"),
                .init(value: HKCategoryValueCervicalMucusQuality.eggWhite.rawValue, nativeName: "HKCategoryValueCervicalMucusQualityEggWhite"),
            ]
        case .contraceptive:
            return [
                .init(value: HKCategoryValueContraceptive.unspecified.rawValue, nativeName: "HKCategoryValueContraceptiveUnspecified"),
                .init(value: HKCategoryValueContraceptive.implant.rawValue, nativeName: "HKCategoryValueContraceptiveImplant"),
                .init(value: HKCategoryValueContraceptive.injection.rawValue, nativeName: "HKCategoryValueContraceptiveInjection"),
                .init(value: HKCategoryValueContraceptive.intrauterineDevice.rawValue, nativeName: "HKCategoryValueContraceptiveIntrauterineDevice"),
                .init(value: HKCategoryValueContraceptive.intravaginalRing.rawValue, nativeName: "HKCategoryValueContraceptiveIntravaginalRing"),
                .init(value: HKCategoryValueContraceptive.oral.rawValue, nativeName: "HKCategoryValueContraceptiveOral"),
                .init(value: HKCategoryValueContraceptive.patch.rawValue, nativeName: "HKCategoryValueContraceptivePatch"),
            ]
        case .environmentalAudioExposureEvent:
            return [
                .init(value: HKCategoryValueEnvironmentalAudioExposureEvent.momentaryLimit.rawValue, nativeName: "HKCategoryValueEnvironmentalAudioExposureEventMomentaryLimit"),
            ]
        case .headphoneAudioExposureEvent:
            return [
                .init(value: HKCategoryValueHeadphoneAudioExposureEvent.sevenDayLimit.rawValue, nativeName: "HKCategoryValueHeadphoneAudioExposureEventSevenDayLimit"),
            ]
        case .lowCardioFitnessEvent:
            return [
                .init(value: HKCategoryValueLowCardioFitnessEvent.lowFitness.rawValue, nativeName: "HKCategoryValueLowCardioFitnessEventLowFitness"),
            ]
        case .menopausalState:
            return [
                .init(value: HKCategoryValueMenopausalState.menopause.rawValue, nativeName: "HKCategoryValueMenopausalStateMenopause"),
                .init(value: HKCategoryValueMenopausalState.perimenopause.rawValue, nativeName: "HKCategoryValueMenopausalStatePerimenopause"),
                .init(value: HKCategoryValueMenopausalState.none.rawValue, nativeName: "HKCategoryValueMenopausalStateNone"),
            ]
        case .ovulationTestResult:
            return [
                .init(value: HKCategoryValueOvulationTestResult.negative.rawValue, nativeName: "HKCategoryValueOvulationTestResultNegative"),
                .init(value: HKCategoryValueOvulationTestResult.luteinizingHormoneSurge.rawValue, nativeName: "HKCategoryValueOvulationTestResultLuteinizingHormoneSurge"),
                .init(value: HKCategoryValueOvulationTestResult.indeterminate.rawValue, nativeName: "HKCategoryValueOvulationTestResultIndeterminate"),
                .init(value: HKCategoryValueOvulationTestResult.estrogenSurge.rawValue, nativeName: "HKCategoryValueOvulationTestResultEstrogenSurge"),
            ]
        case .pregnancyTestResult:
            return [
                .init(value: HKCategoryValuePregnancyTestResult.negative.rawValue, nativeName: "HKCategoryValuePregnancyTestResultNegative"),
                .init(value: HKCategoryValuePregnancyTestResult.positive.rawValue, nativeName: "HKCategoryValuePregnancyTestResultPositive"),
                .init(value: HKCategoryValuePregnancyTestResult.indeterminate.rawValue, nativeName: "HKCategoryValuePregnancyTestResultIndeterminate"),
            ]
        case .moodChanges, .sleepChanges:
            return [
                .init(value: HKCategoryValuePresence.present.rawValue, nativeName: "HKCategoryValuePresencePresent"),
                .init(value: HKCategoryValuePresence.notPresent.rawValue, nativeName: "HKCategoryValuePresenceNotPresent"),
            ]
        case .progesteroneTestResult:
            return [
                .init(value: HKCategoryValueProgesteroneTestResult.negative.rawValue, nativeName: "HKCategoryValueProgesteroneTestResultNegative"),
                .init(value: HKCategoryValueProgesteroneTestResult.positive.rawValue, nativeName: "HKCategoryValueProgesteroneTestResultPositive"),
                .init(value: HKCategoryValueProgesteroneTestResult.indeterminate.rawValue, nativeName: "HKCategoryValueProgesteroneTestResultIndeterminate"),
            ]
        case .abdominalCramps, .acne, .bladderIncontinence, .bloating, .breastPain, .chestTightnessOrPain, .chills, .constipation, .coughing, .diarrhea, .dizziness, .drySkin, .fainting, .fatigue, .fever, .generalizedBodyAche, .hairLoss, .headache, .heartburn, .hotFlashes, .lossOfSmell, .lossOfTaste, .lowerBackPain, .memoryLapse, .nausea, .nightSweats, .pelvicPain, .rapidPoundingOrFlutteringHeartbeat, .runnyNose, .shortnessOfBreath, .sinusCongestion, .skippedHeartbeat, .soreThroat, .vaginalDryness, .vomiting, .wheezing:
            return [
                .init(value: HKCategoryValueSeverity.unspecified.rawValue, nativeName: "HKCategoryValueSeverityUnspecified"),
                .init(value: HKCategoryValueSeverity.notPresent.rawValue, nativeName: "HKCategoryValueSeverityNotPresent"),
                .init(value: HKCategoryValueSeverity.mild.rawValue, nativeName: "HKCategoryValueSeverityMild"),
                .init(value: HKCategoryValueSeverity.moderate.rawValue, nativeName: "HKCategoryValueSeverityModerate"),
                .init(value: HKCategoryValueSeverity.severe.rawValue, nativeName: "HKCategoryValueSeveritySevere"),
            ]
        case .sleepAnalysis:
            return [
                .init(value: HKCategoryValueSleepAnalysis.inBed.rawValue, nativeName: "HKCategoryValueSleepAnalysisInBed"),
                .init(value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, nativeName: "HKCategoryValueSleepAnalysisAsleepUnspecified"),
                .init(value: HKCategoryValueSleepAnalysis.awake.rawValue, nativeName: "HKCategoryValueSleepAnalysisAwake"),
                .init(value: HKCategoryValueSleepAnalysis.asleepCore.rawValue, nativeName: "HKCategoryValueSleepAnalysisAsleepCore"),
                .init(value: HKCategoryValueSleepAnalysis.asleepDeep.rawValue, nativeName: "HKCategoryValueSleepAnalysisAsleepDeep"),
                .init(value: HKCategoryValueSleepAnalysis.asleepREM.rawValue, nativeName: "HKCategoryValueSleepAnalysisAsleepREM"),
            ]
        case .bleedingAfterMenopause, .bleedingAfterPregnancy, .bleedingDuringPregnancy, .menstrualFlow:
            return [
                .init(value: HKCategoryValueVaginalBleeding.unspecified.rawValue, nativeName: "HKCategoryValueVaginalBleedingUnspecified"),
                .init(value: HKCategoryValueVaginalBleeding.light.rawValue, nativeName: "HKCategoryValueVaginalBleedingLight"),
                .init(value: HKCategoryValueVaginalBleeding.medium.rawValue, nativeName: "HKCategoryValueVaginalBleedingMedium"),
                .init(value: HKCategoryValueVaginalBleeding.heavy.rawValue, nativeName: "HKCategoryValueVaginalBleedingHeavy"),
                .init(value: HKCategoryValueVaginalBleeding.none.rawValue, nativeName: "HKCategoryValueVaginalBleedingNone"),
            ]
        default: return []
        }
    }
}
#endif
