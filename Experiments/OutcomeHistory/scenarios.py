"""Join a verified local PlayerResume history to a trusted outcome catalog."""

import argparse
import json
from pathlib import Path
import subprocess

import export
from export import FOCUS, PLAYER, REPO, pilot
from history import SCHEMA, check, digest, encode


MEASURED = {"nodeDigest": pilot.NODE, "passportDigest": PLAYER + "passport.json", "planDigest": PLAYER + "pilot.py"}
INPUTS = {"mapDigest": "Examples/PlayerResume/scenarios.json", **MEASURED,
          "bindingsDigest": "Experiments/OutcomeGeneration/bindings.json",
          "contractsDigest": "Experiments/OutcomeGeneration/contracts.json"}


def explain(root, generator=None, *, spec_scenarios=None):
    check((generator is None) != (spec_scenarios is None), "expected one catalog tool")
    executable = generator if generator is not None else spec_scenarios
    tool = executable.resolve(strict=True)
    check(executable.is_absolute() and tool.is_file() and tool.stat().st_nlink == 1
          and root.resolve() not in tool.parents, "expected a trusted external tool")
    paths = [REPO / name for name in INPUTS.values()]
    command = [tool, "--explain", *paths]
    if spec_scenarios is not None:
        manifest = REPO / "Examples/PlayerResume/SpecScenarios.json"
        paths.append(manifest)
        command = [tool, "--outcome-catalog", manifest]
    check(all(p.resolve(strict=True) == p and root.resolve() not in p.parents for p in paths),
          "foreign catalog source")
    return subprocess.run(command, cwd=REPO, check=True,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=30).stdout


def checked_catalog(history, raw, plan):
    catalog = json.loads(raw, object_pairs_hook=pilot.unique_object)
    pins = history["provenance"]
    check(history["schema"] == SCHEMA and type(catalog["schemaVersion"]) is int and catalog["schemaVersion"] == 1
          and history["node"] == catalog["nodeID"] == pilot.CANDIDATE
          and history["passport_id"] == catalog["passportID"]
          and history["focus"]["criterion"] == catalog["criterion"] == pilot.POSITION,
          "foreign catalog")
    check(digest(encode(plan)) == pins["plan_sha256"]
          and digest(encode(plan["sources"])) == pins["sources_sha256"], "foreign plan")
    for field, path in INPUTS.items():
        value = pilot.digest(REPO / path)
        check(catalog[field] == "sha256:" + value, "different catalog input")
        if field in MEASURED:
            check(plan["sources"].get(path) == value, "different measured source")
    check(catalog["nodePath"] == pilot.NODE and catalog["passportPath"] == MEASURED["passportDigest"]
          and catalog["planPath"] == MEASURED["planDigest"]
          and catalog["nodeDigest"] == "sha256:" + pins["node_sha256"]
          and catalog["passportDigest"] == "sha256:" + pins["passport_sha256"], "different revision")
    mapping = pilot.read(REPO / INPUTS["mapDigest"])
    check(all(catalog[k] == mapping[k] for k in ("schemaVersion", "status", "gate")), "different scenario policy")
    contract, = (row for row in pilot.read(REPO / INPUTS["contractsDigest"]) if row["profile"] == "resume")
    check(catalog["namespace"] == "ResumePosition" and (catalog["host"], catalog["member"]) == ("Player", "resume")
          and all(catalog[k] == contract[k] for k in ("profile", "host", "member", "binding", "probe", "criterion")),
          "different resume profile")
    return catalog, mapping


def observations(history):
    events = history["activations"]
    for index, (event, (name, build, enabled, cases)) in enumerate(zip(events, pilot.matrix(), strict=True)):
        check(event["sequence"] == index and event["build"] == build and event["enabled"] is enabled
              and event["selected_scenario_id"] == FOCUS[name], "different activation")
        position, token = event["obligations"]
        check(position["criterion"] == pilot.POSITION and token["criterion"] == pilot.SILENT
              and not token["attempts"], "different obligations")
        for item, case in zip(position["attempts"], cases, strict=True):
            code = case["name"]
            check(item["scenario_id"] == code and item["selected"] is (code == FOCUS[name]),
                  "different case")
            yield dict(scenario_id=code, sequence=index, activation=event["id"], build=build,
                       criterion=pilot.POSITION, attempt=item["id"], operation=item["operation"],
                       journal_sha256=item["journal_sha256"], outcome=item["outcome"], effect=item["effect"])


def project(history, raw, plan):
    catalog, mapping = checked_catalog(history, raw, plan)
    criteria = {row["id"]: row["pointer"] for row in history["criteria"]}
    check(criteria[pilot.POSITION] == catalog["criterionPointer"], "different measurement address")
    attempts = list(observations(history))
    by_case = {item["scenario_id"]: item for item in attempts}
    check(len(by_case) == len(attempts), "ambiguous case")
    mapped = set()
    rows = []
    for scenario, declared in zip(catalog["scenarios"], mapping["scenarios"], strict=True):
        key = "ResumePosition.scenarios." + declared["id"].rsplit("-", 1)[-1].lower()
        check(scenario["key"] == key
              and all(scenario[k] == declared[k] for k in ("id", "acceptance", "cases", "criteria")),
              "different scenario declaration")
        codes = scenario["cases"]
        check(len(codes) == len(set(codes)) and set(scenario["criteria"]) <= criteria.keys()
              and all(by_case[code]["criterion"] in scenario["criteria"] for code in codes),
              "ambiguous case or criterion")
        mapped.update(codes)
        rows.append(dict(id=scenario["id"], key=key, acceptance=scenario["acceptance"],
                         criteria=scenario["criteria"], cases=codes, observations=[by_case[k] for k in codes]))
    return dict(schema="speclink.outcome_scenarios.v1", scope="local", trust="provider_reported",
                measured_inputs={INPUTS[k]: catalog[k] for k in MEASURED},
                catalog_inputs={path: catalog[k] for k, path in INPUTS.items() if k not in MEASURED},
                admission="not_evaluated", bdd_verdict="not_evaluated", history_sha256=digest(encode(history)),
                catalog_sha256=digest(raw), provenance=history["provenance"], node=history["node"],
                node_path=catalog["nodePath"], passport_id=history["passport_id"],
                criteria=history["criteria"], scenarios=rows,
                attempt_count=len(attempts), unmapped=[a for a in attempts if a["scenario_id"] not in mapped],
                unobserved_criteria=[key for key in criteria if not any(a["criterion"] == key for a in attempts)])


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--replay-sha256", required=True)
    tools = parser.add_mutually_exclusive_group(required=True)
    tools.add_argument("--generator", type=Path)
    tools.add_argument("--spec-scenarios", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        history = export.export(args.archive, args.revision, args.replay_sha256)
        raw = explain(args.archive, args.generator, spec_scenarios=args.spec_scenarios)
        data = encode(project(history, raw, pilot.read(args.archive / "plan.json")))
        export.write(args.archive, args.output, data)
        print(digest(data))
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError,
            IndexError, StopIteration, OverflowError, subprocess.SubprocessError):
        parser.error("Unavailable or inconsistent outcome history, catalog or destination")


if __name__ == "__main__":
    main()
