# Workspace, message presentation and SDK changes after 149201

This change set responds to the sidebar and chat screenshots reported on
2026-11-28. Native acceptance, store-upgrade and distribution evidence are
recorded separately; implementation notes do not claim those gates passed.

## Workspace and navigation

- Compact sidebar presentation follows the current RTL/LTR direction.
- Wide iPad layouts retain the original native split view.
- The root Chats/Library tab strip is removed. The sidebar profile menu opens
  Library and the original related destinations; a separate gear opens Settings.
- Compact and wide sidebars use the same profile control, with fewer header actions.
- Settings and Library use full-screen destinations and preserve the mounted chat.
- The compact reveal's actual scene container uses the available vertical bounds.
  There is no additional background-paint layer concealing a retained tab inset.
- The follow-latest control belongs to the chat detail viewport, with physical
  anchor coordinates independent of interface direction.
- Temporary chats survive a covering destination. Actual departure still discards
  the temporary conversation and its cached draft.

## Messages and search

Known returned sources at the end of completed quotations and list items render
as native citations. Streaming normalization keeps its existing conservative
boundary. Native paragraph flow follows the interface direction while retaining
text identity, selection, links and rich blocks.

Search metadata uses the real execution ID. Final resource snapshots no longer
create another search activity. Separate real executions remain separate, even
when their query text matches. Search rows use the search symbol and source rows
share the original bounded favicon loading component.

In older conversations, repeated search entries may remain when the saved
history does not identify which execution each entry belonged to. The update
preserves those entries to avoid hiding real searches. New searches preserve
execution identity and no longer duplicate final resource summaries. Older
messages still receive citation, direction and icon presentation improvements.

## Original SDK consumption and model selection

Hanlin AI already mounts its original application through the SDK. The audit in
docs/agent-sdk/ORIGINAL_APPLICATION_COVERAGE_20261128.md accounts for all 517
shipping implementation Swift files and 47 public products, including original
provider/model administration, chat engines, tools, library and native panels.

The added HanlinModelPickerView embeds the original searchable picker.
Public APIs enable a model and persist/read its selection by UUID. The original
conversation, headless execution and first-turn composer use that same identity.
The previous integer remains for legacy records. An unavailable or removed
explicit selection cannot silently switch to another model at the old index.

The stored change is a nullable property on the existing SwiftData entity.
Release acceptance must include a store produced by 149201, its retained
conversation/message IDs and drafts, and persisted selection after upgrade.
