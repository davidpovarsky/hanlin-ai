export type MiniAppJSONValue = null | boolean | number | string | MiniAppJSONValue[] | { [key: string]: MiniAppJSONValue };

export interface MiniAppActionInvocation {
  id: string;
  /** Native delivery identity; absent only on the legacy no-token transport. */
  deliveryID?: string;
  action: string;
  caller: string;
  parameters: MiniAppJSONValue;
}

export type MiniAppActionHandler = (invocation: MiniAppActionInvocation) => MiniAppJSONValue | Promise<MiniAppJSONValue>;
export type MiniAppActionHandlers = Readonly<Record<string, MiniAppActionHandler>>;
export type MiniAppInvoke = <T>(operation: string, payload: unknown) => Promise<T>;

function snapshotJSONValue(value: unknown, ancestors = new Set<object>()): MiniAppJSONValue {
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return value;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new Error('Action result contains a non-finite number.');
    return value;
  }
  if (typeof value !== 'object') throw new Error('Action result contains a non-JSON value.');
  if (ancestors.has(value)) throw new Error('Action result contains a cycle.');
  ancestors.add(value);
  try {
    if (Array.isArray(value)) {
      const snapshot: MiniAppJSONValue[] = [];
      for (const item of value) snapshot.push(snapshotJSONValue(item, ancestors));
      return snapshot;
    } else {
      const prototype = Object.getPrototypeOf(value);
      if (prototype !== Object.prototype && prototype !== null) throw new Error('Action result must contain plain JSON objects.');
      const snapshot: Record<string, MiniAppJSONValue> = Object.create(null);
      for (const [key, item] of Object.entries(value)) snapshot[key] = snapshotJSONValue(item, ancestors);
      return snapshot;
    }
  } finally { ancestors.delete(value); }
}

/** Serves a complete handler table for the lifetime of this Expo session.
 * The returned promise remains pending while serving, and rejects on transport
 * errors. It serves one handler at a time and awaits its completion ACK before
 * reading again. Only that sequential runtime path uses the native one-slot
 * delivered-cancellation acknowledgement; it never publishes a cancelled result.
 */
export async function serveMiniAppActions(invoke: MiniAppInvoke, handlers: MiniAppActionHandlers): Promise<void> {
  await invoke('actions.register', { names: Object.keys(handlers) });
  for (;;) {
    const request = await invoke<MiniAppActionInvocation>('actions.next', {});
    // Pin transport identity before the mutable invocation reaches user code.
    const invocationID = request.id;
    const deliveryID = request.deliveryID;
    if (deliveryID !== undefined && (typeof deliveryID !== 'string' || deliveryID.length === 0)) {
      throw new Error('Invalid action delivery identity.');
    }
    let response: { id: string; deliveryID?: string; value?: MiniAppJSONValue; error?: string };
    try {
      const handler = handlers[request.action];
      if (!handler) throw new Error(`No registered handler for ${request.action}`);
      const value = await handler(request);
      if (value === undefined) throw new Error('An action must return a JSON value (use null for no result).');
      // Verify the result before claiming success; cyclic and non-JSON data
      // must not leave the native invocation awaiting an impossible response.
      // Serialize only the checked snapshot, never re-read source getters or toJSON.
      const snapshot = snapshotJSONValue(value);
      const encoded = JSON.stringify(snapshot);
      if (encoded === undefined) throw new Error('Action result is not JSON serializable.');
      response = { id: invocationID, value: JSON.parse(encoded) as MiniAppJSONValue };
    } catch (error) {
      let message = 'Action failed.';
      try {
        const displayed = error instanceof Error ? error.message : String(error);
        if (typeof displayed === 'string') message = displayed;
      } catch {
        // A rejected value must not turn display formatting into a transport failure.
      }
      response = { id: invocationID, error: message };
    }
    if (deliveryID !== undefined) response.deliveryID = deliveryID;
    // Deliberately outside the handler catch: unknown IDs, malformed tokens,
    // authorization and transport failures must still stop this service.
    const acknowledgement = await invoke<unknown>('actions.complete', response);
    const ack = acknowledgement !== null && typeof acknowledgement === 'object'
      ? acknowledgement as Record<string, unknown> : undefined;
    if (deliveryID !== undefined) {
      if (ack?.ok !== true || ack.id !== invocationID || ack.deliveryID !== deliveryID ||
          (ack.disposition !== 'completed' && ack.disposition !== 'cancelled')) {
        throw new Error('Invalid action completion acknowledgement.');
      }
    } else if (ack && 'disposition' in ack) {
      // Preserve the old {ok:true} protocol without accepting a fabricated
      // cancellation for a request that never received a delivery identity.
      throw new Error('Invalid action completion acknowledgement.');
    }
  }
}
