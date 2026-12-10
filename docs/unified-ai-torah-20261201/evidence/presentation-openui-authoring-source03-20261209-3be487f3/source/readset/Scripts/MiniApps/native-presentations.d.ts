/** Hanlin system-surface metadata. Runtime APIs/types come from the original engine SDK. */
/** Original Expo Widgets or ScriptWidget projection; not a full Expo/NativeScript app runtime. */
export type NativePresentationEngine = 'expo' | 'scriptwidget';
export type NativePresentationSourceFormat = 'jsx' | 'tsx' | 'javascript' | 'expo-layout';
export type NativePresentationKind = 'snippet' | 'share' | 'translationUI' | 'keyboard' | 'notificationUI';
/** Widget-local and native-panel actions execute in their original renderer. */
export type NativePresentationAction =
  | { id: string; kind: 'function'; handler: string }
  | { id: string; kind: 'setValue'; stateKey: string; handler?: string }
  | { id: string; kind: 'expoCallback' | 'reload' };
/** Ordinary JSON, not the Host's internal tagged HanlinValue wire encoding. */
export type WidgetActionJSON = null | boolean | number | string
  | WidgetActionJSON[] | { [key: string]: WidgetActionJSON };
export interface WidgetHostAction {
  /** A declared appIntent entrypoint in this same Expo or NativeScript package. */
  entrypointID: string;
  /** The exact registered actions[].id, including its original letter case. */
  actionName: string;
  /** A rendered event's parameters override these defaults; explicit null is retained. */
  parameters?: WidgetActionJSON;
}
/** Continues a declared package action in the foreground Host and retains its actual receipt. */
export type WidgetAction = NativePresentationAction
  | { id: string; kind: 'hostAction'; hostAction: WidgetHostAction; handler?: never; stateKey?: never };
export interface WidgetProgramDefinition {
  abiVersion: 1;
  sourceFormat: NativePresentationSourceFormat;
  actions: WidgetAction[];
  families: ('systemSmall' | 'systemMedium' | 'systemLarge' | 'systemExtraLarge' | 'systemExtraLargePortrait' | 'accessoryCircular' | 'accessoryRectangular' | 'accessoryInline')[];
}
export interface NativePresentationDefinition {
  /** Omission retains the original widget metadata wire format. */
  contentType?: 'widget';
  engine: NativePresentationEngine;
  sourcePath: string;
  sourceFormat: NativePresentationSourceFormat;
  /** Panels use local original-engine actions. A notification continues its existing event envelope. */
  actions?: NativePresentationAction[];
  /** Host-provided input metadata; it does not make arbitrary text fields available in Snippet. */
  input?: { title: string; placeholder?: string; submitTitle: string };
}
/**
 * Original OpenUI program presented only in the interactive Share surface.
 * The host resolves this exact original profile; declaring it grants no capability.
 */
export interface OpenUIPresentationDefinition {
  contentType: 'openUI';
  /** Package-relative original OpenUI source, retained verbatim rather than compiled as TSX. */
  sourcePath: string;
  /** Nonempty, at most 256 UTF-8 bytes, with no control characters; checked natively. */
  profileID: string;
  /** Positive integer. TypeScript's number type does not enforce this native check. */
  profileVersion: number;
  /**
   * Exact raw top-level state key, including any dollar sign; not a JSON path.
   * Nonempty, at most 256 UTF-8 bytes, no control characters. Missing prevents Done;
   * a present null/false/empty string is a result. No implicit export of all state.
   */
  resultStateKey: string;
  /** OpenUI uses its original interpreter and local actions, without a widget engine. */
  engine?: never;
  sourceFormat?: never;
  actions?: never;
  input?: never;
}
/** Legacy widgets and explicit OpenUI share the existing installed entrypoint map. */
export type NativePresentationDeclaration =
  | NativePresentationDefinition
  | OpenUIPresentationDefinition;

