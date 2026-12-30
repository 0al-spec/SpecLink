"""Independent expectations and detached substitutions for a retained PlayerResume run."""
from passport import ENTRY_SHA256, ENTRY_SOURCE, LEGACY_ENTRY_SHA256, PASSPORT_SHA256
from pilot import DRAFT, DRAFT_REVISION, POSITION, SILENT, checker_digest, matches, read, replay, require


# Expected time, actual play entry, first presentation, outcome. All times in ms.
CASES = {
    "reference": (42000, 42000, 42000, "met"),
    "recovery": (42000, 0, 42000, "met"),
    "recovery-17": (42000, 0, 42000, "met"),
    "cold": (42000, 0, 0, "violated"),
    "known-ten": (10000, 10000, 10000, "met"),
    "wrong-source": (10000, 42000, 42000, "violated"),
    "wrong-video": (42000, 42000, 42000, "violated"),
    "known-zero": (0, 0, 0, "met"),
    "unknown-time": (42000, 42000, 42000, "met"),
    "other-video": (42000, 42000, 42000, "met"),
    "new-session": (42000, 42000, 42000, "met"),
    "other-api": (17000, 17000, 17000, "met"),
    "plus-limit": (42000, 42000, 42500, "met"),
    "plus-outside": (42000, 42000, 42600, "violated"),
    "minus-limit": (42000, 42000, 41500, "met"),
    "minus-outside": (42000, 42000, 41400, "violated"),
    "flag-off": (42000, None, None, "unavailable"),
    "regression": (42000, 42000, 0, "violated"),
    "no-witness": (42000, 42000, None, "unknown"),
    "restored": (42000, 42000, 42000, "met"),
}


def check_matrix(report):
    require((report["authority"], report["admission"]) == ("provider_reported", "not_evaluated"),
            "unexpected authority")
    initial, disabled, enabled, rollback = report["history"]
    require(len({item["id"] for item in report["history"]}) == 4 and
            initial["artifact"] == rollback["artifact"] != enabled["artifact"] == disabled["artifact"]
            and report["current"]["id"] == rollback["id"], "activation history")
    rows = {}
    for activation in report["history"]:
        obligations = activation["obligations"]
        silent = obligations[SILENT]
        require(silent["tests"] == silent["attempts"] == [] and silent["outcome"] == "unobserved"
                and silent["gap"] == "no_observations", "token evidence invented")
        for row in obligations[POSITION]["attempts"]:
            rows[row["name"]] = row
    require(list(rows) == list(CASES), "unexpected case coverage")
    remembered = {"recovery", "recovery-17", "known-ten", "known-zero", "wrong-source"}
    for name, (target, argument, first, outcome) in CASES.items():
        row = rows[name]
        expected = dict(ms=target, source="player" if name in remembered else "api")
        require((row["expected"], row.get("playMS"), row["effect"], row["outcome"]) ==
                (expected, argument, first, outcome), f"{name}: unexpected playback")
        if argument is None:
            require(not row["entry"] and not row["executed"] and row["gap"] == "disabled", name)
            continue
        require(row["entry"] and row["executed"] and row["returned"], name + ": play incomplete")
        choice = dict(source=row["source"], ms=row["decisionMS"])
        require(choice == (dict(source="api", ms=42000) if name == "wrong-source" else expected),
                name + ": decision")
        if first is not None:
            require(row["effectMedia"] == ("clip-b" if name == "wrong-video" else row["media"]),
                    name + ": video")
    require(rows["wrong-source"]["gap"] == "wrong_decision" and rows["wrong-video"]["gap"] == "wrong_video",
            "wrong first contradiction")
    require(rows["regression"]["laterMS"] == rows["no-witness"]["laterMS"] == 42000 and
            rows["no-witness"]["gap"] == "first_frame_unobserved", "later frame replaced first")
    require(rows["other-video"]["session"] != rows["new-session"]["session"], "session reused")
    require(rows["reference"]["operation"] != rows["restored"]["operation"], "rollback reused A")
    for value in (41499, 42501, 10000):
        require(not matches(42000, value), f"unexpected comparator acceptance at {value}")


