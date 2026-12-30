"""Exercise the host generator on disposable inputs. Re-pin mutations that target the semantic checks."""
import hashlib
import json
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent


def check(generator: Path, work: Path) -> int:
    config = HERE / "bindings.json"
    gate, player = (HERE.parent / name / "passport.json" for name in ("TicketGate", "PlayerResume"))
    original = json.loads(config.read_bytes())
    files = [work / name for name in ("bindings.json", "gate.json", "resume.json")]
    baseline = [source.read_bytes() for source in (config, gate, player)]
    rejected = 0

    def generate(label, inputs, *, reject=False):
        for path, data in zip(files, inputs, strict=True):
            path.write_bytes(data)
        out = work / (label + ".swift")
        result = subprocess.run([generator, *files, out], capture_output=True, text=True, timeout=30)
        if reject:
            if result.returncode <= 0 or out.exists() or not result.stderr.strip():
                raise ValueError(f"{label}: expected refusal with a diagnostic and no generated code")
        elif result.returncode or not out.is_file() or not out.stat().st_size:
            raise ValueError(f"{label}: generator failed on the baseline: {result.stderr[-500:]}")

    generate("baseline", baseline)
    rendered = (work / "baseline.swift").read_text()
    if rendered.count("public let Admit = AdmitAction(") != 1 or rendered.count("extension AdmitAction {") != 1:
        raise ValueError("baseline: expected one public Admit callable")
    for row in original:
        invocation = f'{row["owner"]}(PerformDependencies(device: device))(request)'
        if rendered.count(invocation) != 1:
            raise ValueError(f'{row["profile"]}: generated command missing or repeated')

    for label, index, changes in (
        ("old-digest", 0, {"passportDigest": "sha256:" + "0" * 64}),
        ("decision", 0, {"probe": "demo.gate.choose"}),
        ("controller", 0, {"probe": "demo.gate.drive"}),
        ("foreign-passport", 0, {"passportDigest": original[1]["passportDigest"]}),
        ("play-argument", 1, {"probe": "play"}),
        ("foreign-criterion", 1, {"criterion": original[0]["criterion"]}),
        ("silent-criterion", 1, {"criterion": "player.resume.handles-expired-token"}),
        ("foreign-binding", 0, {"binding": original[1]["binding"]}),
        ("repeated-profile", 1, {"profile": "gate"}),
        ("injected-site", 0, {"owner": "Gate {}\nimport Darwin"}),
        ("reserved-type", 0, {"device": "Self"}),
        ("aliased-type", 1, {"device": original[0]["device"]}),
        ("name-shadows-site", 1, {"owner": "GateBinding"}),
        ("namespace-field", 0, {"namespace": "Injected"}),
        ("non-ascii-type", 0, {"owner": "TícketGate"}),
        ("title-prefix", 0, {"owner": "badName"}),
        ("trailing-newline", 0, {"owner": "Gate\n"}),
        ("external-path", 1, {"path": "../passport.json"}),
        ("old-admit-owner", 0, {"owner": "Admit"}),
        ("unreviewed-command", 0, {"owner": "AlternateCommand"}),
        ("unreviewed-provider", 0, {"device": "CompatibleTicketDevice"}),
        ("resume-owner-substitution", 1, {"owner": "UnreviewedPlayer"}),
        ("resume-device-substitution", 1, {"device": "OtherDisplay"}),
        ("entry-alias", 0, {"owner": "AdmitAction"}),
        ("device-entry-alias", 0, {"device": "AdmitReport"}),
        ("missing-opt-in", 0, None),
        ("disabled-export", 0, {"exportAdmit": False}),
        ("numeric-export", 0, {"exportAdmit": 1}),
        ("string-export", 0, {"exportAdmit": "true"}),
        ("arbitrary-entry-name", 0, {"export": "Permit"}),
        ("second-export", 1, {"exportAdmit": True}),
        ("null-export", 1, {"exportAdmit": None}),
        ("false-export", 1, {"exportAdmit": False}),
        ("foreign-profile", 0, {"profile": "public"}),
    ):
        rows = [dict(row) for row in original]
        if changes is None:
            del rows[index]["exportAdmit"]
        else:
            rows[index].update(changes)
        generate(label, [json.dumps(rows).encode(), *baseline[1:]], reject=True)
        rejected += 1

    repeated = baseline[0].replace(b'"profile":', b'"pr\\u006ffile":"gate", "profile":', 1)
    generate("duplicate-key", [repeated, *baseline[1:]], reject=True)
    rejected += 1

    # Matching hashes alone cannot authorize the other profile's boundary.
    swapped = [
        dict(original[1], profile="gate", owner=original[0]["owner"], device=original[0]["device"], exportAdmit=True),
        dict(original[0], profile="resume", owner=original[1]["owner"], device=original[1]["device"]),
    ]
    del swapped[1]["exportAdmit"]
    generate("crossed-inputs", [json.dumps(swapped).encode(), baseline[2], baseline[1]], reject=True)
    rejected += 1

    # Preserve the valid passport and adapter pairs, then exchange just their profiles.
    swapped = [dict(original[1], profile="gate", exportAdmit=True), dict(original[0], profile="resume")]
    del swapped[1]["exportAdmit"]
    generate("swapped-profiles", [json.dumps(swapped).encode(), baseline[2], baseline[1]], reject=True)
    rejected += 1

    def reject_passport(label, document, rows):
        data = json.dumps(document).encode()
        rows[1]["passportDigest"] = "sha256:" + hashlib.sha256(data).hexdigest()
        generate(label, [json.dumps(rows).encode(), baseline[1], data], reject=True)

    # Rename a real binding on both sides to isolate naming checks from lookup and digest failures.
    for name, identifier in (
        ("dot", "resume.position"), ("empty", "resume--position"), ("uppercase", "Resume-position"),
        ("prefix", "-resume-position"), ("suffix", "resume-position-"), ("digit", "resume-1position"),
        ("reserved", "self"), ("collision", original[0]["binding"]), ("type-collision", "video-device"),
    ):
        doc = json.loads(baseline[2])
        doc["spec"]["implementation"]["bindings"][0]["id"] = identifier
        reject_passport(name, doc, [original[0], dict(original[1], binding=identifier)])
        rejected += 1

    def first_frame(spec):
        return next(item for item in spec["evidence"]["probes"] if item["id"] == original[1]["probe"])

    def swap_role(spec):
        record = next(item for item in spec["implementation"]["elements"] if item["role"] == "recorder")
        record["role"] = "consumer"

    for label, change in (
        ("invalid-schema", lambda doc: doc.pop("privacy")),
        ("duplicate-probe", lambda doc: doc["evidence"]["probes"].append(first_frame(doc))),
        ("lost-recorder", lambda doc: first_frame(doc).update(element_ids=["present"])),
        ("optional", lambda doc: first_frame(doc).update(required=False)),
        ("level-promotion", lambda doc: first_frame(doc).update(level="L8")),
        ("recorder-as-input", swap_role),
        ("foreign-event", lambda doc: first_frame(doc).update(event="player.play.received")),
        ("wire-alias", lambda doc: first_frame(doc).update(element_ids=["present"], elementIds=["present", "record"])),
        ("required-alias", lambda doc: doc["evidence"].update(required_level="L7", requiredLevel="L8")),
    ):
        document = json.loads(baseline[2])
        change(document["spec"])
        reject_passport(label, document, [original[0], dict(original[1])])
        rejected += 1
    return rejected
