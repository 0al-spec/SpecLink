"""Exercise the TicketGate role declarations with the local SpecLink tools."""
import json
from pathlib import Path

from .fixture import (
    CONSUMES,
    FLOW,
    HERE,
    LABEL,
    PRODUCES,
    change,
    describe,
    digest,
    index,
    project,
    require,
    run,
    stage,
    test,
    variant,
    verify,
)


def exercise(app, tools, flags):
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    run(app, "swift", "build", *flags, "--product", "GateKit")
    executable = Path(run(app, "swift", "build", *flags, "--show-bin-path").strip()) / "GateKit"
    observed = run(app, executable)
    (app / "observations.txt").write_text(observed)
    require(observed.splitlines() == ["99 open [2, 2, 20] prepare 29", "100 closed [1, 1, 10] prepare 29",
                                      "101 closed [1, 1, 10] prepare 29"], "Ticket boundary changed")
    return observed


def controls(work, tools, flags, both):
    marked = (HERE / LABEL).read_text()
    plain = variant(())
    # Both alternatives are valid Swift with the same types. Rebind the inputs, not a stale catalog.
    for case, marker, declaration, changes, reason in (
        ("member", CONSUMES, "\nextension GateCommand { var alternate: Access { access } }\n",
         {"member": "alternate"}, "expected direct input"),
        ("symbol", PRODUCES, "\nfunc otherState(_ motion: GateMotion) -> GateState { resultingState(motion) }\n",
         {"symbol": "otherState"}, f"expected {LABEL}:otherState")
    ):
        app = stage(work / (case + "-plain"), plain + declaration, flags)
        project(app, tools, **changes)
        exercise(app, tools, flags)
        expected = "_value.`alternate`" if case == "member" else "= `otherState`"
        require(expected in (app / FLOW).read_text(), f"Lost {case} rebind")
        app = stage(work / (case + "-explicit"), variant((marker,)) + declaration, flags)
        project(app, tools, **changes)
        index(app, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
        print(f"{case}: plain ran, {marker} rejected rebind", flush=True)

    # After successful generation, capture and report must recheck the source before generic drift.
    baseline = (both / FLOW).read_bytes()
    for number, (before, after, reason) in enumerate((
        ("GateSpec.consumerRole", "OtherSpec.consumerRole", "expected GateSpec.consumerRole"),
        ("GateSpec.consumerRole", "GateSpec.decisionRole", "expected GateSpec.consumerRole"),
        ("GateSpec.outputRole", "GateSpec.consumerRole", "expected GateSpec.outputRole"),
        (r"\GateCommand.access", r"\Ticket.access", "expected direct input"),
        (CONSUMES, CONSUMES + "\n" + CONSUMES, "duplicate @Consumes"),
        (PRODUCES, PRODUCES + "\n" + PRODUCES, "duplicate @Produces"),
        (PRODUCES, PRODUCES + "\nfunc extra(_ motion: GateMotion) -> GateState { .closed }", f"expected {LABEL}:resultingState"),
    ), 1):
        app = stage(work / f"invalid-{number}", change(marked, before, after), flags)
        project(app, tools)
        index(app, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
        require(not (app / FLOW).exists(), "Generated a rejected adapter")
        (both / LABEL).write_text(change(marked, before, after))
        try:
            index(both, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
            index(both, tools, "--client-snapshot", reject=reason)
            index(both, tools, "--client-report", "bound/snapshot.json", "bound/tests.xml", reject=reason)
            require((both / FLOW).read_bytes() == baseline, "Changed flow after rejection")
        finally:
            (both / LABEL).write_text(marked)
        print("Rejected", reason, flush=True)

    qualified = marked.replace("@Consumes(", "@SpecLink.Consumes(").replace("@Produces(", "@SpecLink.Produces(")
    app = stage(work / "qualified", qualified, flags)
    project(app, tools)
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    run(app, "swift", "build", *flags, "--product", "GateKit")
    describe(app, flags)
    verify(app, json.loads(index(app, tools, "--client-snapshot")), (CONSUMES, PRODUCES))

    # The declarations still agree. Swift Testing independently detects the broken rule.
    changed = change(marked, "motion == .unlock ? .open : .closed", ".open")
    app = stage(work / "wrong-body", changed, flags)
    project(app, tools)
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    snapshot = test(app, tools, flags, "bound", "closesAtExpiry", "failed")
    verify(app, snapshot, (CONSUMES, PRODUCES))
    print("Wrong body: declarations resolved, closesAtExpiry failed", flush=True)


def check(work, flags, tools):
    work.mkdir(parents=True)
    baseline = None
    for name, markers in [("plain", ()), ("consumes", (CONSUMES,)), ("produces", (PRODUCES,)),
                          ("both", (CONSUMES, PRODUCES))]:
        print(name, flush=True)
        app = stage(work / name, variant(markers), flags)
        project(app, tools)
        observed = exercise(app, tools, flags)
        # The catalog embeds the revision, which changes when the markers change.
        adapter = (app / FLOW).read_bytes()
        pin = digest(app / "Catalog.json").encode()
        require(adapter.count(pin) == 1 and b'catalogDigest == "' + pin + b'"' in adapter, "Wrong adapter pin")
        comparison = (observed, adapter.replace(pin, b"CATALOG", 1))
        baseline = baseline or comparison
        require(comparison == baseline, "Different behavior or adapter in " + name)
        bound = test(app, tools, flags, "bound", "closesAtExpiry", "passed")
        filtered = test(app, tools, flags, "filtered", "opensBeforeExpiry", "no_result")
        require(bound == filtered, "Snapshot changed with selection")
        verify(app, bound, markers)
        print(observed, end="", flush=True)
    controls(work, tools, flags, app)
