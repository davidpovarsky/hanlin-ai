import datetime as dt
import unittest
from unittest.mock import patch

import owned_rss_observer as observer
from test_owned_rss_observer import FakePublicProc, rows, DEVICE, ROOT, launcher


class PersistentZombie(FakePublicProc):
    def __init__(self, source_rows, births, arguments, terminal=900):
        super().__init__(source_rows, births, arguments)
        self.terminal = terminal
        self.metadata_reads = 0
        self.short_failures = 0
        self.metadata = dict(pid=terminal, ppid=899, pgid=899, rssBytes=0, state="Z",
                             birthEpoch=100, birthIdentity="100:ps-second")
        self.second = None

    def short(self, pid):
        if pid == self.terminal:
            self.short_failures += 1
            raise observer.ProcessDisappeared(pid, 13)
        return super().short(pid)

    def terminal_census_metadata(self, pid, minimum_birth):
        self.metadata_reads += 1
        return dict(self.second if self.metadata_reads > 1 and self.second else self.metadata)


class OldZombieTests(unittest.TestCase):
    def setUp(self):
        self.rows = rows()
        self.births = {pid:1000+pid for pid in self.rows}
        self.births[100],self.births[200]=1000,1200
        self.arguments={400:launcher(DEVICE),500:launcher(DEVICE.replace("11111111","22222222",1))}
        self.phases=[dict(name="test-without-building",pid=200,pgid=200,
                          startedEpoch=1200.2,digest="phase-one",terminal=False)]
        self.request=dict(mode="snapshot",ownerPID=100,deviceUUID=DEVICE,deviceRoot=ROOT,
                          minimumBirth=1200,phases=self.phases,rememberedPIDs=[])

    def api(self, terminal=900):
        return PersistentZombie(self.rows,self.births,self.arguments,terminal)

    def test_stable_old_foreign_zombie_is_explicit_and_keeps_full_owned_detail(self):
        api=self.api()
        value=observer.collect_public_snapshot(self.request,api)
        self.assertEqual(value["verifiedAbsentCensusPIDs"],[])
        self.assertEqual(value["verifiedOldZombieCensusPIDs"],[api.metadata])
        self.assertNotIn(900,value["rows"])
        self.assertEqual(api.metadata_reads,2)
        self.assertEqual(api.short_failures,2)
        self.assertEqual(value["detailedPIDs"],[100,101,200,201,202,400,401,402])
        self.assertEqual(value["detailedPIDs"],api.detail_reads)
        scope=observer.OwnedScope(100,1000,DEVICE,ROOT)
        owned=scope.select(value["rows"],value["births"],value["arguments"],self.phases,True)
        self.assertEqual(owned["coveredPIDs"],api.detail_reads)
        self.assertEqual(owned["ownedPhysicalFootprintBytes"],
                         sum(value["rows"][pid]["physicalFootprintBytes"] for pid in api.detail_reads))

    def test_protected_pid_never_reaches_terminal_fallback(self):
        for pid in [100,200,402]:
            with self.subTest(pid=pid):
                api=self.api(pid)
                request=dict(self.request,rememberedPIDs=[402])
                with self.assertRaises(observer.ProcessDisappeared):
                    observer.collect_public_snapshot(request,api)
                self.assertEqual(api.metadata_reads,0)

    def test_direct_protected_parent_or_group_is_never_excluded(self):
        for key in ["ppid","pgid"]:
            with self.subTest(edge=key):
                api=self.api()
                api.metadata[key]=200
                with self.assertRaisesRegex(observer.MetadataTransition,"protected ownership"):
                    observer.collect_public_snapshot(self.request,api)

    def test_terminal_anchor_of_any_live_edge_is_never_excluded(self):
        for key in ["ppid","pgid"]:
            with self.subTest(edge=key):
                api=self.api()
                api.rows[901]=dict(pid=901,ppid=1,pgid=901,comm="live-unclassified")
                api.rows[901][key]=900
                with self.assertRaisesRegex(observer.MetadataTransition,"anchors a live parent/group"):
                    observer.collect_public_snapshot(self.request,api)

    def test_prospective_owned_parent_group_or_shared_group_is_never_excluded(self):
        for key,value in [("ppid",401),("pgid",401),("pgid",90)]:
            with self.subTest(edge=key,value=value):
                api=self.api()
                api.metadata[key]=value
                with self.assertRaisesRegex(observer.MetadataTransition,"prospective owned"):
                    observer.collect_public_snapshot(self.request,api)

    def test_second_read_rejects_reuse_and_every_identity_transition(self):
        for key,value in [("pid",901),("ppid",898),("pgid",898),("rssBytes",1),
                          ("state","R"),("birthEpoch",101),("birthIdentity","101:ps-second")]:
            with self.subTest(field=key):
                api=self.api();api.second=dict(api.metadata,**{key:value})
                with self.assertRaisesRegex(observer.MetadataTransition,"identity changed"):
                    observer.collect_public_snapshot(self.request,api)

    def test_second_short_must_be_same_typed_zero_esrch(self):
        for outcome in ["readable","permission","wrong_pid","wrong_flavor"]:
            with self.subTest(outcome=outcome):
                api=self.api();original=api.short
                def short(pid):
                    if pid==900 and api.short_failures:
                        if outcome=="readable":
                            return dict(pid=900,ppid=899,pgid=899,comm="reused")
                        if outcome=="permission":
                            raise observer.ObservationError("EPERM")
                        raise observer.ProcessDisappeared(901 if outcome=="wrong_pid" else 900,
                                                          3 if outcome=="wrong_flavor" else 13)
                    return original(pid)
                api.short=short
                with self.assertRaises(observer.ObservationError):
                    observer.collect_public_snapshot(self.request,api)
                self.assertEqual(api.metadata_reads,1)

    def test_first_permission_refusal_never_uses_terminal_metadata(self):
        api=self.api();original=api.short
        def denied(pid):
            if pid==900: raise observer.ObservationError("EPERM")
            return original(pid)
        api.short=denied
        with self.assertRaisesRegex(observer.ObservationError,"EPERM"):
            observer.collect_public_snapshot(self.request,api)
        self.assertEqual(api.metadata_reads,0)

    def test_adapter_requests_only_exact_scalar_metadata(self):
        api=object.__new__(observer.PublicLibproc)
        row="2810 2809 2809 0 Z Fri Dec 11 01:15:45 2026"
        with patch("owned_rss_observer.command",return_value=row) as command:
            actual=api.terminal_census_metadata(2810,1796952200)
        self.assertEqual(command.call_args.args[0],
                         ["/bin/ps","-p","2810","-o","pid=,ppid=,pgid=,rss=,stat=,lstart="])
        self.assertEqual(actual["birthEpoch"],
                         dt.datetime(2026,12,11,1,15,45,tzinfo=dt.timezone.utc).timestamp())

    def test_parser_requires_one_complete_old_terminal_zero_rss_row(self):
        valid="2810 2809 2809 0 Z Fri Dec 11 01:15:45 2026"
        epoch=dt.datetime(2026,12,11,1,15,45,tzinfo=dt.timezone.utc).timestamp()
        self.assertEqual(observer.parse_old_zombie_metadata(valid,2810,epoch+2)["rssBytes"],0)
        for row in ["",valid+"\n"+valid,"bad row",valid.replace("2810","2811",1),
                    valid.replace("2809","0",1),valid.replace("0 Z","1 Z"),
                    valid.replace(" Z "," R "),valid.replace(" Z "," <defunct> "),
                    valid.replace("2026","bad")]:
            with self.subTest(row=row),self.assertRaises(observer.MetadataTransition):
                observer.parse_old_zombie_metadata(row,2810,epoch+2)
        for minimum in [epoch-10,epoch,epoch+0.99,epoch+1]:
            with self.subTest(minimum=minimum),self.assertRaises(observer.MetadataTransition):
                observer.parse_old_zombie_metadata(valid,2810,minimum)

    def test_command_enforces_utc_c_locale_and_original_three_second_timeout(self):
        class Result:
            returncode=0;stdout="ok";stderr=""
        with patch("owned_rss_observer.subprocess.run",return_value=Result()) as run:
            self.assertEqual(observer.command(["/bin/ps","-p","2810"]),"ok")
        args=run.call_args.kwargs
        self.assertEqual(args["timeout"],3)
        self.assertEqual({key:args["env"][key] for key in ["LC_ALL","LANG","TZ"]},
                         dict(LC_ALL="C",LANG="C",TZ="UTC"))

    def test_reparented_remembered_owned_child_remains_accounted(self):
        api=self.api();api.rows[402]["ppid"]=1;api.rows[402]["pgid"]=777
        request=dict(self.request,rememberedPIDs=[402])
        value=observer.collect_public_snapshot(request,api)
        self.assertIn(402,value["detailedPIDs"])
        self.assertIn(402,api.detail_reads)


if __name__=="__main__":
    unittest.main(verbosity=2)
