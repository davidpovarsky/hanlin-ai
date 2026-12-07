import { VStack } from "../compat"
import { theme, cardFrame } from "../../theme/iosTheme"

export function IOSCard(props: {
  children: any
  spacing?: number
  background?: string
  onAppear?: () => void
}) {
  return (
    <VStack
      spacing={props.spacing ?? 10}
      alignment="leading"
      padding={14}
      frame={cardFrame}
      background={props.background ?? theme.card}
      cornerRadius={18}
      onAppear={props.onAppear}
    >
      {props.children}
    </VStack>
  )
}
