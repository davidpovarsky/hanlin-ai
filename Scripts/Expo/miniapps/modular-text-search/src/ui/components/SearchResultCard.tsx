import { Button, HStack, Label, Safari, Text, VStack } from "../compat"
import { formatNumber, isRtlLocale } from "../../logic/localization.js"
import { versionLabel } from "../../logic/searchGrouping.js"
import { Badge } from "./Badge"
import { ExpandedTextBlock } from "./ExpandedTextBlock"
import { IOSCard } from "./IOSCard"

function VersionSummary(props: {
  locale: string
  t: (key: string, params?: Record<string, any>) => string
  result: any
  expandedState: any
  onLoadFullText: (result: any) => void
  onClose: (id: string) => void
  engine: any
}) {
  const rtl = isRtlLocale(props.locale)
  const result = props.result
  const t = props.t
  const canOpenText = Boolean(result.ref)
  const canOpenSource = canOpenText && typeof props.engine?.buildWebUrl === "function"
  const sourceLabel = props.engine?.sourceLabel || props.engine?.label || t("source")
  const title = result.version || result.hebrewVersionTitle || t("variantVersion")
  const meta = [result.lang, result.path].filter(Boolean).join(" · ")

  return (
    <VStack
      spacing={8}
      padding={12}
      frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
      background="secondarySystemGroupedBackground"
      cornerRadius={14}
    >
      <HStack spacing={6} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <Badge tint="systemGray">{t("variantVersion")}</Badge>
        {result.lang ? <Badge tint="systemBlue">{result.lang}</Badge> : null}
      </HStack>

      <Text
        font="subheadline"
        fontWeight="semibold"
        multilineTextAlignment={rtl ? "trailing" : "leading"}
        frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
      >
        {title}
      </Text>

      {meta ? (
        <Text
          font="caption"
          foregroundStyle="secondaryLabel"
          multilineTextAlignment={rtl ? "trailing" : "leading"}
          frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
        >
          {meta}
        </Text>
      ) : null}

      <Text
        font="callout"
        foregroundStyle="label"
        multilineTextAlignment={rtl ? "trailing" : "leading"}
        frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
      >
        {result.snippet || t("noSnippet")}
      </Text>

      <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <Button
          title={props.expandedState ? t("refreshFullText") : t("fullText")}
          accessibilityIdentifier={"modular-full-text-load-"+String(result.id)}
          systemImage="doc.text"
          action={() => props.onLoadFullText(result)}
          disabled={!canOpenText}
          buttonStyle="bordered"
          buttonBorderShape="capsule"
          controlSize="small"
        />
        {canOpenSource ? (
          <Button
            title={t("openInSource", { source: sourceLabel })}
            accessibilityIdentifier={"modular-source-link-"+String(result.id)}
            systemImage="safari"
            action={() => Safari.openURL(props.engine.buildWebUrl(result.ref))}
            buttonStyle="bordered"
            buttonBorderShape="capsule"
            controlSize="small"
          />
        ) : null}
      </HStack>

      <ExpandedTextBlock
        entryID={String(result.id)}
        locale={props.locale}
        t={t}
        state={props.expandedState}
        onClose={() => props.onClose(result.id)}
      />
    </VStack>
  )
}

