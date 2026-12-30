"""Check a collector's complete measured scope against a local Git commit, without checkout."""

import re
import subprocess

from history import check, digest


def verify(repo, revision, sources, measured):
    check(re.fullmatch(r"[a-f0-9]{40}", revision), "full commit required")

    def git(*args, payload=None):
        return subprocess.run(["git", "--no-replace-objects", "-C", repo, *args], check=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, input=payload,
                              timeout=30).stdout

    check(git("cat-file", "-t", revision) == b"commit\n", "expected a commit")
    objects = {}
    total = 0
    for entry in git("ls-tree", "-rlz", "--full-tree", revision).split(b"\0")[:-1]:
        attributes, raw_path = entry.split(b"\t", 1)
        path = raw_path.decode("utf-8")
        if measured(path):
            mode, kind, oid, size = attributes.split()
            check(mode in (b"100644", b"100755") and kind == b"blob", "expected regular source")
            total += int(size)
            objects[path] = oid
    check(0 < len(objects) <= 1024 and objects.keys() == sources.keys() and total <= 32 * 1024**2,
          "incomplete source inventory")
    blobs = git("cat-file", "--batch", payload=b"".join(oid + b"\n" for oid in objects.values()))
    offset = 0
    for path, oid in objects.items():
        end = blobs.index(b"\n", offset)
        actual, kind, length = blobs[offset:end].split()
        offset = end + 1
        end = offset + int(length)
        check((actual, kind) == (oid, b"blob") and blobs[end:end+1] == b"\n"
              and digest(blobs[offset:end]) == sources[path], "source blob mismatch")
        offset = end + 1
    check(offset == len(blobs), "unexpected Git output")
