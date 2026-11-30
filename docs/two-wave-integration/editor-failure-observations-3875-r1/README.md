# Editor failure observations: source and compiler proof

This proof applies to the planned source tree 6942c7baf7c0aa64e6fbf6dc6474b4cf00c243cc on parent 3875b0ebffcece8c8b64a2269e3b9ab29d6269e0. The only source change is AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift. The candidate already contains the exact published 6f Home helper, plus failure-only evidence around the existing Files, Expo checkpoint and conflict Home boundaries. All 52 original test bodies and original guards remain.

The original whole52 compiler ran once under root release 82b8694a0a5e1ab37883d74febc02f40b54158e6ee2027f925e0dfa52436ce0a. It passed in 2.2548532080254517 seconds on local Xcode27.0/SDK27.0 with seven unchanged inputs, empty stdout/stderr and no remaining source process. This is not native Editor acceptance or hosted27.2 compilation. The original failure evidence remains intact.

candidate-packet.tar.gz contains exactly the frozen23 candidate payloads plus its manifest. compiler-terminal-packet.tar.gz contains exactly the frozen51 terminal payloads plus its manifest, including the first read-only collection stop. Both archives contain lossless original bytes and modes. The source commit and proof-only child are to be created only from the reviewed immutable file map; no ref was queried or changed during this preparation.
