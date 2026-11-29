import {VStack,HStack,Text,Button,Image} from '@expo/ui/swift-ui';
import {
  accessibilityIdentifier,accessibilityLabel,accessibilityValue,
  background,containerBackground,controlSize,font,foregroundStyle,frame,padding,
  widgetAccentedRenderingMode,
} from '@expo/ui/swift-ui/modifiers';

const observed = (name, label, value) => [
  accessibilityIdentifier('hanlin-appearance-expo-' + name),
  accessibilityLabel(label),
  accessibilityValue(value),
];

export default function Appearance(props) {
  'widget';
  const count = props.count ?? 0;
  if (!Number.isSafeInteger(count) || count < 0 || count >= Number.MAX_SAFE_INTEGER) {
    throw Error('Appearance count is not a supported integer');
  }
  const current = String(count);
  return <VStack spacing={3} modifiers={[
    containerBackground('clear','widget'),font({textStyle:'caption'}),
  ]}>
    <HStack spacing={8}>
      <Text>Expo</Text>
      <Text modifiers={observed('count','Appearance count: ' + current,current)}>
        {'Appearance count: ' + current}
      </Text>
    </HStack>
    <HStack spacing={8}>
      <VStack alignment="leading" spacing={2} modifiers={[frame({width:80}),controlSize('mini')]}>
        <Text modifiers={[foregroundStyle({type:'hierarchical',style:'primary'})]}>Primary</Text>
        <Text modifiers={[foregroundStyle({type:'hierarchical',style:'secondary'})]}>Secondary</Text>
        <Text modifiers={[foregroundStyle('white'),padding({all:2}),background('#19324D')]}>Local patch</Text>
        <Button label="Add" target="increment" onPress={()=>({count:count+1})}
          modifiers={observed('add','Add','Count ' + current)}/>
      </VStack>
      <HStack spacing={3}>
        <VStack spacing={2} modifiers={[frame({width:32})]}>
          <Image uiImage="assets/appearance-reference.png" modifiers={[
            widgetAccentedRenderingMode('accented'),frame({width:32,height:24}),
            ...observed('image-accented','Authored image mode accented','Reference image'),
          ]}/>
          <Text>A</Text>
        </VStack>
        <VStack spacing={2} modifiers={[frame({width:32})]}>
          <Image uiImage="assets/appearance-reference.png" modifiers={[
            widgetAccentedRenderingMode('desaturated'),frame({width:32,height:24}),
            ...observed('image-desaturated','Authored image mode desaturated','Reference image'),
          ]}/>
          <Text>D</Text>
        </VStack>
        <VStack spacing={2} modifiers={[frame({width:32})]}>
          <Image uiImage="assets/appearance-reference.png" modifiers={[
            widgetAccentedRenderingMode('accentedDesaturated'),frame({width:32,height:24}),
            ...observed('image-accented-desaturated','Authored image mode accented desaturated','Reference image'),
          ]}/>
          <Text>AD</Text>
        </VStack>
        <VStack spacing={2} modifiers={[frame({width:32})]}>
          <Image uiImage="assets/appearance-reference.png" modifiers={[
            widgetAccentedRenderingMode('fullColor'),frame({width:32,height:24}),
            ...observed('image-full-color','Authored image mode full color','Reference image'),
          ]}/>
          <Text>FC</Text>
        </VStack>
      </HStack>
    </HStack>
  </VStack>;
}
