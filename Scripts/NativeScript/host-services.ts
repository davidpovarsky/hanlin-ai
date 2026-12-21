import { createAppleServices, createWorkspaceServices } from '../../Packages/HanlinExpoUI/src/apple-services';
export type { AgentWorkspaceJSON, AgentWorkspaceIdentity, AgentWorkspaceFileReference, AgentWorkspaceRetention, AgentWorkspaceVersionReference, AgentWorkspaceArtifact, AgentWorkspaceVersionOptions, AgentWorkspaceCommand, AgentWorkspaceFileReceipt, AgentWorkspaceResults, AgentWorkspaceResponse, AgentWorkspaceServices } from '../../Packages/HanlinExpoUI/src/apple-services';
export type { AppleJSON, AppleParameters, AppleCapabilityQuery, AppleCapabilityDescriptor, AppleNativeServices, AppleInvocationOptions } from '../../Packages/HanlinExpoUI/src/apple-services';
import { createMiniAppAssistant } from '../../Packages/HanlinExpoUI/src/miniapp-assistant';
export type { MiniAppAssistant, MiniAppAssistantRequest, MiniAppAssistantPart, MiniAppAssistantModel, MiniAppAssistantEvent, MiniAppAssistantUsage, MiniAppAssistantRun, MiniAppAssistantResult, MiniAppAssistantOptions, MiniAppAssistantAbortSignal, MiniAppAssistantJSON } from '../../Packages/HanlinExpoUI/src/miniapp-assistant';
import type { MiniAppLiveActivities } from "../../Packages/HanlinExpoUI/src/system-surfaces";
export type { NativeSurfaceJSON, NativeSurfaceAction, NativeSurfaceNode, NativeSurfaceProperties, LiveActivityStart, NativeSurfaceLiveActivityStart, ScriptWidgetLiveActivityStart, LiveActivityUpdate, LiveActivityEnd, MiniAppLiveActivities } from "../../Packages/HanlinExpoUI/src/system-surfaces";
/** Typed facade over the existing Objective-C metadata bridge. No extra runtime. */
export type HanlinRuntimeKind = 'node' | 'typeScript' | 'localPython' | 'javaScriptCore' | 'shell';
export type RuntimeJSONValue = null | boolean | number | string | RuntimeJSONValue[] | { [key: string]: RuntimeJSONValue };
export interface RuntimeExecutionLimits {
  timeoutMilliseconds?: number;
  /** Preview only; full stdout/stderr remain in the job's artifacts. */
  maximumOutputBytes: number;
}
export interface RuntimeOutputArtifact { path: string; bytes: number; sha256: string }
export interface RuntimeExecutionResult {
  executionID: string;
  stdout: string;
  stderr: string;
  value?: RuntimeJSONValue;
  exitCode?: number;
  durationMilliseconds: number;
  didTimeOut: boolean;
  wasCancelled: boolean;
  outputWasTruncated: boolean;
  outputFiles?: Record<string, RuntimeOutputArtifact>;
}
export interface RuntimeExecutionOptions {
  arguments?: string[];
  environment?: Record<string, string>;
  limits?: RuntimeExecutionLimits;
}
export interface RuntimeRequestHandle {
  /** Null only when the native session rejected admission. */
  readonly requestID: string | null;
  readonly result: Promise<RuntimeExecutionResult>;
  /** Cooperative request, not a claim that a native operation has drained. */
  cancel(): boolean;
}
/** The existing Host storage areas. The native context chooses the package. */
export type MiniAppFileArea = 'data' | 'documents' | 'state' | 'cache';
export interface MiniAppFileServices {
  /** Null means missing; an empty string is an existing zero-byte file. */
  readBase64(path: string, area?: MiniAppFileArea): Promise<string | null>;
  /** Base64 bytes, not a path or a caller-selected storage owner. */
  writeBase64(path: string, base64: string, area?: MiniAppFileArea): Promise<{ok: true}>;
  delete(path: string, area?: MiniAppFileArea): Promise<{ok: true}>;
  list(area?: MiniAppFileArea): Promise<string[]>;
}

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

/** One result-producing handler bound to the current package/window provider. */
export interface MiniAppActionRequest {
  readonly caller: string;
  readonly parameters: RuntimeJSONValue;
}
export type MiniAppActionHandler = (request: MiniAppActionRequest) => RuntimeJSONValue | Promise<RuntimeJSONValue>;

export interface NativeRuntimeBridge {
  registerRequestHandlerCapabilityHandler(action: string, capability: string,
    handler: (caller: string, payloadJSON: string, reply: (result: string | null, error: string | null) => void) => void): void;
  sendRequestActionCapabilityPayloadJSONCompletion(target: string, action: string, capability: string, payloadJSON: string, completion: (result: string | null, error: string | null) => void): void;
  executeRuntimeCompletion(payloadJSON: string, completion: (result: string | null, error: string | null) => void): string | null;
  cancelRuntime(requestID: string): boolean;
}
declare const HanlinNativeServicesBridge: {
  activeSessionBridge(): NativeRuntimeBridge | null;
};

