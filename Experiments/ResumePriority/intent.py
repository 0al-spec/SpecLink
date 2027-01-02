"""Resolve five reviewed citations from trusted, locally verified SpecDraft read_notes input."""
import argparse
import hashlib
import json
import os
import re
import sys
import tempfile

from m11 import CANDIDATE, POSITION, REVISION, external, unique_object


ORIGINS = (
    ("resume-frame", "human", "60abee6e690f44739f6dd9dc92d9d7c1"),
    ("resume-tolerance", "human", "42a928443da04db3b7f84326b02865c1"),
    ("resume-priority", "human", "eb324946dd4b48fa8329efb6369f18c1"),
    ("resume-diff-rules", "agent", "078c7332ded149788fecde0ae9d5fb16"),
    ("roadmap-m11", "agent", "9af87aa70a464ef4ab0aa68a31451912"),
)


def require(ok):
    if not ok:
        raise ValueError("unresolved resume intent")


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")


def project(notes):
    require(notes["artifact_kind"] == "conversation_notes" and notes["canonical"] is False
            and type(notes["schema_version"]) is int and notes["schema_version"] == 1
            and type(notes["omitted_nodes"]) is int and notes["omitted_nodes"] == 0
            and type(notes["nodes"]) is list and type(notes["history"]) is list
            and 0 < len(notes["history"]) <= 100)
    current = notes["revision"]
    history = {}
    for item in notes["history"]:
        require(item["revision"] == current and re.fullmatch("[0-9a-f]{32}", current) and current not in history)
        history[current] = item["source"]
        current = item["parent_revision"]
    require(current is None or (len(history) == 100 and current not in history
                                and re.fullmatch("[0-9a-f]{32}", current)))

    entries, excerpts = [], []
    for name, speaker, revision in ORIGINS:
        node, = (row for row in notes["nodes"] if row["id"] == name)
        require(type(node["sources"]) is list and len(node["sources"]) == 1)
        source, = node["sources"]
        require(source.keys() == {"quote", "ref", "speaker"} and source["speaker"] == speaker
                and all(type(source[k]) is str and source[k].strip() for k in ("ref", "quote"))
                and source == history[revision])
        # A link may carry the same citation as its node. Only node attributions identify words.
        require(sum(s["ref"] == source["ref"] for s in history.values()) == 1
                and sum(s["ref"] == source["ref"] for row in notes["nodes"] for s in row["sources"]) == 1)
        entries.append(dict(id=name, speaker=speaker, revision=revision,
                            source_sha256=hashlib.sha256(encode(source)).hexdigest()))
        excerpts.append(source["quote"])
    return dict(schema="speclink.resume_intent.v1", node=CANDIDATE, node_sha256=REVISION, criterion=POSITION,
                pointer="/acceptance/0", entries=entries), excerpts


def publish(target, raw):
    # A hard link publishes complete bytes and refuses an existing destination atomically.
    fd, temporary = tempfile.mkstemp(dir=target.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        os.link(temporary, target)
    finally:
        os.unlink(temporary)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--output", required=True, type=external)
    parser.add_argument("--show-words", action="store_true")
    args = parser.parse_args()
    try:
        notes = json.loads(sys.stdin.buffer.read().decode("utf-8"), object_pairs_hook=unique_object)
        projection, excerpts = project(notes)
        raw = encode(projection) + b"\n"
        publish(args.output, raw)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError):
        sys.exit("Expected verified SpecDraft history with five unique citations and a fresh private destination")
    print(hashlib.sha256(raw).hexdigest())
    if args.show_words:
        print(json.dumps(excerpts, ensure_ascii=False))


if __name__ == "__main__":
    main()
