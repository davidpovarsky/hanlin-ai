import { Button, HStack, Label, ProgressView, Text, VStack } from "../compat"
import { isRtlLocale } from "../../logic/localization.js"
import { TextVersionView } from "./TextVersionView"

export function ExpandedTextBlock(props: {
  entryID: string
  locale: string
  t: (key: string, params?: Record<string, any>) => string
  state: any
  onClose: () => void
}) {
  const state = props.state
  const t = props.t
  const rtl = isRtlLocale(props.locale)

  if (!state) return null

  if (state.loading) {
    return (
      <HStack spacing={8} foregroundStyle="secondaryLabel">
        <ProgressView />
        <Text>{t("loadingFullText")}</Text>
      </HStack>
    )
  }

  if (state.error) {
    return (
      <VStack spacing={8} alignment={rtl ? "trailing" : "leading"} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <Label title={t("fullTextError")} systemImage="exclamationmark.triangle" foregroundStyle="systemRed" />
        <Text font="footnote" foregroundStyle="secondaryLabel">{state.error}</Text>
        <Button accessibilityIdentifier={"modular-full-text-close-"+props.entryID} title={t("close")} action={props.onClose} buttonStyle="bordered" />
      </VStack>
    )
  }

  const data = state.data
  const versions = data?.versions ?? []

  return (
    <VStack spacing={10} alignment={rtl ? "trailing" : "leading"} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
      <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <VStack spacing={2} alignment={rtl ? "trailing" : "leading"} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
          <Text font="headline">{data?.heRef || data?.ref}</Text>
          <Text font="caption" foregroundStyle="secondaryLabel">
            {data?.categories?.join(" / ") || data?.title || "Source Text"}
          </Text>
        </VStack>
        <Button accessibilityIdentifier={"modular-full-text-close-"+props.entryID} title={t("close")} action={props.onClose} buttonStyle="borderless" />
      </HStack>

      {data?.warnings?.length ? (
        <Text font="caption" foregroundStyle="systemOrange">
          {data.warnings.join(" · ")}
        </Text>
      ) : null}

      {versions.length ? (
        versions.map((version: any) => (
          <TextVersionView
            key={version.id}
            entryID={props.entryID}
            locale={props.locale}
            t={t}
            version={version}
          />
        ))
      ) : (
        <Text foregroundStyle="secondaryLabel">{t("noVersions")}</Text>
      )}
    </VStack>
  )
}
