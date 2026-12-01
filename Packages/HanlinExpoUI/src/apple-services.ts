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
