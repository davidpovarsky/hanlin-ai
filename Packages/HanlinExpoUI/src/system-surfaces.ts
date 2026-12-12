/** Shared native system-surface contract; this is not the expo-widgets module.
 * React Native and NativeScript use the same ActivityKit host and renderer. */
export type NativeSurfaceJSON = null | boolean | number | string | NativeSurfaceJSON[]
  | { [key: string]: NativeSurfaceJSON };

export interface NativeSurfaceAction {
  __hanlinAppIntent: true;
  name: string;
  parameters?: NativeSurfaceJSON;
}

export interface NativeSurfaceProperties {
  text?: string;
  content?: string;
  title?: string;
  systemName?: string;
  systemImage?: string;
  spacing?: number;
  alignment?: string;
  fill?: string;
  cornerRadius?: number;
  value?: number;
  max?: number;
  intent?: NativeSurfaceAction;
  font?: number;
  fontWeight?: 'ultraLight' | 'thin' | 'light' | 'regular' | 'medium' | 'semibold' | 'bold' | 'heavy' | 'black';
  foregroundStyle?: string;
  padding?: number;
  frame?: {width?: number; height?: number};
  opacity?: number;
  lineLimit?: number;
  minimumScaleFactor?: number;
  strikethrough?: boolean;
}

/** Primitives already rendered by the native system-surface host. Buttons
 * address an installed action using the entrypoint selected at activity start. */
export interface NativeSurfaceNode {
  kind: 'text' | 'image' | 'button' | 'hStack' | 'vStack' | 'zStack'
    | 'fragment' | 'group' | 'groupBox' | 'spacer' | 'divider' | 'progress' | 'label'
    | 'markdown' | 'contentUnavailableView' | 'circle' | 'capsule' | 'rectangle'
    | 'roundedRectangle' | 'liveActivityUI' | 'liveActivityContent'
    | 'liveActivityCompactLeading' | 'liveActivityCompactTrailing' | 'liveActivityMinimal'
    | 'liveActivityExpandedLeading' | 'liveActivityExpandedTrailing'
    | 'liveActivityExpandedCenter' | 'liveActivityExpandedBottom';
  key?: string;
  properties?: NativeSurfaceProperties;
  children?: NativeSurfaceNode[];
}

export interface NativeSurfaceLiveActivityStart {
  scriptWidgetEntrypointID?: never;
  widgetInstanceID?: never;
  title?: string;
  root: NativeSurfaceNode;
  state?: NativeSurfaceJSON;
  actionEntrypointID?: string;
  staleDateEpochMilliseconds?: number;
  relevanceScore?: number;
}

/** Runs this installed original ScriptWidget program for the Lock Screen and
 * every $dynamic_island region. The package's automatic default instance is
 * used when widgetInstanceID is omitted; no system widget placement is needed. */
export interface ScriptWidgetLiveActivityStart {
  scriptWidgetEntrypointID: string;
  widgetInstanceID?: string;
  family?: 'systemSmall' | 'systemMedium' | 'systemLarge' | 'systemExtraLarge' | 'systemExtraLargePortrait' | 'accessoryCircular' | 'accessoryRectangular' | 'accessoryInline';
  title?: string;
  state?: Record<string, NativeSurfaceJSON>;
  staleDateEpochMilliseconds?: number;
  relevanceScore?: number;
}
export type LiveActivityStart = NativeSurfaceLiveActivityStart | ScriptWidgetLiveActivityStart;

export interface LiveActivityUpdate {
  title?: string;
  root?: NativeSurfaceNode;
  state?: NativeSurfaceJSON;
  staleDateEpochMilliseconds?: number;
  relevanceScore?: number;
}

export interface LiveActivityEnd {
  title?: string;
  root?: NativeSurfaceNode;
  state?: NativeSurfaceJSON;
  dismissAfterSeconds?: number;
}

export interface MiniAppLiveActivities {
  areEnabled(): Promise<boolean>;
  list(): Promise<string[]>;
  start(request: LiveActivityStart): Promise<{activityID: string}>;
  update(activityID: string, request: LiveActivityUpdate): Promise<{ok: boolean}>;
  end(activityID: string, request?: LiveActivityEnd): Promise<{ok: boolean}>;
}
