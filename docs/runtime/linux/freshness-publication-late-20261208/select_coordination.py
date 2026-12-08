from pathlib import Path
import json,datetime,hashlib
out=Path('/mnt/development/projects/evidence/hanlin-linux-freshness-late-ff770f81')
h=json.loads((out/'heartbeat-source.json').read_bytes());meta=json.loads((out/'heartbeat-capture.json').read_bytes());inbox_meta=json.loads((out/'inbox.command.json').read_bytes())
at=datetime.datetime.fromisoformat(meta['finishedUTC']).timestamp()
ids={'ab08f0b45c8143ea95e4494f746bcbcf','ddde5fbae7154053fb3fc881ae8bbb6e'}
conv_ids={'conv-ff770f81be75451e8b0afb40f1d7e7da','conv-8c41bf36fbf9486abf72060e38d617e3','conv-3be487f363704f81bcec61339386b15f'}
projects=[];sessions=[]
for p in h['projects']:
 if p.get('project_id') not in ids:continue
 rows=[]
 for row in p.get('agent_sessions',[]):
  if row.get('conversation_id') not in conv_ids:continue
  d={k:row.get(k) for k in ['run','at','state','stage','evidence','conversation_id','conversation_title','agent_id','agent_kind']}
  report_at=row.get('at')
  d['ageSecondsAtCapture']=round(at-report_at,3) if isinstance(report_at,(int,float)) else None
  d['freshSelfReportAtCapture']=isinstance(report_at,(int,float)) and 0<=at-report_at<=600 and row.get('state') in ('working','waiting','blocked')
  rows.append(d);sessions.append(d)
 projects.append({'project':p['project'],'project_id':p['project_id'],'registered_at':p.get('registered_at'),'snapshotAgentCounts':p.get('agent_counts'),'totalSessionRows':len(p.get('agent_sessions',[])),'selectedSessions':rows})
conversations=[]
for c in h['conversations']:
 if c.get('conversation_id') not in conv_ids:continue
 selected=[s for s in sessions if s.get('conversation_id')==c['conversation_id']]
 freshest={}
 for s in selected:
  key=(s.get('agent_id'),s.get('run'))
  if key not in freshest or (s.get('at') or 0)>(freshest[key].get('at') or 0):freshest[key]=s
 rows=list(freshest.values());fresh=[r for r in rows if r['freshSelfReportAtCapture']]
 conversations.append({'conversation_id':c['conversation_id'],'conversation_title':c.get('conversation_title'),'projects':c.get('projects'),'last_report_at':c.get('last_report_at'),'snapshotActiveAgentCount':c.get('active_agent_count'),'snapshotFreshChatReport':c.get('fresh_chat_report'),'uniqueFreshReportersAtCapture':len({r['agent_id'] for r in fresh}),'freshChatGPTReporterAtCapture':any(r['agent_kind']=='chatgpt' for r in fresh),'selectedSessionCount':len(rows)})
inbox=json.loads((out/'inbox.stdout').read_bytes());messages=inbox if isinstance(inbox,list) else inbox.get('messages',[])
selected=[]
for m in messages:
 relevant=m.get('reference') in conv_ids or (m.get('project') or '').lower() in ('hanlin ai','itorahshortcutskit') or 'hanlin' in (m.get('subject') or '').lower()
 if not relevant:continue
 if m.get('created_at',0)<=1796761697:continue
 selected.append(m)
result={'schema':1,'reviewer':'/root/mac2_inventory','conversation':'conv-ff770f81be75451e8b0afb40f1d7e7da','scope':'One captured supported Heartbeat read and original inbox list, then offline selection only. No report, acknowledgement, claim or ownership mutation.','source':meta,'actualSourceSchemaVersion':h.get('schema_version'),'captureSchemaFieldNote':'Initial capture metadata looked for schema; immutable raw uses schema_version. This derived observation reads the already saved raw field.','sourceAgeSecondsAtCapture':round(at-h['collected_at'],3),'freshThresholdSeconds':600,'projects':projects,'conversations':conversations,'unlinkedRunsCount':h.get('unlinked_runs_count'),'inbox':{'command':inbox_meta,'listedCount':len(messages),'selectedCount':len(selected),'incrementalAfterEpoch':1796761697,'messages':selected},'limitations':['Freshness reflects explicit self-reports at the saved capture time only.','Stale/absent reports do not establish that a chat stopped.','Worker reports or CPU/CI activity do not establish an active ChatGPT conversation.','Other-owner statements are attributed reports, not transferred Linux gate evidence.']}
assert not (out/'coordination-selected-private.json').exists();b=(json.dumps(result,indent=2,sort_keys=True)+'\n').encode();(out/'coordination-selected-private.json').write_bytes(b)
print(json.dumps({'path':str(out/'coordination-selected-private.json'),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'actualSourceSchemaVersion':h.get('schema_version'),'sourceAgeSecondsAtCapture':result['sourceAgeSecondsAtCapture'],'conversations':conversations,'projects':[{'project':p['project'],'selectedSessions':[r for r in p['selectedSessions'] if r['freshSelfReportAtCapture']]} for p in projects],'inboxSummary':{'listedCount':len(messages),'selectedCount':len(selected),'messages':[{'id':m.get('id'),'project':m.get('project'),'created_at':m.get('created_at'),'subject':m.get('subject'),'reference':m.get('reference'),'body':m.get('body')} for m in selected]}},sort_keys=True))