export function SearchResultCard(props: {
  locale: string
  t: (key: string, params?: Record<string, any>) => string
  group: any
  expandedStates: Record<string, any>
  versionsExpanded: boolean
  onToggleVersions: () => void
  onLoadFullText: (result: any) => void
  onClose: (id: string) => void
  engine: any
  onAppear?: () => void
}) {
  const result = props.group.primary
  const variants = Array.isArray(props.group.variants) ? props.group.variants : []
  const t = props.t
  const canOpenText = Boolean(result.ref)
  const canOpenSource = canOpenText && typeof props.engine?.buildWebUrl === "function"
  const sourceLabel = props.engine?.sourceLabel || props.engine?.label || t("source")
  const rtl = isRtlLocale(props.locale)
  const title = result.heRef || result.ref || t("unnamedResult")
  const subtitle = [result.version, result.path].filter(Boolean).join(" · ")
  const versionCount = variants.length

  return (
    <IOSCard spacing={10} background="systemBackground" onAppear={props.onAppear}>
      <VStack spacing={6} alignment={rtl ? "trailing" : "leading"} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
          <Badge tint="systemBlue">{t("mainVersion")}</Badge>
          {result.lang ? <Badge>{result.lang}</Badge> : null}
        </HStack>

        <Text
          accessibilityIdentifier={"modular-result-reference-"+String(result.id)}
          font="title3"
          fontWeight="semibold"
          multilineTextAlignment={rtl ? "trailing" : "leading"}
          frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
        >
          {title}
        </Text>

        {result.ref && result.heRef ? (
          <Text font="caption" foregroundStyle="secondaryLabel">{result.ref}</Text>
        ) : null}
      </VStack>

      <Text
        accessibilityIdentifier={"modular-result-snippet-"+String(result.id)}
        font="body"
        multilineTextAlignment={rtl ? "trailing" : "leading"}
        foregroundStyle="label"
        frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
      >
        {result.snippet || t("noSnippet")}
      </Text>

      {subtitle ? (
        <Text
          font="caption"
          foregroundStyle="secondaryLabel"
          multilineTextAlignment={rtl ? "trailing" : "leading"}
          frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}
        >
          {subtitle}
        </Text>
      ) : null}

      <HStack spacing={6} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        {result.score != null ? <Badge>score {Number(result.score).toFixed(1)}</Badge> : null}
        {result.compDate != null ? <Badge>{String(result.compDate)}</Badge> : null}
        {versionLabel(result) ? <Badge tint="systemGray">{versionLabel(result)}</Badge> : null}
      </HStack>

      <HStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
        <Button
          title={props.expandedStates[result.id] ? t("refreshFullText") : t("fullText")}
          accessibilityIdentifier={"modular-full-text-load-"+String(result.id)}
          systemImage="doc.text"
          action={() => props.onLoadFullText(result)}
          disabled={!canOpenText}
          buttonStyle="borderedProminent"
          buttonBorderShape="capsule"
          controlSize="small"
        />
        {canOpenSource ? (
          <Button
            title={t("openInSource", { source: sourceLabel })}
            accessibilityIdentifier={"modular-source-link-"+String(result.id)}
            systemImage="safari"
            action={() => Safari.openURL(props.engine.buildWebUrl(result.ref))}
            buttonStyle="bordered"
            buttonBorderShape="capsule"
            controlSize="small"
          />
        ) : (
          <Label title={t("noRef")} systemImage="info.circle" foregroundStyle="secondaryLabel" />
        )}
      </HStack>

      <ExpandedTextBlock
        entryID={String(result.id)}
        locale={props.locale}
        t={t}
        state={props.expandedStates[result.id]}
        onClose={() => props.onClose(result.id)}
      />

      {versionCount > 0 ? (
        <Button
          title={props.versionsExpanded
            ? t("hideVersions")
            : t("moreVersions", { count: formatNumber(versionCount, props.locale) })}
          systemImage={props.versionsExpanded ? "chevron.up" : "chevron.down"}
          action={props.onToggleVersions}
          buttonStyle="plain"
          foregroundStyle="secondaryLabel"
        />
      ) : null}

      {props.versionsExpanded ? (
        <VStack spacing={8} frame={{ maxWidth: "infinity", alignment: rtl ? "trailing" : "leading" }}>
          {variants.map((variant: any) => (
            <VersionSummary
              key={variant.id}
              locale={props.locale}
              t={t}
              result={variant}
              expandedState={props.expandedStates[variant.id]}
              onLoadFullText={props.onLoadFullText}
              onClose={props.onClose}
              engine={props.engine}
            />
          ))}
        </VStack>
      ) : null}
    </IOSCard>
  )
}
