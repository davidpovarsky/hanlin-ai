# Hanlin A2UI rich catalog v1

The original Hanlin A2UI processor can install these shared native components as
one versioned catalog. Schemas and matching builders are supplied together;
installation does not grant tool authority, start an agent session or change the
default catalog.

| Contract | Value |
| --- | --- |
| Catalog ID | `https://hanlin.ai/a2ui/catalogs/rich/v1` |
| Presentation reference | `hanlin.a2ui.rich`, version `1` |
| Components | `DataTable`, `Mermaid`, `Diff`, `YouTubePreview` |
| Original entry | `HanlinRichCatalog.makeExtension(onTrace:)` |
| Model guidance | `HanlinRichCatalog.modelGuidance` |

## Install and bind the original run

Create the configuration from the original component implementations. Obtain its
schema bytes through the original processor's serializer:

```swift
@MainActor
func richCatalogConfiguration() throws -> HanlinA2UICatalogConfiguration {
    try HanlinA2UICatalogConfiguration(extensions: [
        HanlinRichCatalog.makeExtension()
    ])
}

let catalogs = try richCatalogConfiguration()
let capabilities = try catalogs.rendererCapabilitiesJSON(includeInlineCatalogs: true)
```

The existing producer/profile owner must advertise those exact capability bytes,
the installed-only guidance and relevant examples. Installation alone does not
advertise a capability. Do not derive runtime projection from this document, a
copied schema or a private adapter.

For an existing `HanlinA2UIPresentationConsumer`, call its original public
`bindCatalogs(catalogs, forRun: runID)` before that run's first live **or replayed**
structured part. The adapter freezes `.standard` on first legacy use and rejects
rebinding. Use the same configuration for original complete-part validation and
persisted replay admission. Preserve original session, run, message, part and
interaction identities; no new store or dispatcher is introduced.

The original configuration rejects catalog/reference/component-name collisions.
`media/v1`, its `YouTube` schema, and the official Basic catalog stay unchanged.
`YouTubePreview` is a distinct extension name for optional source metadata.

## Component contracts

| Component | Inputs | Original rendering |
| --- | --- | --- |
| `DataTable` | `columns`: 1–64 stable `id`/dynamic `title`; `rows`: up to 10,000 stable `id`/`cells`; `pageSize`: 1–100, default 20 | Public `HanlinDataTable` supplies local search, stable sorting and pagination. |
| `Mermaid` | `source`: original bound or literal string | `ChatCodeFenceView(kind: "mermaid")` uses the same bundled offline renderer and source controls as Markdown. |
| `Diff` | `source`: original bound or literal string containing unified diff | `ChatCodeFenceView(kind: "diff")` uses the original preview and source controls. |
| `YouTubePreview` | `url`; optional `posterUrl` and `caption`, each a supplied string or original binding/function result | Original `HanlinYouTubeVideo`, `HanlinYouTubePreview` and `HanlinYouTubePlayerView` retain validation, consent, player and media-store ownership. |

### Tables and rich child controls

Cells appear in column order and contain exactly one of `value` or `child`.
`value` is a visible string, number, boolean or null, or an original data binding.
Required column titles retain string types; unresolved or non-string titles make the table unavailable.
Only scalar display metadata participates in search/sort. A bound composite value
displays as an empty scalar; object JSON, hidden input values and action arguments
are never indexed.

`child` references an existing component ID. The original `ComponentNodeView`
renders that exact `Node`; local filtering/sorting/paging retains the original
row/column `sourceIndex`, binding and action identity. Child controls have empty
search metadata. The adapter does not wrap rows in another action or dispatch a
tool on a local filter, sort or page change.

Column/row IDs must remain stable and unique. Update the row list through original
`updateComponents` messages and bound values through `updateDataModel`. The shared
component reports invalid identities instead of inventing replacements or
truncating records.

### Source and media provenance

Code source stays in the existing preview component, including LTR source within
an RTL chat. Non-string bound source is unavailable, not stringified JSON. Code and
titles retain the original content budgets; the 2,048-byte media cap does not apply. Supply Mermaid syntax or unified diff, not HTML or page scripts.

`YouTubePreview` receives only source-supplied metadata. The original DTO admits
HTTPS poster URLs through `HanlinRemoteMediaURL`, limits each supplied string to
2,048 UTF-8 bytes, and treats an empty poster or whitespace-only caption as absent.
No thumbnail, title, attribution or verification claim is inferred.

A supplied but missing/unresolved/non-string/invalid/oversized metadata value makes
the preview unavailable. It is not silently treated as absent. The schema uses
the original `DynamicValue` resolver constrained to strings/bindings/functions so
the actual bound type survives. Upstream `DynamicString` intentionally stringifies
even object/array values; it is unsuitable for this strict metadata boundary.

