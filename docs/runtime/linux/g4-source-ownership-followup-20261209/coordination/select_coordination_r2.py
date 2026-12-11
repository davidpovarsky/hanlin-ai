from pathlib import Path
import json,datetime,hashlib
out=Path('/mnt/development/projects/evidence/hanlin-linux-freshness-g4-followup-ff770f81')
(out/'select_coordination_r2.py').write_bytes(Path(__file__).read_bytes())
h=json.loads((out/'heartbeat-source.json').read_bytes());meta=json.loads((out/'heartbeat-capture.json').read_bytes());inbox_meta=json.loads((out/'inbox.command.json').read_bytes())
at=datetime.datetime.fromisoformat(meta['finishedUTC']).timestamp()
ids={'ab08f0b45c8143ea95e4494f746bcbcf','ddde5fbae7154053fb3fc881ae8bbb6e','02930c78c767870f858aa3565d4b8d59','f81f3964da3221d9a2af15f7854215c8'}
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
 if m.get('created_at',0)<=1796773797:continue
 selected.append(m)
result={'schema':1,'reviewer':'/root','conversation':'conv-ff770f81be75451e8b0afb40f1d7e7da','scope':'One captured supported Heartbeat read and original inbox list, then offline selection only. No report, acknowledgement, claim or ownership mutation.','source':meta,'actualSourceSchemaVersion':h.get('schema_version'),'captureSchemaFieldNote':'Initial capture metadata looked for schema; immutable raw uses schema_version. This derived observation reads the already saved raw field.','sourceAgeSecondsAtCapture':round(at-h['collected_at'],3),'freshThresholdSeconds':600,'projects':projects,'conversations':conversations,'unlinkedRunsCount':h.get('unlinked_runs_count'),'inbox':{'command':inbox_meta,'listedCount':len(messages),'selectedCount':len(selected),'incrementalAfterEpoch':1796773797,'messages':selected},'limitations':['Freshness reflects explicit self-reports at the saved capture time only.','Stale/absent reports do not establish that a chat stopped.','Worker reports or CPU/CI activity do not establish an active ChatGPT conversation.','Other-owner statements are attributed reports, not transferred Linux gate evidence.']}
assert not (out/'coordination-selected-private-r2.json').exists();b=(json.dumps(result,indent=2,sort_keys=True)+'\n').encode();(out/'coordination-selected-private-r2.json').write_bytes(b)

public_sessions=[]
seen=set()
for row in sessions:
 key=(row.get('conversation_id'),row.get('agent_id'),row.get('run'),row.get('at'))
 if key in seen or not row['freshSelfReportAtCapture']:continue
 seen.add(key)
 public_sessions.append({k:row[k] for k in ['conversation_id','agent_id','agent_kind','run','at','state','stage','evidence','ageSecondsAtCapture','freshSelfReportAtCapture']})
message_meta=[]
for m in selected:
 message_meta.append({k:m.get(k) for k in ['id','project','created_at','subject','reference','type','status']})
public={'schema':1,'reviewer':'/root','conversation':'conv-ff770f81be75451e8b0afb40f1d7e7da','createdUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'heartbeatCapture':meta,'actualSourceSchemaVersion':h.get('schema_version'),'sourceAgeSecondsAtCapture':result['sourceAgeSecondsAtCapture'],'freshThresholdSeconds':600,'relevantConversationsAtCapture':conversations,'freshRelevantReporterRowsAtCapture':public_sessions,'inbox':{'command':inbox_meta,'listedCount':len(messages),'selectedIncrementalCount':len(selected),'incrementalAfterEpoch':1796773797,'selectedMessageMetadata':message_meta,'privateRawPath':str(out/'inbox.stdout')},'accessRoute':'Original supported sudo read of latest.json and original agent_inbox.py list only.','rawHeartbeatOrInboxPublished':False,'privateCustody':{'directory':str(out),'selectedBytes':len(b),'selectedSHA256':hashlib.sha256(b).hexdigest()},'sourceOrOwnerMutation':False,'limitations':result['limitations']}
public_bytes=(json.dumps(public,indent=2,sort_keys=True)+'\n').encode();(out/'coordination-public-r2.json').write_bytes(public_bytes)
files=[]
for p in sorted(out.iterdir()):
 if p.is_file():
  raw=p.read_bytes();files.append({'path':p.name,'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest()})
custody={'schema':1,'directory':str(out),'files':files,'noAdditionalLiveReadDuringSelection':True}
(out/'private-custody-r2.json').write_text(json.dumps(custody,indent=2,sort_keys=True)+'\n')
print(json.dumps({'public':public,'publicBytes':len(public_bytes),'publicSHA256':hashlib.sha256(public_bytes).hexdigest(),'custodySHA256':hashlib.sha256((out/'private-custody-r2.json').read_bytes()).hexdigest()},sort_keys=True))
