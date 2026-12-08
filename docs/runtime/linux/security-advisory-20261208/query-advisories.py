from pathlib import Path
import json,urllib.request,urllib.error,hashlib,datetime,re,concurrent.futures
out=Path("/Users/m1/builds/hanlin-linux-admission-ff770f81/docs/runtime/linux/security-advisory-20261208")
assert not (out/"summary.json").exists(),"Never overwrite an executed advisory receipt"
(out/"query-advisories.py").write_text(Path(__file__).read_text())
inputs=json.loads((out/"inputs.json").read_text())
def request(url,payload=None,maximum=8*1024*1024):
 data=None if payload is None else json.dumps(payload,separators=(",",":")).encode()
 headers={"User-Agent":"Hanlin-upstream-admission/1","Accept":"application/json"}
 if data is not None:headers["Content-Type"]="application/json"
 req=urllib.request.Request(url,data=data,headers=headers)
 try:
  with urllib.request.urlopen(req,timeout=30) as response:
   raw=response.read(maximum+1)
   if len(raw)>maximum:raise RuntimeError("Response exceeds bounded retention")
   return {"url":url,"status":response.status,"serverDate":response.headers.get("Date"),"contentType":response.headers.get("Content-Type"),"sizeBytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()},raw
 except urllib.error.HTTPError as error:
  raw=error.read(65536)
  return {"url":url,"status":error.code,"sizeBytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()},raw
summary={"observedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"status":"INCOMPLETE","securityAcceptance":False,"queryCount":len(inputs["rows"]),"unassessed":inputs["unassessed"],"methodReferences":["https://google.github.io/osv.dev/post-v1-querybatch/","https://ossf.github.io/osv-schema/#affectedpackage-field"]}
try:
 meta,index=request("https://osv-vulnerabilities.storage.googleapis.com/ecosystems.txt",maximum=1024*1024)
 (out/"ecosystems-index.txt").write_bytes(index);(out/"ecosystems-index-http.json").write_text(json.dumps(meta,indent=2)+"\n")
 summary["coverageIndex"]={"httpStatus":meta["status"],"Go":"Go" in index.decode(errors="replace").splitlines(),"Alpine:v3.25":"Alpine:v3.25" in index.decode(errors="replace").splitlines()}
 queries=[row["query"] for row in inputs["rows"]];pending=list(enumerate(queries));matches=[{} for _ in queries];pages=[]
 for page in range(10):
  if not pending:break
  payload={"queries":[q for _,q in pending]};(out/("request-"+str(page)+".json")).write_text(json.dumps(payload,indent=2)+"\n")
  http,raw=request("https://api.osv.dev/v1/querybatch",payload)
  (out/("response-"+str(page)+".json")).write_bytes(raw);(out/("response-"+str(page)+"-http.json")).write_text(json.dumps(http,indent=2)+"\n")
  if http["status"]!=200:raise RuntimeError("OSV batch returned HTTP"+str(http["status"]))
  result=json.loads(raw);rows=result.get("results")
  if not isinstance(rows,list) or len(rows)!=len(pending):raise RuntimeError("Missing or misaligned batch results")
  next_pending=[]
  for (index,query),row in zip(pending,rows):
   if not isinstance(row,dict):raise RuntimeError("Malformed query result")
   for v in row.get("vulns",[]):
    if not isinstance(v,dict) or not re.fullmatch(r"[A-Za-z0-9._-]{3,160}",v.get("id","")):raise RuntimeError("Malformed advisory ID")
    matches[index][v["id"]]=v
   if row.get("next_page_token"):
    q=dict(queries[index]);q["page_token"]=row["next_page_token"];next_pending.append((index,q))
  pages.append(http);pending=next_pending
 if pending:raise RuntimeError("Pagination exceeds bounded query budget; results incomplete")
 ids=sorted({key for row in matches for key in row})
 if len(ids)>128:raise RuntimeError("Detail count exceeds bounded query budget")
 details={}
 def fetch(id):
  http,raw=request("https://api.osv.dev/v1/vulns/"+id,maximum=2*1024*1024)
  return id,http,raw
 with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
  for id,http,raw in pool.map(fetch,ids):
   (out/"details").mkdir(exist_ok=True);(out/"details"/(id+".json")).write_bytes(raw)
   (out/"details"/(id+"-http.json")).write_text(json.dumps(http,indent=2)+"\n")
   if http["status"]!=200:raise RuntimeError("Advisory detail fetch failed:"+id)
   d=json.loads(raw)
   if d.get("id")!=id:raise RuntimeError("Detail ID mismatch")
   details[id]={"id":id,"aliases":d.get("aliases",[]),"summary":d.get("summary"),"published":d.get("published"),"modified":d.get("modified"),"withdrawn":d.get("withdrawn"),"references":d.get("references",[]),"severity":d.get("severity",[])}
 summary.update(status="LOOKUP_COMPLETE",pages=len(pages),uniqueAdvisories=len(ids),details=details,rows=[{**row,"result":"MATCHES_FOUND" if match else "NO_MATCHES_RETURNED","advisories":sorted(match),"ecosystemExportPresent":summary["coverageIndex"].get(row["query"]["package"]["ecosystem"],False)} for row,match in zip(inputs["rows"],matches)])
 summary["limitation"]="Package/version advisory lookup only. Empty results are not a safety or coverage guarantee, especially when an ecosystem is absent from the current export index. No call-graph reachability or exploit/security acceptance is claimed."
except Exception as error:summary["error"]=str(error)
summary["finishedAtUTC"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
(out/"summary.json").write_text(json.dumps(summary,indent=2)+"\n")
print(json.dumps({k:v for k,v in summary.items() if k not in ["rows","details"]}))
if summary["status"]=="LOOKUP_COMPLETE":print(json.dumps({"matchedRows":[{"category":r["category"],"query":r["query"],"advisories":r["advisories"]} for r in summary["rows"] if r["advisories"]]}))
