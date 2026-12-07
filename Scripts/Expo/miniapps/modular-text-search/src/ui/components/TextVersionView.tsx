import { HStack, Text, VStack } from "../compat"
import { Badge } from "./Badge"
import { IOSCard } from "./IOSCard"

export function TextVersionView(props: {
  entryID: string
  locale: string
  t: (key: string, params?: Record<string, any>) => string
  version: any
}) {
  const version = props.version
  const t = props.t
  const isRtl = version.direction === "rtl"
  const alignment = isRtl ? "trailing" : "leading"

  return (
    <IOSCard background="secondarySystemGroupedBackground" spacing={8}>
      <VStack spacing={4} alignment={alignment} frame={{ maxWidth: "infinity", alignment }}>
        <Text accessibilityIdentifier={"modular-loaded-version-"+props.entryID+":"+String(version.id)} font="subheadline" fontWeight="semibold">
          {version.versionTitleInHebrew || version.versionTitle || t("untitledVersion")}
        </Text>
        <HStack spacing={6} frame={{ maxWidth: "infinity", alignment }}>
          {version.language ? <Badge accessibilityIdentifier={"modular-version-language-"+props.entryID+":"+String(version.id)}>{version.language}</Badge> : null}
          {version.license ? <Badge>{version.license}</Badge> : null}
          {version.isSource ? <Badge tint="systemBlue">{t("source")}</Badge> : null}
          {version.isPrimary ? <Badge tint="systemGreen">{t("primary")}</Badge> : null}
        </HStack>
      </VStack>

      <Text
        accessibilityIdentifier={"modular-full-text-body-"+props.entryID+":"+String(version.id)}
        font="body"
        multilineTextAlignment={isRtl ? "trailing" : "leading"}
        frame={{ maxWidth: "infinity", alignment }}
      >
        {version.text || t("noVersionText")}
      </Text>
    </IOSCard>
  )
}