The original player preserves video identity across metadata changes. Poster
consent is separately scoped to the exact poster URL; a new URL cannot inherit
approval. Loading media or opening its canonical source remains a local user
choice, not agent/tool permission. History keeps original action restrictions
and sanctioned local media behavior.

## Few-shot frames

These are protocol examples, not source verification or playback evidence.
Advertise examples only for a catalog actually installed in the original run.

### Table with bound child field and explicit action

```jsonl
{"version":"1.0","createSurface":{"surfaceId":"table-example","catalogId":"https://hanlin.ai/a2ui/catalogs/rich/v1"}}
{"version":"1.0","updateDataModel":{"surfaceId":"table-example","path":"/","value":{"name":"ירושלים","note":""}}}
{"version":"1.0","updateComponents":{"surfaceId":"table-example","components":[{"id":"root","component":"DataTable","columns":[{"id":"place","title":"Place"},{"id":"count","title":"Count"},{"id":"action","title":"Action"}],"rows":[{"id":"first","cells":[{"value":{"@path":"/name"}},{"value":12},{"child":"open"}]},{"id":"second","cells":[{"value":"Haifa"},{"value":2},{"child":"note"}]}],"pageSize":20},{"id":"open","component":"Button","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","child":"open-label","action":{"event":{"name":"select","context":{"row":"first","note":{"@path":"/note"}}}}},{"id":"open-label","component":"Text","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","text":"Open"},{"id":"note","component":"TextField","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","label":"Note","value":{"@path":"/note"}}]}}
```

The original host action broker decides what the explicit `select` event may do.
Cell/row source data is not an authorization token.

### The same Mermaid and diff previews used by Markdown

```jsonl
{"version":"1.0","createSurface":{"surfaceId":"code-example","catalogId":"https://hanlin.ai/a2ui/catalogs/rich/v1"}}
{"version":"1.0","updateComponents":{"surfaceId":"code-example","components":[{"id":"root","component":"Column","@catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json","children":["diagram","diff"]},{"id":"diagram","component":"Mermaid","@catalogId":"https://hanlin.ai/a2ui/catalogs/rich/v1","source":"flowchart TD\n A[מקור] --> B[Result]"},{"id":"diff","component":"Diff","@catalogId":"https://hanlin.ai/a2ui/catalogs/rich/v1","source":"--- a/example.txt\n+++ b/example.txt\n@@ -1 +1 @@\n-old\n+new"}]}}
```

### YouTube metadata from an actual source result

After the existing source/tool producer supplies `/source/videoURL`,
`/source/posterURL` and `/source/caption` in this surface's original data model:

```jsonl
{"version":"1.0","updateComponents":{"surfaceId":"source-media","components":[{"id":"root","component":"YouTubePreview","url":{"@path":"/source/videoURL"},"posterUrl":{"@path":"/source/posterURL"},"caption":{"@path":"/source/caption"}}]}}
```

Create `source-media` with the rich catalog first. Omit an optional property if the
source did not supply it. Do not make up a URL or caption to satisfy the example.
A supplied binding whose value is absent intentionally shows unavailable.

## Source integration and verification

This topic consumes shared Table source
`7e5f9c9039ce82b64e84f22d136db903fcf8eec3` and original YouTube preview source
`9ca724cea56fd1d25dfd987bb7c504fa30fa2451`. The coordinated package owner adds only
the internal `HanlinA2UI → HanlinRichUI` and `HanlinA2UI → HanlinChatUI` edges.
There is no reverse dependency or second renderer. Canonical lockfiles and SDK
production remain with their existing owner.

The original `HanlinA2UIRichCatalogTests` suite covers installed schema/builder
identity, standard rejection, capabilities, table scalar/child identity and action
context, malformed/composite data, source bindings, YouTube metadata and history
restrictions. Nine cases were authored on 2026-12-04; execution awaits the
coordinated original SDK/native gate.

| Layer | Current status for this topic |
| --- | --- |
| Original shared Table contract source review | CLEAR; separate component results remain bound to their original source |
| Rich catalog source and nine original SDK cases | Authored; native execution NOT_RUN |
| Actual mounted interaction | NOT_RUN on the common candidate |
| Full app, physical device, release/ABI | Separate original-owner gates; no acceptance inferred |

Interactive chart selection/filter and MapKit result adapters are pending shared
work. This four-component catalog does not advertise them. Successful schema
construction or a demo does not establish actual rendering, touch, accessibility,
replay, source provenance or playback acceptance.
