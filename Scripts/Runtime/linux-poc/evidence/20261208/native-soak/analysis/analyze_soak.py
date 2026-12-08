#!/usr/bin/env python3
"""Verify and summarize closed receipts from the original native-runtime soak.

This is an offline evidence analyzer. It never boots, retries, or substitutes an
engine. Partial or contradictory evidence is rejected before statistics qualify.
"""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path
import statistics


def sha_bytes(value):
    return hashlib.sha256(value).hexdigest()


def sha_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def reject_constant(value):
    raise ValueError("non-finite JSON numeric constant: " + value)


def read_json(path):
    return json.loads(path.read_text(), parse_constant=reject_constant)


def read_rows(path):
    return [json.loads(line, parse_constant=reject_constant) for line in path.read_text().splitlines() if line.strip()]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def finite_nonnegative(value, label):
    require(type(value) in (int, float) and math.isfinite(value) and value >= 0,
            label + " must be finite and nonnegative")


def check_resources(resources, label):
    for key in ("process_cpu_seconds", "process_user_seconds", "process_system_seconds"):
        finite_nonnegative(resources[key], label + " " + key)
    require(type(resources["process_rss_bytes"]) is int and
            0 < resources["process_rss_bytes"] <= 768 * 1024 * 1024,
            label + " sampled RSS limit exceeded or invalid")
    require(abs(resources["process_cpu_seconds"] - resources["process_user_seconds"] -
                resources["process_system_seconds"]) < 1e-5, label + " CPU counters do not agree")


def distribution(values):
    values = sorted(values)
    if not values:
        return None

    def percentile(fraction):
        point = (len(values) - 1) * fraction
        lower = math.floor(point)
        upper = math.ceil(point)
        return values[lower] + (values[upper] - values[lower]) * (point - lower)

    return {
        "count": len(values), "minimum": values[0], "median": statistics.median(values),
        "mean": statistics.mean(values), "p95": percentile(0.95),
        "p99": percentile(0.99), "maximum": values[-1],
        "percentile_method": "linear interpolation on sorted observations (n-1 rank)",
    }


def slope_per_minute(points):
    if len(points) < 2:
        return None
    xs, ys = zip(*points)
    center_x, center_y = statistics.mean(xs), statistics.mean(ys)
    denominator = sum((x - center_x) ** 2 for x in xs)
    if denominator == 0:
        return None
    return sum((x - center_x) * (y - center_y) for x, y in points) / denominator * 60


