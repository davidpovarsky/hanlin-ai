import { createAppleServices, createWorkspaceServices } from './apple-services';
export type { AgentWorkspaceJSON, AgentWorkspaceIdentity, AgentWorkspaceFileReference, AgentWorkspaceRetention, AgentWorkspaceVersionReference, AgentWorkspaceArtifact, AgentWorkspaceVersionOptions, AgentWorkspaceCommand, AgentWorkspaceFileReceipt, AgentWorkspaceResults, AgentWorkspaceResponse, AgentWorkspaceServices } from './apple-services';
export type { AppleJSON, AppleParameters, AppleCapabilityQuery, AppleCapabilityDescriptor, AppleNativeServices, AppleInvocationOptions } from './apple-services';
import { createMiniAppAssistant } from './miniapp-assistant';
export type { MiniAppAssistant, MiniAppAssistantRequest, MiniAppAssistantPart, MiniAppAssistantModel, MiniAppAssistantEvent, MiniAppAssistantUsage, MiniAppAssistantRun, MiniAppAssistantResult, MiniAppAssistantOptions, MiniAppAssistantAbortSignal, MiniAppAssistantJSON } from './miniapp-assistant';
import type { MiniAppLiveActivities } from "./system-surfaces";
export type { NativeSurfaceJSON, NativeSurfaceAction, NativeSurfaceNode, NativeSurfaceProperties, LiveActivityStart, NativeSurfaceLiveActivityStart, ScriptWidgetLiveActivityStart, LiveActivityUpdate, LiveActivityEnd, MiniAppLiveActivities } from "./system-surfaces";
import { requireNativeModule } from 'expo';
import { fromByteArray, toByteArray } from 'base64-js';
import { serveMiniAppActions, type MiniAppActionHandlers, type MiniAppJSONValue } from './miniapp-actions';
export type { MiniAppActionInvocation, MiniAppActionHandler, MiniAppActionHandlers, MiniAppJSONValue } from './miniapp-actions';

interface NativeHostServicesModule {
  invoke(operation: string, payloadJSON: string): Promise<string>;
  hasCapability(capability: string): Promise<boolean>;
}
const NativeHostServices = requireNativeModule<NativeHostServicesModule>('HanlinHostServices');

/** Standard React Native root props supplied to a declared embedded-result entrypoint. */
export interface HanlinExpoRootProps {
  hanlin?: {
    kind: 'embeddedResult';
    handler: string;
    ownerID: string;
    installedPackageID: string;
    generation: number;
    resultReference?: string;
    payload?: MiniAppJSONValue;
  };
}

export type HanlinRuntimeKind = 'node' | 'typeScript' | 'localPython' | 'javaScriptCore' | 'shell';
export type MiniAppOperation = 'display' | 'insert' | 'replaceSelection' | 'replaceDocument' | 'custom';
export interface MiniAppContent {
  kind: 'text' | 'url' | 'file' | 'json';
  text?: string; url?: string; attachmentID?: string; typeIdentifier?: string; name?: string;
}
export interface MiniAppSharedContext {
  id: string; appID: string; actionID?: string; operation: MiniAppOperation;
  inputs: MiniAppContent[]; opensInNewWindow: boolean;
  source: {
    appID: string; displayName: string; documentID?: string; documentTitle?: string;
    revision?: string; documentText?: string; kind?: string; locator?: string; sceneID?: string;
    selection?: {location: number; length: number; text: string; blockIDs: string[]};
    metadata: Record<string, string>;
  };
}
export interface MiniAppOutput {
  operation?: MiniAppOperation;
  status?: 'success' | 'error' | 'cancelled';
  items?: MiniAppContent[];
  message?: string;
  metadata?: Record<string, string>;
}
export interface MiniAppShortcutProgress {
  completedUnitCount: number;
  totalUnitCount: number;
  message?: string;
}
export interface MiniAppSharing {
  /** Report actual completed work inside a long-running Shortcuts action. */
  reportShortcutProgress(progress: MiniAppShortcutProgress): Promise<{ok: true}>;
  getContext(): Promise<MiniAppSharedContext>;
  complete(output: string | MiniAppOutput): Promise<{ok: true}>;
  cancel(): Promise<{ok: true}>;
  readAttachment(id: string): Promise<{base64: string}>;
  writeAttachment(file: {base64: string; name?: string; typeIdentifier?: string}): Promise<MiniAppContent>;
}

