set -eu
cd /work/hanlin-compat
python3 -m pip --version
python3 -m pip --isolated --disable-pip-version-check install --no-index --no-deps --no-compile --no-cache-dir --target /work/hanlin-compat/site-packages /work/hanlin-compat/fixtures/hanlin_compat_fixture-1.0.0-py3-none-any.whl
PYTHONPATH=/work/hanlin-compat/site-packages python3 -c 'import hashlib,pathlib,hanlin_compat_fixture; assert hanlin_compat_fixture.answer()==42; p=pathlib.Path("out/pip.txt"); p.write_bytes(b"42\n"); print("HANLIN_RESULT_pip="+hashlib.sha256(p.read_bytes()).hexdigest())'