def analyze(receipts, launch):
    outcome = read_json(receipts / "soak.json")
    dispatch = read_json(launch / "dispatch-result.json")
    freeze = read_json(launch / "source-freeze.json")
    identity = read_json(receipts / "soak-process.json")
    plan = read_json(receipts / "plan.json")
    rows = read_rows(receipts / "soak.stdout.log")
    samples = read_rows(receipts / "soak.host-samples.jsonl")
    require(outcome["acceptance_checks_passed"] is True, "runner did not accept the completed soak")
    require(outcome["exit"] == 0 and outcome["watchdog_reason"] is None, "watchdog or process failure")
    require(dispatch["exit"] == 0 and not dispatch["outer_timed_out"], "outer dispatch incomplete or failed")
    require(dispatch["source_hashes_unchanged"] is True and outcome["binary_unchanged"] is True, "measured source or binary changed")
    require(plan["phase"] == "soak" and plan["soak_seconds"] >= 1800, "not a qualifying thirty-minute plan")
    require(outcome["source_files_sha256"] == freeze["source_files_sha256"], "source receipt mismatch")
    require(plan["source_files_sha256"] == freeze["source_files_sha256"], "plan source mismatch")
    workspace = receipts.parent.resolve()
    require(Path(freeze["workspace"]).resolve() == workspace == Path(plan["workspace"]).resolve(),
            "workspace identity mismatch")
    expected_sources = {"Package.swift", "Sources/HanlinLinuxUpstreamPOC/main.swift", "run_poc.py"}
    require(set(freeze["source_files_sha256"]) == expected_sources, "unexpected source receipt paths")
    source_bytes = {name: sha_file(workspace / name) for name in sorted(expected_sources)}
    require(source_bytes == freeze["source_files_sha256"], "retained measured source bytes changed")
    binary = workspace / "build/out/Products/Release/HanlinLinuxUpstreamPOC"
    require(Path(identity["command"][0]).resolve() == binary.resolve(), "binary path differs from owned dispatch")
    binary_bytes_sha256 = sha_file(binary)
    require(binary_bytes_sha256 == outcome["binary_sha256"], "retained measured binary bytes changed")
    rootfs_bytes_sha256 = sha_file(workspace / "alpine-minirootfs-3.25.0-aarch64.tar.gz")
    require(rootfs_bytes_sha256 == plan["rootfs_sha256"], "retained input rootfs bytes changed")
    for key, name in (("stdout_sha256", "soak.stdout.log"), ("stderr_sha256", "soak.stderr.log"),
                      ("host_samples_sha256", "soak.host-samples.jsonl")):
        require(outcome[key] == sha_bytes((receipts / name).read_bytes()), "raw receipt hash mismatch: " + name)
    require(all(row.get("status") == "passed" for row in rows), "native receipt contains a non-pass row")
    groups = {}
    for row in rows:
        groups.setdefault(row["check"], []).append(row)
    require(set(groups) == {"soak_rootfs", "soak_start", "soak_cycle_start", "soak_worker",
                           "soak_cancellation", "soak_cycle", "soak_finish"}, "unexpected native row types")
    require(len(groups["soak_start"]) == len(groups["soak_finish"]) == len(groups["soak_rootfs"]) == 1,
            "runtime was missing, restarted, or completion was duplicated")
    start, finish = groups["soak_start"][0], groups["soak_finish"][0]
    run_id = start["run_id"]
    require(all(row.get("run_id") == run_id for row in rows if row["check"] != "soak_rootfs"),
            "a native row is bound to another run ID")
    require(start["host_pid"] == identity["pid"] == outcome["pid"], "owned PID mismatch")
    check_resources(start["resources"], "initial")
    check_resources(finish["resources"], "final; frozen harness finish alone is insufficient")
    finite_nonnegative(start["boot_seconds"], "boot duration")
    finite_nonnegative(finish["shutdown_seconds"], "shutdown duration")
    finite_nonnegative(finish["runtime_live_seconds"], "total live duration")
    require(start["single_long_lived_runtime"] and finish["single_long_lived_runtime"], "single-runtime invariant missing")
    require(start["jit_enabled"] is False and start["jit_prepared"] is False, "initial JIT invariant failed")
    require(finish["jit_enabled"] is False and finish["jit_prepared"] is False, "final JIT invariant failed")
    require(finish["run_id"] == run_id, "runtime ID changed")
    require(finish["runtime_live_seconds"] >= plan["soak_seconds"], "short run cannot qualify")
    require(finish["runtime_live_seconds"] <= plan["soak_seconds"] + 30, "completion exceeded cycle overrun bound")
    require(finish["requested_runtime_seconds"] == plan["soak_seconds"], "requested duration mismatch")
    require(start["upstream_revision"] == plan["upstream_revision"] == "3ddefa0506f162e45c7191497f959726c9530334",
            "upstream release mismatch")
    require(start["rootfs_sha256"] == plan["rootfs_sha256"] == "d5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672",
            "rootfs mismatch")
    rootfs_row = groups["soak_rootfs"][0]
    require(rootfs_row["fresh_root"] is True and rootfs_row["rootfs_sha256"] == rootfs_bytes_sha256,
            "fresh-root receipt or rootfs content binding failed")
    cycles = groups["soak_cycle"]
    starts = groups["soak_cycle_start"]
    workers = groups["soak_worker"]
    cancellations = groups["soak_cancellation"]
    require(len(cycles) >= 3 and len(starts) == len(cycles) == len(cancellations), "cycle coverage incomplete")
    require(finish["cycles_completed"] == outcome["cycle_count"] == len(cycles), "cycle count mismatch")
    require(finish["workers_completed"] == outcome["worker_count"] == len(workers), "worker count mismatch")
    require(finish["cancellations_completed"] == outcome["cancellation_count"] == len(cancellations), "cancellation count mismatch")
    require(finish["concurrency_levels_observed"] == [1, 2, 4], "concurrency coverage incomplete")
    require(len({row["worker_id"] for row in workers}) == len(workers), "duplicate worker ID")
    expected_worker_total = 0
    expected_nonzero = 0
    previous_live = 0
    previous_cpu = start["resources"]["process_cpu_seconds"]
    per_cycle = []
    cursor = 2
    require(rows[0]["check"] == "soak_rootfs" and rows[1]["check"] == "soak_start" and
            rows[-1]["check"] == "soak_finish", "native top-level event order invalid")
    for index, cycle in enumerate(cycles):
        concurrency = (1, 2, 4)[index % 3]
        cycle_id = run_id + "-C" + str(index)
        require(cycle["cycle"] == index and cycle["cycle_id"] == cycle_id and cycle["run_id"] == run_id,
                "cycle identity or ordering mismatch")
        require(cycle["concurrency"] == concurrency and cycle["worker_count"] == concurrency,
                "cycle concurrency/count mismatch")
        require(cycle["all_ready_before_release"] is True, "worker readiness barrier did not pass")
        require(cycle["jit_enabled"] is False and cycle["jit_prepared"] is False, "cycle JIT invariant failed")
        for key in ("cycle_seconds", "process_cpu_seconds_in_cycle", "runtime_live_seconds"):
            finite_nonnegative(cycle[key], key)
        require(cycle["cycle_seconds"] <= 30 and cycle["process_cpu_seconds_in_cycle"] <= 20,
                "cycle safety threshold exceeded")
        resources = cycle["resources"]
        check_resources(resources, "cycle completion " + str(index))
        require(resources["process_cpu_seconds"] >= previous_cpu, "cumulative CPU regressed")
        require(cycle["runtime_live_seconds"] > previous_live, "runtime clock did not increase")
        cycle_start = starts[index]
        require(cycle_start["cycle_id"] == cycle_id and cycle_start["concurrency"] == concurrency and
                cycle_start["cycle"] == index,
                "cycle start does not match completion")
        before = cycle_start["resources"]
        check_resources(before, "cycle start " + str(index))
        finite_nonnegative(cycle_start["runtime_live_seconds"], "cycle start live duration")
        require(previous_live <= cycle_start["runtime_live_seconds"] < cycle["runtime_live_seconds"] <= finish["runtime_live_seconds"],
                "cycle start/live/completion time order invalid")
        require(previous_cpu <= before["process_cpu_seconds"] <= resources["process_cpu_seconds"],
                "cycle start cumulative CPU regressed")
        require(abs(resources["process_cpu_seconds"] - before["process_cpu_seconds"] -
                    cycle["process_cpu_seconds_in_cycle"]) < 1e-6, "cycle CPU delta differs from actual before/after counters")
        require(abs(cycle["runtime_live_seconds"] - cycle_start["runtime_live_seconds"] -
                    cycle["cycle_seconds"]) <= 0.05, "cycle monotonic duration disagrees with live interval")
        event_types = ["soak_cycle_start"] + ["soak_worker"] * concurrency + ["soak_cancellation", "soak_cycle"]
        cycle_events = rows[cursor:cursor + len(event_types)]
        require([event["check"] for event in cycle_events] == event_types and
                all(event.get("cycle_id") == cycle_id for event in cycle_events), "per-cycle native event order invalid")
        cursor += len(event_types)
        group = [row for row in workers if row["cycle_id"] == cycle_id]
        require(len(group) == concurrency and sorted(row["worker_index"] for row in group) == list(range(concurrency)),
                "per-cycle workers incomplete or duplicated")
        for worker in group:
            worker_id = cycle_id + "-W" + str(worker["worker_index"])
            code = 7 if worker["worker_index"] % 2 == 0 else 0
            expected = worker_id + "_SUM=50005000_KERNEL=6.12.120-swipterm\n"
            require(worker["worker_id"] == worker_id and worker["cycle"] == index and worker["concurrency"] == concurrency,
                    "worker identity mismatch")
            require(worker["termination"] == "exited(" + str(code) + ")" and worker["expected_exit_status"] == code,
                    "unexpected guest exit status")
            normalized = worker["output_text"].replace("\r\n", "\n")
            require(normalized == expected == worker["output_normalized_lf"], "full guest output mismatch")
            require(worker["expected_output_sha256"] == worker["output_normalized_sha256"] == sha_bytes(expected.encode()),
                    "expected/full output digest mismatch")
            require(worker["output_text_utf8_sha256"] == sha_bytes(worker["output_text"].encode()), "output text digest mismatch")
            finite_nonnegative(worker["command_and_drain_seconds"], "worker duration")
            require(worker["fixed_output_drain_seconds"] == 0.1, "functional drain identity changed")
            require(worker["command_and_drain_seconds"] <= cycle["cycle_seconds"] + 0.01,
                    "worker duration inconsistent with cycle duration")
            expected_nonzero += int(code != 0)
        cancel = cancellations[index]
        require(cancel["cycle_id"] == cycle_id and cancel["operation_id"] == cycle_id + "-CANCEL" and cancel["cycle"] == index,
                "cancellation identity mismatch")
        require(cancel["ready_before_kill"] is True and cancel["termination"] == "signaled(SwiptermKit.LinuxSignal(rawValue: 9))",
                "ready-before-kill/SIGKILL result mismatch")
        finite_nonnegative(cancel["seconds"], "cancellation duration")
        require(cancel["seconds"] <= cycle["cycle_seconds"] + 0.01 and
                cancel["mechanism"] == "upstream_process_SIGKILL", "cancellation duration or mechanism mismatch")
        expected_worker_total += concurrency
        previous_live = cycle["runtime_live_seconds"]
        previous_cpu = resources["process_cpu_seconds"]
        per_cycle.append({
            "cycle": index, "concurrency": concurrency, "runtime_live_seconds": cycle["runtime_live_seconds"],
            "cycle_seconds": cycle["cycle_seconds"], "cpu_seconds_in_cycle": cycle["process_cpu_seconds_in_cycle"],
            "process_rss_bytes": resources["process_rss_bytes"], "process_cpu_seconds": resources["process_cpu_seconds"],
            "cancel_seconds": cancel["seconds"],
        })
    require(expected_worker_total == len(workers), "orphan worker receipts")
    require(cursor == len(rows) - 1, "unbound native events remain")
    require(finish["resources"]["process_cpu_seconds"] >= previous_cpu,
            "final cumulative CPU regressed")
    require(len(rows) == outcome["native_row_count"], "native row count mismatch")
    require(len(samples) == outcome["host_sample_count"], "sample count mismatch")
    require(all(sample["pid"] == identity["pid"] for sample in samples), "host telemetry sampled another process")
    available = [sample for sample in samples if sample["telemetry_status"] == "available"]
    unavailable = [sample for sample in samples if sample["telemetry_status"] != "available"]
    require(len(unavailable) == outcome["unavailable_host_samples"], "unavailable sample count mismatch")
    require(available and all(type(sample["process_rss_bytes"]) is int and
                             0 < sample["process_rss_bytes"] <= 768 * 1024 * 1024 for sample in available),
            "external sampled RSS limit exceeded or unavailable")
    previous_elapsed = -1
    for sample in samples:
        finite_nonnegative(sample["elapsed_seconds"], "host sample elapsed duration")
        require(sample["elapsed_seconds"] > previous_elapsed, "host samples are out of order")
        previous_elapsed = sample["elapsed_seconds"]
        require(len(sample["system_load_1_5_15"]) == 3, "host load field is incomplete")
        for load in sample["system_load_1_5_15"]:
            finite_nonnegative(load, "host system load")
        if sample["telemetry_status"] == "available":
            finite_nonnegative(sample["process_percent_cpu"], "host process percent CPU")
    require(all(sample["free_disk_bytes"] >= 2 * 1024 ** 3 for sample in samples), "disk safety threshold crossed")
    native_rss = [row["process_rss_bytes"] for row in per_cycle]
    after_warmup = [(row["runtime_live_seconds"], row["process_rss_bytes"]) for row in per_cycle if row["runtime_live_seconds"] >= 300]
    first_window = [row["process_rss_bytes"] for row in per_cycle if 300 <= row["runtime_live_seconds"] < 600]
    last_window = [row["process_rss_bytes"] for row in per_cycle if row["runtime_live_seconds"] >= finish["runtime_live_seconds"] - 300]
    cpu_total = finish["resources"]["process_cpu_seconds"] - start["resources"]["process_cpu_seconds"]
    summary = {
        "status": "EXECUTED_PASS_INDEPENDENT_RECEIPT_VALIDATION",
        "scope": "one original native JITless macOS runtime; standalone fixture; no product/device/performance-win claim",
        "source_commit": freeze["source_commit"], "source_files_sha256": freeze["source_files_sha256"],
        "binary_sha256": outcome["binary_sha256"], "run_id": run_id, "native_pid": identity["pid"],
        "independent_retained_byte_verification": {
            "source_files_sha256": source_bytes, "binary_sha256": binary_bytes_sha256,
            "rootfs_sha256": rootfs_bytes_sha256,
            "scope": "Actual retained local bytes rehashed after process completion and compared with frozen launch/outcome receipts; this does not prove deterministic source-to-binary reproduction.",
        },
        "started_at": start["at"], "finished_at": finish["at"], "runtime_live_seconds": finish["runtime_live_seconds"],
        "cycles_completed": len(cycles), "workers_completed": len(workers), "cancellations_completed": len(cancellations),
        "total_guest_operations": len(workers) + len(cancellations), "deliberate_nonzero_exit_checks": expected_nonzero,
        "unexpected_output_or_status_count": 0, "host_samples": len(samples), "unavailable_host_samples": len(unavailable),
        "native_cycle_rss_bytes": distribution(native_rss),
        "external_ps_rss_bytes_whole_process": distribution([sample["process_rss_bytes"] for sample in available]),
        "external_ps_percent_cpu_whole_process": distribution([sample["process_percent_cpu"] for sample in available]),
        "native_process_cpu_seconds_during_live_interval": cpu_total,
        "average_native_process_cpu_percent_of_one_core": cpu_total / finish["runtime_live_seconds"] * 100,
        "system_load_one_minute": distribution([sample["system_load_1_5_15"][0] for sample in samples]),
        "cancel_seconds": distribution([row["seconds"] for row in cancellations]),
        "rss_after_five_minutes_OLS_bytes_per_minute": slope_per_minute(after_warmup),
        "initial_process_rss_bytes": start["resources"]["process_rss_bytes"],
        "final_process_rss_bytes": finish["resources"]["process_rss_bytes"],
        "independent_final_rss_cap_check": "passed; required because frozen native/runner completion omits this final sample guard",
        "independent_cycle_start_rss_cap_check": "passed for every pre-cycle sample as well as every completion and available host sample",
        "rss_median_minutes_5_to_10_bytes": statistics.median(first_window) if first_window else None,
        "rss_median_last_five_minutes_bytes": statistics.median(last_window) if last_window else None,
        "rss_trend_caveat": "Observed sampled RSS/allocator behavior only; this analysis does not prove or disprove leaks.",
        "cycle_distributions_by_concurrency": {
            str(level): {
                "cycle_wall_seconds": distribution([row["cycle_seconds"] for row in per_cycle if row["concurrency"] == level]),
                "process_cpu_seconds": distribution([row["cpu_seconds_in_cycle"] for row in per_cycle if row["concurrency"] == level]),
            } for level in (1, 2, 4)
        },
        "timing_caveat": "Functional workload includes readiness barrier, 100 ms command drain, cancellation, plus 2 s between-cycle cooldown; no engine-comparison inference.",
        "physical_device_acceptance": False, "production_integration": False,
        "performance_comparison": False, "g0_accepted": False, "g1_accepted": False,
        "evidence_input_sha256": {
            "receipts/" + name: sha_bytes((receipts / name).read_bytes()) for name in
            ("soak.json", "soak.stdout.log", "soak.stderr.log", "soak.host-samples.jsonl", "soak-process.json", "plan.json")
        },
    }
    summary["evidence_input_sha256"].update({"launch/" + name: sha_bytes((launch / name).read_bytes())
                                            for name in ("source-freeze.json", "dispatch-result.json")})
    return summary, per_cycle


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--receipts", type=Path, required=True)
    parser.add_argument("--launch", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    require(not args.output.exists(), "output must be new; prior analysis is preserved")
    summary, cycles = analyze(args.receipts, args.launch)
    args.output.mkdir(parents=True)
    (args.output / "soak-analysis.json").write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n")
    with (args.output / "soak-cycle-metrics.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(cycles[0]))
        writer.writeheader()
        writer.writerows(cycles)
    print(json.dumps(summary, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
