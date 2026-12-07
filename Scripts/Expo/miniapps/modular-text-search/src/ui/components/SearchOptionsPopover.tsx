import { Button, HStack, Picker, ScrollView, Text, TextField, Toggle, useState, VStack } from "../compat"
import { versionModeOptions } from "../../logic/localization.js"
import { Badge } from "./Badge"

const sizeOptions = [10, 20, 50, 100]
const slopOptions = [0, 1, 3, 5, 10, 25, 50]
const tabs = ["engine", "search", "sort", "filters", "text", "debug"]

export function SearchOptionsPopover(props: {
  locale: string
  engine: any
  engineId: string
  engines: any[]
  onEngineChanged: (engineId: string) => void
  t: (key: string, params?: Record<string, any>) => string
  searchOptions: any
  setSearchOptions: (updater: any) => void
  textOptions: any
  setTextOptions: (updater: any) => void
  filtersText: string
  setFiltersText: (value: string) => void
  filterFieldsText: string
  setFilterFieldsText: (value: string) => void
  aggsText: string
  setAggsText: (value: string) => void
  customVersionsText: string
  setCustomVersionsText: (value: string) => void
  showPayload: boolean
  setShowPayload: (value: boolean) => void
  activeFilters: string[]
  onReset: () => void
  onClose: () => void
}) {
  const [tab, setTab] = useState("search")
  const t = props.t
  const metadata = props.engine?.optionMetadata || {}
  const searchTypes: string[] = metadata.searchTypes || []
  const searchFields: string[] = metadata.searchFields || []
  const sortMethods: string[] = metadata.sortMethods || []
  const sortFields: string[] = metadata.sortFields || []
  const aggregationFields: string[] = metadata.aggregationFields || []
  const returnFormats: string[] = metadata.returnFormats || []
  const fieldByType = metadata.fieldByType || {}
  const updateSearch = (patch: any) => props.setSearchOptions((current: any) => ({ ...current, ...patch }))
  const updateText = (patch: any) => props.setTextOptions((current: any) => ({ ...current, ...patch }))
  const versionModes = versionModeOptions(t)

  return (
    <VStack
      spacing={12}
      padding={14}
      frame={{ minWidth: 320, maxWidth: 380, maxHeight: 560, alignment: "top" }}
      background="systemBackground"
      presentationDetents={[420, "medium", "large"]}
      presentationDragIndicator="visible"
    >
      <VStack spacing={3} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
        <Text accessibilityIdentifier="modular-filter-heading" font="headline" fontWeight="bold">{t("optionsTitle")}</Text>
        <Text font="caption" foregroundStyle="secondaryLabel">{t("optionsSubtitle")}</Text>
      </VStack>

      <Picker
        title=""
        value={tab}
        onChanged={(value: string) => setTab(value)}
        pickerStyle="segmented"
      >
        {tabs.map(item => (
          <Text key={item} tag={item}>{t(`tab${item.charAt(0).toUpperCase()}${item.slice(1)}`)}</Text>
        ))}
      </Picker>

      <ScrollView frame={{ maxHeight: 390 }}>
        <VStack spacing={12} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
          {tab === "engine" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <Picker
                title={t("enginePicker")}
                value={props.engineId}
                onChanged={(value: string) => props.onEngineChanged(value)}
                pickerStyle="menu"
              >
                {props.engines.map(engine => (
                  <Text key={engine.id} tag={engine.id}>{engine.label}</Text>
                ))}
              </Picker>

              <VStack spacing={4} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
                <Text font="subheadline" fontWeight="semibold">{props.engine?.label || props.engineId}</Text>
                {props.engine?.description ? (
                  <Text font="caption" foregroundStyle="secondaryLabel">{props.engine.description}</Text>
                ) : null}
              </VStack>

              <HStack spacing={6}>
                {props.engine?.capabilities?.search ? <Badge tint="systemBlue">{t("capabilitySearch")}</Badge> : null}
                {props.engine?.capabilities?.fullText ? <Badge tint="systemGreen">{t("capabilityFullText")}</Badge> : null}
                {props.engine?.capabilities?.snippets ? <Badge tint="systemPurple">{t("capabilitySnippet")}</Badge> : null}
              </HStack>
            </VStack>
          ) : null}

          {tab === "search" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <Picker
                title={t("searchType")}
                value={props.searchOptions.type}
                onChanged={(value: string) => updateSearch({ type: value, field: fieldByType[value] || props.searchOptions.field })}
                pickerStyle="segmented"
              >
                {searchTypes.map(type => <Text key={type} tag={type}>{type}</Text>)}
              </Picker>

              <Picker
                title={t("searchField")}
                value={props.searchOptions.field}
                onChanged={(value: string) => updateSearch({ field: value })}
                pickerStyle="menu"
              >
                {searchFields.map(field => <Text key={field} tag={field}>{field}</Text>)}
              </Picker>

              <Picker
                title={t("resultCount")}
                value={props.searchOptions.size}
                onChanged={(value: number) => updateSearch({ size: value })}
                pickerStyle="menu"
              >
                {sizeOptions.map(size => <Text key={String(size)} tag={size}>{String(size)}</Text>)}
              </Picker>

              <Picker
                title={t("slop")}
                value={props.searchOptions.slop}
                onChanged={(value: number) => updateSearch({ slop: value })}
                pickerStyle="menu"
              >
                {slopOptions.map(slop => <Text key={String(slop)} tag={slop}>{String(slop)}</Text>)}
              </Picker>
            </VStack>
          ) : null}

          {tab === "sort" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <Picker
                title={t("sortMethod")}
                value={props.searchOptions.sort_method}
                onChanged={(value: string) => updateSearch({ sort_method: value })}
                pickerStyle="segmented"
              >
                {sortMethods.map(method => <Text key={method} tag={method}>{method}</Text>)}
              </Picker>

              <Picker
                title={t("sortField")}
                value={props.searchOptions.sort_fields?.[0] ?? "pagesheetrank"}
                onChanged={(value: string) => updateSearch({ sort_fields: [value] })}
                pickerStyle="menu"
              >
                {sortFields.map(field => <Text key={field} tag={field}>{field}</Text>)}
              </Picker>

              <Toggle
                title={t("reverseSort")}
                value={Boolean(props.searchOptions.sort_reverse)}
                onChanged={(value: boolean) => updateSearch({ sort_reverse: value })}
              />

              <TextField
                title={t("scoreMissing")}
                value={String(props.searchOptions.sort_score_missing ?? "")}
                onChanged={(value: string) => updateSearch({ sort_score_missing: Number(value) })}
                prompt="0.04"
              />
            </VStack>
          ) : null}

          {tab === "filters" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <VStack spacing={6} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
                <Text font="subheadline" fontWeight="semibold">{t("activeFilters")}</Text>
                {props.activeFilters.length ? (
                  <HStack spacing={6}>
                    {props.activeFilters.slice(0, 3).map(filter => <Badge key={filter}>{filter}</Badge>)}
                    {props.activeFilters.length > 3 ? <Badge>+{props.activeFilters.length - 3}</Badge> : null}
                  </HStack>
                ) : (
                  <Text font="caption" foregroundStyle="secondaryLabel">{t("noActiveFilters")}</Text>
                )}
              </VStack>

              <Toggle
                title={t("sourceProjection")}
                value={props.searchOptions.source_proj !== false}
                onChanged={(value: boolean) => updateSearch({ source_proj: value })}
              />

              <TextField
                title={t("filters")}
                value={props.filtersText}
                onChanged={props.setFiltersText}
                prompt={t("filtersPrompt")}
                axis="vertical"
                lineLimit={{ min: 2, max: 4 }}
              />

              {props.searchOptions.type === "sheet" ? (
                <TextField
                  title={t("filterFields")}
                  value={props.filterFieldsText}
                  onChanged={props.setFilterFieldsText}
                  prompt={t("filterFieldsPrompt")}
                  axis="vertical"
                  lineLimit={{ min: 2, max: 4 }}
                />
              ) : null}

              <TextField
                title={t("aggregations")}
                value={props.aggsText}
                onChanged={props.setAggsText}
                prompt={aggregationFields.join(", ")}
              />

              <Text font="caption" foregroundStyle="secondaryLabel">{t("helpFilters")}</Text>
            </VStack>
          ) : null}

          {tab === "text" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <Picker
                title={t("fullTextVersion")}
                value={props.textOptions.versionMode}
                onChanged={(value: string) => updateText({ versionMode: value })}
                pickerStyle="menu"
              >
                {versionModes.map(mode => <Text key={mode.value} tag={mode.value}>{mode.label}</Text>)}
              </Picker>

              {props.textOptions.versionMode === "custom" ? (
                <TextField
                  title={t("customVersion")}
                  value={props.customVersionsText}
                  onChanged={props.setCustomVersionsText}
                  prompt={t("customVersionPrompt")}
                  axis="vertical"
                  lineLimit={{ min: 2, max: 4 }}
                />
              ) : null}

              <Picker
                title={t("returnFormat")}
                value={props.textOptions.return_format}
                onChanged={(value: string) => updateText({ return_format: value })}
                pickerStyle="menu"
              >
                {returnFormats.map(format => <Text key={format} tag={format}>{format}</Text>)}
              </Picker>

              <Toggle
                title={t("fillMissing")}
                value={props.textOptions.fill_in_missing_segments === "1"}
                onChanged={(value: boolean) => updateText({ fill_in_missing_segments: value ? "1" : "0" })}
              />
            </VStack>
          ) : null}

          {tab === "debug" ? (
            <VStack spacing={10} alignment="leading" frame={{ maxWidth: "infinity", alignment: "leading" }}>
              <Toggle
                title={props.showPayload ? t("hidePayload") : t("showPayload")}
                value={props.showPayload}
                onChanged={props.setShowPayload}
              />
              <Text font="caption" foregroundStyle="secondaryLabel">{t("payload")}</Text>
            </VStack>
          ) : null}
        </VStack>
      </ScrollView>

      <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: "trailing" }}>
        <Button
          title={t("reset")}
          systemImage="arrow.counterclockwise"
          action={props.onReset}
          buttonStyle="bordered"
          buttonBorderShape="capsule"
          controlSize="small"
        />
        <Button
          accessibilityIdentifier="modular-filter-done"
          title={t("done")}
          action={props.onClose}
          buttonStyle="borderedProminent"
          buttonBorderShape="capsule"
          controlSize="small"
        />
      </HStack>
    </VStack>
  )
}
