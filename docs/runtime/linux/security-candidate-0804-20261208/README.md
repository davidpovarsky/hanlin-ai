# Actual published0804 binary security scan

## Result and limits

The exact executable that passed the canonical0804 workload and the update/rollback fixture was scanned once on 2026-12-08. The actual scan completed at13:54:31 UTC and returned16 unique Go vulnerability IDs:11 with function-symbol evidence,1 with package evidence and4 with module-version evidence. The841 finding messages are not841 unique vulnerabilities.

The scanner exited0 in JSON mode. Its structured findings remain present; this exit status is not security clearance. Binary symbol presence does not establish source-call reachability, exploitability or an application attack path. Source-call reachability, product acceptance and distribution permission remain false.

This is a static scan of the executed binary. It did not execute another guest, replay the fixture, rebuild the engine or rebuild the scanner. The original Go1.26.8 and sing-tun pins were not silently changed.

## Exact subject

- Release:0.2.2026120804.
- Package commit:12384d711b95fce50da5ec43acba78e3be45c0b6.
- Original producer:3e36254af48c34214e739f5b5a0c09ae220a49ca.
- Executable:35,142,200 bytes; SHA25631a00e9df8a1fee8b842acebdd2709930d4d3d0b10420211f7b750560470f75b.
- The original executable and canonical/rollback execution are bound in[the rehearsal report](../rollback-20261208/README.md).
- The original published assets and source diff are bound in[the0804 audit](../upstream-refresh-0804-20261208/README.md).

## Method and evidence

The verified existing govulncheck v1.10.0 binary was used with mode=binary and format=json, nice10, GOMAXPROCS2, a minimal explicit environment, private cache and bounded spooled output. Command timing, exact stdout/stderr hashes and scanner configuration are in assessment.json and the individual command receipts. The build-info reader independently observed Go1.26.8 and github.com/sagernet/sing-tun at v0.9.7-0.20261208115507-8bea429fe24d in the subject.

The database was https://vuln.go.dev, whose scanner-reported last modification was2026-12-04T21:12:45Z. Retained raw JSON contains the consulted advisory records and findings. Its uncompressed size is991,163 bytes and SHA256 is e6077d1abf4658f7f7bcc21190973c33f8628d1a98526c97873c69e01cde7790. The compressed file was decompressed and checked against that exact receipt before committing this record.

An initial transport/preparation script had a Python syntax error before executing any command. That error is preserved in transport-preparation-error.txt. The corrected executed-scan-driver.py ran the subject scan once, receiving that retained error text as its first argument. No scanner retry or additional native execution occurred.

The finding groups and complete IDs are preserved in assessment.json. The evidence manifest covers this report, exact driver and all raw files; it does not hash itself. No executable or framework ZIP is published in this directory.
