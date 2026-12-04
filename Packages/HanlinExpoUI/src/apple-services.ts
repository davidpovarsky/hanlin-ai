/** Shared thin facade over the existing native Host Services transport. */
export type AppleJSON = null | boolean | number | string | AppleJSON[] | {[key: string]: AppleJSON};
export type AppleParameters = {[key: string]: AppleJSON};
export interface AppleCapabilityQuery {
  text?: string;
  family?: string;
  framework?: string;
  consumer?: 'swift' | 'sdk' | 'agent' | 'agentFreeCode' | 'node' | 'typescript' | 'python' | 'jsc' | 'expo' | 'nativescript' | 'builtinTool';
  implementedOnly?: boolean;
}
export interface AppleCapabilityDescriptor {
  operationID: string;
  frameworks: string[];
  family: string;
  requestSchemaJSON: string;
  responseSchemaJSON: string;
  exposure: Record<string, string>;
  [key: string]: unknown;
}
export interface AppleInvocationOptions { schemaRevision?: number }
export interface AppleNativeServices {
  /** Discover exact parameters, native availability requirements and implementation evidence. */
  catalog(query?: AppleCapabilityQuery): Promise<AppleCapabilityDescriptor[]>;
  /** Calls the operation's one native Swift implementation. A failed call is never retried. */
  invoke<T = AppleJSON>(operationID: string, parameters?: AppleParameters, options?: AppleInvocationOptions): Promise<T>;
}
export type AppleHostTransport = <T>(operation: string, payload: unknown) => Promise<T>;

export function createAppleServices(transport: AppleHostTransport): AppleNativeServices {
  return Object.freeze({
    async catalog(query: AppleCapabilityQuery = {}): Promise<AppleCapabilityDescriptor[]> {
      if (!query || typeof query !== 'object' || Array.isArray(query))
        return Promise.reject(new TypeError('Apple catalog query must be an object.'));
      validateAppleJSON(query);
      return transport('apple.catalog', query);
    },
    async invoke<T = AppleJSON>(operationID: string, parameters: AppleParameters = {}, options: AppleInvocationOptions = {}): Promise<T> {
      if (typeof operationID !== 'string' || operationID.length === 0 || operationID.includes('\0'))
        return Promise.reject(new TypeError('Apple operationID must be a nonempty string.'));
      if (!parameters || typeof parameters !== 'object' || Array.isArray(parameters))
        return Promise.reject(new TypeError('Apple parameters must be an object.'));
      if (!options || typeof options !== 'object' || Array.isArray(options) ||
          Object.keys(options).some(key => key !== 'schemaRevision'))
        return Promise.reject(new TypeError('Apple options accept only schemaRevision.'));
      const schemaRevision = options.schemaRevision ?? 1;
      if (!Number.isSafeInteger(schemaRevision) || schemaRevision < 1)
        return Promise.reject(new TypeError('Apple schemaRevision must be a positive integer.'));
      validateAppleJSON(parameters);
      return transport<T>('apple.invoke', {operationID, parameters, schemaRevision});
    },
  });
}

function validateAppleJSON(value: unknown, ancestors = new Set<object>()): void {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new TypeError('Apple payload requires finite JSON numbers.');
    return;
  }
  if (typeof value !== 'object' || Object.prototype.toString.call(value) !== '[object Object]' && !Array.isArray(value)
      || typeof (value as {toJSON?: unknown}).toJSON === 'function')
    throw new TypeError('Apple payload must contain only plain JSON objects and values.');
  if (ancestors.has(value)) throw new TypeError('Apple payload cannot contain a JSON cycle.');
  ancestors.add(value);
  for (const item of Array.isArray(value) ? value : Object.values(value)) validateAppleJSON(item, ancestors);
  ancestors.delete(value);
}

