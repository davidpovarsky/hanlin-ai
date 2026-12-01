# Fresh-checkout simulator configuration

`Config.xcconfig` is intentionally ignored because an existing local file may contain API credentials. A Git checkout or source archive therefore does not supply it. Before the first simulator build from a fresh checkout, run this explicit configuration-only phase from the repository root:

```bash
python3 Scripts/CI/IntegrationValidation/run_cache_app_native.py --phase configure-simulator
```

The command uses the original full-app simulator configuration in `.github/workflows/build-ios26-unsigned-ipa.yml`, through the existing `original_config()` extractor. It preserves the canonical AI_HLY host, compiler settings, absolute checkout paths and Xcode variable references. It does not substitute a smaller host or change the nine global importer settings returned by `original_import_settings()`.

## Creation and retained configuration

- A missing file is created with the complete validated simulator recipe and **blank** `HANLIN_API_KEY` / `HANLIN_OPEN_API_KEY` slots. These are unconfigured keys, not working or placeholder production credentials.
- An existing regular file is retained byte-for-byte without reading or logging its values or changing its modification time or permissions.
- A symlink or non-file path is refused and left unchanged. Resolve the intended local configuration explicitly before retrying.
- Invalid or incomplete recipes fail before an output file is created. A complete private temporary file is published without overwriting an existing destination.

The JSON result is `CONFIG_CREATED`, `CONFIG_RETAINED`, or `CONFIGURATION_FAILED`. `CONFIG_RETAINED` reports preservation; it does not validate the existing file or its credentials. Run the command in the **destination checkout after source transfer**, or preserve an already authorized destination configuration; generated absolute paths belong to that checkout. Do not copy a generated Config between differently located checkouts.

## Remaining build prerequisites

Configuration creation does not prepare native binaries, resolve packages, generate RuntimeHostResources, stage headers, run Xcode, or provision credentials or signing assets. Continue through the existing authorized Mac preparation route and the shared build queue. The full native runner's `prepare` phase uses this same non-overwriting creation helper before its existing manifest/project checks, package resolution, modular-header staging and A2UI-schema staging.

The existing native phases retain their explicit evidence and DerivedData arguments:

```bash
python3 Scripts/CI/IntegrationValidation/run_cache_app_native.py \
  --phase prepare --derived /absolute/owned/DerivedData --evidence /absolute/fresh/evidence
```

Use the authorized runner's existing managed storage/build adapter where required. The example above documents the runner's arguments; it does not start a build or replace shared Mac ownership. Review the current [build and run guide](../product-split/CURRENT_BUILD_AND_RUN.md) and the exact native-artifact/RuntimeHost requirements before a build.

Live-provider and release work still require the project's actual authorized configuration and signing workflow. A blank simulator configuration is neither credential provisioning nor release acceptance. Preserve existing protected configuration; do not commit or publish its contents.

## Focused portable verification

```bash
python3 -m unittest discover -s Scripts/CI/Tests -p 'test_config_bootstrap.py' -v
```

These checks exercise fresh creation against the original simulator recipe, preservation of existing bytes and metadata, refusal of symlinks/non-files, incomplete-recipe failure without a partial file, and the configuration-only CLI. They do not establish native build or simulator runtime acceptance.
