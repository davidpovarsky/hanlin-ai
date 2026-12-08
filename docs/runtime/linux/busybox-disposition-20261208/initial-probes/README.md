# Initial advisory extraction probe retained

The first HTML-to-diff extraction used rstrip() on the complete patch. That
removed the final blank context line from the AWK patch, leaving its final hunk
line count invalid. The strict source comparison correctly rejected it.

Apple patch dry-run exit status alone did not expose this invalid extraction:
both forward and reverse probes returned zero. These initial probes are invalid
for deciding repair presence or absence and are not counted as acceptance.

The source tarball, all Alpine patches, and the reconstructed package source
were unaffected. prepare_busybox_advisory_patches.py re-extracts the original
retained HTML while preserving every final context line. The strict comparison
then independently validates hunk counts, exact reconstruction, and old/new
contexts. No BusyBox binary was built or executed.