export type HanlinDataArea = 'data' | 'documents' | 'state' | 'cache';

export interface RuntimeExecutionLimits {
  /** Omit for no explicit deadline; this is not a default timeout. */
  timeoutMilliseconds?: number;
  /** Preview budget; full output remains in the runtime job artifacts. */
  maximumOutputBytes: number;
}

export interface RuntimeOutputArtifact {
  path: string;
  bytes: number;
  sha256: string;
}

export interface RuntimeExecutionResult {
  executionID: string;
  stdout: string;
  stderr: string;
  value?: unknown;
  exitCode?: number;
  durationMilliseconds: number;
  didTimeOut: boolean;
  wasCancelled: boolean;
  outputWasTruncated: boolean;
  outputFiles?: Record<string, RuntimeOutputArtifact>;
}

async function invoke<T>(operation: string, payload: unknown): Promise<T> {
  const response = await NativeHostServices.invoke(operation, JSON.stringify(payload,
    operation === 'widgets.publishPrepared' ? (_key, value: unknown) => {
      if (typeof value === 'number' && !Number.isFinite(value)) {
        throw new Error('Prepared widget props contain a non-finite number.');
      }
      return value;
    } : (operation === 'liveActivities.start' || operation === 'liveActivities.update'
      || operation === 'liveActivities.end') ? (_key, value: unknown) => {
      if (typeof value === 'number' && !Number.isFinite(value)) {
        throw new Error('Live Activity payload contains a non-finite number.');
      }
      return value;
    } : undefined));
  const value: unknown = JSON.parse(response);
  if ((operation === 'miniapps.complete' || operation === 'miniapps.cancel') &&
      (value === null || typeof value !== 'object' || Array.isArray(value) ||
       !Object.hasOwn(value, 'ok') || (value as {ok?: unknown}).ok !== true)) {
    throw new Error('MiniApps operation was not acknowledged.');
  }
  return value as T;
}

/** Replace the props of an existing, explicitly declared prepared Expo widget.
 * Props belong to the selected instance and are shared by all its supported sizes.
 * For the original dynamic Widget API, use expo-widgets createWidget directly. */
export interface ExpoWidgetPublicationRequest {
  engine: 'expo';
  entrypointID: string;
  props: Record<string, MiniAppJSONValue>;
  /** Omit for the installation's existing default instance. */
  variantID?: string;
}

/** Actual persistence/catalog facts; no receipt claims the OS has rendered a widget. */
export interface ExpoWidgetPublicationReceipt {
  ok: true;
  published: true;
  publication: 'prepared-expo-state';
  engine: 'expo';
  stateCommitted: true;
  catalogVisible: true;
  reloadRequested: true;
  osRendered: null;
  installedPackageID: string;
  packageID: string;
  generation: number;
  entrypointID: string;
  variantID: string;
  entityID: string;
  artifactSHA256: string;
  revision: number;
  supportedFamilies: string[];
}

/** Frozen positional compatibility call: its saved root has no modern renderer. */
export interface LegacyWidgetStorageReceipt {
  ok: true;
  published: false;
  storage: 'legacy-widget-exposure';
  remediation: string;
}

function publishWidget(request: ExpoWidgetPublicationRequest): Promise<ExpoWidgetPublicationReceipt>;
/** @deprecated Stores the legacy tree only. Use the tagged overload or original expo-widgets createWidget. */
function publishWidget(entrypointID: string, family: string, root: unknown,
  validUntil?: string | number | Date): Promise<LegacyWidgetStorageReceipt>;
