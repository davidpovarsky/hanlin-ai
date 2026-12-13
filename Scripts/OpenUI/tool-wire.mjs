// Both upstream renderers return through the same existing Hanlin Host bridge.
// lang-core takes positional arguments and a raw result. react-lang's public
// toolProvider takes an MCP request object and decodes an MCP result envelope.
const invocationKeys = ['generation', 'invocationID', 'purpose', 'statementID', 'version'];
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function invocationID(crypto) {
  if (typeof crypto?.randomUUID === 'function') return crypto.randomUUID();
  // WK file origins need not expose the secure-context randomUUID convenience.
  // getRandomValues is real WebCrypto, including on those origins. Never use a
  // counter, timestamp or Math.random as a logical Host receipt identity.
  if (typeof crypto?.getRandomValues !== 'function') throw new Error('Secure tool invocation identity unavailable');
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

function validateInvocation(value, generation) {
  if (!value || typeof value !== 'object' || Array.isArray(value) ||
      JSON.stringify(Object.keys(value).sort()) !== JSON.stringify(invocationKeys) ||
      value.version !== 1 || typeof value.invocationID !== 'string' || !uuid.test(value.invocationID) ||
      (value.purpose !== 'query' && value.purpose !== 'explicitAction') ||
      typeof value.statementID !== 'string' || value.statementID.trim().length === 0 ||
      !Number.isSafeInteger(value.generation) || value.generation !== generation) {
    throw new Error('Invalid tool invocation context');
  }
  return value;
}

// options belongs to one actual original renderer generation. Legacy providers
// without options keep their original API/body; Home requires the typed context.
export function createHostToolProviders(post, options) {
  const assertCurrent = () => {
    if (!Number.isSafeInteger(options.generation) || options.generation < 0 ||
        typeof options.isCurrent !== 'function' || !options.isCurrent()) {
      throw new Error('Presentation replaced');
    }
  };
  const nativeToolProvider = {
    callTool(name, args, invocation) {
      const body = { kind: 'tool', name, args: JSON.parse(JSON.stringify(args)) };
      if (!options) return post(body);
      assertCurrent();
      body.invocation = validateInvocation(invocation, options.generation);
      body.generation = options.generation;
      // The original manager owns this invocation. No automatic resend occurs
      // here, especially when an action may have executed but its ACK was lost.
      return Promise.resolve(post(body)).then(result => { assertCurrent(); return result; });
    },
  };
  const reactToolProvider = {
    async callTool({ name, arguments: args = {}, hanlinInvocation }) {
      return { structuredContent: await nativeToolProvider.callTool(name, args, hanlinInvocation) };
    },
  };
  if (options) {
    const createInvocationContext = ({ purpose, statementID }) => {
      assertCurrent();
      return Object.freeze(validateInvocation({ version: 1,
        invocationID: invocationID(options.crypto ?? globalThis.crypto),
        purpose, statementID, generation: options.generation }, options.generation));
    };
    nativeToolProvider.createInvocationContext = createInvocationContext;
    reactToolProvider.createInvocationContext = createInvocationContext;
  }
  return { nativeToolProvider, reactToolProvider };
}
