"""Narrow observer for the two synthetic tasks at the pinned Supervisor revision."""

from dataclasses import asdict, dataclass


@dataclass(frozen=True)
class Task:
    id: str
    title: str
    goal: str

    @property
    def path(self):
        return f"specs/nodes/{self.id}.yaml"

    def yaml(self):
        return (
            f"id: {self.id}\nkind: spec\nstatus: outlined\n"
            f"title: {self.title}\nprompt: {self.goal}\n"
        )


RECEIPT = Task("SG-SPEC-9001", "Prepare a receipt", "List the returned items.")
SHIPMENT = Task("SG-SPEC-9002", "Prepare a shipment", "Print the destination label.")
START = "You are refining a specification node in SpecGraph."


def one(lines, prefix):
    matches = [line.removeprefix(prefix).strip() for line in lines if line.startswith(prefix)]
    if len(matches) != 1 or not matches[0]:
        raise ValueError(f"Missing or ambiguous field {prefix!r}")
    return matches[0]


def inspect_prompt(output, selected):
    """Read the emitted document separately from the selection announcements."""
    if output.splitlines().count(START) != 1 or output.count(START) != 1:
        raise ValueError("Expected one refinement prompt")
    header, body = output.split(START)
    headers = [
        one(header.splitlines(), "Selected spec node: ").split(" — ")[0],
        one(header.splitlines(), "Would execute prompt for: "),
    ]
    lines = body.strip().splitlines()
    sections = ["Goal:", "Allowed paths:", "Expected outputs:"]
    if [line for line in lines if line in sections] != sections:
        raise ValueError("Missing, reordered or repeated prompt sections")
    goal, paths, end = map(lines.index, sections)
    if (
        len(lines) < 2
        or not lines[0].startswith("Spec node ID: ")
        or not lines[1].startswith("Title: ")
    ):
        raise ValueError("Unexpected prompt identity block")
    path = "\n".join(lines[paths + 1 : end]).strip()
    if not path.startswith("- "):
        raise ValueError("Missing allowed path")
    actual = {
        "id": one(lines, "Spec node ID: "),
        "title": one(lines, "Title: "),
        "goal": "\n".join(lines[goal + 1 : paths]).strip(),
        "path": path.removeprefix("- "),
    }
    if not all(actual.values()):
        raise ValueError("Missing prompt content")
    expected = {**asdict(selected), "path": selected.path}
    differences = [field for field in expected if expected[field] != actual[field]]
    return {"headers": headers, "prompt": actual, "differences": differences}
