from pathlib import Path
import hashlib,json,sys
source=Path(sys.argv[1]).read_text()
template=Path(sys.argv[2]).read_text()
markers=[
("    open func didReceive(_ notification: UNNotification) {","\n    /// A system notification action"),
("    open func didReceive(_ response: UNNotificationResponse,","\n    private func apply("),
("    private func enqueueContinuationIfPresent() throws {","\n}\n\nprivate struct HanlinNotificationContentError")
]
methods=[]
for start,end in markers:
 assert source.count(start)==1,start
 offset=source.index(start)
 stop=source.index(end,offset)
 methods.append(source[offset:stop].rstrip()+"\n")
assert template.count("__ORIGINAL_METHODS__")==1
generated=template.replace("__ORIGINAL_METHODS__","\n".join(methods))
Path(sys.argv[3]).write_text(generated)
print(json.dumps({"controllerSHA256":hashlib.sha256(source.encode()).hexdigest(),"methodSHA256":[hashlib.sha256(x.encode()).hexdigest() for x in methods],"harnessSHA256":hashlib.sha256(generated.encode()).hexdigest(),"transformation":"THREE_COMPLETE_METHODS_BYTE_EXTRACTED_WITHOUT_BODY_EDITS"}))