/** Workspace values are projections of the original Swift SDK, never access grants. */
export type AgentWorkspaceJSON = null | boolean | number | string | AgentWorkspaceJSON[] | {[key: string]: AgentWorkspaceJSON};
export interface AgentWorkspaceIdentity {
  app: string; account: string; workspace: string; space: string;
  conversationID: string; profileID?: string; isTemporary: boolean;
}
export interface AgentWorkspaceFileReference {
  virtualPath: string; area: 'data' | 'documents' | 'state' | 'cache';
  scope: 'app' | 'package' | 'agent' | 'system' | 'shared'; ownerID?: string;
  agentWorkspace?: AgentWorkspaceIdentity;
  fileName: string; mimeType: string; byteCount: number; sha256: string;
}
export type AgentWorkspaceRetention = {kind: 'durable'; expiresAt?: never} | {kind: 'cache'; expiresAt?: string};
export interface AgentWorkspaceVersionReference { id: string; version: number; sha256: string }
export interface AgentWorkspaceArtifact {
  id: string; version: number; metadataRevision: number; referenceID: string;
  owner: AgentWorkspaceIdentity; title: string; mimeType: string; byteCount: number; sha256: string;
  createdAt: string; updatedAt: string; removedAt?: string;
  source: {kind: 'toolResult'; resultReference: string; file?: never}
    | {kind: 'hostFile'; file: AgentWorkspaceFileReference; resultReference?: never};
  provenance: {call?: Record<string, AgentWorkspaceJSON>; workflowRunID?: string; checkpointPath?: string};
  dependencies: AgentWorkspaceVersionReference[]; retention: AgentWorkspaceRetention;
}
export interface AgentWorkspaceVersionOptions {
  artifactID?: string; expectedLatestVersion?: number;
  retention?: AgentWorkspaceRetention; dependencies?: AgentWorkspaceVersionReference[];
}
export type AgentWorkspaceCommand =
  | {operation: 'list'; includeAllVersions?: boolean; includeRemoved?: boolean; offset?: number; limit?: number}
  | {operation: 'get'; reference: string}
  | {operation: 'read'; reference: string; offset?: number; limit?: number; encoding?: 'text' | 'base64'}
  | ({operation: 'create'; title: string; mimeType?: string} & AgentWorkspaceVersionOptions
      & ({text: string; dataBase64?: never} | {dataBase64: string; text?: never}))
  | ({operation: 'register'; file: AgentWorkspaceFileReference; title?: string} & AgentWorkspaceVersionOptions)
  | {operation: 'update'; reference: string; expectedMetadataRevision: number; title?: string; retention?: AgentWorkspaceRetention}
  | {operation: 'export'; reference: string; fileName: string}
  | {operation: 'restore'; reference: string; expectedLatestVersion: number; fileName: string}
  | {operation: 'forget'; reference: string; expectedMetadataRevision: number}
  | {operation: 'cleanup'};
export interface AgentWorkspaceFileReceipt {
  file: AgentWorkspaceFileReference; artifact?: AgentWorkspaceArtifact; registrationError?: string;
  /** False still acknowledges publication; callers must not automatically repeat it. */
  publicationDurable?: boolean;
}
export interface AgentWorkspaceResults {
  list: {artifacts: AgentWorkspaceArtifact[]; total: number; offset: number; nextOffset: number | null};
  get: AgentWorkspaceArtifact;
  read: {reference: string; encoding: 'text' | 'base64'; content: string; offset: number;
    bytes: number; totalBytes: number; nextOffset: number | null};
  create: AgentWorkspaceArtifact; register: AgentWorkspaceArtifact; update: AgentWorkspaceArtifact;
  export: AgentWorkspaceFileReceipt; restore: AgentWorkspaceFileReceipt;
  forget: {forgottenReference: string; canonicalEffectReceiptsPreserved: true};
  cleanup: {removedExpiredCacheReferences: string[]};
}
export type AgentWorkspaceResponse<C extends AgentWorkspaceCommand = AgentWorkspaceCommand> =
  C extends AgentWorkspaceCommand ? {
    schemaRevision: 1; operation: C['operation'];
    effectState: C['operation'] extends 'list' | 'get' | 'read' ? 'confirmedNoEffect' : 'confirmedCommitted';
    authorityCurrent: boolean; result: AgentWorkspaceResults[C['operation']];
  } : never;
export interface AgentWorkspaceServices {
  /** Uses the handle issued to this execution. An owner cannot be selected in JSON. */
  invoke<C extends AgentWorkspaceCommand>(command: C): Promise<AgentWorkspaceResponse<C>>;
}

export function createWorkspaceServices(transport: AppleHostTransport): AgentWorkspaceServices {
  return Object.freeze({
    async invoke<C extends AgentWorkspaceCommand>(command: C): Promise<AgentWorkspaceResponse<C>> {
      if (!command || typeof command !== 'object' || Array.isArray(command))
        throw new TypeError('Workspace command must be a JSON object.');
      validateAppleJSON(command);
      return transport<AgentWorkspaceResponse<C>>('agent.workspace', command);
    },
  });
}