/** An explicit exposure of an installed Expo or NativeScript package. */
interface PreparedMiniAppEntrypointBase {
  id: string;
  /**
   * keyboard/notificationUI/spotlight/capture reference the prepared foreground
   * bundle here. Their nativePresentations entry separately points to compiled
   * original-renderer UI source; the foreground bundle is not executed in a keyboard.
   */
  sourcePath: string;
}
/** Capture hands its saved files to one declared prepared action; Spotlight may only open the app. */
export type PreparedMiniAppEntrypoint = PreparedMiniAppEntrypointBase & (
  | {kind: 'capture'; exportedSymbol: string}
  | {kind: 'appIntent' | 'embeddedResult' | 'share' | 'translationUI' | 'liveActivity'
      | 'keyboard' | 'notificationUI' | 'spotlight'; exportedSymbol?: string}
);
export interface NativePresentationManifest {
  entrypoints?: PreparedMiniAppEntrypoint[];
  /**
   * Keys are declared appIntent, translationUI, keyboard or notificationUI entrypoint IDs.
   * Snippet and interactive Share use the same appIntent descriptor and registered action ID;
   * do not create a separate Share catalog or a second entrypoint just to select the surface.
   * Explicit openUI declarations currently require appIntent and support Share only.
   */
  nativePresentations?: Record<string, NativePresentationDeclaration>;
}
export interface KeyboardPresentationContext {
  documentContextBeforeInput?: string;
  documentContextAfterInput?: string;
  selectedText?: string;
  /** Actual iOS setting. Reads of the installed shared catalog do not require Full Access. */
  hasFullAccess: boolean;
}
export type KeyboardPresentationEdit =
  | { operation: 'insertText'; text: string; offset?: never }
  | { operation: 'deleteBackward' | 'nextInputMode'; text?: never; offset?: never }
  | { operation: 'adjustTextPosition'; offset: number; text?: never };
export interface NativePresentationContext {
  kind: NativePresentationKind;
  sessionID: string;
  inputText: string;
  parameters: WidgetActionJSON;
  allowsReplacement: boolean;
  /** Present in a keyboard. Offsets count characters, as UITextDocumentProxy specifies. */
  keyboard?: KeyboardPresentationContext;
}
export interface NativePresentationEffect {
  /** Defaults to false when omitted; retained for existing translation panels. */
  expandsSheet?: boolean;
  finishRequested?: boolean;
  replacementText?: string | null;
  /** Applied sequentially by the current keyboard's textDocumentProxy. */
  keyboardEdits?: KeyboardPresentationEdit[];
  /** openApp persists the notification's exact event, then performs its system default action. */
  notificationAction?: 'openApp' | 'dismiss';
  /**
   * Snippet/Share explicit JSON result. Null is a result; omission retains the prior result.
   * The host confirms only an acknowledged current revision; setting output does not close the surface.
   * JavaScript numbers must be finite. Byte buffers, bigint, functions and undefined are not JSON results.
   */
  output?: WidgetActionJSON;
}
/** Return this field from an original Expo Widgets callback to affect its current surface. */
export interface NativePresentationPropsEffect {
  __hanlinPresentationEffect: NativePresentationEffect;
}
export interface NativePresentationIdentity {
  installedPackageID: string;
  packageID: string;
  generation: number;
  entrypointID: string;
  variantID?: string;
}
/** Plain JSON in userInfo["hanlin-miniapp-presentation"]. */
export interface NotificationPresentationPayloadV1 {
  schemaVersion: 1;
  /** Identifies a declared notificationUI presentation in the current installed generation. */
  identity: NativePresentationIdentity;
  parameters?: WidgetActionJSON;
}
/**
 * For foreground continuation, also supply the existing typed
 * userInfo["hanlin-miniapp-event"]. Its action entrypoint may differ, but its
 * installedPackageID/packageID/generation must match the presentation.
 * Queue admission reports queued; only the actual Host records completion.
 */
export interface NotificationPresentationUserInfoV1 {
  'hanlin-miniapp-presentation': NotificationPresentationPayloadV1;
  [key: string]: unknown;
}

/** Files delivered by the native capture handoff are already copied into this package's Documents area. */
export interface NativeCaptureFile {
  id: string;
  area: 'documents';
  /** Relative path accepted by the existing Host.files API. */
  path: `captures/${string}/${string}.jpg`;
  contentType: 'public.jpeg';
  mimeType: 'image/jpeg';
  byteCount: number;
  sha256: string;
  width: number;
  height: number;
}
/** Ordinary JSON passed to the action selected by a capture entrypoint's exportedSymbol. */
export interface NativeCaptureInput {
  source: 'lockedCamera' | 'applicationCamera';
  sessionID: string;
  installedPackageID: string;
  packageID: string;
  generation: number;
  entrypointID: string;
  files: NativeCaptureFile[];
}
/** Ordinary input for a Spotlight entrypoint which declares an action. */
export interface NativeSpotlightInput {
  source: 'spotlight';
}
