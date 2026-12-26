"""Documents the published Node host package fingerprints must stay unchanged.

A repository cleanup once removed them as old notes. The SDK installer then
rejects the published package, so no host can install the SDK from GitHub.
When a new package is published with other documents, update this list with it.
"""
import hashlib
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[3]
PUBLISHED = {
    "DURABLE_INVOCATION_DELIVERY_2026-11-13.md":
        "810922f08de982da10f4319454d7784ecd31c73d7e5d651d269be40d960d72bf",
    "EXPO_HOST_FACADE_CORRECTIONS_2026-11-13.md":
        "11f29f3c73015c955e5c63eddc7ccf264ac4489ce0fa927838ba1a364a225bc4",
    "EXPO_STRICT_TYPES_AND_FILE_WIRE_2026-11-14.md":
        "e1a48b1daa1020475feec68d3296a21ce063fef6b6354ee9f485d55f6988d98d",
    "METADATA_FRAMEWORK_DEDUP_2026-11-15.md":
        "5a40ec3f450ba1c7a5941b76df1bdc40aa972049e0130a70258cdbe7ab323c51",
    "MINIAPP_ACTION_LIFETIME_2026-11-13.md":
        "0392ccf073019a5a5260cf84b3967831b5916a992d61ae824a7f313e9dd8f234",
    "NATIVESCRIPT_RUNTIME_WIRE_2026-11-13.md":
        "da34a6f1432e7eaa5ee0c0f05a04a2451ba9e2d7f390fd87d134c45f89a12ce0",
    "ORIGINAL_UPSTREAM_BUILD.md":
        "dbce13974c47d171dec19432a97b2cf56d4e42e3be78a32afff4dc0cd0eb5639",
    "OWNED_SHARE_INGRESS_2026-11-13.md":
        "b49fdab8b88cc5225480fd9b24a9213ba5437fb298b327db18069dc27aadc059",
    "PREPARED_PACKAGE_VERSION_CONTRACT_2026-11-13.md":
        "68b8ad713aa3177eeb4e3f5a03390f9e40f858fd14f55c50ac357931ddcdf349",
    "SDK_ARCHIVE_MEMBER_IDENTITY.md":
        "34f1cd61cb4321b7ec3c71777844a7cc1c7feb4f77fdf2e5679074e6a7fd3ec2",
    "SKILL_RUNTIME_CONTRACT_2026-11-16.md":
        "4ed91dfebcb5c146338b570e1bed33357c2cc10ed3217112c9f2e67bdf901eb9",
}


class PublishedDocumentationInputTests(unittest.TestCase):
    def test_fingerprinted_documents_are_tracked_unchanged(self):
        for name, expected in PUBLISHED.items():
            with self.subTest(name):
                # Read Git's copy: a Windows checkout may change line endings.
                shown = subprocess.run(["git", "-C", str(ROOT), "show", ":docs/miniapp-sdk/" + name],
                                       capture_output=True)
                self.assertEqual(shown.returncode, 0, "missing from Git")
                self.assertEqual(hashlib.sha256(shown.stdout).hexdigest(), expected)


if __name__ == "__main__":
    unittest.main()
