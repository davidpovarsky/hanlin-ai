"""Offline bridge to the original iTorahPush state validator."""
import json
import pathlib
import sys


def main():
    if len(sys.argv) != 2:
        raise ValueError("expected canonical source root")
    sys.path.insert(0, str(pathlib.Path(sys.argv[1]) / "server"))
    from agent_live_activity import validate_state
    from push_api import Problem

    request = json.load(sys.stdin)
    if type(request) is not dict or set(request) != {"state", "now"}:
        raise ValueError("invalid validation request")
    try:
        state = validate_state(request["state"], request["now"])
    except Problem as error:
        print(json.dumps({"ok": False, "message": error.message}))
        return 2
    print(json.dumps({"ok": True, "state": state}, ensure_ascii=True, allow_nan=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
