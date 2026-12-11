# Published admission checkpoint with separate remote readback

The single root-owned operation job_2ac07646b503 fast-forwarded the isolated branch to78c02c977cd34a7534c4a750001648684dc178f5 and updated draft PR48. Both writes returned success. The wrapper then failed its head assertion because the immediate PATCH response still reported the preceding acf2bfb8 head. That original failed notification and raw response are retained unchanged.

A separate read-only GET and git remote-ref observation at18:18:27.549681UTC confirmed exact78c02, the open draft state and unchanged App160baseb597867b. The description matches SHA-256c920d9145ce7f7131a7de7a4330d8a48fd457e248754b4884dd6e4eb507e7608. No second push or PATCH was made to obtain that confirmation. This is a publication readback, not CI or product acceptance. The public branch contains source/text/metadata plus the small owned wheel fixture; private native binaries and third-party package payloads were not published.