function publishWidget(request: ExpoWidgetPublicationRequest | string, family?: string, root?: unknown,
  validUntil?: string | number | Date): Promise<ExpoWidgetPublicationReceipt | LegacyWidgetStorageReceipt> {
  if (typeof request !== 'string') return invoke('widgets.publishPrepared', request);
  let validUntilISO: string | undefined;
  let validUntilEpochMilliseconds: number | undefined;
  if (validUntil instanceof Date) {
    validUntilISO = validUntil.toISOString();
    validUntilEpochMilliseconds = validUntil.getTime();
  } else if (typeof validUntil === 'number') {
    validUntilISO = new Date(validUntil).toISOString();
    validUntilEpochMilliseconds = validUntil;
  } else if (typeof validUntil === 'string') {
    validUntilISO = validUntil;
    const parsed = Date.parse(validUntil);
    if (!Number.isNaN(parsed)) validUntilEpochMilliseconds = parsed;
  }
  return invoke('widgets.publish', {entrypointID: request, family, root,
    validUntil: validUntilISO, validUntilEpochMilliseconds});
}

export const hostServices = {
  apple: createAppleServices(invoke),
  workspace: createWorkspaceServices(invoke),
  assistant: createMiniAppAssistant(invoke),
  actions: {
    /** Call once after loading the complete action table. Runs until session teardown. */
    register: (handlers: MiniAppActionHandlers): Promise<void> => serveMiniAppActions(invoke, handlers),
  },
  miniapps: {
    reportShortcutProgress: (progress: MiniAppShortcutProgress) => invoke<{ok: true}>('miniapps.shortcutProgress', progress),
    getContext: () => invoke<MiniAppSharedContext>('miniapps.context', {}),
    complete: async (output: string | MiniAppOutput) => {
      const receipt = await invoke<{ok: true}>('miniapps.complete', output);
      void invoke('miniapps.return', {}).catch(() => {});
      return receipt;
    },
    cancel: async () => {
      const receipt = await invoke<{ok: true}>('miniapps.cancel', {});
      void invoke('miniapps.return', {}).catch(() => {});
      return receipt;
    },
    readAttachment: (id: string) => invoke<{base64: string}>('miniapps.readAttachment', {id}),
    writeAttachment: (file: {base64: string; name?: string; typeIdentifier?: string}) => invoke<MiniAppContent>('miniapps.writeAttachment', file),
  } satisfies MiniAppSharing,
  hasCapability(capability: string): Promise<boolean> {
    return NativeHostServices.hasCapability(capability);
  },

  executeRuntime(
    kind: HanlinRuntimeKind,
    source: string,
    options: {
      arguments?: string[];
      environment?: Record<string, string>;
      limits?: RuntimeExecutionLimits;
    } = {}
  ): Promise<RuntimeExecutionResult> {
    return invoke('runtime.execute', { kind, source, ...options });
  },

  async readFile(path: string, area: HanlinDataArea = 'data'): Promise<Uint8Array | null> {
    const { base64 } = await invoke<{ base64?: string | null }>('files.read', { path, area });
    if (base64 == null) return null;
    return toByteArray(base64);
  },

  writeFile(path: string, data: Uint8Array, area: HanlinDataArea = 'data'): Promise<{ ok: true }> {
    return invoke('files.write', { path, area, base64: fromByteArray(data) });
  },

  deleteFile(path: string, area: HanlinDataArea = 'data'): Promise<{ ok: true }> {
    return invoke('files.delete', { path, area });
  },

  async listFiles(area: HanlinDataArea = 'data'): Promise<string[]> {
    return (await invoke<{ files: string[] }>('files.list', { area })).files;
  },

  liveActivities: {
    areEnabled: async () => (await invoke<{enabled: boolean}>('liveActivities.areEnabled', {})).enabled,
    list: async () => (await invoke<{activityIDs: string[]}>('liveActivities.list', {})).activityIDs,
    start: request => invoke('liveActivities.start', request),
    update: (activityID, request) => invoke('liveActivities.update', {...request, activityID}),
    end: (activityID, request = {}) => invoke('liveActivities.end', {...request, activityID}),
  } satisfies MiniAppLiveActivities,

  publishWidget,
} as const;
