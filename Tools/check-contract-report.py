"""Check the M2 fixture against this attempt and isolated negative controls."""

import json
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from tempfile import TemporaryDirectory


def check(index, run, expectation):
    report = json.loads((run / "contracts.json").read_bytes())
    expected = "passed" if expectation == "full" else "no_result"
    if report["criteria"] != {"known-request": expected, "eligible-result": expected, "required-bindings": "passed"}:
        raise ValueError(f"Unexpected {expectation} contract findings")
    if len(report["findings"]) != 7 or any(row["status"] != expected for row in report["findings"]):
        raise ValueError("Expected all seven Swift Testing obligations")
    if expectation == "filtered":
        return

    with TemporaryDirectory(dir=run) as temp:
        scratch = Path(temp)
        cases = scratch / "control.xml"
        command = [index, "--route-contracts", run / "package.json", cases, run / "bindings"]
        module, selector = report["findings"][0]["test"].split(".")
        for mutation, wanted in (("wrong-module", "no_result"), ("wrong-name", "no_result"),
                                 ("duplicate", "ambiguous"), ("skipped", "skipped"), ("failure", "failed")):
            xml = ET.parse(run / "tests.xml")
            case = xml.find(f".//testcase[@classname='{module}'][@name='{selector}']")
            if mutation == "wrong-module":
                case.set("classname", "OtherTests")
            elif mutation == "wrong-name":
                case.set("name", selector.removesuffix("()"))
            elif mutation == "duplicate":
                xml.find(".//testsuite").append(case)
            else:
                ET.SubElement(case, mutation)
            xml.write(cases, encoding="utf-8")
            altered = json.loads(subprocess.check_output(command))
            if altered["findings"][0]["status"] != wanted or altered["criteria"]["known-request"] == "passed":
                raise ValueError(f"Unexpected outcome after {mutation}")

        cases.write_bytes((run / "tests.xml").read_bytes())
        probes = scratch / "bindings"
        shutil.copytree(run / "bindings", probes)
        command[-1] = probes
        def rejects(reason):
            result = subprocess.run(command, capture_output=True, text=True)
            if result.returncode != 1 or reason not in result.stderr:
                raise ValueError(f"Expected {reason} in {result.stderr}")

        rejects("swiftc rejection for requires")
        for key, replacement, reason in (("Contract.swift", b"// unrelated control\n", "Compiler control differs"),
                                         ("requires.exit", b"0\n", "Unexpected swiftc exit for requires"),
                                         ("Contract.log", b"error: no such module\n", "Control consumer failed")):
            (probes / key).write_bytes(replacement)
            rejects(reason)
            shutil.copyfile(run / "bindings" / key, probes / key)


if __name__ == "__main__":
    check(sys.argv[1], Path(sys.argv[2]), sys.argv[3])
