import hashlib,json,os,pathlib
O=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-archive-execution01/input-transfer01')
P=pathlib.Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-relay01/archive-profile-receipt01')
if os.path.lexists(P):
 print(json.dumps({'status':'EXISTING_PHASE_INSPECT_NO_REPLAY','files':[{'name':p.name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(P.iterdir()) if p.is_file()]}))
 raise SystemExit(0)
c=(O/'CAPTURE.py').read_bytes()
assert len(c)==13914 and hashlib.sha256(c).hexdigest()=='1c906d0b1aca477fdff13d5370af90af501df4b3a85e08434ef76d2a8f791ff1'
d=b"exec /bin/cat '/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3-archive-retention01/profile-archive01/RESULT.json'\n"
assert len(d)==117 and hashlib.sha256(d).hexdigest()=='9de63d216888ec7849d740fffba56b03638afc8e87fa7cf8db17e4c18f7e4fea'
binding={'phase':'archive-profile-receipt01','outerSeconds':45,'dispatchBytes':len(d),'dispatchSHA256':hashlib.sha256(d).hexdigest(),'target':'scaleway-mac','scope':'ORIGINAL_SSH_TRANSPORT_RAW_CAPTURE_ONLY','relayScope':'msg-b61124d84fad45a6becc4047d24ac801','maximumExpectedCaptureBytes':2*1024**2,'expectedRemoteReceiptBytes':406812,'expectedRemoteReceiptSHA256':'37071abb24ab9d694b05137c14dbb2c767d44141143c6ab2ecabd3af9acab416'}
exec(compile(c,str(O/'CAPTURE.py'),'exec'),{'__name__':'__main__','__file__':str(O/'CAPTURE.py'),'BINDING':binding,'DISPATCH_BYTES':d})
