import { Label, Text, VStack } from "../compat"

export function EmptyState(props: {
  title: string
  message: string
  systemImage?: string
}) {
  return (
    <VStack
      spacing={10}
      padding={24}
      frame={{ maxWidth: "infinity", alignment: "center" }}
      foregroundStyle="secondaryLabel"
    >
      <Label
        title={props.title}
        systemImage={props.systemImage ?? "magnifyingglass"}
        font="headline"
      />
      <Text
        font="subheadline"
        multilineTextAlignment="center"
      >
        {props.message}
      </Text>
    </VStack>
  )
}