def check(directory, report):
    check_matrix(report)
    rejected = {}

    # Substitute a single decoded projection after the seal check. The archive stays read-only.
    def reject(name, relative, replacement, reason):
        def reader(path):
            return replacement if path == directory / relative else read(path)

        try:
            replay(directory, reader=reader)
        except ValueError as error:
            require(reason in str(error), f"{name}: unexpected rejection: {error}")
            rejected[name] = str(error)
            return
        raise ValueError(f"{name}: accepted inconsistent evidence")

    a = read(directory / "initial/reference.json")
    b = read(directory / "enabled/regression.json")
    lost = read(directory / "enabled/no-witness.json")
    restored = read(directory / "rollback/restored.json")
    reject("A for B", "enabled/regression.json", a, "scope mismatch")
    reject("B for A", "initial/reference.json", b, "scope mismatch")
    reject("old A on rollback", "rollback/restored.json", a, "scope mismatch")
    reject("old A activation only", "rollback/restored.json", dict(restored, activation=a["activation"]),
           "scope mismatch: activation")
    reject("foreign build only", "enabled/regression.json", dict(b, build=a["build"]), "scope mismatch: build")
    reject("old activation", "rollback/activation.json", read(directory / "initial/activation.json"),
           "activation mismatch")
    reject("stale channel", "active.json", read(directory / "enabled/activation.json"), "current channel")
    build = read(directory / "B/build.json")
    reject("foreign installation", "B/build.json", dict(build, installed=report["builds"]["A"]["artifact"]),
           "shipping mismatch")
    reject("foreign session", "rollback/restored.json", dict(restored, session=a["session"]), "reused ID")
    reject("foreign operation", "enabled/regression.json", dict(b, operation=a["operation"]), "reused ID")
    reject("foreign B frame", "enabled/no-witness.json",
           dict(lost, frame=dict(b["later"], slot="first")), "frame scope")
    reject("later as missing first", "enabled/no-witness.json", dict(lost, frame=lost["later"]), "frame scope")
    reject("foreign first", "rollback/restored.json", dict(restored, frame=a["frame"]), "frame scope")
    reject("input code", "initial/reference.json",
           dict(a, samples=[a["samples"][0], dict(a["samples"][1], code=0), a["samples"][2]]),
           "entry mismatch")
    reject("broken link", "initial/reference.json",
           dict(a, samples=[*a["samples"][:2], dict(a["samples"][2], after=a["samples"][0]["event"])]),
           "broken flow link")
    reject("media marker", "initial/reference.json",
           dict(a, frame=dict(a["frame"], marker=read(directory / "initial/wrong-video.json")["frame"]["marker"])),
           "foreign marker")
    reject("time marker", "initial/reference.json",
           dict(a, frame=dict(a["frame"], marker=b["frame"]["marker"])), "decoded time")
    reject("unconfirmed display", "initial/reference.json",
           dict(a, frame=dict(a["frame"], presentedTime=0)), "not presented")
    reject("skip count", "initial/reference.json",
           dict(a, frame=dict(a["frame"], droppedBeforePresentation=-1)), "invalid skip count")
    plan = read(directory / "plan.json")
    other_entry = LEGACY_ENTRY_SHA256 if plan["passport"] == PASSPORT_SHA256 else ENTRY_SHA256
    reject("foreign Entry.swift", "plan.json", dict(plan, sources={**plan["sources"], ENTRY_SOURCE: other_entry}),
           "passport and Entry.swift revision mismatch")
    manifest = {**plan["sources"], "Experiments/PlayerResume/passport.json": "0" * 64}
    reject("foreign passport source", "plan.json", dict(plan, sources=manifest), "passport revision")
    if "format" in report:
        reject("canonical as draft", "plan.json", {k: v for k, v in plan.items() if k != "format"},
               "draft mixed")
        reject("draft as canonical", "plan.json", dict(plan, node=DRAFT, candidate=DRAFT_REVISION),
               "expected canonical")
        shipped = [info["artifact"] for info in report["builds"].values()]
        for label in (*report["builds"], "empty"):
            payload = b"" if label == "empty" else (directory / label / "PlayerResume").read_bytes()
            try:
                checker_digest(payload, shipped)
            except ValueError as error:
                require(str(error) == ("ResumeOutcome: empty checker" if label == "empty" else
                                       "ResumeOutcome: checker equals shipped artifact"), "unexpected checker rejection")
                rejected[f"{label} as ResumeOutcome"] = str(error)
            else:
                raise ValueError(f"accepted {label} as ResumeOutcome")
        record = read(directory / "outcomes.json")
        rows = record["attempts"]
        first, second = rows[:2]
        for name, replacements, reason in (
            ("foreign", [dict(first, attempt=a["operation"]), *rows[1:]], "foreign or reordered"),
            ("foreign operation", [dict(first, operation=second["operation"]), *rows[1:]], "foreign operation"),
            ("missing", rows[:-1], "incomplete batch"),
            ("repeated", [first, first, *rows[2:]], "foreign or reordered"),
            ("swapped", [second, first, *rows[2:]], "foreign or reordered"),
            ("substituted", [dict(first, outcome="violated"), *rows[1:]], "verdict mismatch"),
            ("wrong activation", [dict(first, activation=b["activation"]), *rows[1:]], "evidence scope"),
            ("wrong artifact", [dict(first, artifact=build["artifact"]), *rows[1:]], "evidence scope"),
            ("wrong journal", [dict(first, journal=second["journal"]), *rows[1:]], "evidence scope"),
        ):
            reject("ResumeOutcome " + name, "outcomes.json", dict(record, attempts=replacements), reason)
        for key in ("plan", "checker"):
            reject("ResumeOutcome " + key, "outcomes.json", dict(record, **{key: "0" * 64}), "evidence scope")
    require(replay(directory) == report, "replay changed findings")
    return dict(run=report["run"], cases=len(CASES), comparator="passed", rejected=rejected, replay="identical")
