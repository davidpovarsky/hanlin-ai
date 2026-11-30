def retain_original_nativescript_wrapper(original, native, owner, evidence, donor, donor_assets):
    """Require the original installed wrapper and upstream bytes from the same support ZIP."""
    rows = [row for row in donor["supportArtifacts"] if row["target"] == "HanlinNativeScriptHostSupport"]
    require(len(rows) == 1 and rows[0]["bytes"] == 12837976
            and rows[0]["checksum"] == "ba72f71a6b5f61c78e26857bad5155b6c119ac3234073417ff4d9de771aa9da4",
            "Exact original NativeScript support archive required")
    row = rows[0]
    archive = donor_assets / row["archive"]
    archive_stat = archive.lstat()
    cache_link = donor_assets.parent / "current-native-cache" / (row["checksum"] + "-" + row["archive"])
    require(stat.S_ISREG(archive_stat.st_mode) and archive_stat.st_uid == os.geteuid()
            and archive_stat.st_nlink == 2 and metadata(cache_link.lstat()) == metadata(archive_stat),
            "The original archive and its one owned cache hardlink must remain the exact same file")
    before = original.record(archive)
    require(before["bytes"] == row["bytes"] and before["sha256"] == row["checksum"],
            "Original NativeScript support archive changed")
    groups, provenance = native.support_paths(ROOT, ["TNSWidgets", "NSCWinterTC"])
    require(provenance["architecture"] == "arm64"
            and groups["HanlinNativeScriptHostSupport"] == row["installPaths"]
            and provenance == row["metadataTool"],
            "The unchanged original wrapper/tool/source exporter guard refused the installation")
    prefix = "Scripts/NativeScript/node_modules/@nativescript/ios/framework/internal/metadata-generator-arm64/bin/"
    names = [prefix + leaf for leaf in
             ("build-step-metadata-generator.py", "build-step-metadata-generator-upstream.py")]
    wrapper_source = ROOT / "Scripts/NativeScript/build-step-metadata-generator-wrapper.py"
    wrapper_before = file_identity(wrapper_source, 1024**2, owner)
    proof = []
    with zipfile.ZipFile(archive) as packed:
        for name in names:
            candidates = [item for item in packed.infolist()
                          if item.filename == row["root"] + "/" + name]
            require(len(candidates) == 1, "Original NativeScript launcher member is ambiguous")
            item = candidates[0]
            mode = item.external_attr >> 16
            require(not item.is_dir() and not item.flag_bits & 1
                    and stat.S_IFMT(mode) in (0, stat.S_IFREG) and mode & 0o777 == 0o755
                    and 0 < item.file_size <= 1024**2,
                    "Original launcher must be a bounded regular executable")
            body = packed.read(item)
            physical = file_identity(ROOT / name, 1024**2, owner)
            require(physical["bytes"] == len(body) == item.file_size
                    and physical["sha256"] == hashlib.sha256(body).hexdigest()
                    and physical["mode"] == "100755"
                    and (ROOT / name).read_bytes() == body,
                    "Installed wrapper/upstream differs from its exact CRC-verified original member")
            if name == names[0]:
                require(body == wrapper_source.read_bytes() and b"HANLIN_METADATA_WRAPPER_V1" in body,
                        "The installed wrapper must equal its whole original checked-in source")
            held = copy_original_file(original, owner, ROOT / name,
                evidence / "host-refresh/native-launcher-originals" / Path(name).name, 1024**2)
            require(file_identity(ROOT / name, 1024**2, owner) == physical,
                    "Installed original launcher changed during proof retention")
            proof.append({"path": name, "member": item.filename, "crc32": item.CRC,
                          "externalAttr": item.external_attr, "installed": physical, "retained": held})
    require(original.record(archive) == before
            and metadata(archive.lstat()) == metadata(cache_link.lstat()) == metadata(archive_stat)
            and file_identity(wrapper_source, 1024**2, owner) == wrapper_before,
            "Original support archive or wrapper source changed during admission")
    return original.json_put(evidence / "host-refresh/native-launcher-admission.json", {
        "status": "VERIFIED_ORIGINAL_WRAPPER_AND_UPSTREAM", "archive": original.record(archive),
        "sourceWrapper": original.record(wrapper_source), "metadataTool": provenance,
        "rows": proof, "wholeOriginalExporterGuardRetained": True,
        "sourceWrapperReconstructed": False, "upstreamSynthesized": False,
        "failed441LauncherBytesClaimed": False, "nativeCompilationRequested": False})


