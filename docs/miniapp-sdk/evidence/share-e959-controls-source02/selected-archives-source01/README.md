# Original selected Share archive producer proposal

This is an inert source proposal for exactly the 53 host and 1,204 installed-profile members already bound by member map abbe75e7 and size computation8f7567d2. It reuses the complete original97bc archive_packet function and the original Root control-archive adapter's read/exclusive helpers. It does not introduce another archive format, selection or staging engine.

Expected outputs remain SHARE-HOST-SOURCES.tar.gz:85,267 bytes/f519063a, and HANLIN-SELECTED-PROFILE.tar.gz:17,536,936 bytes/9b79d7e1. Both archives, all headers/member contents, and all1,257 source identities are checked before creating the proposed exclusive output namespace.

The proposed new /dev/shm namespace is capped at24 MiB. Rounded archives plus a2 MiB input-identity allowance,64 KiB receipt and8 KiB directory/alignment allowance total19,795,968 bytes. Root's existing4 MiB capture relay is separate and unchanged; no evidence is retired or overwritten.

The original producer keeps member, tar and compression buffers in memory. The earlier128 MiB streaming counter does not establish its peak. PLAN.json therefore retains the earlier512 MiB packing forecast and explicitly proposes a matching finite AS ceiling and a distinct Root runtime scope. RESOURCE_NOTICE remains None. No payload operation is authorized by this source packet.

Only AST parsing, exact helper/function comparisons, source metadata arithmetic and whole Root-adapter inversion were performed. No archive was assembled, no tmpfs namespace allocated, and no upload, SDK generator or Mac command invoked. The parent83-file controls and current two-join overlay remain unchanged. Root reviews source and resource controls before any separately admitted dispatch.
