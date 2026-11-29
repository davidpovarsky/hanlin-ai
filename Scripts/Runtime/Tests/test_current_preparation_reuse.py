"""One new regression for exact parent/base separation, not an acceptance replay."""
import copy
import json
import unittest

from Scripts.Runtime.current_preparation_reuse import join_prepared_source

FIXTURE = json.loads(r'''{"failedSDKAdmissionCommit":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","sourceBaseCommit":"e1d649ead2b081b8051b547822c79fa0d7acc770","sourceBaseTree":"746ec347c93030f95ed43920cb274d03f1343e28","shippingCommit":"0bc7c8add68c3ba2781672f881ddea74f3738416","shippingTree":"f079283567bae65834a9dd4a23c0dab99b7511bb","preparationEvidenceReuse":{"source":{"commit":"5fa883b7437fb05fbea843b26322c1a37872fa89","currentLifetimeCommit":"025bb01c6fc83bb62616999e59525dc0285600ab","currentLifetimeTree":"ddc740836d521f146904c625d6fb13c484cacbe6","failedPreparationCommit":"2aeabcff4035ae1c2b2171a884e977faea7005c5","failedPreparationTree":"a9a6dcd11a25e09175d1b3592abbf0b46eee50d0","failedRegressionCommit":"956f499481e97c292242e9ecd103ef8d239985ed","failedRegressionTree":"e8a1fa7d9125f5c1366c49c82bbc8835c7b53c69","failedSDKAdmissionTree":"48cfcd2cdde3ffae06b6197e08e22c85b626c589","parent":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","pr23Commit":"c1f3941f96b20a465b43a5e24b9ac75be2506e6e","pr23Tree":"52fe4d00ff7dec5fe538d79630a72828eaf97053","previousRouteCommit":"012f11647d6a3d67cbeefdfc0f40a2d9357a0407","previousRouteTree":"412c4f2f17f23b0d1a2e943d916f83c622129311","schemaRouteCommit":"927d3f77c7844a2d0ab822ca9607d927c59bda23","schemaRouteTree":"83cae3d07bcabbeccd8849fa560fde8a4223e95b","shippingCommit":"0bc7c8add68c3ba2781672f881ddea74f3738416","shippingParents":["1cc4ec3d8035798de15473251f1b867430864efe","b9992972a5d384db299da53a20eb2d52c0608b16"],"shippingTree":"f079283567bae65834a9dd4a23c0dab99b7511bb","sourceBaseCommit":"e1d649ead2b081b8051b547822c79fa0d7acc770","sourceBaseParents":["025bb01c6fc83bb62616999e59525dc0285600ab","c1f3941f96b20a465b43a5e24b9ac75be2506e6e"],"sourceBaseTree":"746ec347c93030f95ed43920cb274d03f1343e28","tree":"5a61e90a0f796bdf689f38d9bc2aaa117ab899fd"},"origin":{"repository":"davidpovarsky/hanlin-ai","runID":"46312010544","runAttempt":"1","jobID":141500298979,"sourceCommit":"5fa883b7437fb05fbea843b26322c1a37872fa89","sourceTree":"5a61e90a0f796bdf689f38d9bc2aaa117ab899fd","immediateParent":"e77ccaa7b534d87d6ea77d9ea4fc9072bc79b815","overall":"FAIL","lifetime":"NOT_RUN"}}}''')


class CurrentPreparationSourceTests(unittest.TestCase):
    def test_parent_and_source_baseline_are_distinct_authenticated_fields(self):
        value = copy.deepcopy(FIXTURE)
        historical = copy.deepcopy(value["preparationEvidenceReuse"]["source"])
        current = copy.deepcopy(historical)
        head = "c" * 40
        current.update(commit=head, tree="d" * 40,
            parent=value["preparationEvidenceReuse"]["origin"]["sourceCommit"],
            failedLifetimeTree=value["preparationEvidenceReuse"]["origin"]["sourceTree"],
            failedSDKAdmissionCommit=historical["parent"])
        original = copy.deepcopy((current, historical, value))
        self.assertNotEqual(historical["parent"], value["sourceBaseCommit"])
        self.assertNotEqual(current["parent"], value["sourceBaseCommit"])
        join_prepared_source(current, historical, value, head)
        self.assertEqual((current, historical, value), original)
        for field in ("commit", "parent", "failedLifetimeTree", "failedSDKAdmissionCommit",
                      "failedSDKAdmissionTree", "sourceBaseCommit", "sourceBaseTree",
                      "shippingCommit", "shippingTree", "schemaRouteCommit", "previousRouteTree"):
            changed = copy.deepcopy(current)
            changed[field] = "0" * len(changed[field])
            with self.subTest(field=field), self.assertRaises(ValueError):
                join_prepared_source(changed, historical, value, head)
        for field in ("sourceBaseParents", "shippingParents"):
            changed = copy.deepcopy(current)
            changed[field] = list(reversed(changed[field]))
            with self.subTest(field=field), self.assertRaises(ValueError):
                join_prepared_source(changed, historical, value, head)
        relabeled = copy.deepcopy(historical)
        relabeled["parent"] = value["sourceBaseCommit"]
        with self.assertRaises(ValueError):
            join_prepared_source(current, relabeled, value, head)
        with self.assertRaises(ValueError):
            join_prepared_source(current, historical, value, "a" * 40)
        self.assertEqual((current, historical, value), original)


if __name__ == "__main__":
    unittest.main()
