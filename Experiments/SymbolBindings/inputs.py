"""Bounded, local inputs. Never follow paths outside the operator's client."""

import hashlib
import json
from pathlib import Path
import re
import stat


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def version(value, *allowed):
    return type(value) is int and value in allowed


def one(items, reason):
    matches = list(items)
    check(len(matches) == 1, reason)
    return matches[0]


def label(value):
    check(type(value) is str and re.fullmatch(r"[A-Za-z_][A-Za-z_0-9.-]{0,95}", value), "label")
    return value


def digest(data):
    return hashlib.sha256(data).hexdigest()


def blob(path, limit=1024**2):
    check(path.resolve(strict=True) == path.absolute() and stat.S_ISREG(path.stat().st_mode),
          "expected a regular file")
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    check(0 < len(data) <= limit, "input size")
    return data


def decode(data):
    def unique(pairs):
        result = dict(pairs)
        check(len(pairs) == len(result), "duplicate field")
        return result

    def invalid(_):
        raise ValueError("non-finite number")

    return json.loads(data.decode("utf-8"), object_pairs_hook=unique, parse_constant=invalid)


class Client:
    def __init__(self, root):
        self.root = Path(root).resolve(strict=True)
        self.pins = {}

    def path(self, name):
        check(type(name) is str and len(name) <= 256
              and all(re.fullmatch(r"[A-Za-z0-9_.-]+", part) and part not in (".", "..")
                      for part in name.split("/")), "invalid relative path")
        return self.root / name

    def read(self, name):
        data = blob(self.path(name))
        pin = "sha256:" + digest(data)
        check(self.pins.setdefault(name, pin) == pin, "changed input")
        return data

    def json(self, name):
        return decode(self.read(name))

    def pin(self, name):
        if name not in self.pins:
            self.read(name)
        return self.pins[name]