/** Capture once inside this package's active session. A later global session
 * cannot redirect the returned facade's calls or cancellation handles. */
export function createHostServices() {
  if (typeof HanlinNativeServicesBridge === 'undefined') throw new Error('Hanlin Host Services metadata is unavailable.');
  const bridge = HanlinNativeServicesBridge.activeSessionBridge();
  if (!bridge) throw new Error('No active Hanlin NativeScript session.');
  return createHostServicesForBridge(bridge);
}

/** The Host supplies this opaque provider-bound bridge to one cooperating window. */
export function createHostServicesForBridge(bridge: NativeRuntimeBridge) {
  const boundBridge = bridge;
  function startRuntime(kind: HanlinRuntimeKind, source: string, options: RuntimeExecutionOptions = {}): RuntimeRequestHandle {
    let requestID: string | null = null;
    const result = new Promise<RuntimeExecutionResult>((resolve, reject) => {
      requestID = boundBridge.executeRuntimeCompletion(JSON.stringify({kind, source, ...options}), (receipt, error) => {
        if (error !== null) { reject(new Error(error)); return; }
        if (receipt === null) { reject(new Error('Runtime returned no execution receipt.')); return; }
        try { resolve(JSON.parse(receipt) as RuntimeExecutionResult); }
        catch { reject(new Error('Runtime returned invalid receipt JSON.')); }
      });
    });
    return {requestID, result, cancel: () => requestID !== null && boundBridge.cancelRuntime(requestID)};
  }
  function share<T>(operation: string, payload: unknown = {}): Promise<T> {
    return new Promise((resolve, reject) => {
      boundBridge.sendRequestActionCapabilityPayloadJSONCompletion(
        'hanlin.cross-app', operation, 'miniapps', JSON.stringify(payload), (receipt, error) => {
          if (error !== null) { reject(new Error(error)); return; }
          if (receipt === null) { reject(new Error('MiniApps returned no receipt.')); return; }
          try {
            const value: unknown = JSON.parse(receipt);
            if ((operation === 'miniapps.complete' || operation === 'miniapps.cancel') &&
                (value === null || typeof value !== 'object' || Array.isArray(value) ||
                 !Object.hasOwn(value, 'ok') || (value as {ok?: unknown}).ok !== true)) {
              reject(new Error('MiniApps operation was not acknowledged.'));
              return;
            }
            resolve(value as T);
          } catch { reject(new Error('MiniApps returned invalid JSON.')); }
        });
    });
  }
  function fileRequest(operation: string, payload: Record<string, string>): Promise<unknown> {
    return new Promise((resolve, reject) => {
      boundBridge.sendRequestActionCapabilityPayloadJSONCompletion(
        'hanlin.host-services', operation, 'files', JSON.stringify(payload), (receipt, error) => {
          if (error !== null) { reject(new Error(error)); return; }
          if (receipt === null) { reject(new Error('File operation returned no receipt.')); return; }
          try { resolve(JSON.parse(receipt) as unknown); }
          catch { reject(new Error('File operation returned invalid JSON.')); }
        });
    });
  }
  function fileRecord(value: unknown): Record<string, unknown> {
    if (value === null || typeof value !== 'object' || Array.isArray(value)) {
      throw new Error('File operation returned an invalid receipt.');
    }
    return value as Record<string, unknown>;
  }
  function fileAcknowledgment(value: unknown): {ok: true} {
    const receipt = fileRecord(value);
    if (!Object.hasOwn(receipt, 'ok') || receipt.ok !== true) {
      throw new Error('File operation was not acknowledged.');
    }
    return {ok: true};
  }
  const files: MiniAppFileServices = {
    async readBase64(path, area = 'data') {
      const receipt = fileRecord(await fileRequest('files.read', {path, area}));
      if (!Object.hasOwn(receipt, 'base64') || (receipt.base64 !== null && typeof receipt.base64 !== 'string')) {
        throw new Error('File read returned invalid base64 metadata.');
      }
      return receipt.base64 as string | null;
    },
    async writeBase64(path, base64, area = 'data') {
      return fileAcknowledgment(await fileRequest('files.write', {path, base64, area}));
    },
    async delete(path, area = 'data') {
      return fileAcknowledgment(await fileRequest('files.delete', {path, area}));
    },
    async list(area = 'data') {
      const receipt = fileRecord(await fileRequest('files.list', {area}));
      if (!Object.hasOwn(receipt, 'files') || !Array.isArray(receipt.files)
        || receipt.files.some(file => typeof file !== 'string')) {
        throw new Error('File listing returned invalid names.');
      }
      return [...receipt.files] as string[];
    },
  };
  function surface<T>(operation: string, payload: unknown = {}): Promise<T> {
    return new Promise((resolve, reject) => {
      boundBridge.sendRequestActionCapabilityPayloadJSONCompletion(
        'hanlin.host-services', operation, 'live-activity', JSON.stringify(payload, (_key, value: unknown) => {
          if (typeof value === 'number' && !Number.isFinite(value)) {
            throw new Error('Live Activity payload contains a non-finite number.');
          }
          return value;
        }), (receipt, error) => {
          if (error !== null) { reject(new Error(error)); return; }
          if (receipt === null) { reject(new Error('Live Activity operation returned no result.')); return; }
          try { resolve(JSON.parse(receipt) as T); } catch { reject(new Error('Live Activity operation returned invalid JSON.')); }
        });
    });
  }
  function assistant<T>(operation: string, payload: unknown): Promise<T> {
    return new Promise((resolve, reject) => {
      boundBridge.sendRequestActionCapabilityPayloadJSONCompletion(
        'hanlin.host-services', operation, 'assistant', JSON.stringify(payload), (receipt, error) => {
          if (error !== null) { reject(new Error(error)); return; }
          if (receipt === null) { reject(new Error('Assistant returned no result.')); return; }
          try { resolve(JSON.parse(receipt) as T); } catch { reject(new Error('Assistant returned invalid JSON.')); }
        });
    });
  }
  function appleTransport<T>(operation: string, payload: unknown): Promise<T> {
    return new Promise((resolve, reject) => {
      boundBridge.sendRequestActionCapabilityPayloadJSONCompletion(
        'hanlin.host-services', operation, operation === 'agent.workspace' ? 'agent.workspace' : 'apple', JSON.stringify(payload), (receipt, error) => {
          if (error !== null) { reject(new Error(error)); return; }
          if (receipt === null) { reject(new Error('Apple API returned no result.')); return; }
          try { resolve(JSON.parse(receipt) as T); }
          catch { reject(new Error('Apple API returned invalid JSON.')); }
        });
    });
  }
  const liveActivities: MiniAppLiveActivities = {
    areEnabled: async () => (await surface<{enabled: boolean}>('liveActivities.areEnabled')).enabled,
    list: async () => (await surface<{activityIDs: string[]}>('liveActivities.list')).activityIDs,
    start: request => surface('liveActivities.start', request),
    update: (activityID, request) => surface('liveActivities.update', {...request, activityID}),
    end: (activityID, request = {}) => surface('liveActivities.end', {...request, activityID}),
  };
  const miniapps: MiniAppSharing = {
    reportShortcutProgress: progress => share('miniapps.shortcutProgress', progress),
    getContext: () => share('miniapps.context'),
    complete: async output => {
      const receipt = await share<{ok: true}>('miniapps.complete', output);
      void share('miniapps.return').catch(() => {});
      return receipt;
    },
    cancel: async () => {
      const receipt = await share<{ok: true}>('miniapps.cancel');
      void share('miniapps.return').catch(() => {});
      return receipt;
    },
    readAttachment: id => share('miniapps.readAttachment', {id}),
    writeAttachment: file => share('miniapps.writeAttachment', file),
  };
  return {
    /** Register synchronously inside the window factory. The Host validates the
     * installed action/capability and releases this handler when that window closes. */
    registerRequestHandler(action: string, capability: string, handler: MiniAppActionHandler): void {
      boundBridge.registerRequestHandlerCapabilityHandler(action, capability, (caller, payloadJSON, reply) => {
        void Promise.resolve().then(() => handler({
          caller, parameters: JSON.parse(payloadJSON) as RuntimeJSONValue,
        })).then(value => {
          const encoded = JSON.stringify(value, (_key, item: unknown) => {
            if (typeof item === 'number' && !Number.isFinite(item)) {
              throw new Error('Action result contains a non-finite number.');
            }
            return item;
          });
          if (typeof encoded !== 'string') throw new Error('A MiniApp action must return a JSON value.');
          return encoded;
        }).then(
          encoded => reply(encoded, null),
          error => {
            let message = 'Action failed.';
            try {
              const display = error instanceof Error ? error.message : String(error);
              if (typeof display === 'string') message = display;
            } catch {}
            reply(null, message);
          },
        );
      });
    },
    files,
    apple: createAppleServices(appleTransport),
    workspace: createWorkspaceServices(appleTransport),
    assistant: createMiniAppAssistant(assistant),
    miniapps,
    liveActivities,
    startRuntime,
    executeRuntime(kind: HanlinRuntimeKind, source: string, options: RuntimeExecutionOptions = {}): Promise<RuntimeExecutionResult> {
      return startRuntime(kind, source, options).result;
    },
  };
}
