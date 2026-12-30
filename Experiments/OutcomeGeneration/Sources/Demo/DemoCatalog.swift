/// The in-package comparison driver only needs the projected identities.
package var demoCatalog: (sites: [String: String], gateDigest: String, videoDigest: String) {
    (["gate": GateBinding.perform.catalogDigest, "resume": ResumePosition.perform.catalogDigest],
     GateBinding.passportDigest, ResumePosition.passportDigest)
}
