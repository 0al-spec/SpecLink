"""Read the compiler's resolved references in this Swift 6.4 experiment. Fail closed on shape drift."""
import json
from pathlib import Path
import re
import subprocess


def require(ok, message):
    if not ok:
        raise ValueError(message)


def compiler(app, binary, cache):
    target = json.loads(subprocess.check_output(["swiftc", "-print-target-info"]))["target"]["unversionedTriple"]
    cmd = ["swiftc", "-parse-as-library", "-swift-version", "6", "-module-name", "ParcelKit",
           "-D", "DEBUG", "-D", "SWIFT_PACKAGE",
           "-target", target.replace("macosx", "macosx15.0"), "-I", binary, "-F", binary / "PackageFrameworks",
           "-module-cache-path", cache]
    for name in ("SpecLinkMacros", "DeclarationMacros"):
        cmd.extend(["-load-plugin-executable", f"{binary / name}#{name}"])
    return [*cmd, *sorted((app / "Sources/ParcelKit").glob("*.swift"))]


def inspect(app, swiftc, contract, evidence, mapping=None):
    # Always invoke the compiler on the current sources. No scans of old incremental logs.
    probe = subprocess.run([*swiftc, "-dump-ast", "-Xfrontend", "-dump-macro-expansions"], cwd=app,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if probe.returncode:
        raise ValueError("Swift failed to resolve the client\n" + probe.stdout[-1500:])
    tree = probe.stdout
    # Indentation delimits one Swift 6.4 dump node. Match the complete node, including its kind.
    def subtree(node, marker, tree=tree):
        items = [m for m in re.finditer(r"^( *)\(" + node + r" .*", tree, re.MULTILINE) if marker in m[0]]
        require(len(items) == 1, "Expected one typed " + marker)
        root, = items
        end = re.compile(r"^ {0," + str(len(root[1])) + r"}\S", re.MULTILINE).search(tree, root.end())
        require(end, "Unterminated node for " + marker)
        return tree[root.start():end.start()]

    body = subtree("processed_init=call_expr", 'type="ObservedFlow<')
    require("@__swiftmacro_" in body.splitlines()[0] and "DeclaredObject" in body.splitlines()[0],
            "Expected the owner peer expansion")
    types = body.split("ObservedFlow<", 1)[1].split(">", 1)[0].split(", ")
    require(len(types) == 6, "Unexpected compiler type list")
    _, constructor, generated = body.partition('(argument label="decision"')
    args, invoke, invocation = generated.partition('(argument label="invoke"')
    require(constructor and invoke, "Missing attached observation")

    def refs(text):
        return re.findall(r'\bdecl="ParcelKit\.\(file\)\.([^"@]+)@([^"]+\.swift):\d+:\d+"', text)

    actual = [(symbol, str(Path(path).relative_to(app))) for symbol, path in refs(args)]
    roles = [contract["client"][name]["anchor"] for name in ("decision", "consumer", "output")]
    expected = [(role["symbol"], role["path"]) for role in roles]
    binding = json.loads((mapping or app / "mapping.json").read_bytes())["client"]["bind"]
    folder = "Sources/ParcelKit/"
    member = types[3] + "." + binding["inputMember"]
    pinned = [(symbol, folder + "Catalog.generated.swift") for symbol in
              (contract["namespace"] + "." + role for role in ("decisionRole", "consumerRole", "outputRole"))]
    wanted = [expected[0], ("Binding extension.callAsFunction", folder + "Label.swift"),
              *expected[1:], (member, roles[1]["path"])]
    linked = [*wanted, ("Roles.init(_:_:_:)", folder + "Observation.swift"), *pinned]
    require(actual == linked, f"Resolved roles differ: {actual} vs {linked}")

    # Swift 6.4 prints original and processed recording initializers in this closure.
    names = [s.split(" [with ")[0].split("@")[0] for s in re.findall(r'\bdecl="([^"]+)"', invocation)
             if ".pattern binding initializer." not in s]
    role = "ParcelKit.(file).ObservedFlow."
    runtime = "SpecLinkRuntime.(file)."
    def raw(typ):
        return f"ParcelKit.(file).{typ}.rawValue"
    record = [role + "record(_:make:)", runtime + "DecisionRecording.init(operationID:decision:input:output:offer:dropped:)",
              raw(types[1]), raw(types[1]), raw(types[5])]
    route = [role + "input", *record, *record, runtime + "DecisionFlow extension.observe(_:decide:bind:consume:)",
             role + "decision", role + "bind", role + "output", role + "consumer"]
    require(names == route and invocation.count("(keypath_application_expr") == 2,
            f"Unexpected invocation: {names}")

    # This fixture authors exactly one reader on Binding. Verify the actual property and its use.
    port = binding["port"]
    declaration = f'"{port["name"]}" interface_type="any {port["interface"]}"'
    owner = subtree("struct_decl", '] "Binding" ')
    fields = [line for line in owner.splitlines() if "(var_decl " in line and "readImpl=stored" in line]
    require(len(fields) == 1 and declaration in fields[0] and "DeclaredObject" in fields[0], "Wrong binding port")
    method = subtree("func_decl", '] "callAsFunction(_:)" interface_type="(Binding) ->')
    lookup = subtree("processed_init=try_expr", "Label.swift:", method)
    load, using, arguments = lookup.partition('(argument label="using"')
    require(using and 'decl="ParcelKit.(file).loadTemplate(_:using:)@' in load and
            f'decl="ParcelKit.(file).Binding.{port["name"]}@@__swiftmacro_' in arguments.splitlines()[1],
            "Unresolved binding port")

    expansions = re.findall(r"^let dispatch = ObservedFlow\(decision:.*?^\}$", tree, re.MULTILINE | re.DOTALL)
    require(len(set(expansions)) == 1 and "DecisionFlow.observe(" in expansions[0]
            and "DecisionRecording(" in expansions[0], "Missing or ambiguous expansion")
    if evidence:
        evidence.mkdir(exist_ok=True)
        stored = "let " + port["name"] + ": any " + port["interface"]
        require(stored in tree.splitlines(), "Missing generated read port")
        (evidence / "expansion.swift").write_text(stored + "\n\n" + expansions[0] + "\n")
        payload = {"inference": types, "declarations": actual, "invoke": names,
                   "port": port, "contract": roles, "member": member}
        (evidence / "resolved.json").write_text(json.dumps(payload, indent=2) + "\n")
