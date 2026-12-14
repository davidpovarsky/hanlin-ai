'use strict';
const {createElement:h}=require('react');
const {Voltra:V,renderLiveActivityToString}=require('@use-voltra/ios-server');
const T=(value,size=14)=>h(V.Text,{style:{fontSize:size}},value);
const R=(...xs)=>h(V.HStack,{spacing:6},...xs);
const C=(...xs)=>h(V.VStack,{alignment:'leading',spacing:4},...xs);
const S=name=>h(V.Symbol,{name});
const lt=(text,font=14)=>({text,modifiers:[{font}]});
const lr=(...hstack)=>({hstack,spacing:6});
const lc=(...vstack)=>({vstack,alignment:'leading',spacing:4});
const ls=symbol=>({symbol});
const values=[12,24,18,36,42,28,38,45,41,47,39,50];
const chart=()=>h(V.Chart,{xAxisVisibility:'hidden',yAxisVisibility:'hidden',legendVisibility:'hidden',yScale:{min:0,max:50},style:{height:72}},h(V.BarMark,{data:values.map((y,x)=>({x,y})),color:'#16A34A',cornerRadius:2}));
const lchart=()=>({chart:[{bar:values,color:'#16A34A',cornerRadius:2}],min:0,max:50,axes:false,modifiers:[{frame:{height:72}}]});
const entries=[['מקור',12],['קומפילציה',24],['בדיקות',38],['חתימה',45],['פריסה',41],['אימות',50]];
async function make(id,title,detail,ldetail){
 const v={lockScreen:C(R(S('chart.bar'),T(title,16)),detail()),island:{expanded:{center:T(title,16),leading:S('chart.bar'),trailing:T('78%'),bottom:detail()},compact:{leading:S('chart.bar'),trailing:T('78%')},minimal:S('chart.bar')}};
 const l={lockScreen:lc(lr(ls('chart.bar'),lt(title,16)),ldetail()),compactLeading:ls('chart.bar'),compactTrailing:lt('78%'),minimal:ls('chart.bar'),expanded:{center:lt(title,16),leading:ls('chart.bar'),trailing:lt('78%'),bottom:ldetail()}};
 return {id,state:{title},voltra:{uiJsonData:await renderLiveActivityToString(v)},lykta:l};
}
(async()=>{const cases=[
 await make('rich-chart','מדדי פיתוח',()=>C(chart(),T('12 מדידות')),()=>lc(lchart(),lt('12 מדידות'))),
 await make('rich-rows','שלבי פיתוח',()=>C(...entries.map(([label,value])=>R(S('checkmark.circle'),T(label),h(V.Spacer,null),T(String(value))))),()=>lc(...entries.map(([label,value])=>lr(ls('checkmark.circle'),lt(label),{spacer:true},lt(String(value))))))
];console.log(JSON.stringify({scope:'fictional same semantic chart and repeated rows; not pixel-identical or UI render benchmarks',cases},null,2));})().catch(e=>{console.error(e);process.exitCode=1;});