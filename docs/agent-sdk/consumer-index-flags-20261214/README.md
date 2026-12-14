# SDK consumer edit preservation

Base: `3ef963d26b718128738a3d13817b4ca29a5dcf74`.
Original installer Git blob: `57da54ad1bf5fbb3e61d50279861a0f3c290b872`.

## Fixed behavior

The existing installer checked `git status` before resetting its generated
manifest and updating a host's selected SDK checkout. Git deliberately omits
some working-tree edits when an entry has `assume-unchanged` or
`skip-worktree` set. The original guard could therefore miss a host edit;
an exact reproduction let preparation reset an edited generated manifest.

The same guard now checks materialized flagged entries against their Git index
objects before the original reset path. It preserves the flags, normal sparse
omissions, Git line-ending normalization, `core.filemode=false`, and
`core.symlinks=false`. Changed source content, deletion, tracked executable
mode and symlink targets are refused. A generated file replaced by a symlink
is preserved even when the linked contents match the recorded profile.
Exact installer-owned generated files can still be reset when marked
`skip-worktree`; the original restore uses its supported ignore-bits option
only after edit validation.

This changes no SDK product pin, registry, renderer, runtime or host application.

## Validation

The original installer and native ownership helper were fetched from the base
above and their Git blob identities checked. The fixtures run the original Git,
edit guard and checkout-preparation path in local temporary repositories.

- Original source: 11 methods executed; 6 failure records and 2 errors.
  The raw output is retained in `baseline.log`.
- Final candidate: 13 methods executed, all passed, zero failures, errors or skips.
  Two later cases cover disabled filesystem symlink support and generated-file
  symlink preservation. They were not part of the 11-method baseline run.
- Python 3.12.16, Git 2.56.1, Linux x86_64. Exact input and output SHA-256 values
  are in `verification.json`.

Command:

```sh
python3 -m unittest discover -s Scripts/SDK/tests -p test_install_index_flags.py -v
```

These are local synthetic Git repositories, not full SDK or Apple host
acceptance. No Swift, simulator, physical device, CI, signing or release ran.
A separate reviewer must assess this source change before integration through
the original coordinated lane.
