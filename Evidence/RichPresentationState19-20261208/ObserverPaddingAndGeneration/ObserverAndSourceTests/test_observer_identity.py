import importlib.util,pathlib,subprocess,unittest,errno,signal
from unittest.mock import patch
p=pathlib.Path(__file__).with_name("owned_workers.py")
spec=importlib.util.spec_from_file_location("candidate_owned_workers",p)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
ROOT=pathlib.Path("/owned/lower19")
EXE="/Applications/Xcode_27.2.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/"
def row(pid,value,uid=501,start="Tue Dec  8 03:00:00 2026",rss=64):
    return f"{uid} {pid} 10 20 {rss} {start} {value}\n"
def answer(output,code=0,stderr=""):
    return subprocess.CompletedProcess([],code,output,stderr)
def command(name="swift-frontend",output="/owned/lower19/object.o"):
    return EXE+name+" -o "+output
class ObserverIdentityTests(unittest.TestCase):
    def setUp(self):
        self.uid=patch.object(m.os,"getuid",return_value=501);self.uid.start()
        self.clock=patch.object(m,"clock",return_value=0);self.clock.start()
        self.kill=patch.object(m.os,"kill");self.signal=self.kill.start()
    def tearDown(self):
        self.kill.stop();self.clock.stop();self.uid.stop()
    def test_inventory_retains_all_rss_but_queries_only_exact_candidates(self):
        initial=row(101,"swift-frontend",rss=123)+row(202,"Finder",rss=456)+row(303,"clang",uid=0,rss=789)
        with patch.object(m.subprocess,"run",side_effect=[answer(initial),answer(row(101,command(),rss=124))]) as run:
            rows=m.read_rows()
        self.assertEqual([r["pid"] for r in rows],[101,202,303])
        self.assertEqual([r["rssBytes"] for r in rows],[124*1024,456*1024,789*1024])
        self.assertEqual(run.call_args_list[1].args[0][3],"101")
        self.assertTrue(m.owned_output(rows[0],ROOT));self.assertFalse(m.owned_output(rows[1],ROOT))
        self.assertEqual(rows[2]["command"],"");self.signal.assert_not_called()
    def test_real_ps_right_padding_keeps_compiler_discovery_and_original_argv(self):
        initial=row(101,"swift-frontend  ")+row(102,"clang           ")+row(202,"Python          ")
        exact_argv=command("clang")+"   "
        with patch.object(m.subprocess,"run",side_effect=[answer(initial),answer(row(101,command())+row(102,exact_argv))]) as run:
            rows=m.read_rows()
        self.assertEqual({r["pid"] for r in rows if m.owned_output(r,ROOT)},{101,102})
        self.assertEqual(run.call_count,2)
        self.assertEqual({r["pid"]:r for r in rows}[102]["command"],exact_argv)
        self.assertEqual({r["pid"]:r for r in rows}[202]["command"],"")
        self.signal.assert_not_called()
    def test_truncated_accounting_name_cannot_itself_authorize_output(self):
        initial=row(101,"appintentsmetada")
        with patch.object(m.subprocess,"run",side_effect=[answer(initial),answer(row(101,command("appintentsmetadataprocessor","/foreign/file")))]) as run:
            rows=m.read_rows()
        self.assertEqual(run.call_count,2);self.assertFalse(m.owned_output(rows[0],ROOT))
    def test_installed_resolved_aliases_are_in_original_candidate_set(self):
        initial=row(101,"swift-frontend")+row(102,"clang")
        with patch.object(m.subprocess,"run",side_effect=[answer(initial),answer(row(101,command("swiftc"))+row(102,command("clang++")))]) as run:
            rows=m.read_rows()
        self.assertTrue(all(m.owned_output(r,ROOT) for r in rows))
        self.assertEqual(run.call_args_list[1].args[0][3],"101,102")
    def test_known_identity_is_queried_even_if_accounting_name_changes(self):
        with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"renamed")),answer(row(101,command()))]) as run:
            rows=m.read_rows([101])
        self.assertEqual(run.call_count,2);self.assertTrue(m.owned_output(rows[0],ROOT))
    def test_pid_reuse_between_stages_is_rejected(self):
        with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")),answer(row(101,command("clang"),start="Tue Dec  8 03:00:01 2026"))]):
            with self.assertRaisesRegex(RuntimeError,"identity changed"):m.read_rows()
        self.signal.assert_not_called()
    def test_uid_change_between_stages_is_rejected(self):
        with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")),answer(row(101,command("clang"),uid=0))]):
            with self.assertRaisesRegex(RuntimeError,"identity changed"):m.read_rows()
    def test_vanished_candidate_requires_actual_esrch(self):
        with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")+row(202,"Finder")),answer("",1)]):
            self.signal.side_effect=ProcessLookupError(errno.ESRCH,"gone")
            rows=m.read_rows()
        self.assertEqual([r["pid"] for r in rows],[202]);self.signal.assert_called_once_with(101,0)
    def test_missing_candidate_present_or_eperm_is_not_silently_dropped(self):
        for error in [None,PermissionError(errno.EPERM,"unknown")]:
            with self.subTest(error=type(error).__name__):
                self.signal.side_effect=error
                with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")),answer("",1)]):
                    with self.assertRaises(RuntimeError):m.read_rows()
    def test_unexpected_or_duplicate_targeted_identity_is_rejected(self):
        for detailed in [row(999,command()),row(101,command())+row(101,command())]:
            with self.subTest(output=detailed):
                with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")),answer(detailed)]):
                    with self.assertRaises(RuntimeError):m.read_rows()
    def test_truncated_output_and_unavailable_arguments_are_rejected(self):
        for replies in [[answer(row(101,"clang").rstrip("\n"))],
                        [answer(row(101,"clang")),answer(row(101,command()).rstrip("\n"))],
                        [answer(row(101,"clang")),answer(row(101,"[clang]"))]]:
            with self.subTest(replies=len(replies)):
                with patch.object(m.subprocess,"run",side_effect=replies):
                    with self.assertRaises(RuntimeError):m.read_rows()
    def test_before_signal_rechecks_original_start_identity(self):
        rows=[answer(row(101,"clang")),answer(row(101,command("clang"))),
              answer(row(101,"clang",start="Tue Dec  8 03:00:01 2026")),
              answer(row(101,command("clang"),start="Tue Dec  8 03:00:01 2026"))]
        with patch.object(m.subprocess,"run",side_effect=rows):
            workers=m.OwnedWorkers(ROOT);self.assertFalse(workers.observe())
            workers.send(signal.SIGTERM,"owned-only")
        self.signal.assert_not_called()
    def test_exhausted_shared_budget_prevents_second_query(self):
        self.clock.stop();self.clock=patch.object(m,"clock",side_effect=[0,0.2,1.01]);self.clock.start()
        with patch.object(m.subprocess,"run",return_value=answer(row(101,"clang"))) as run:
            with self.assertRaises(TimeoutError):m.read_rows()
        self.assertEqual(run.call_count,1);self.signal.assert_not_called()
    def test_each_query_uses_remaining_shared_one_second_budget(self):
        self.clock.stop();self.clock=patch.object(m,"clock",side_effect=[0,0.1,0.6,0.9]);self.clock.start()
        with patch.object(m.subprocess,"run",side_effect=[answer(row(101,"clang")),answer(row(101,command("clang")))]) as run:
            m.read_rows()
        self.assertAlmostEqual(run.call_args_list[0].kwargs["timeout"],0.9)
        self.assertAlmostEqual(run.call_args_list[1].kwargs["timeout"],0.4)
if __name__=="__main__":unittest.main(verbosity=2)
