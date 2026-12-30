"""Check the pinned PlayerResume draft and its source files without requiring Git history."""
import hashlib
import json


# Pin the complete draft, including its criterion, test and probe bindings.
PASSPORT_SHA256 = "81c43cf5640d7618acbee010b0e1beb086629c3ec094619bd23beeef3f598ce1"
# Git blob IDs reported by FeaturePassport resolve-sources for the pinned Swift anchors.
SOURCE_BLOBS = {
    "Experiments/PlayerResume/Sources/PlayerResume/Entry.swift": "7847ec81fde9cfe9d20e885ae757e606ce51d8b3",
    "Experiments/PlayerResume/Sources/PlayerResume/Player.swift": "f1f55fdaef2ed56123629d54f3004513297ec39b",
    "Experiments/PlayerResume/Sources/PlayerResume/Presentation.swift": "e64b5cb50c165a58b5c97f8835a3f9d1784d757b",
    "Experiments/PlayerResume/Tests/PlayerResumeTests/PlayerResumeTests.swift": "c1c02d6b17251694ffbf6d1227f4887f166cf59d"
}


def verify_passport(root):
    data = (root / "Experiments/PlayerResume/passport.json").read_bytes()
    if hashlib.sha256(data).hexdigest() != PASSPORT_SHA256:
        raise ValueError("unexpected PlayerResume passport")
    for path, expected in SOURCE_BLOBS.items():
        source = (root / path).read_bytes()
        header = b"blob %d\0" % len(source)
        if hashlib.sha1(header + source, usedforsecurity=False).hexdigest() != expected:
            raise ValueError("passport source mismatch: " + path)
    return json.loads(data)
