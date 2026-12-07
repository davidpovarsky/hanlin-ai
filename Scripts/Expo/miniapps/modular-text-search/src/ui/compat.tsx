// Narrow, package-local adapter: original Scripting view props -> actual SwiftUI Expo controls.
// No mock UI and no emulation of the search or data layer.
import React, { useEffect } from 'react';
import { PlatformColor, Linking } from 'react-native';
import {
  VStack as NativeVStack, HStack as NativeHStack, Text as NativeText,
  Button as NativeButton, Label as NativeLabel, Menu as NativeMenu,
  Picker as NativePicker, ScrollView as NativeScrollView, Toggle as NativeToggle,
  TextField as NativeTextField, LabeledContent, Popover, useNativeState
} from '@hanlin/expo-ui';
import * as M from '@hanlin/expo-ui/modifiers';
export { useState } from 'react';
export { ProgressView } from '@hanlin/expo-ui';

type FontParams=Parameters<typeof M.font>[0];
type FrameParams=Parameters<typeof M.frame>[0];
type Style = {
  children?:React.ReactNode; accessibilityIdentifier?:string;
  padding?:number; frame?:Omit<FrameParams,'maxWidth'|'maxHeight'> & {maxWidth?:number|'infinity';maxHeight?:number|'infinity'};
  background?:string; cornerRadius?:number; foregroundStyle?:string;
  font?:FontParams['textStyle']; fontWeight?:FontParams['weight']; monospaced?:boolean;
  multilineTextAlignment?:Parameters<typeof M.multilineTextAlignment>[0];
  buttonStyle?:Parameters<typeof M.buttonStyle>[0]; buttonBorderShape?:Parameters<typeof M.buttonBorderShape>[0];
  controlSize?:Parameters<typeof M.controlSize>[0]; disabled?:boolean; onAppear?:()=>void;
  lineLimit?:number|{min:number;max:number}; tag?:string|number;
  textCase?:null|'uppercase'|'lowercase'; presentationDetents?:Array<number|'medium'|'large'>;
  presentationDragIndicator?:Parameters<typeof M.presentationDragIndicator>[0];
};
const color=(name:string)=>PlatformColor(name+'Color');
function modifiers(p:Style):ReturnType<typeof M.padding>[] {
  const out:ReturnType<typeof M.padding>[]=[];
  if(p.accessibilityIdentifier)out.push(M.accessibilityIdentifier(p.accessibilityIdentifier));
  if(p.font||p.fontWeight||p.monospaced)out.push(M.font({textStyle:p.font,weight:p.fontWeight,design:p.monospaced?'monospaced':undefined}));
  if(p.foregroundStyle)out.push(M.foregroundStyle(color(p.foregroundStyle)));
  if(p.multilineTextAlignment)out.push(M.multilineTextAlignment(p.multilineTextAlignment));
  if(p.padding!=null)out.push(M.padding({all:p.padding}));
  if(p.frame){const {maxWidth,maxHeight,...rest}=p.frame;out.push(M.frame({...rest,maxWidth:maxWidth==='infinity'?Infinity:maxWidth,maxHeight:maxHeight==='infinity'?Infinity:maxHeight}));}
  if(p.background)out.push(M.background(color(p.background)));
  if(p.cornerRadius!=null)out.push(M.cornerRadius(p.cornerRadius));
  if(p.buttonStyle)out.push(M.buttonStyle(p.buttonStyle));
  if(p.buttonBorderShape)out.push(M.buttonBorderShape(p.buttonBorderShape));
  if(p.controlSize)out.push(M.controlSize(p.controlSize));
  if(p.disabled!=null)out.push(M.disabled(p.disabled));
  if(p.onAppear)out.push(M.onAppear(p.onAppear));
  if(p.lineLimit!=null)out.push(typeof p.lineLimit==='number'?M.lineLimit(p.lineLimit):M.lineLimit(p.lineLimit));
  if(p.tag!=null)out.push(M.tag(p.tag));
  if(p.textCase)out.push(M.textCase(p.textCase));
  if(p.presentationDetents)out.push(M.presentationDetents(p.presentationDetents.map(d=>typeof d==='number'?{height:d}:d)));
  if(p.presentationDragIndicator)out.push(M.presentationDragIndicator(p.presentationDragIndicator));
  return out;
}
export function VStack(p:Style & {spacing?:number;alignment?:'leading'|'center'|'trailing'}) {
  return <NativeVStack spacing={p.spacing} alignment={p.alignment} modifiers={modifiers(p)}>{p.children}</NativeVStack>;
}
export function HStack(p:Style & {spacing?:number}) {
  return <NativeHStack spacing={p.spacing} modifiers={modifiers(p)}>{p.children}</NativeHStack>;
}
export function Text(p:Style){return <NativeText modifiers={modifiers(p)}>{p.children}</NativeText>}
type Icon=React.ComponentProps<typeof NativeButton>['systemImage'];
export function Label(p:Style & {title:string;systemImage:string}) {
  return <NativeLabel title={p.title} systemImage={p.systemImage as Icon} modifiers={modifiers(p)}/>;
}
type PopoverOptions={isPresented:boolean;onChanged:(value:boolean)=>void;arrowEdge?:'leading'|'trailing'|'top'|'bottom'|'none';presentationCompactAdaptation?:'popover';content:React.ReactNode};
export function Button(p:Style & {title:string;systemImage?:string;action:()=>void;popover?:PopoverOptions}) {
  const button=<NativeButton label={p.title} systemImage={p.systemImage as Icon} onPress={p.action} modifiers={modifiers(p)}/>;
  if(!p.popover)return button;
  const o=p.popover;
  return <Popover isPresented={o.isPresented} onIsPresentedChange={o.onChanged} arrowEdge={o.arrowEdge}>
    <Popover.Trigger>{button}</Popover.Trigger><Popover.Content>{o.content}</Popover.Content>
  </Popover>;
}
export function Menu(p:Style & {title:string;systemImage?:string}) {
  return <NativeMenu label={p.title} systemImage={p.systemImage as Icon} modifiers={modifiers(p)}>{p.children}</NativeMenu>;
}
export function Picker<T extends string|number>(p:Style & {title:string;value:T;onChanged:(value:T)=>void;pickerStyle:Parameters<typeof M.pickerStyle>[0]}) {
  return <NativePicker<T> label={p.title} selection={p.value} onSelectionChange={p.onChanged} modifiers={[...modifiers(p),M.pickerStyle(p.pickerStyle)]}>{p.children}</NativePicker>;
}
export function Toggle(p:Style & {title:string;value:boolean;onChanged:(value:boolean)=>void}) {
  return <NativeToggle label={p.title} isOn={p.value} onIsOnChange={p.onChanged} modifiers={modifiers(p)}/>;
}
export function TextField(p:Style & {title:string;value:string;onChanged:(value:string)=>void;prompt?:string;axis?:'vertical'|'horizontal'}) {
  const text=useNativeState(String(p.value??''));
  useEffect(()=>{text.set(String(p.value??''))},[text,p.value]);
  return <LabeledContent label={p.title}><NativeTextField text={text} placeholder={p.prompt} axis={p.axis} onTextChange={p.onChanged} modifiers={modifiers(p)}/></LabeledContent>;
}
export function ScrollView(p:Style){return <NativeScrollView modifiers={modifiers(p)}>{p.children}</NativeScrollView>}
export const Safari={openURL:(url:string)=>{if(/^https:\/\//i.test(url))void Linking.openURL(url);}};
