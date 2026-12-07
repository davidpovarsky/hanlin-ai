import { Text } from "../compat"

export function Badge(props: {
  children: any
  tint?: string
  accessibilityIdentifier?: string
}) {
  return (
    <Text
      accessibilityIdentifier={props.accessibilityIdentifier}
      font="caption2"
      fontWeight="semibold"
      foregroundStyle={props.tint ?? "secondaryLabel"}
      padding={6}
      background="tertiarySystemGroupedBackground"
      cornerRadius={999}
    >
      {props.children}
    </Text>
  )
}
