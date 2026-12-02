#!/usr/bin/env python3
"""Turn `terraform show -json <plan>` into a Markdown "what-if": counts per action and,
for every changed resource, a Before / After table of the attributes that change.

Sensitive values are masked, unknown values show as "(known after apply)".
Usage: plan_summary.py <plan.json> <plan.txt> <title> > summary.md
"""
import json
import sys

MAX_VALUE = 120          # characters shown per value
MAX_TEXT_PLAN = 40000    # keep the whole comment under GitHub's 65,536 character limit

ICONS = {
    "create": ":heavy_plus_sign: create",
    "update": ":pencil2: update",
    "delete": ":x: delete",
    "replace": ":recycle: replace",
    "read": ":mag: read",
    "no-op": "no-op",
}


def action_of(actions):
    if actions in (["delete", "create"], ["create", "delete"]):
        return "replace"
    return actions[0] if actions else "no-op"


def flatten(value, prefix=""):
    """Flatten nested dict/list values into {"a.b[0].c": leaf}."""
    out = {}
    if isinstance(value, dict):
        if not value and prefix:
            out[prefix] = {}
        for k, v in value.items():
            out.update(flatten(v, f"{prefix}.{k}" if prefix else k))
    elif isinstance(value, list):
        if not value and prefix:
            out[prefix] = []
        for i, v in enumerate(value):
            out.update(flatten(v, f"{prefix}[{i}]"))
    else:
        out[prefix] = value
    return out


def flags(value):
    """Flatten a sensitive/unknown marker tree into the set of flagged paths."""
    return {k for k, v in flatten(value).items() if v is True}


def flagged(path, paths):
    return any(path == p or path.startswith(p + ".") or path.startswith(p + "[") for p in paths)


def show(value):
    if value is None:
        return "_null_"
    text = json.dumps(value) if not isinstance(value, str) else value
    text = text.replace("|", "\\|").replace("\n", " ")
    if len(text) > MAX_VALUE:
        text = text[: MAX_VALUE - 1] + "…"
    return f"`{text}`" if text else "`\"\"`"


def diff_rows(change):
    before = flatten(change.get("before") or {})
    after = flatten(change.get("after") or {})
    unknown = flags(change.get("after_unknown") or {})
    sens_b = flags(change.get("before_sensitive") or {})
    sens_a = flags(change.get("after_sensitive") or {})
    replace_paths = {
        ".".join(str(p) for p in path) for path in (change.get("replace_paths") or [])
    }

    def has_children(path, keys):
        return any(k.startswith(path + ".") or k.startswith(path + "[") for k in keys)

    rows = []
    for path in sorted(set(before) | set(after) | unknown):
        # A whole block that becomes unknown is shown through its child rows, not as a separate "null" row.
        if path in unknown and path not in before and has_children(path, before):
            continue
        is_unknown = flagged(path, unknown)
        b = "_(sensitive)_" if flagged(path, sens_b) else show(before.get(path))
        if is_unknown:
            a = "_(known after apply)_"
        elif flagged(path, sens_a):
            a = "_(sensitive)_"
        else:
            a = show(after.get(path))
        if not is_unknown and before.get(path) == after.get(path) and path in before and path in after:
            continue
        if not is_unknown and before.get(path) is None and after.get(path) is None:
            continue
        note = " :recycle: forces replacement" if flagged(path, replace_paths) else ""
        rows.append(f"| `{path}`{note} | {b} | {a} |")
    return rows


def main():
    plan_json, plan_txt, title = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(plan_json, encoding="utf-8") as fh:
        plan = json.load(fh)

    changes = [rc for rc in plan.get("resource_changes", []) if action_of(rc["change"]["actions"]) not in ("no-op", "read")]
    drift = plan.get("resource_drift", []) or []
    counts = {}
    for rc in changes:
        a = action_of(rc["change"]["actions"])
        counts[a] = counts.get(a, 0) + 1

    out = [f"## Terraform what-if: {title}", ""]
    if not changes and not plan.get("output_changes"):
        out.append(":white_check_mark: **No changes.** Infrastructure matches the configuration.")
    else:
        out.append("| Action | Count |")
        out.append("|---|---|")
        for a in ("create", "update", "replace", "delete"):
            out.append(f"| {ICONS[a]} | {counts.get(a, 0)} |")
        if counts.get("delete") or counts.get("replace"):
            out += ["", "> [!WARNING]", "> This plan **deletes or replaces** resources. Check the rows marked :x: / :recycle: before approving."]

    if drift:
        out += ["", f"> [!NOTE]", f"> {len(drift)} resource(s) changed **outside Terraform** since the last apply (drift)."]
        for d in drift:
            out.append(f"> - `{d['address']}` ({action_of(d['change']['actions'])})")

    for rc in changes:
        a = action_of(rc["change"]["actions"])
        rows = diff_rows(rc["change"])
        out += ["", "<details>", f"<summary>{ICONS[a]} <code>{rc['address']}</code> ({len(rows)} attribute(s))</summary>", ""]
        out += ["| Attribute | Before | After |", "|---|---|---|"]
        out += rows or ["| _(no attribute changes)_ | | |"]
        out += ["", "</details>"]

    oc = {k: v for k, v in (plan.get("output_changes") or {}).items() if action_of(v["actions"]) != "no-op"}
    if oc:
        out += ["", "<details><summary>Output changes</summary>", "", "| Output | Before | After |", "|---|---|---|"]
        for name, ch in sorted(oc.items()):
            after = "_(known after apply)_" if ch.get("after_unknown") else ("_(sensitive)_" if ch.get("after_sensitive") else show(ch.get("after")))
            before = "_(sensitive)_" if ch.get("before_sensitive") else show(ch.get("before"))
            out.append(f"| `{name}` | {before} | {after} |")
        out += ["", "</details>"]

    with open(plan_txt, encoding="utf-8") as fh:
        text = fh.read()
    if len(text) > MAX_TEXT_PLAN:
        text = text[:MAX_TEXT_PLAN] + "\n... (truncated, download the plan artifact for the full output)"
    out += ["", "<details><summary>Full <code>terraform plan</code> output</summary>", "", "```hcl", text, "```", "", "</details>"]

    print("\n".join(out))


if __name__ == "__main__":
    main()
