#!/usr/bin/env python3
"""GCP-only ABI/return-contract controls; never import or execute retirement worker."""
import ast, ctypes, errno, hashlib, json, os, sys, types, unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(sys.argv.pop(1))
RAW = SOURCE.read_bytes()
TREE = ast.parse(RAW)
HELPER = next(n for n in TREE.body if isinstance(n,ast.FunctionDef) and n.name=="list_xattrs_nofollow")
INVENTORY = next(n for n in TREE.body if isinstance(n,ast.FunctionDef) and n.name=="inventory_bare")
NO_METADATA = next(n for n in ast.walk(INVENTORY) if isinstance(n,ast.Assert)
    and isinstance(n.msg,ast.Constant) and n.msg.value=="Flags or extended metadata require separate preservation")
HELPER_CODE = compile(ast.Module(body=[HELPER],type_ignores=[]),str(SOURCE),"exec")
GATE_CODE = compile(ast.Module(body=[NO_METADATA],type_ignores=[]),str(SOURCE),"exec")
ABI = ctypes.CFUNCTYPE(ctypes.c_ssize_t,ctypes.c_char_p,ctypes.c_void_p,
                      ctypes.c_size_t,ctypes.c_int,use_errno=True)

class DarwinXattrContract(unittest.TestCase):
    def exercise(self,payload=b"",result=None,error=0,path=Path("/owned/בדיקה"),
                 expected=None):
        calls=[]
        @ABI
        def native(p,buf,capacity,options):
            calls.append((p,capacity,options))
            if payload:
                ctypes.memmove(buf,payload,len(payload))
            ctypes.set_errno(error)
            return len(payload) if result is None else result
        library=types.SimpleNamespace(listxattr=native)
        namespace={"ctypes":ctypes,"os":os,"_darwin_listxattr":None}
        exec(HELPER_CODE,namespace)
        with patch.object(ctypes,"CDLL",return_value=library) as loader:
            if expected:
                with self.assertRaises(expected) as caught:
                    namespace["list_xattrs_nofollow"](path)
                value=caught.exception
            else:
                value=namespace["list_xattrs_nofollow"](path)
            loader.assert_called_once_with("/usr/lib/libSystem.B.dylib",use_errno=True)
        self.assertEqual(calls,[(os.fsencode(path),65536,0x21)])
        self.assertEqual(native.argtypes,[ctypes.c_char_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_int])
        self.assertIs(native.restype,ctypes.c_ssize_t)
        return value

    def test_empty_is_zero_and_original_gate_accepts(self):
        attrs=self.exercise()
        self.assertEqual(attrs,[])
        exec(GATE_CODE,{"item":{"flags":0,"xattrs":attrs}})

    def test_all_names_including_compression_survive_and_original_gate_refuses(self):
        names=["com.apple.ResourceFork","com.apple.decmpfs","custom.בדיקה"]
        attrs=self.exercise(b"\0".join(x.encode() for x in names)+b"\0")
        self.assertEqual(attrs,names)
        with self.assertRaisesRegex(AssertionError,"Flags or extended metadata"):
            exec(GATE_CODE,{"item":{"flags":0,"xattrs":attrs}})

    def test_permission_error_is_not_absence(self):
        error=self.exercise(result=-1,error=errno.EACCES,expected=OSError)
        self.assertEqual(error.errno,errno.EACCES)

    def test_not_supported_is_not_absence(self):
        error=self.exercise(result=-1,error=errno.ENOTSUP,expected=OSError)
        self.assertEqual(error.errno,errno.ENOTSUP)

    def test_buffer_range_error_is_not_truncation_or_retry(self):
        error=self.exercise(result=-1,error=errno.ERANGE,expected=OSError)
        self.assertEqual(error.errno,errno.ERANGE)

    def test_missing_path_is_not_absence(self):
        error=self.exercise(result=-1,error=errno.ENOENT,expected=OSError)
        self.assertEqual(error.errno,errno.ENOENT)

    def test_io_error_is_not_absence(self):
        error=self.exercise(result=-1,error=errno.EIO,expected=OSError)
        self.assertEqual(error.errno,errno.EIO)

    def test_invalid_return_length_refuses(self):
        self.exercise(result=65537,expected=AssertionError)

    def test_unterminated_name_refuses(self):
        self.exercise(payload=b"com.apple.FinderInfo",expected=AssertionError)

    def test_empty_name_refuses(self):
        self.exercise(payload=b"valid\0\0",expected=AssertionError)

    def test_invalid_utf8_refuses(self):
        self.exercise(payload=b"\xff\0",expected=UnicodeDecodeError)

    def test_nul_path_refuses_before_native_loading(self):
        namespace={"ctypes":ctypes,"os":os,"_darwin_listxattr":None}
        exec(HELPER_CODE,namespace)
        with patch.object(ctypes,"CDLL",side_effect=AssertionError("must not load")) as loader:
            with self.assertRaisesRegex(AssertionError,"NUL"):
                namespace["list_xattrs_nofollow"]("/owned/a\0b")
            loader.assert_not_called()

    def test_missing_native_library_refuses_without_fallback(self):
        namespace={"ctypes":ctypes,"os":os,"_darwin_listxattr":None}
        exec(HELPER_CODE,namespace)
        with patch.object(ctypes,"CDLL",side_effect=OSError("library missing")):
            with self.assertRaisesRegex(OSError,"library missing"):
                namespace["list_xattrs_nofollow"]("/owned/a")

    def test_missing_native_symbol_refuses_without_fallback(self):
        namespace={"ctypes":ctypes,"os":os,"_darwin_listxattr":None}
        exec(HELPER_CODE,namespace)
        with patch.object(ctypes,"CDLL",return_value=object()):
            with self.assertRaises(AttributeError):
                namespace["list_xattrs_nofollow"]("/owned/a")

if __name__=="__main__":
    print(json.dumps({"scope":"GCP ctypes ABI seam and original refusal statement only; no Darwin execution",
        "sourceSHA256":hashlib.sha256(RAW).hexdigest(),"source":str(SOURCE)}),flush=True)
    unittest.main(verbosity=2)
