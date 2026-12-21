"""Look up proposal 0007 review notes against SpecGraph's pinned draft criteria."""

import argparse
import json
import re
import subprocess
import sys
from collections import Counter
from dataclasses import asdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKSPACE = ROOT / ".specgraph-workspace"
REVIEW = WORKSPACE / "docs/reviews/0007-core-mvp"
BASE = "1c8a745f5b458bc3e42700f8c501a0d7abfc9958"
HEADER = "| Criterion | Review | Record | Observation and limit |"
ROW = re.compile(
    r"\| \[(SPECLINK-SPEC-[0-9]{4})(#/acceptance/[0-9]+)\]\(\.\./\.\./drafts/\1\.yaml\)"
    r" \| (exercised|partial|open) \| \[[^|\]]+\]\((core-[1-6]\.md|adoption\.md)\) \| ([^|]+) \|"
)


def original(path: Path) -> bytes:
    from traceability.criterion_inputs import pinned_blob, read_regular

    name = path.relative_to(ROOT).as_posix()
    blob = pinned_blob(ROOT, BASE, name)
    if path.resolve(strict=True) != path or read_regular(path) != blob:
        raise ValueError(f"Review input changed since {BASE}: {name}")
    return blob


def inventory() -> dict:
    from traceability.criterion_inputs import parse_inventory

    criteria = {}
    for number in range(7, 16):
        node = f"SPECLINK-SPEC-{number:04d}"
        path = WORKSPACE / f"docs/drafts/{node}.yaml"
        raw = original(path)
        selection = parse_inventory(raw, node, BASE, path.relative_to(ROOT).as_posix())
        if selection.status != "idea" or not selection.sources:
            raise ValueError(f"Expected the proposed criteria for {node}")
        for source in selection.sources:
            criteria[f"{node}#{source.pointer}"] = asdict(source)
    return criteria


def review() -> dict:
    from traceability.criterion_inputs import read_regular, sha256

    criteria = inventory()
    if REVIEW.resolve(strict=True) != REVIEW:
        raise ValueError("Expected review documents in the workspace")
    note = read_regular(REVIEW / "review.md")
    lines = note.decode().splitlines()
    if f"Reviewed revision `{BASE}`." not in lines:
        raise ValueError("Review must name the reference revision")
    records, rows = {}, {}
    for line_no, line in enumerate(lines, 1):
        if not line.lstrip().startswith("|") or line in (
            HEADER,
            "| --- | --- | --- | --- |",
        ):
            continue
        match = ROW.fullmatch(line)
        if not match or not match[5].strip():
            raise ValueError(f"Invalid review row at line {line_no}")
        node, pointer, status, record, detail = match.groups()
        key = node + pointer
        if key not in criteria or key in rows:
            raise ValueError(f"Unknown or repeated criterion: {key}")
        if record not in records:
            records[record] = sha256(original(REVIEW / record))
        rows[key] = dict(
            source=criteria[key],
            review=status,
            record=record,
            note=detail,
            line=line_no,
        )
    missing = criteria.keys() - rows.keys()
    if missing:
        raise ValueError("Unreviewed criteria: " + ", ".join(sorted(missing)))
    if list(rows) != list(criteria):
        raise ValueError("Expected one entry per criterion in source order")
    return {
        "revision": BASE,
        "canonical": False,
        "admission": "not_evaluated",
        "review_sha256": sha256(note),
        "record_sha256": records,
        "inventory_counts": dict(Counter(row["review"] for row in rows.values())),
        "criteria": rows,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "specgraph", type=Path, help="Path to a trusted SpecGraph checkout"
    )
    parser.add_argument("--criterion", help="Full draft ID followed by #/acceptance/N")
    parser.add_argument(
        "--json", action="store_true", help="Print machine-readable review notes"
    )
    args = parser.parse_args()
    sys.path.insert(0, str((args.specgraph / "tools").resolve(strict=True)))
    result = review()
    rows = result["criteria"]
    if args.criterion is not None:
        if args.criterion not in rows:
            raise ValueError(f"Unknown criterion: {args.criterion}")
        result["criteria"] = {args.criterion: rows[args.criterion]}
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return
    print(
        f"Draft review at {BASE} · {len(rows)} criteria · {result['inventory_counts']}"
    )
    for key, row in result["criteria"].items():
        if args.criterion is not None or row["review"] != "exercised":
            print(f"{key} [{row['review']}] {row['source']['text']}")
            print(f"  {row['note']}")
            print(
                f"  {row['source']['path']} → {REVIEW.relative_to(ROOT) / row['record']}"
            )
    print(
        "Checked source addresses and review records only. No tests rerun or evidence admitted."
    )


if __name__ == "__main__":
    try:
        main()
    except (
        ImportError,
        OSError,
        TypeError,
        ValueError,
        subprocess.CalledProcessError,
    ) as error:
        raise SystemExit(f"Core review unavailable: {error}") from error
