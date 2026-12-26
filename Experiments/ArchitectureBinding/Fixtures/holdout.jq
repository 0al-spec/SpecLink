# Synthetic direct references for a policy control. Never relabel a measured run.
reduce ["baseline", "repeat", "variant"][] as $arm (.;
  (.[$arm].immediate, .[$arm].final) |= (
    .split = "holdout"
    | .cases[0] += {origin:"direct", operation:$arm, invocation:"fixture"}
  )
)
