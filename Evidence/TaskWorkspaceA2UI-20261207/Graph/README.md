# Optional TaskWorkspace product: original native graph proof

This directory records the root integration of the original optional HanlinTaskVisualizationUI product. The original TaskVisualizationKit revision is 6492b3bc8c72f1cd8d83f1443df73f0d98b839a0; the adapter product sources are the reviewed d7f239d81244a6fc7137066d48f479dbd9f166fd cut, with the test-only visibility correction from 6a610abef0f71f1b68e360f18be9bc74242d2405.

## Actual results

| Gate | Observed result |
| --- | --- |
| Original native package evaluation and generator | PASS: 26 original manifest evaluations; 10.996 seconds |
| Exact generated root manifest, actual Swift dump-package | PASS: 1.325 seconds; 131 targets, 59 products, 28 dependencies |
| Independent comparison with previous native graph | All 129 original targets, 58 products and 27 dependencies unchanged after the recorded source-directory relocation |
| Additive graph | Two optional targets, one optional product, one exact Kit dependency |
| Original full Xcode project generator | PASS: byte-identical project after relocating 19 source-directory strings to the verified consumer checkout |
| Original application target | No new TaskWorkspace product linkage |
| Original application dependency lock | 44-pin bytes unchanged; actual full consumer resolution remains open |

This is actual manifest/generator execution. It is not application compilation or native adapter runtime acceptance. The adapter's separate focused native run uses the original source closure and retains its own compiler failures and execution receipts.

## Source and output identity

- Input transfer: 850 verified files, 2,815,697 compressed bytes, SHA256 4d56453d629849fb56fe7b393461780b92383a8034381aa7f93850e9e02d043f.
- Optional package manifest: ca35031cbb4e956f2580637bd049d1d7ebb0db914d6b4cf87008c43e836565f4.
- Generated root Package.swift: a55008422c61b51ab107bfb36ae8a2709e52f326112679077c7aa368d1c18ffb.
- Original producer provenance: f84c4603a586ff5a9b3dca7c5e72a04c82157486c16fbde14d5b8efeb6c1324c.
- Exact root native JSON: 158686d1f541199a0a4a7ec1268068f22af2ef46fa6428609aef97b855a8321e.
- Original Xcode project: 3e00515a8d933c7f64a13d4e3ea538515367e270ca20c85d9b913a38debe258b.
- Original application lock: eaec08bc11dca7bc1c8b89cf0e7c783b0afab60137c1e7c6c586cd9af828f992.
- Compact proof: 94 files, 109,587 bytes, SHA256 5f1090fd879c1d9ec57a97f375ca9d6d2684c820af252a9d31a2b73138ba4416.

The unchanged original producer ran on Mac1 with its actual native Swift toolchain. The original Python helper requires a modern Python; the existing Python 3.12.16 interpreter was used. A recording wrapper captured actual Swift arguments and outputs without fabricating manifest JSON.

## Retained failures and boundaries

The first preparation omitted the original extension_inventory.py helper and stopped before native manifest evaluation. Adding that exact original helper resolved the missing-input error; its source was not changed. The first non-mutating project comparison used Mac paths against the GCP checkout and reported only path relocation differences. That failed comparison is retained in ORIGINAL-PROJECT-CHECK.json. The second original-generator comparison records the exact 19 relocations and a byte-identical project in ORIGINAL-PROJECT-CHECK02.json.

A strict SSH host-key check and a one-time download URL failed during transfer. The existing Sentinel chunk upload completed with the original archive hash; no host-key/auth policy was changed.

The full application's resolver/SDK lock, native consumer build, mounted native workspace behavior, constrained Share/Snippet capability, physical devices and distribution are separate gates. The optional product does not install a default catalog or add a competing renderer, task store, runtime or action queue.
