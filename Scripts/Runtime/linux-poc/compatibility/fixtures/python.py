import hashlib
import json
import pathlib
import sys

base = pathlib.Path('/work/hanlin-compat')
data = (base / 'fixtures/hello.txt').read_bytes()
assert data.decode('utf-8') == 'שלום Hanlin\n'
result = {'sum': sum(range(1, 101)), 'text': data.decode('utf-8'), 'input_sha256': hashlib.sha256(data).hexdigest()}
assert result['sum'] == 5050
encoded = (json.dumps(result, ensure_ascii=False, sort_keys=True, separators=(',', ':')) + '\n').encode('utf-8')
(base / 'out/python.txt').write_bytes(encoded)
assert (base / 'out/python.txt').read_bytes() == encoded
print(sys.version)
print('HANLIN_RESULT_python=' + hashlib.sha256(encoded).hexdigest())
