'use strict';
// Trusted, static lab gallery. Fictional sample data; no provider or network I/O.
const {createElement:h}=require('react');
const {Voltra:V,renderWidgetToJson,renderLiveActivityToJson,renderLiveActivityToString}=require('@use-voltra/ios-server');
const label=(value,size=13)=>h(V.Text,{style:{fontSize:size}},value);
const col=(...children)=>h(V.VStack,{alignment:'leading',spacing:6},...children);
const row=(...children)=>h(V.HStack,{spacing:8},...children);
const mark=()=>h(V.Symbol,{name:'chart.bar'});
const samples=Object.freeze([{x:'א׳',y:12},{x:'ב׳',y:24},{x:'ג׳',y:18},{x:'ד׳',y:36},{x:'ה׳',y:42}]);
function chart(){return h(V.Chart,{yScale:{min:0,max:50},legendVisibility:'hidden',style:{height:80}},
  h(V.BarMark,{data:samples,color:'#16A34A',cornerRadius:3}));}
function summary(){return row(mark(),label('התקדמות',17),h(V.Spacer,null),label('78%',18));}
function metric(){return col(label('בדיקות פיתוח',16),label('156 מתוך 200'),h(V.LinearProgressView,{value:0.78,maximumValue:1}));}
function detailed(){return col(summary(),chart(),label('נתוני דוגמה · ללא חיבור לשרת',11));}
function widgets(){return {
  systemSmall:metric(),
  systemMedium:detailed(),
  systemLarge:col(detailed(),metric()),
  systemExtraLarge:row(detailed(),metric()),
  accessoryCircular:h(V.CircularProgressView,{value:0.78,maximumValue:1}),
  accessoryRectangular:row(mark(),col(label('בדיקות'),label('156/200'))),
  accessoryInline:label('בדיקות 78%')
};}
function activity(){return {lockScreen:detailed(),island:{expanded:{leading:mark(),trailing:label('78%'),center:label('בדיקות'),bottom:chart()},compact:{leading:mark(),trailing:label('78%')},minimal:mark()},supplementalActivityFamilies:{small:row(mark(),label('78%'))}};}
async function generate(){return {widget:renderWidgetToJson(widgets()),activity:renderLiveActivityToJson(activity()),activityCompressed:await renderLiveActivityToString(activity())};}
module.exports={generate,widgets,activity,samples};
if(require.main===module)generate().then(x=>console.log(JSON.stringify(x,null,2))).catch(e=>{console.error(e);process.exitCode=1;});
