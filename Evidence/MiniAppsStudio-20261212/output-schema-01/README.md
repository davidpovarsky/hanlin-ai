# Native presentation output-schema clarification

Status: **reviewed documentation only**. This intake adds one clarification to the existing AI-visible system-surfaces guide and preserves the accepted renderer/format matrix.

## Change

The guide now tells authors to declare the optional result contract in the matching registered `actions[].outputSchema`. The existing installed catalog binds that schema to widget and OpenUI descriptors, and the existing confirmation path validates the selected output before writing terminal success.

The text distinguishes shared-executor draft preservation after schema rejection from the public **Run MiniApp Snippet** error path, which attempts to cancel its session and propagates an error. It does not promise an editable retry in the same system Snippet or successful cancellation persistence. Omitting the schema preserves the original output and confirmation checks.

## Exact source

| Item | Identity |
| --- | --- |
| Intake parent | `b94f4cc740981d4f40f613aaaf5a45355c80b6dd` |
| Guide preimage | `42f007576dacfde6ef9ef72abc24dedc36b3bdd0` — 33,120 bytes |
| Guide postimage | `eb39c5bde878aa1d6eb5255d4a0c311c67ef7c19` — 33,834 bytes |
| Final author receipt | `09ac3328c96285b733f0394e128a334984277521` |
| Strict patch | `67ee3f2a7b261207e7e492c9ea8a639ab27e3ac0` |
| Independent source peer | `65333f617274a025b9652e86c9dd74660444c9a6` |

The single insertion adds 714 bytes and 12 lines. Its complete inverse returns all 33,120 original bytes. All nine fenced examples, four snippet markers, and the existing format matrix and compatibility note remain exact. The author and independent peer joined eight current source/fixture bodies, including the actual installed-catalog publisher.

## Evidence and limits

[SOURCE-RECEIPT.json](SOURCE-RECEIPT.json) contains the full insertion inverse and original source references. [SOURCE.patch](SOURCE.patch) is the exact one-hunk guide patch. [INDEPENDENT-SOURCE-PEER.json](INDEPENDENT-SOURCE-PEER.json) records the independent source and membership review. [INTAKE.json](INTAKE.json) binds this guide change and the additive evidence paths.

The existing native and rich fixtures were inspected as source only. No tests, generator, compiler, host, simulator, device, Shortcuts, Share, or workflow execution occurred for this documentation intake. No prior PASS is inherited. No production, type, manifest, runtime, catalog, lock or workflow source changes are included.

Git publication does not stage an updated SDK or qualify an installed app. Original staging, matching-host, native surface and physical acceptance remain separate work. Root retains the branch/PR publication decision; this packet was prepared as an unreferenced child.
