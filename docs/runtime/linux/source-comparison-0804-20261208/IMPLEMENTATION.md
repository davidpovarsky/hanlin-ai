# Supplemental original0804 artifact comparison

This source change fixes the existing comparison's positional section assumption. The retained published and local `000005.o` objects are valid ARM64 Mach-O64 objects. All three local slices have an additional 18-byte `__TEXT,__cstring` section, so their section lists differ from the published objects. The original decoder can read both; the comparison wrapper stops at the differing lists.

Repository inspection at `c389d5d65ed5646a32e09d06f3adff5afa0732b5` found only frozen comparison scripts under historical evidence directories. There was no active comparator under `Scripts`. The new `Scripts/Runtime/compare_framework_artifact_sections.py` is a source successor to those exact original ar/Mach-O functions and0804 wrapper, attributed by path and SHA256 in its module header. All frozen scripts, reports and engine files remain unchanged.

## Behavior

The original BSD ar and little-endian Mach-O64 decoding and bounds are retained, with explicit exceptions that remain active under optimized Python. Matching uses unique `(segment, section)` identities. The report retains original section ordinals, header hashes, flags, addresses, offsets, payload sizes/hashes and raw relocation sizes/hashes. Added, removed and reordered sections remain explicit differences. Duplicate identities are ambiguous and produce a LIMITED result. Malformed structures and archive-member order mismatches retain explicit limitations; non-Mach-O members are only compared as raw bytes.

The report never deletes, combines or normalizes bytes to make objects equal. A matching common section does not make an object with additional sections equal. Raw relocations are not interpreted as equivalent targets: local Mach-O relocations may refer to section ordinals, which can change when a section is inserted. Existing kernel machine-code/unwind differences must remain visible.

## Bounds and custody

The CLI requires the exact SHA256 of the unchanged prior report and its original0804 source/run identity. Archive paths and hashes come from that authenticated report. Containers remain read-only and are hashed before and after inspection through the same open file handles. Changed identity/size/mtime/ctime, duplicate ZIP names, symlink input paths, malformed section/relocation extents and exceeded limits are rejected.

The inherited container/expanded limit is512MiB and512ZIP members; each selected ar is bounded to64MiB,4096members and4096sections per object. Output is bounded to16MiB. The CLI's analysis budget is120seconds by default, never more than180; its external owner must retain a finite process deadline as well. This is local file analysis with no artifact execution, compiler, subprocess, engine, network or upload.

The output directory must be new. The original LIMITED report is never rewritten. Successful analysis has status COMPLETE with actual equality/difference fields; exit0 does not establish binary equality, reproducibility, semantic equivalence, security or distribution permission. Unsupported/malformed structures remain LIMITED/FAILED. Partial completed rows survive later input/budget failures.

## Validation and execution separation

Focused controls use independently constructed tiny synthetic Mach-O/ar/ZIP inputs. They cover additions/removals/reordering, ambiguous keys, metadata and raw relocation changes, preserved kernel code/unwind differences, original malformed-input bounds, input mutation, hash mismatch, symlink/duplicate-container rejection and partial results on budget failure. They execute no original closed container or native engine.

The real supplemental comparison remains NOT_RUN until the parent independently reviews the frozen source and authorizes its one bounded execution. Existing native/benchmark/collector tests are unrelated to this portable artifact-analysis change and are not repeated or counted as this change's tests.
