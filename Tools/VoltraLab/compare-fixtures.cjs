'use strict';
const {render}=require('./lab-renderer.cjs');
const now=1800000000;
const cases=[
{id:'status',state:{revision:1,title:'משימת פיתוח',layout:'status',subtitle:'הושלם',symbol:'checkmark.circle'}},
{id:'progress',state:{revision:2,title:'בדיקות פיתוח',layout:'progress',progressPermille:780,metrics:[{label:'עברו',value:'156/200'}],symbol:'hammer'}},
{id:'countdown',state:{revision:3,title:'טיימר לימוד',layout:'countdown',timerEndsAt:now+900,symbol:'timer'}},
{id:'metrics',state:{revision:4,title:'מדדי ביצוע',layout:'metrics',metrics:[{label:'עברו',value:'156'},{label:'נכשלו',value:'4'},{label:'נותרו',value:'40'}],symbol:'chart.bar'}}
];
function lykta(s){
 const t=(value,font='body')=>({text:value,modifiers:[{font}]});
 const row=children=>({hstack:children,spacing:6});
 const col=children=>({vstack:children,alignment:'leading',spacing:6});
 const icon={symbol:s.symbol||'sparkles'};
 const timer={timer:[now,s.timerEndsAt||now+1],countsDown:true};
 const pct=Math.round((s.progressPermille||0)/10)+'%';
 const compact=s.layout==='progress'?t(pct,'caption'):s.layout==='countdown'?timer:s.layout==='metrics'?t(s.metrics[0].value,'caption'):t(s.subtitle||s.title,'caption');
 const detail=[];
 if(s.subtitle)detail.push(t(s.subtitle,'caption'));
 if(s.layout==='progress')detail.push(row([{progress:s.progressPermille/1000},t(pct,'headline')]));
 if(s.layout==='countdown')detail.push(timer);
 if(s.metrics)detail.push(row(s.metrics.map(m=>col([t(m.label,'caption'),t(m.value,'headline')]))));
 return {lockScreen:col([row([icon,t(s.title,'headline')]),...detail]),compactLeading:icon,compactTrailing:compact,minimal:icon,expanded:{center:t(s.title,'headline'),leading:icon,trailing:compact,bottom:col(detail.length?detail:[t(s.title,'caption')])}};
}
(async()=>{
 const out=[];
 for(const c of cases){const v=await render({state:c.state},now);out.push({...c,voltra:v.contentState,lykta:lykta(c.state)});}
 console.log(JSON.stringify({scope:'fictional offline same semantic content, eight regions for rich paths; no network or device lifecycle',now,cases:out},null,2));
})().catch(e=>{console.error(e);process.exitCode=1;});