from pathlib import Path
import hashlib,json,re
R=Path('/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-action-json-snapshot-source01')
srel='Packages/HanlinExpoUI/src/miniapp-actions.ts'
trel='Packages/HanlinExpoUI/tests/miniapp-actions.test.mjs'
old=(R/'original'/srel).read_text();new=(R/'source'/srel).read_text()
ops=json.loads((R/'REVERSAL.json').read_text())['operations']
rev=new;proof=[]
for op in reversed(ops):
 assert rev.count(op['after'])==1
 rev=rev.replace(op['after'],op['before'])
 proof.append({'kind':op['kind'],'oneExactOccurrence':True})
assert rev==old
assert old.split('function assertJSONValue',1)[0]==new.split('function snapshotJSONValue',1)[0]
marker='    } catch (error) {'
assert old[old.index(marker):]==new[new.index(marker):]
ot=(R/'original'/trel).read_bytes();nt=(R/'source'/trel).read_bytes()
assert len(ot)==11073 and nt.startswith(ot)
assert nt[len(ot):]==(R/'ADDED-TESTS.mjs.txt').read_bytes()
assert nt==(R/'test-before-product-edit'/trel).read_bytes()
oldnames=re.findall(r"^test\('([^']+)'",ot.decode(),re.M)
newnames=re.findall(r"^test\('([^']+)'",nt.decode(),re.M)
ledger=json.loads((R/'TEST-LEDGER.json').read_text())
assert len(oldnames)==10 and len(newnames)==14 and newnames[:10]==oldnames
assert oldnames==ledger['originalTopLevelMethods'] and newnames[10:]==ledger['newTopLevelMethods']
raw=(R/'focused01/stdout.log').read_text()
top=re.findall(r'^✔ (.+?) \([0-9.]+ms\)$',raw,re.M)
nested=re.findall(r'^  ✔ (.+?) \([0-9.]+ms\)$',raw,re.M)
assert top==newnames and len(nested)==16
summary={k:int(v) for k,v in re.findall(r'^ℹ (tests|pass|fail|cancelled|skipped|todo) (\d+)$',raw,re.M)}
assert summary=={'tests':30,'pass':30,'fail':0,'cancelled':0,'skipped':0,'todo':0}
base=(R/'baseline01/stdout.log').read_text()
bs={k:int(v) for k,v in re.findall(r'^ℹ (tests|pass|fail|cancelled|skipped|todo) (\d+)$',base,re.M)}
assert bs=={'tests':2,'pass':0,'fail':2,'cancelled':0,'skipped':0,'todo':0}
for folder in ['baseline01','focused01']:
 receipt=json.loads((R/folder/'RESULT.json').read_text())
 for stream in ['stdout','stderr']:
  b=(R/folder/(stream+'.log')).read_bytes()
  assert hashlib.sha256(b).hexdigest()==receipt[stream+'SHA256']
assert json.loads((R/'baseline01/RESULT.json').read_text())['testSHA256']==hashlib.sha256(nt).hexdigest()
doc=(R/'original/docs/miniapp-sdk/ASSISTANT_TOOLS_AND_COMPOSER.md').read_text().splitlines()
witness=[{'line':i+1,'text':l} for i,l in enumerate(doc) if any(x in l.lower() for x in ['acyclic','finite','serveMiniAppActions'.lower(),'actions.complete'])]
req=json.loads((R/'REQUIREMENTS.json').read_text())
out={'twoSourceReversalsExact':proof,'exportsByteExact':True,'handlerCatchAndDeliveryACKSuffixExact':True,'oldTestsBytes':len(ot),'newTestsBytes':len(nt),'wholeOriginalTestPrefixExact':True,'addedTestsExact':True,'baselineTestsSameBytes':True,'originalMethods':len(oldnames),'newMethods':len(newnames)-len(oldnames),'reportedTopLevel':len(top),'reportedNested':len(nested),'focusedRawSummary':summary,'baselineRawSummary':bs,'allRawReceiptHashesExact':True,'guideWitness':witness,'requirements':req,'MacActions':0,'NodeExecutions':0,'testReplay':0}
print(json.dumps(out,ensure_ascii=False))
