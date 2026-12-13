# Original MessageUI Host and tool integration

This adds the MessageUI family to the original Apple tool, Host dispatcher, capability metadata and original NativeApp/canonical indexes. Native implementation and controller/session lifetime remain in the existing MessageUI leaf; there is no second mail transport, file store or presentation registry.

The pure SDK Host projection accepts only the three native operation identifiers and the original request schema. It checks UTF-8 wire size before allocation/parsing, binds the operation exactly, and reuses native request validation. Serialized paths, file handles, presentation permission and submission claims are rejected.

Passive capabilities call MessageUI's actual capability methods. The agent's prepare operations return an original NativeApp route with operationExecuted:false and submissionOccurred:false. A route carries request metadata only. Native presentation requires a current visible original session and an explicit user action; requested attachments are selected again there. The generic JSON Host deliberately cannot return/present a UIKit controller. Noninteractive consumers must not advertise automatic preparation. Actual sent/saved/cancelled/interrupted native receipts remain those of the native implementation; no route is a sending acknowledgment.

Composer controls have explicit from-message defaults. Subject replacement/clearing and mail HTML/plain selection only apply after an explicit choice. Absence remains absence. Result cards show actual native availability through the original UI component types and original EN/HE localization.

Verification:6 pure Host methods /15 planned executions;8 App integration methods /12 planned executions. New source grammar is distinct from Apple compilation and runtime. At authoring these new gates are NOT_RUN; native MessageUI21/42 was passed on dd527aa2 and is not a substitute for Host/App acceptance. No account setup, live composer presentation or recipient delivery has been verified.

Global catalog registration is a separate pending integration hunk while the original catalog's logical ownership is being confirmed in Asana1221159580097710. This source checkpoint does not claim the family is discoverable end to end before that hunk and the original App gate are accepted.
