# Use only the synthetic observation's input, labels and context.
def run($id; $boundary; $keep):
  .runID = $id
  | .afterBoundary = $boundary
  | .cases[0].after = [.cases[0].before[] | select(.pointID as $p | $keep | index($p) != null)];

def arm($id; $scale; $gate; $representatives):
  {
    residualScale: $scale,
    controls: [{
      caseID: .cases[0].caseID,
      mode: "relief",
      planeDigest: ("sha256:" + ("d" * 64)),
      samplesDigest: ("sha256:" + ("e" * 64)),
      initializationDigest: ("sha256:" + ("f" * 64))
    }],
    immediate: run($id; "PlaneGate"; $gate),
    final: run($id; "ColorPlateaus"; $representatives)
  };

{
  baseline: arm("first"; 1; ["1", "2", "4", "5"]; ["1", "2"]),
  repeat: arm("second"; 1; ["4", "5", "2", "1"]; ["2", "1"]),
  variant: arm("relaxed"; 1.25; ["1", "2", "3", "4", "5", "6"]; ["2", "3", "5"])
}
