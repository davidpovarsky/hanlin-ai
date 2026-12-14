# Pip strict-redirect archive: distinct capacity proposal

This source-only proposal changes the closed3cec strict-redirect collector's capacity constants. The accepted r2 result retained an8MiB prefix from a chunked response and refused because exact completion had not been established. That prefix is not a complete archive or accepted recipe checksum. No body was reopened for this preparation.

## Seven literal changes

| Limit | Original | Proposed |
|---|---:|---:|
| Compressed bytes |8MiB|32MiB|
| Expanded bytes, including headers/padding |64MiB|256MiB|
| Owned storage |96MiB|384MiB|

Four source/output/unit identity strings also change for a unique r3 attempt. Reversing those seven literal sites restores every original37764-byte collector byte. All14 helper/class definitions, authenticate_references, collect and imports remain byte-identical. main changes only its unit string. No helper, scheduler, retry or cap loop is added.

## Unchanged transport and other limits

The original URL, recipeSHA512, artifact/root, complete archive/certifi checksum universe and accepted certifi exclusion remain exact. Transport still allows at most2GET, one exact permitted first302 follow, zero retries and a shared120-second budget. It does not directly probe the destination, normalize a Location, select an alternative or follow a second redirect.

All other limits remain:10000 members,32 notices,256KiB per notice,4MiB total notices,8MiB inventory,100 owned output paths,4096-byte archive paths, original path/link/type rules,570-second work plus30-second closeout,600-second outer and660-second Sentinel bounds.

The unchanged original root-fixed-redirect-policy.json is retained as historical evidence. Its old8/64/96MiB preserved-capacity fields describe the earlier policy. This separately requested proposal changes exactly those three capacities; it leaves destination, status, request-count and deadline predicates unchanged and grants no actual authorization.

## Finite capacity, not a fit claim

32MiB compressed and256MiB expanded are bounded policy ceilings, not observed complete sizes or promises of fit. The unchanged completion logic still refuses at the compressed cap without exact declared completion.

The listed storage components total32+256+8+4=300MiB, leaving84MiB within384MiB owned. The original64MiB additional free margin remains, so the collector's own formula is448MiB. Root must separately perform fresh capacity, owner coordination and input authorization. No current capacity or output-path observation occurred here.

Expanded size, member/path/notice limits, checksum, archive layout, storage and remaining deadlines may still fail. Each failure remains terminal; no further capacity increase or retry is automatic.

## Historical and acceptance boundaries

The first234 HTTP302 failure, redirect source235 and r2actual237/+0 remain separate and unchanged. The prior certifi patch is not recounted. This source adds zero rows; G0/G1/G6, product, security, legal, distribution and source-to-installed-build acceptance remain false.

No target import, test, request, body/archive read, process/job/device/capacity probe or root mutation occurred. No new tests are authored for unchanged logic. Independent source review and root's future operation decision remain pending.
