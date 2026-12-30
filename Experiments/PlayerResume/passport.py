"""Check the pinned PlayerResume draft and its source files without requiring Git history."""
import hashlib
import json


# Pin the complete draft, including its criterion, test and probe bindings.
PASSPORT_SHA256 = "429a0c4c6541c45b2068104976ea39acd244035bedd4d909660bf7e0573ea289"
ENTRY_SOURCE = "Experiments/PlayerResume/Sources/PlayerResume/Entry.swift"
ENTRY_SHA256 = "2d931ce03e2b92d432de502321489355615dd624ef3d7354f49efe54bf3f913f"

# Read-only compatibility for the 0.1.0 archives, including the original draft.
LEGACY_PASSPORT_SHA256 = "81c43cf5640d7618acbee010b0e1beb086629c3ec094619bd23beeef3f598ce1"
LEGACY_ENTRY_SHA256 = "5169bde6f7e3cd93cabbac2434a9e2834c8c85cf863fa4ffe417a1bd31fd6c21"

# Git blob IDs of the Swift anchors at the pinned source commit.
SOURCE_BLOBS = {
    "Experiments/PlayerResume/Sources/PlayerResume/Entry.swift": "47d03cbfd10fdc3b6eb9dcf2ea963af687126f34",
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
