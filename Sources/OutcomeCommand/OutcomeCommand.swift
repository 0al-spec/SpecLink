import Foundation

/// Shared by the build tool and the offline scenario reader. Both parse the same
/// command for a reviewed binding, even before SwiftPM has created build outputs.
public enum OutcomeCommand {
    public static func namespace(for binding: String) -> String? {
        guard binding.range(of: #"^[a-z][a-z0-9]*(?:-[a-z][a-z0-9]*)*\z"#,
                            options: .regularExpression) != nil else { return nil }
        return binding.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    public static func site(namespace: String) -> String { "\(namespace).perform" }

    public static func annotation(namespace: String) -> String { "@SpecObject(\(site(namespace: namespace)))" }

    public static func forwarded(namespace: String, owner: String, device: String) -> String {
        let annotation = annotation(namespace: namespace)
        return """
        \(annotation)
        struct \(owner) {
            @MainActor
            func callAsFunction(_ request: \(device).Request) throws -> \(device).Reply {
                try deps.device.perform(request)
            }
        }
        """
    }
}
