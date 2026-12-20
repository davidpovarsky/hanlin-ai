"""Negative controls for the audited private copy path, using the tracked Swift sources."""
import unittest

from Scripts.Audit.audit_miniapp_reachability import (
    COMPOSER, INBOX, PRIVATE_OWNER, ROOT, TrackedSources, audit_private_share,
)


class PrivateShareReachabilityTests(unittest.TestCase):
    def setUp(self):
        sources = TrackedSources(ROOT)
        self.swift = {path: sources.read_text(path) for path in (COMPOSER, INBOX, PRIVATE_OWNER)}

    def test_original_copy_path(self):
        audit_private_share(self.swift)

    def test_reject_extra_access(self):
        self.swift[PRIVATE_OWNER] += "\nlet other = ChavrusaShareInbox.shared"
        with self.assertRaises(ValueError):
            audit_private_share(self.swift)

    def test_reject_changed_boundary(self):
        for path, anchor in (
            (PRIVATE_OWNER, "privateDirectory: directory"),
            (PRIVATE_OWNER, "try ownsAttachment($0)"),
            (PRIVATE_OWNER, "trackRetirement(Task { _ = await copy.result })"),
            (COMPOSER, "privateAttachmentOwner() === owner"),
            (INBOX, "store.ownedFile(batchID: batchID, itemID: item.id)"),
            (INBOX, "== item.sha256"),
        ):
            with self.subTest(anchor=anchor):
                changed = self.swift[path].replace(anchor, "changed")
                self.assertNotEqual(changed, self.swift[path])
                with self.assertRaises(ValueError):
                    audit_private_share({**self.swift, path: changed})
