// These attributes appear only in the staged client.
@attached(peer, names: named(FlowDecision))
public macro TrialDecision() = #externalMacro(module: "FlowPeers", type: "AliasPeer")

@attached(peer, names: named(FlowInput))
public macro TrialConsumer() = #externalMacro(module: "FlowPeers", type: "AliasPeer")

@attached(peer, names: named(FlowOutput))
public macro TrialOutput() = #externalMacro(module: "FlowPeers", type: "AliasPeer")
