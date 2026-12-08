# Lower19 packaging03 source proposal

This is source-only preparation after the actual packaging02 build preserved in commit42ceb3fa. No source has been staged to the Mac, and no new generation, build, signing, simulator, installation or test phase is admitted by this package. Both controller phase authorization flags are false. The original15methods /19expanded cases remain NOT_RUN.

## Narrow original changes

The private host YAML changes only the existing framework dependency's codeSign value fromfalse totrue, and adds SKIP_COPYING_TEST_FRAMEWORKS:"NO" to HanlinRichStateHost's own settings. The test target and global settings remain structurally unchanged. The original resource helper retains its single-parent confinement assertion and changes only the allowed output namespace from xcode-runtime-packaging02 to03.

The original runner's only code delta is the corresponding namespace and immutable binding filename. Reversing those literals returns the full reviewed7d4179 runner byte-for-byte. The original owned-worker observer changes only its exact permitted signing-products prefix; reversing it returns a843d1b5 byte-for-byte. Four remaining helpers are unchanged. No new runner, signing helper, parser, dependency source, library-copy script, test body or assertion is introduced.

All159 original Git inputs were compared against7e906e280cf60ff4ddb4121aca8b480706fa3727 with zero mismatches. The fixture still has175payloads and145original Swift inputs. Exactly two fixture payloads change: the host YAML and the confined resource helper. The original source manifest and whole15method/19case test file are byte-exact. The staging packet contains184files and1,801,444payload bytes; it exists only on GCP.

## Evidence for the test-support setting

Packaging02's actual raw native log eb6a2c13 shows the host's SKIP_COPYING_TEST_FRAMEWORKS=YES and DEPLOYMENT_LOCATION=NO. Its generated descriptor still declares IsAppHostedTestBundle=true and an injection-library path. File absence in that build is not an executed test failure.

The original public Swift Build repository at commit780625808918e4384ed16ea091954dd2364d5397 supplies a concrete source mechanism. XCTestHostTaskProducer maps hosted test targets and creates the original copy tasks when the skip flag and deployment-location flag are false. Its library list includes libXCTestBundleInject.dylib for an application test host. The original task-construction test explicitly opts into copying with SKIP_COPYING_TEST_FRAMEWORKS=NO, noting the changed default. ProductPlan maps TEST_HOST to the producer's executable product. Three full original source files are retained with their original license headers, exact URLs, commit, Git blob SHA1 and SHA256; this is evidence only, not a dependency incorporated into the app.

The public source commit is not claimed byte-identical to the installed Xcode27.2 build service. The cited construction test is macOS; it does not qualify iOS execution. The proposal asks the original installed Xcode to prepare its supported closure itself. It neither copies a guessed Apple library nor assumes test-without-building will repair an incomplete product.

EXPECTED-XCTEST-SUPPORT.json lists the source-derived framework and library candidates, conditional SwiftTesting components and platform-extension uncertainty. It is not an installed-file inventory or an exhaustive claim about the future output. Actual native acceptance must inspect Xcode's copy steps, selected support-file identities, nested signatures, generated descriptor and loader closure.

## Preserved controls and separate acceptance

The original30-second generation and180-second build limits, jobs2, absolute own2GiB cap, OS4GiB disk margin, minimum available-page estimate2.5GiB, own RSS2GiB, swap/pressure guards, paired observations, postflight, ownership/deadline guardian and source/product fences remain unchanged. The minimum peer floor remains the preceding source configuration's2GiB, with fresh actual owner reconciliation required before any admission. No currently active allocation is asserted here.

The original unsigned40products, failedpackaging01, signedpackaging02's42products, raw evidence, copied57products,80header inputs and source framework8358 remain immutable. A future CodeSignOnCopy may change the embedded copy's signature bytes and therefore its whole-file SHA; the source framework must remain8358, while the actual signed output will receive its own recorded identity before any lifecycle gate.

A future build must consume its own successful generation RESULT, runUUID, strict closure and three exact generated files. The old46c generation receipt is not reused for the changed YAML. Current acceptedGeneration fields are deliberately empty. The proposed native sequence is stage/generate review, then build admission, then actual product acceptance; device/test lifecycle remains a separate later decision. No old classifier, observer or guard suites were replayed for the reversible namespace delta.
