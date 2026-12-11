// Generated from installed original Swift JSExport signatures and original editor catalogs.
// Run Scripts/MiniApps/generate-scriptwidget-service-types.mjs; do not edit.
/// <reference path="./components.d.ts" />
/// <reference path="./service-types.d.ts" />

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeAlarms.swift */
declare const $alarms: {
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  status(): ScriptWidgetNativePromise<{"authorization": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  pending(): ScriptWidgetNativePromise<{key: string; state: string}[]>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  schedule(options: ScriptWidgetAlarmOptions): ScriptWidgetNativePromise<{"key": string; "status": string; "replayed": boolean}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  cancel(key: string): ScriptWidgetNativePromise<{"key": string; "status": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  stop(key: string): ScriptWidgetNativePromise<{"key": string; "status": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  pause(key: string): ScriptWidgetNativePromise<{"key": string; "status": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  resume(key: string): ScriptWidgetNativePromise<{"key": string; "status": string}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeBluetooth.swift */
declare const $bluetooth: {
  /** Original catalog platforms: macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.9. Read-only battery levels of connected accessories. Requires bluetooth in widget.json (with minimumRuntimeVersion 1.9); without it isAvailable() is false, authorizationStatus() is undeclared and devices() rejects [permission_denied]. devices() resolves {status, items}: status is ok, or off when the platform reports the Bluetooth radio switched off; at most 16 items sorted by name, each exactly {name, kind, battery, charging}. name is at most 64 characters; kind is headphones, mouse, keyboard, trackpad or other; battery holds level, or left/right/case for headphones that report them, each 0 to 1; charging is true, false or null when unknown. Addresses, serial numbers and other identifiers are never returned. The Mac reads Apple keyboards, mice and trackpads from the I/O Registry (AirPods are not readable there); Android reads external input devices; Linux reads /sys/class/power_supply. iPhone, iPad and Windows reject [unsupported_platform]. Counts against the eight system-data queries and cannot run in future timeline entries or Live Activities. Web Studio returns editable samples, never this computer's accessories. */
  isAvailable(): boolean;
  /** Original catalog platforms: macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.9. Read-only battery levels of connected accessories. Requires bluetooth in widget.json (with minimumRuntimeVersion 1.9); without it isAvailable() is false, authorizationStatus() is undeclared and devices() rejects [permission_denied]. devices() resolves {status, items}: status is ok, or off when the platform reports the Bluetooth radio switched off; at most 16 items sorted by name, each exactly {name, kind, battery, charging}. name is at most 64 characters; kind is headphones, mouse, keyboard, trackpad or other; battery holds level, or left/right/case for headphones that report them, each 0 to 1; charging is true, false or null when unknown. Addresses, serial numbers and other identifiers are never returned. The Mac reads Apple keyboards, mice and trackpads from the I/O Registry (AirPods are not readable there); Android reads external input devices; Linux reads /sys/class/power_supply. iPhone, iPad and Windows reject [unsupported_platform]. Counts against the eight system-data queries and cannot run in future timeline entries or Live Activities. Web Studio returns editable samples, never this computer's accessories. */
  authorizationStatus(): string;
  /** Original catalog platforms: macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.9. Read-only battery levels of connected accessories. Requires bluetooth in widget.json (with minimumRuntimeVersion 1.9); without it isAvailable() is false, authorizationStatus() is undeclared and devices() rejects [permission_denied]. devices() resolves {status, items}: status is ok, or off when the platform reports the Bluetooth radio switched off; at most 16 items sorted by name, each exactly {name, kind, battery, charging}. name is at most 64 characters; kind is headphones, mouse, keyboard, trackpad or other; battery holds level, or left/right/case for headphones that report them, each 0 to 1; charging is true, false or null when unknown. Addresses, serial numbers and other identifiers are never returned. The Mac reads Apple keyboards, mice and trackpads from the I/O Registry (AirPods are not readable there); Android reads external input devices; Linux reads /sys/class/power_supply. iPhone, iPad and Windows reject [unsupported_platform]. Counts against the eight system-data queries and cannot run in future timeline entries or Live Activities. Web Studio returns editable samples, never this computer's accessories. */
  devices(): ScriptWidgetNativePromise<ScriptWidgetBluetoothDevices>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeCalendar.swift */
declare const $calendar: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires calendar in widget.json and full system Calendar access. The user's native Settings source selection limits metadata, events and cached snapshots; scripts cannot enlarge it. Use calendars() for permitted IDs and show setup when no sources are selected. Queries are read-only, limited to 31 days and 50 items. Preview calendarSelection simulates this scope without granting package permission. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires calendar in widget.json and full system Calendar access. The user's native Settings source selection limits metadata, events and cached snapshots; scripts cannot enlarge it. Use calendars() for permitted IDs and show setup when no sources are selected. Queries are read-only, limited to 31 days and 50 items. Preview calendarSelection simulates this scope without granting package permission. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires calendar in widget.json and full system Calendar access. The user's native Settings source selection limits metadata, events and cached snapshots; scripts cannot enlarge it. Use calendars() for permitted IDs and show setup when no sources are selected. Queries are read-only, limited to 31 days and 50 items. Preview calendarSelection simulates this scope without granting package permission. */
  requestAuthorization(): ScriptWidgetNativePromise<boolean>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires calendar in widget.json and full system Calendar access. The user's native Settings source selection limits metadata, events and cached snapshots; scripts cannot enlarge it. Use calendars() for permitted IDs and show setup when no sources are selected. Queries are read-only, limited to 31 days and 50 items. Preview calendarSelection simulates this scope without granting package permission. */
  calendars(): ScriptWidgetNativePromise<({"id": string; "title": string})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. Calendar writes need calendar and calendarWrite; updates are limited to events this installation created. */
  create(options: ScriptWidgetCalendarMutation): ScriptWidgetNativePromise<{"id": string; "calendarID": string; "status": string; "replayed": boolean}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. Calendar writes need calendar and calendarWrite; updates are limited to events this installation created. */
  update(options: ScriptWidgetCalendarUpdate): ScriptWidgetNativePromise<{"id": string; "calendarID": string; "status": string; "replayed": boolean}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires calendar in widget.json and full system Calendar access. The user's native Settings source selection limits metadata, events and cached snapshots; scripts cannot enlarge it. Use calendars() for permitted IDs and show setup when no sources are selected. Queries are read-only, limited to 31 days and 50 items. Preview calendarSelection simulates this scope without granting package permission. */
  events(options?: ScriptWidgetCalendarQuery): ScriptWidgetNativePromise<ScriptWidgetNativeList<ScriptWidgetCalendarEvent> & {truncated: boolean}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeConsole.swift */
declare const $console: {
  log(string: string): void;
  error(string: string): void;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeContacts.swift */
declare const $contacts: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  selected(): ScriptWidgetNativePromise<({"id": string; "name": string; "organization": string; "phones": (string)[]; "emails": (string)[]})[]>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Plugin/ScriptWidgetDataSources.swift */
declare const $dataSource: {
  request(pluginID: string, operationID: string, parameters?: ScriptWidgetJSONObject): ScriptWidgetNativePromise<ScriptWidgetJSON>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeDevice.swift */
declare const $device: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  screen(): {"width": number; "height": number; "scale": number};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  language(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  model(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  name(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  battery(): {"level": number; "state": string};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  systemVersion(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  isdarkmode(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  totalDiskSpace(): number;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Device values depend on hardware. Some legacy Mac values are placeholders; inspect the API documentation before using them as measurements. */
  freeDiskSpace(): number;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeDocuments.swift */
declare const $documents: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  list(): ScriptWidgetNativePromise<({"id": string; "name": string; "type": string; "bytes": number})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  readJSON(id: string): ScriptWidgetNativePromise<ScriptWidgetJSONObject | ScriptWidgetJSON[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  readCSV(id: string): ScriptWidgetNativePromise<{"headers": (string)[]; "rows": ((string)[])[]; "truncated": boolean}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Component/ScriptWidgetRuntimeElement.swift */
declare const $element: {
  createElement(tag: string | ((props: Record<string, unknown>) => JSX.Element), props: Record<string, unknown> | null, children: JSX.Child[] | null): JSX.Element;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFile.swift */
declare const $file: {
  exists(relativePath: string): boolean;
  read(relativePath: string): string;
  readJSON(relativePath: string): ScriptWidgetJSONObject | undefined;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeHealth.swift */
declare const $health: {
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  requestAuthorization(): ScriptWidgetNativePromise<boolean>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  stepCountToday(): ScriptWidgetNativePromise<ScriptWidgetHealthMeasurement>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  activeEnergyToday(): ScriptWidgetNativePromise<ScriptWidgetHealthMeasurement>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  heartRateLatest(): ScriptWidgetNativePromise<ScriptWidgetHealthMeasurement>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  sleepSummary(options?: ScriptWidgetHealthWindow): ScriptWidgetNativePromise<{"start": string; "end": string; "timeZone": string; "hasSamples": boolean; "totalSleepSeconds": number; "inBedSeconds": number; "awakeSeconds": number; "stages": {"unspecified": number; "core": number; "deep": number; "rem": number}; "sourceCount": number; "truncated": boolean; "conflictSeconds": number; "aggregation": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  activitySummary(options?: {date?: string}): ScriptWidgetNativePromise<ScriptWidgetHealthActivity>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Read-only HealthKit. Request access in the app. Runtime 1.4 adds sleepSummary (up to 7 days / 256 samples, union with explicit stage-conflict precedence), activitySummary (one local Gregorian day including active-energy or move-time mode and optional goals), and workouts (up to 31 days / 50 fully-contained summaries, optional kcal/meters). These require an explicit health manifest; all share the query budget and cannot run in future/Live Activity presentations. No Health readings are persisted by the API. Authorization completion does not reveal whether individual read types were granted; empty results must not be labelled permission denied. API 1.3 readings add hasSamples: false means no readable samples, never a read-denial verdict. Existing value/unit/start/end fields remain. */
  workouts(options?: ScriptWidgetHealthWorkoutsQuery): ScriptWidgetNativePromise<ScriptWidgetHealthWorkouts>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Read-only daily HealthKit statistics on installed iPhone/iPad widgets. Declare health and minimumRuntimeVersion 1.6, review Health access in native Settings. No separate System Access toggle. Missing readings are null/hasSamples false and cannot establish read denial. No raw samples, persistence or queries in future/Live Activity presentations. Preview fixtures never access real Health data. */
  dailyStatistics(options: ScriptWidgetHealthDailyQuery): ScriptWidgetNativePromise<ScriptWidgetHealthDailyStatistics>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeHome.swift */
declare const $home: {
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  items(): ScriptWidgetNativePromise<{id: string; name: string; kind: string; value: ScriptWidgetJSON; isCached: boolean; metric: string; unit: string}[]>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  setPower(options: {id: string; on: boolean}): ScriptWidgetNativePromise<{"id": string; "value": boolean; "status": string}>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  runScene(options: {id: string; requestID: string}): ScriptWidgetNativePromise<{"id": string; "status": string; "replayed": boolean}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFetch.swift */
declare const $http: {
  get(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<string>;
  getResponse(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<ScriptWidgetHTTPResponse>;
  post(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<string>;
  put(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<string>;
  patch(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<string>;
  delete(url: string, params?: ScriptWidgetHTTPOptions): ScriptWidgetNativePromise<string>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeCloudJSON.swift */
declare const $icloud: {
  readJSON(name: string): ScriptWidgetNativePromise<ScriptWidgetCloudJSONDocument>;
  writeJSON(name: string, value: ScriptWidgetJSONObject, expectedRevision: string): ScriptWidgetNativePromise<ScriptWidgetCloudJSONDocument>;
  resolveJSON(name: string, value: ScriptWidgetJSONObject, expectedRevision: string): ScriptWidgetNativePromise<ScriptWidgetCloudJSONDocument>;
  sync(): ScriptWidgetNativePromise<ScriptWidgetCloudJSONSync>;
  status(): ScriptWidgetNativePromise<ScriptWidgetCloudJSONStatus>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeLocation.swift */
declare const $location: {
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Package 2.0 requires location permission. Request system access in the app. Widgets also require isAuthorizedForWidgetUpdates. Cache is rechecked against authorization and precision, discarded after 24 hours or revocation, and reports age/isStale. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Package 2.0 requires location permission. Request system access in the app. Widgets also require isAuthorizedForWidgetUpdates. Cache is rechecked against authorization and precision, discarded after 24 hours or revocation, and reports age/isStale. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Package 2.0 requires location permission. Request system access in the app. Widgets also require isAuthorizedForWidgetUpdates. Cache is rechecked against authorization and precision, discarded after 24 hours or revocation, and reports age/isStale. */
  isAuthorizedForWidgetUpdates(): boolean;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Package 2.0 requires location permission. Request system access in the app. Widgets also require isAuthorizedForWidgetUpdates. Cache is rechecked against authorization and precision, discarded after 24 hours or revocation, and reports age/isStale. */
  requestAuthorization(options?: ScriptWidgetLocationOptions): ScriptWidgetNativePromise<boolean>;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Package 2.0 requires location permission. Request system access in the app. Widgets also require isAuthorizedForWidgetUpdates. Cache is rechecked against authorization and precision, discarded after 24 hours or revocation, and reports age/isStale. */
  current(options?: ScriptWidgetLocationOptions): ScriptWidgetNativePromise<{"latitude": number; "longitude": number; "altitude": number; "accuracy": number; "verticalAccuracy": number; "speed": number; "course": number; "timestamp": string; "accuracyAuthorization": string; "age": number; "isStale": boolean}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeMaps.swift */
declare const $maps: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  search(options: ScriptWidgetMapSearch): ScriptWidgetNativePromise<({"name": string; "address": string; "latitude": number; "longitude": number})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  geocode(address: string): ScriptWidgetNativePromise<({"name": string; "address": string; "latitude": number; "longitude": number})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  reverseGeocode(options: ScriptWidgetMapRegion): ScriptWidgetNativePromise<({"name": string; "address": string; "latitude": number; "longitude": number})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  snapshot(options: ScriptWidgetMapSnapshot): ScriptWidgetNativePromise<{"image": string; "width": number; "height": number; "provider": string}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeMusic.swift */
declare const $music: {
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.4. Read-only Music app playback, not every audio player. Requires an installed owner, music permission and Music library approval in native Settings. current() is asynchronous and returns provider, state, hasItem, nullable title/artist/album/duration/position and capturedAt. State may be playing while details are absent (Home Sharing). Native player access is main-thread-only: synchronous hosts prepare one snapshot before JSC waits; background previews capture on the main queue. No playback/queue mutation, scans, artwork, credential or subscription inference. No live queries in future entries/Live Activities. Main system-player API is unavailable on macOS; Web supplies editable samples, never actual device access. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.4. Read-only Music app playback, not every audio player. Requires an installed owner, music permission and Music library approval in native Settings. current() is asynchronous and returns provider, state, hasItem, nullable title/artist/album/duration/position and capturedAt. State may be playing while details are absent (Home Sharing). Native player access is main-thread-only: synchronous hosts prepare one snapshot before JSC waits; background previews capture on the main queue. No playback/queue mutation, scans, artwork, credential or subscription inference. No live queries in future entries/Live Activities. Main system-player API is unavailable on macOS; Web supplies editable samples, never actual device access. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.4. Read-only Music app playback, not every audio player. Requires an installed owner, music permission and Music library approval in native Settings. current() is asynchronous and returns provider, state, hasItem, nullable title/artist/album/duration/position and capturedAt. State may be playing while details are absent (Home Sharing). Native player access is main-thread-only: synchronous hosts prepare one snapshot before JSC waits; background previews capture on the main queue. No playback/queue mutation, scans, artwork, credential or subscription inference. No live queries in future entries/Live Activities. Main system-player API is unavailable on macOS; Web supplies editable samples, never actual device access. */
  current(): ScriptWidgetNativePromise<ScriptWidgetMusicSnapshot>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeNotifications.swift */
declare const $notifications: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  status(): ScriptWidgetNativePromise<{"authorization": string}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  pending(): ScriptWidgetNativePromise<{key: string; title: string; body: string; repeats: boolean; date: string | null}[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  schedule(options: ScriptWidgetNotificationOptions): ScriptWidgetNativePromise<{"key": string; "status": string}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  cancel(key: string): ScriptWidgetNativePromise<{"key": string; "status": string}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimePhotos.swift */
declare const $photos: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires photos permission and explicit native photo/album selection (none by default). Limited Photos authorization is supported. items({limit:1..4,offset:0..63,maxAgeSeconds:0..86400}) returns bounded, metadata-stripped JPEG thumbnails as image data URLs. Four 768px / 128KiB thumbnails at most; private snapshots expire after 24h and are rechecked against current access, selected sources and asset revisions. Cloud-only items report unavailableCount; download them in Photos first. Future timeline/Live Activity presentations read matching snapshots only. Web uses editable sample data and photosSelection IDs; no actual library access. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires photos permission and explicit native photo/album selection (none by default). Limited Photos authorization is supported. items({limit:1..4,offset:0..63,maxAgeSeconds:0..86400}) returns bounded, metadata-stripped JPEG thumbnails as image data URLs. Four 768px / 128KiB thumbnails at most; private snapshots expire after 24h and are rechecked against current access, selected sources and asset revisions. Cloud-only items report unavailableCount; download them in Photos first. Future timeline/Live Activity presentations read matching snapshots only. Web uses editable sample data and photosSelection IDs; no actual library access. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires photos permission and explicit native photo/album selection (none by default). Limited Photos authorization is supported. items({limit:1..4,offset:0..63,maxAgeSeconds:0..86400}) returns bounded, metadata-stripped JPEG thumbnails as image data URLs. Four 768px / 128KiB thumbnails at most; private snapshots expire after 24h and are rechecked against current access, selected sources and asset revisions. Cloud-only items report unavailableCount; download them in Photos first. Future timeline/Live Activity presentations read matching snapshots only. Web uses editable sample data and photosSelection IDs; no actual library access. */
  requestAuthorization(): ScriptWidgetNativePromise<boolean>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires photos permission and explicit native photo/album selection (none by default). Limited Photos authorization is supported. items({limit:1..4,offset:0..63,maxAgeSeconds:0..86400}) returns bounded, metadata-stripped JPEG thumbnails as image data URLs. Four 768px / 128KiB thumbnails at most; private snapshots expire after 24h and are rechecked against current access, selected sources and asset revisions. Cloud-only items report unavailableCount; download them in Photos first. Future timeline/Live Activity presentations read matching snapshots only. Web uses editable sample data and photosSelection IDs; no actual library access. */
  items(options?: ScriptWidgetPhotoQuery): ScriptWidgetNativePromise<ScriptWidgetNativeList<ScriptWidgetPhoto> & {unavailableCount: number}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeReminders.swift */
declare const $reminders: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  isAvailable(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  authorizationStatus(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  requestAuthorization(): ScriptWidgetNativePromise<boolean>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  lists(): ScriptWidgetNativePromise<({"id": string; "title": string})[]>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  items(options?: ScriptWidgetRemindersQuery): ScriptWidgetNativePromise<ScriptWidgetNativeList<ScriptWidgetReminder> & {truncated: boolean}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  create(options: ScriptWidgetReminderCreate): ScriptWidgetNativePromise<{"id": string; "listID": string; "status": string; "replayed": boolean}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  update(options: ScriptWidgetReminderUpdate): ScriptWidgetNativePromise<{"id": string; "listID": string; "status": string; "replayed": boolean}>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Requires reminders in widget.json and full system Reminders access. Reads require native Settings selected lists. create/update/setCompleted additionally require remindersWrite and a native declared action, stable requestID, durable replay receipts and an unchanged selected list. Web writes update preview-only items/receipts; receipt identities are derived from that state, with configurable API errors. Use lists() for IDs. items() selects pending due dates or completed completion dates in a positive window of at most 31 days, up to 50 items. Undated pending reminders are excluded. remindersSelection mocks the user scope without granting permission. */
  setCompleted(options: ScriptWidgetReminderCompleted): ScriptWidgetNativePromise<{"id": string; "listID": string; "status": string; "replayed": boolean}>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeServices.swift */
declare const $services: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.4: status(service) and profile(service) are asynchronous. Only provider: github. Unknown providers reject with service_operation. Requires an installed owner and services permission. profile additionally requires network and api.github.com in networkDomains, a native connected GitHub account and explicit owner grant. Native Settings handles credentials; scripts cannot log in or obtain tokens. profile returns service, subject, username, displayName, publicRepositories, privateRepositories, followers and following (missing values are null). No live queries in future entries or Live Activities. Eight shared data queries; native requests also share the eight concurrent/32 total network budget, while Web uses its existing preview network budget. Web uses editable best-state samples only; it never authenticates or sends these requests. */
  status(service: "github"): ScriptWidgetNativePromise<string>;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.4: status(service) and profile(service) are asynchronous. Only provider: github. Unknown providers reject with service_operation. Requires an installed owner and services permission. profile additionally requires network and api.github.com in networkDomains, a native connected GitHub account and explicit owner grant. Native Settings handles credentials; scripts cannot log in or obtain tokens. profile returns service, subject, username, displayName, publicRepositories, privateRepositories, followers and following (missing values are null). No live queries in future entries or Live Activities. Eight shared data queries; native requests also share the eight concurrent/32 total network budget, while Web uses its existing preview network budget. Web uses editable best-state samples only; it never authenticates or sends these requests. */
  profile(service: "github"): ScriptWidgetNativePromise<ScriptWidgetConnectedProfile>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeStorage.swift */
declare const $storage: {
  /** Read a package-scoped string. Missing keys return an empty string. */
  getString(key: string): string;
  /** Set a package-scoped string, limited to 256 KiB of UTF-8. Check the success result. */
  setString(key: string, value: string): boolean;
  /** Read a package-scoped JSON object. Missing or invalid values return an empty object. */
  getJSON(key: string): ScriptWidgetJSONObject;
  /** Store a valid JSON object, limited to 256 KiB encoded. Check the success result. */
  setJSON(key: string, value: ScriptWidgetJSONObject): boolean;
  /** Atomically replace a string only when it still matches expected. A missing key matches an empty string. Conflicts return false; reread and retry a bounded number of times. Requires the shared storage container. */
  compareAndSetString(key: string, expected: string, value: string): boolean;
  /** Atomically replace a JSON object if its current value equals expected, independent of property order. A missing key matches an empty object. Wrong types and conflicts return false. Requires the shared storage container. */
  compareAndSetJSON(key: string, expected: ScriptWidgetJSONObject, value: ScriptWidgetJSONObject): boolean;
  /** Remove a key from this package only. */
  remove(key: string): boolean;
  /** List keys in this package's namespace. */
  keys(): string[];
  /** Clear this package's storage. Other packages are unaffected. */
  clear(): boolean;
  /** Hanlin exact-value additions; missing values are null. */
  get(key: string): ScriptWidgetJSON;
  set(key: string, value: ScriptWidgetJSON): boolean;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeSystem.swift */
declare const $system: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  appInfo(): {"name": string; "bundleId": string; "version": string; "build": string};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  locale(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  preferredLanguages(): (string)[];
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  timeZone(): {"identifier": string; "abbreviation": string; "offsetSeconds": number};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  is24HourClock(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  calendarInfo(): {"identifier": string; "firstWeekday": number; "minimumDaysInFirstWeek": number};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  systemUptime(): number;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  memory(): {"physical": number};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  thermalState(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  lowPowerMode(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  brightness(): number;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  reduceMotionEnabled(): boolean;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  platform(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  hostName(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  processName(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  osVersionString(): string;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  processorCount(): number;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** System metadata. Hardware-specific values may be unavailable. Runtime 1.8 cpuUsage() and networkThroughput() measure the whole machine on the Mac, Windows and Linux only. Runtime 1.10 audioOutput() reads the current output device and its volume. */
  activeProcessorCount(): number;
  /** Original catalog platforms: macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.8. Whole-machine CPU busy share, a number from 0 to 1. Read-only, no permission. Two samples of the machine's cumulative counters about 200 ms apart, taken when the script asks; a second call within a second reuses the result. iPhone, iPad and Android throw [unsupported_platform]: check $system.supports("cpuUsage") first. */
  cpuUsage(): number;
  /** Original catalog platforms: macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.8. {receivedBytesPerSecond, sentBytesPerSecond} summed over every network interface except the loopback (a VPN's traffic also counts on the interface it runs over). Read-only, no permission. Two samples of the machine's cumulative counters about 200 ms apart, taken when the script asks; a second call within a second reuses the result. iPhone, iPad and Android throw [unsupported_platform]: check $system.supports("networkThroughput") first. */
  networkThroughput(): {"receivedBytesPerSecond": number; "sentBytesPerSecond": number};
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.10. The current audio output device, read-only, no permission: {name, kind, volume, muted}, or null when there is no output device. name is at most 64 characters; kind is speaker, headphones, bluetooth, usb, hdmi, airplay or other; volume is 0 to 1, or null when the device has no volume the system reports; muted is true, false or null when unknown (always null on iPhone and iPad). Device identifiers and addresses are never returned. The Mac reads the default output device (CoreAudio); iPhone and iPad the current audio route without activating a session; Android the device media plays on and the media volume; Linux PipeWire's default sink through wpctl; Windows the default output device (Core Audio). Where it cannot be read it throws [unsupported_platform]: check $system.supports("audioOutput") first. To switch the device or mute, link to the system's own controls; a widget cannot change them. Values are read when the entry is built, also for future timeline entries. */
  audioOutput(): ScriptWidgetAudioOutput | null;
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.8. Whether this system can answer $system.cpuUsage() ("cpuUsage"), $system.networkThroughput() ("networkThroughput") or, from runtime 1.10, $system.audioOutput() ("audioOutput"). Any other name is false, and so is "audioOutput" on runtime 1.8 and 1.9. Use it instead of try/catch to choose a fallback display. */
  supports(name: string): boolean;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeWeather.swift */
declare const $weather: {
  /** Original catalog platforms: ios, macos; availability and package permissions must still be checked at runtime. */
  /** Runtime 1.6. Installed widgets require manifest permission, explicit native System Access, system authorization where applicable, an active installation and bounded queries. Writes require a user action; future timelines and Live Activities cannot call this API. Web and CLI fixtures never access real device data. */
  forecast(options: ScriptWidgetWeatherOptions): ScriptWidgetNativePromise<ScriptWidgetWeatherForecast>;
};

/** Original native implementation: Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeConsole.swift */
declare const console: {
  log(string: string): void;
  error(string: string): void;
};

/** Read-only object with the values the user chose in the widget's settings form, one property per key declared in widget.json settings. A value that is missing or no longer fits its declaration reads as the declared default. Declaring settings requires minimumRuntimeVersion 1.7. */
declare const $settings: ScriptWidgetSettings;

/** Original registration diagnostic; function JSX components resolve their own builder. */
declare function $component<P>(name: string, builder: (props: P) => JSX.Element): void;

/** Captures the actual original native element for each supplied Dynamic Island region. */
declare function $dynamic_island(regions: ScriptWidgetDynamicIslandRegions): void;

/** Surface kinds projected from Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift. */
type ScriptWidgetPresentationKind = "snippet" | "share" | "translationUI" | "keyboard" | "notificationUI";

declare const $presentation: {
  expandSheet(): void;
  finish(replacementText?: string | null): void;
  /** Explicit JSON output for Snippet/Share; host confirmation commits the acknowledged result. */
  setResult(value: ScriptWidgetJSON): void;
  keyboard: {insertText(text: string): void; deleteBackward(): void; adjustTextPosition(offset: number): void; nextInputMode(): void};
  notification: {openApp(): void; dismiss(): void};
};

declare namespace JSX { interface GlobalProperties { actionParameters?: ScriptWidgetJSON; } }
