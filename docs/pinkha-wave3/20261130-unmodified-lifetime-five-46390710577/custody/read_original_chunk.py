#!/usr/bin/env python3
"""Bounded read-only transfer of one exact UTF-8 original segment."""
import hashlib,json,os,stat,sys
from pathlib import Path
sys.dont_write_bytecode=True
INDEX=Path(__file__).with_name('source-index.prepublication.json')
raw=INDEX.read_bytes()
assert len(raw)==50254 and hashlib.sha256(raw).hexdigest()=="11e36d4628589d781ea80fd29994ef329f55a823e27856589dc245e2d8608775"
manifest=json.loads(raw)
assert len(sys.argv)==3
index,offset=map(int,sys.argv[1:])
assert 0<=index<len(manifest['rows']) and 0<=offset<=2*1024**2 and offset%32768==0
row=manifest['rows'][index]
path=Path(manifest['sourceRoot'])/row['path']
keys=('st_dev','st_ino','st_mode','st_uid','st_gid','st_nlink','st_size','st_mtime_ns','st_ctime_ns')
def meta(value):return {key:getattr(value,key) for key in keys}
assert meta(path.lstat())==row['sourceMetadata']
fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NOATIME|os.O_CLOEXEC)
try:
 assert meta(os.fstat(fd))==row['sourceMetadata']
 with os.fdopen(fd,'rb',closefd=False) as stream:data=stream.read(2*1024**2+1)
 assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256']
 assert meta(os.fstat(fd))==row['sourceMetadata'] and meta(path.lstat())==row['sourceMetadata']
finally:os.close(fd)
text=data.decode('utf8')
assert len(text)==row['characters'] and text.encode('utf8')==data
assert offset<len(text) or len(text)==0
print(json.dumps({'path':row['path'],'gitBlob':row['gitBlob'],'offset':offset,'body':text[offset:offset+32768]},ensure_ascii=False))
