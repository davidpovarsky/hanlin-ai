import {VStack,HStack,Text,Spacer,ProgressView} from '@expo/ui/swift-ui';
type Props = {label:string; value:number; rows:number};
export default function Widget(props:Props) {
  return <VStack spacing={4}><Text>{props.label}</Text><ProgressView value={props.value}/>{Array.from({length:props.rows},(_,i)=><HStack key={i}><Text>{'שלב '+(i+1)}</Text><Spacer/><Text>{String(i+1)}</Text></HStack>)}</VStack>;
}