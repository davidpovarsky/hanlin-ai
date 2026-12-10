// SPDX-License-Identifier: Apache-2.0
// Adapted from everettjf/scriptwidget Web/preview-engine/src/package/settings.js
// at e033a4962e9dff2e131f8a68a86798cfac31a1ea (blob 80396b5a63911b51b97b7400b880f74734a5d22a).
// Shape is enforced by the generated Codable schema. These are the original
// semantic checks, using the host's Swift-compatible grapheme count.

const settingsRuntimeVersion = "1.7";
const settingTypes = ["toggle", "choice", "text", "number", "date", "color", "place", "calendar"];
const settingsLimits = { settings: 24, options: 16, title: 40, optionValue: 64, text: 500, defaultTextLength: 100, placeholder: 80 };

const settingValidKey = (key) => typeof key === "string" && /^[a-z][A-Za-z0-9]{0,31}$/.test(key);
const settingValidColor = (value) => typeof value === "string" && /^#[0-9A-F]{6}$/.test(value);
const settingValidDate = (value) => {
  if (typeof value !== "string" || !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value)) return false;
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  return year >= 1900 && year <= 2200 && date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
};
const settingFinite = (value) => typeof value === "number" && Number.isFinite(value);

const blankTitle = value => /^[\t\p{Zs}]*$/u.test(value);
const textLimitDescription = value => {
  const rounded = Math.trunc(value);
  return rounded >= -(2 ** 63) && rounded < 2 ** 63 ? String(BigInt(rounded)) : String(value);
};

export function validateSettings(manifest, error, supportsRuntime, settingLength) {
  const settings = manifest.settings;
  if (settings == null) return;
  if (!supportsRuntime(settingsRuntimeVersion, manifest.minimumRuntimeVersion ?? "0.0")) error("settings_runtime", "settings require minimumRuntimeVersion 1.7 or later.");
  if (settings.length === 0) error("empty_settings", "settings must declare at least one setting, or be left out.");
  if (settings.length > settingsLimits.settings) error("too_many_settings", `A package may declare at most ${settingsLimits.settings} settings.`);
  const seen = new Set();
  for (const setting of settings) {
    const name = setting.key;
    if (!settingValidKey(name)) { error("invalid_setting_key", `Setting key ${name} must start with a lowercase letter and contain 1–32 letters or digits.`); continue; }
    if (seen.has(name.toLowerCase())) error("duplicate_settings", `Setting key ${name} is declared twice.`);
    seen.add(name.toLowerCase());
    if (!settingTypes.includes(setting.type)) { error("invalid_setting_type", `Setting ${name} has an unknown type ${setting.type}.`); continue; }
    if (blankTitle(setting.title) || settingLength(setting.title) > settingsLimits.title) error("invalid_setting_title", `Setting ${name} needs a title of 1–${settingsLimits.title} characters.`);
    const has = (field) => setting[field] !== undefined && setting[field] !== null;
    const allowed = {
      toggle: ["default"], choice: ["default", "options"], text: ["default", "maxLength", "placeholder"], number: ["default", "min", "max", "step"],
      date: ["default"], color: ["default"], place: [], calendar: [],
    }[setting.type];
    for (const field of ["default", "options", "min", "max", "step", "maxLength", "placeholder"]) {
      if (has(field) && !allowed.includes(field)) error("invalid_setting_field", `Setting ${name} of type ${setting.type} cannot declare ${field}.`);
    }
    if (setting.type === "toggle" && has("default") && typeof setting.default !== "boolean") error("invalid_setting_default", `Setting ${name} needs a true or false default.`);
    if (setting.type === "choice") {
      const options = setting.options ?? [];
      if (options.length === 0 || options.length > settingsLimits.options) error("invalid_setting_options", `Setting ${name} needs 1–${settingsLimits.options} options.`);
      const values = new Set();
      for (const option of options) {
        if (option.value === "" || settingLength(option.value) > settingsLimits.optionValue || /[\u0000-\u001F\u007F]/.test(option.value)) error("invalid_setting_options", `Setting ${name} has an option value that is empty, too long or contains control characters.`);
        if (blankTitle(option.title) || settingLength(option.title) > settingsLimits.title) error("invalid_setting_options", `Setting ${name} has an option without a 1–${settingsLimits.title} character title.`);
        const canonicalValue = option.value.normalize("NFC");
        if (values.has(canonicalValue)) error("invalid_setting_options", `Setting ${name} has the option ${option.value} twice.`);
        values.add(canonicalValue);
      }
      if (has("default") && !(typeof setting.default === "string" && values.has(setting.default.normalize("NFC")))) error("invalid_setting_default", `Setting ${name} needs a default that is one of its options.`);
    }
    if (setting.type === "text") {
      const maximum = has("maxLength") ? setting.maxLength : settingsLimits.defaultTextLength;
      if (!Number.isInteger(maximum) || maximum < 1 || maximum > settingsLimits.text) error("invalid_setting_length", `Setting ${name} needs a maxLength from 1 to ${settingsLimits.text}.`);
      if (has("default") && !(typeof setting.default === "string" && settingLength(setting.default) <= maximum)) error("invalid_setting_default", `Setting ${name} needs a text default of at most ${textLimitDescription(maximum)} characters.`);
      if (has("placeholder") && settingLength(setting.placeholder) > settingsLimits.placeholder) error("invalid_setting_placeholder", `Setting ${name} has a placeholder longer than ${settingsLimits.placeholder} characters.`);
    }
    if (setting.type === "number") {
      if (!has("min") || !has("max") || !(setting.min < setting.max)) error("invalid_setting_range", `Setting ${name} needs min and max, with min below max.`);
      if (has("step") && !(setting.step > 0)) error("invalid_setting_range", `Setting ${name} needs a step above zero.`);
      if (has("default") && !(settingFinite(setting.default) && has("min") && has("max") && setting.default >= setting.min && setting.default <= setting.max)) error("invalid_setting_default", `Setting ${name} needs a number default between min and max.`);
    }
    if (setting.type === "date" && has("default") && !settingValidDate(setting.default)) error("invalid_setting_default", `Setting ${name} needs a date default written as YYYY-MM-DD.`);
    if (setting.type === "color" && has("default") && !settingValidColor(setting.default)) error("invalid_setting_default", `Setting ${name} needs a color default written as #RRGGBB in capitals.`);
    if (setting.type === "calendar" && !manifest.permissions.includes("calendar")) error("setting_calendar_permission", `Setting ${name} picks a calendar, which requires the calendar permission.`);
  }
}
