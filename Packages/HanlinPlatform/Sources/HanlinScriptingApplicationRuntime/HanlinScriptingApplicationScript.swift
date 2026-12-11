@MainActor
enum HanlinScriptingApplicationScript {
    static let bootstrap = #"""
    (() => {
      "use strict";
      const state = [];
      const effects = new Map();
      const handlers = new Map();
      const contexts = new Map();
      let navigationDestinationBuilders = [];
      let hookCursor = 0;
      let handlerCursor = 0;
      let presentedElement = null;
      let dismissPresentation = null;
      let rendering = false;
      let renderPending = false;
      let renderScheduled = false;
      let scrollRevision = 0;
      let scrollTarget = null;
      let scrollAnchor = null;
      let nativeRequestCounter = 0;
      const nativeRequests = new Map();
      const assistantStreams = new Map();

      function nativeError(value) {
        const error = new Error(value?.message || "The native operation failed.");
        error.name = value?.name || "Error";
        error.code = value?.code || "native_failure";
        return error;
      }

      function decodeNativeResult(json) {
        const result = JSON.parse(json);
        if (!result.ok) throw nativeError(result.error);
        return result.value;
      }

      function nativeCallSync(operation, payload = {}) {
        return decodeNativeResult(__hanlinNativeFileSync(operation, JSON.stringify(payload)));
      }

      function nativeCallAsync(operation, payload = {}, signal = null) {
        if (signal?.aborted) return Promise.reject(signal.reason ?? abortError());
        const id = `native-${++nativeRequestCounter}`;
        return new Promise((resolve, reject) => {
          const onAbort = () => {
            if (!nativeRequests.delete(id)) return;
            __hanlinCancelNative(id);
            reject(signal.reason ?? abortError());
          };
          if (signal) signal.addEventListener("abort", onAbort);
          nativeRequests.set(id, { resolve, reject, signal, onAbort });
          __hanlinNativeAsync(id, operation, JSON.stringify(payload));
        });
      }

      globalThis.MiniApps = Object.freeze({
        getContext: () => nativeCallAsync("miniapps.context").then(JSON.parse),
        complete: async result => {
          const receipt = JSON.parse(await nativeCallAsync("miniapps.complete", result));
          void nativeCallAsync("miniapps.return").catch(() => {});
          return receipt;
        },
        cancel: async () => {
          const receipt = JSON.parse(await nativeCallAsync("miniapps.cancel"));
          void nativeCallAsync("miniapps.return").catch(() => {});
          return receipt;
        },
        readAttachment: id => nativeCallAsync("miniapps.readAttachment", {id}).then(JSON.parse),
        writeAttachment: file => nativeCallAsync("miniapps.writeAttachment", file).then(JSON.parse)
      });

      function resolveNativeRequest(id, json) {
        const request = nativeRequests.get(id);
        if (!request) return;
        nativeRequests.delete(id);
        request.signal?.removeEventListener("abort", request.onAbort);
        try { request.resolve(decodeNativeResult(json)); }
        catch (error) { request.reject(error); }
      }

      class HanlinAssistantStream {
        constructor(id) {
          this.id = id;
          this.queue = [];
          this.waiter = null;
          this.terminalError = null;
          this.finished = false;
          this.cancelled = false;
        }
        [Symbol.asyncIterator]() { return this; }
        next() {
          if (this.queue.length > 0) return Promise.resolve({ value: this.queue.shift(), done: false });
          if (this.terminalError) return Promise.reject(this.terminalError);
          if (this.finished) return Promise.resolve({ value: undefined, done: true });
          if (this.waiter) return Promise.reject(new TypeError("Assistant streams must be read sequentially"));
          return new Promise((resolve, reject) => { this.waiter = { resolve, reject }; });
        }
        return() {
          if (!this.finished && !this.cancelled) {
            this.cancelled = true;
            assistantStreams.delete(this.id);
            __hanlinCancelNative(this.id);
          }
          this.finished = true;
          this.waiter?.resolve({ value: undefined, done: true });
          this.waiter = null;
          this.queue.length = 0;
          return Promise.resolve({ value: undefined, done: true });
        }
        push(chunk) {
          if (this.finished || this.cancelled) return;
          if (this.waiter) {
            const waiter = this.waiter;
            this.waiter = null;
            waiter.resolve({ value: chunk, done: false });
          } else {
            if (this.queue.length >= 256) {
              this.fail(new Error("Assistant stream buffer limit exceeded"));
              __hanlinCancelNative(this.id);
              return;
            }
            this.queue.push(chunk);
          }
        }
        finish() {
          if (this.finished || this.cancelled) return;
          this.finished = true;
          assistantStreams.delete(this.id);
          this.waiter?.resolve({ value: undefined, done: true });
          this.waiter = null;
        }
        fail(error) {
          if (this.finished || this.cancelled) return;
          this.finished = true;
          this.terminalError = error;
          assistantStreams.delete(this.id);
          this.waiter?.reject(error);
          this.waiter = null;
          this.queue.length = 0;
        }
      }

      function receiveAssistantChunk(id, json) {
        const stream = assistantStreams.get(id);
        if (!stream) return;
        let result;
        try { result = JSON.parse(json); }
        catch (_) { stream.fail(new Error("The Assistant bridge returned invalid JSON.")); return; }
        if (!result.ok) { stream.fail(nativeError(result.error)); return; }
        if (result.value === null) { stream.finish(); return; }
        stream.push(result.value);
      }

      function normalizeAssistantProvider(provider) {
        if (provider == null) return null;
        if (["openai", "gemini", "anthropic", "deepseek", "openrouter"].includes(provider)) {
          return provider;
        }
        if (typeof provider === "object" && provider !== null
            && Object.keys(provider).length === 1
            && typeof provider.custom === "string" && provider.custom.length > 0) {
          return { custom: provider.custom };
        }
        throw new TypeError("Invalid Assistant provider");
      }

      function validateAssistantContent(content, depth = 0) {
        if (depth > 16) throw new TypeError("Assistant message content is too deeply nested");
        if (typeof content === "string") return;
        if (Array.isArray(content)) {
          if (content.length > 64) throw new TypeError("Assistant message content is too large");
          content.forEach(item => validateAssistantContent(item, depth + 1));
          return;
        }
        if (!content || typeof content !== "object") throw new TypeError("Invalid Assistant message content");
        if (content.type === "text" && typeof content.content === "string") return;
        if (content.type === "image" && typeof content.content === "string"
            && content.content.startsWith("data:image/") && content.content.includes(";base64,")) return;
        if (content.type === "document" && content.content && typeof content.content === "object"
            && typeof content.content.mediaType === "string"
            && typeof content.content.data === "string") return;
        throw new TypeError("Invalid Assistant message content");
      }

      function normalizeAssistantMessages(messages) {
        const values = Array.isArray(messages) ? messages : [messages];
        if (values.length === 0 || values.length > 128) throw new TypeError("Assistant messages are required");
        return values.map(message => {
          if (!message || (message.role !== "user" && message.role !== "assistant")) {
            throw new TypeError("Invalid Assistant message role");
          }
          validateAssistantContent(message.content);
          return { role: message.role, content: message.content };
        });
      }

      function validateAssistantSchema(schema, state = { nodes: 0 }, depth = 0) {
        if (!schema || typeof schema !== "object" || Array.isArray(schema) || depth > 32) {
          throw new TypeError("Invalid Assistant JSON schema");
        }
        if (++state.nodes > 4096) throw new TypeError("Assistant JSON schema is too large");
        if (!["string", "number", "boolean", "object", "array"].includes(schema.type)) {
          throw new TypeError("Invalid Assistant JSON schema type");
        }
        if (typeof schema.description !== "string") throw new TypeError("Assistant schema descriptions are required");
        if (schema.required !== undefined && typeof schema.required !== "boolean") {
          throw new TypeError("Invalid Assistant schema required flag");
        }
        if (schema.type === "object") {
          if (!schema.properties || typeof schema.properties !== "object" || Array.isArray(schema.properties)) {
            throw new TypeError("Assistant object schemas require properties");
          }
          for (const value of Object.values(schema.properties)) validateAssistantSchema(value, state, depth + 1);
        }
        if (schema.type === "array") validateAssistantSchema(schema.items, state, depth + 1);
        return schema;
      }

      function startAssistantStream(payload) {
        const id = `assistant-${++nativeRequestCounter}`;
        const stream = new HanlinAssistantStream(id);
        assistantStreams.set(id, stream);
        __hanlinNativeAssistantStart(id, JSON.stringify(payload));
        return stream;
      }

      class HanlinDOMException extends Error {
        constructor(message = "", name = "Error") { super(message); this.name = name; }
        get code() { return this.name === "AbortError" ? 20 : this.name === "TimeoutError" ? 23 : 0; }
      }

      function abortError(message = "The operation was aborted.") { return new HanlinDOMException(message, "AbortError"); }
      function timeoutError(message = "The operation timed out.") { return new HanlinDOMException(message, "TimeoutError"); }

      class HanlinAbortEvent {
        constructor(signal) { this.type = "abort"; this.target = signal; }
      }

      class HanlinAbortSignal {
        constructor() { this.aborted = false; this.reason = undefined; this.onabort = null; this.listeners = new Set(); }
        throwIfAborted() { if (this.aborted) throw this.reason ?? abortError(); }
        addEventListener(type, listener) { if (type === "abort" && typeof listener === "function") this.listeners.add(listener); }
        removeEventListener(type, listener) { if (type === "abort") this.listeners.delete(listener); }
        _abort(reason) {
          if (this.aborted) return;
          this.aborted = true;
          this.reason = reason === undefined ? abortError() : reason;
          const event = new HanlinAbortEvent(this);
          try { this.onabort?.(event); } catch (_) {}
          for (const listener of [...this.listeners]) { try { listener(event); } catch (_) {} }
          this.listeners.clear();
        }
        static abort(reason) { const signal = new HanlinAbortSignal(); signal._abort(reason); return signal; }
        static timeout(delay) {
          const milliseconds = Number(delay);
          if (!Number.isFinite(milliseconds) || milliseconds < 0) throw new TypeError("Delay must be a non-negative finite number");
          const controller = new HanlinAbortController();
          nativeCallAsync("runtime.delay", { milliseconds }).then(
            () => controller.abort(timeoutError()),
            error => { if (error?.name !== "AbortError") controller.abort(error); }
          );
          return controller.signal;
        }
        static any(signals) {
          const controller = new HanlinAbortController();
          for (const signal of signals) {
            if (signal.aborted) { controller.abort(signal.reason); break; }
            signal.addEventListener("abort", () => controller.abort(signal.reason));
          }
          return controller.signal;
        }
      }

      class HanlinAbortController {
        constructor() { this.signal = new HanlinAbortSignal(); }
        abort(reason) { this.signal._abort(reason); }
      }

      function utf8Bytes(value) {
        const encoded = unescape(encodeURIComponent(String(value)));
        return Uint8Array.from(encoded, character => character.charCodeAt(0));
      }

      function utf8String(bytes) {
        let binary = "";
        for (let index = 0; index < bytes.length; index += 0x8000) {
          binary += String.fromCharCode(...bytes.subarray(index, index + 0x8000));
        }
        try { return decodeURIComponent(escape(binary)); }
        catch (_) { return binary.replace(/[^\x00-\x7f]/g, "\ufffd"); }
      }

      const base64Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
      function bytesToBase64(bytes) {
        let output = "";
        for (let index = 0; index < bytes.length; index += 3) {
          const first = bytes[index];
          const second = index + 1 < bytes.length ? bytes[index + 1] : 0;
          const third = index + 2 < bytes.length ? bytes[index + 2] : 0;
          const value = (first << 16) | (second << 8) | third;
          output += base64Alphabet[(value >>> 18) & 63];
          output += base64Alphabet[(value >>> 12) & 63];
          output += index + 1 < bytes.length ? base64Alphabet[(value >>> 6) & 63] : "=";
          output += index + 2 < bytes.length ? base64Alphabet[value & 63] : "=";
        }
        return output;
      }

      function base64ToBytes(value) {
        const input = String(value).replace(/\s+/g, "");
        if (input.length % 4 !== 0 || /[^A-Za-z0-9+/=]/.test(input)) return null;
        const output = [];
        for (let index = 0; index < input.length; index += 4) {
          const a = base64Alphabet.indexOf(input[index]);
          const b = base64Alphabet.indexOf(input[index + 1]);
          const c = input[index + 2] === "=" ? 0 : base64Alphabet.indexOf(input[index + 2]);
          const d = input[index + 3] === "=" ? 0 : base64Alphabet.indexOf(input[index + 3]);
          if (a < 0 || b < 0 || c < 0 || d < 0) return null;
          const combined = (a << 18) | (b << 12) | (c << 6) | d;
          output.push((combined >>> 16) & 255);
          if (input[index + 2] !== "=") output.push((combined >>> 8) & 255);
          if (input[index + 3] !== "=") output.push(combined & 255);
        }
        return Uint8Array.from(output);
      }

      class HanlinData {
        constructor(bytes) { this.bytes = Uint8Array.from(bytes ?? []); }
        get size() { return this.bytes.length; }
        resetBytes(startIndex, endIndex) { this.bytes.fill(0, startIndex, endIndex); }
        advanced(amount) { return new HanlinData(this.bytes.slice(amount)); }
        replaceSubrange(startIndex, endIndex, data) {
          const output = new Uint8Array(this.size - (endIndex - startIndex) + data.size);
          output.set(this.bytes.slice(0, startIndex));
          output.set(data.bytes, startIndex);
          output.set(this.bytes.slice(endIndex), startIndex + data.size);
          this.bytes = output;
        }
        slice(start = 0, end = this.size) { return new HanlinData(this.bytes.slice(start, end)); }
        append(other) {
          const output = new Uint8Array(this.size + other.size);
          output.set(this.bytes); output.set(other.bytes, this.size); this.bytes = output;
        }
        getBytes() { return this.toUint8Array(); }
        toUint8Array() { return new Uint8Array(this.bytes); }
        toArrayBuffer() { return this.toUint8Array().buffer; }
        toBase64String() { return bytesToBase64(this.bytes); }
        toHexString() { return [...this.bytes].map(value => value.toString(16).padStart(2, "0")).join(""); }
        toRawString(encoding = "utf8") {
          if (!["utf8", "utf-8", "ascii"].includes(encoding)) throw new Error("HANLIN_DATA:unsupported_encoding");
          return encoding === "ascii" ? String.fromCharCode(...this.bytes) : utf8String(this.bytes);
        }
        toDecodedString(encoding = "utf8") { return this.toRawString(encoding); }
        toIntArray() { return [...this.bytes]; }
        static fromIntArray(value) { return new HanlinData(Uint8Array.from(value)); }
        static fromString(value, encoding) { return this.fromRawString(value, encoding); }
        static fromRawString(value, encoding = "utf8") {
          if (!["utf8", "utf-8", "ascii"].includes(encoding)) throw new Error("HANLIN_DATA:unsupported_encoding");
          return new HanlinData(encoding === "ascii" ? Uint8Array.from([...String(value)], item => item.charCodeAt(0) & 255) : utf8Bytes(value));
        }
        static fromFile(path) {
          try { return new HanlinData(base64ToBytes(nativeCallSync("file.readData", { path }))); }
          catch (_) { return null; }
        }
        static fromArrayBuffer(value) { return value?.byteLength ? new HanlinData(new Uint8Array(value)) : null; }
        static fromUint8Array(value) { return value?.byteLength ? new HanlinData(value) : null; }
        static fromBase64String(value) { const bytes = base64ToBytes(value); return bytes ? new HanlinData(bytes) : null; }
        static fromHexString(value) {
          const text = String(value); if (text.length % 2 || /[^0-9a-f]/i.test(text)) return null;
          return new HanlinData(Uint8Array.from(text.match(/../g) ?? [], item => parseInt(item, 16)));
        }
        static combine(values) {
          const output = new HanlinData(); for (const value of values) output.append(value); return output;
        }
        static fromJPEG(image, compressionQuality = 1) {
          if (!(image instanceof HanlinUIImage)) return null;
          if (typeof compressionQuality !== "number" || !Number.isFinite(compressionQuality)
              || compressionQuality < 0 || compressionQuality > 1) return null;
          return image.toJPEGData(compressionQuality);
        }
        static fromPNG(image) {
          return image instanceof HanlinUIImage ? image.toPNGData() : null;
        }
      }

      class HanlinUIImage {
        constructor(encodedData) {
          if (!(encodedData instanceof HanlinData) || encodedData.size === 0) {
            throw new TypeError("UIImage requires non-empty encoded image data");
          }
          this._encodedData = encodedData.slice();
          this.size = Object.freeze({ width: 0, height: 0 });
          this.scale = 1;
          this.imageOrientation = "up";
        }
        toJPEGData(compressionQuality = 1) {
          if (typeof compressionQuality !== "number" || !Number.isFinite(compressionQuality)
              || compressionQuality < 0 || compressionQuality > 1) return null;
          try {
            const base64 = decodeNativeResult(__hanlinNativeImageJPEG(
              this._encodedData.toBase64String(), compressionQuality
            ));
            return HanlinData.fromBase64String(base64);
          } catch (_) { return null; }
        }
        toPNGData() { return null; }
        toBase64String() { return this._encodedData.toBase64String(); }
        static fromData(data) {
          try { return data instanceof HanlinData && data.size > 0 ? new HanlinUIImage(data) : null; }
          catch (_) { return null; }
        }
        static fromFile(path) {
          try { return this.fromData(HanlinData.fromFile(path)); }
          catch (_) { return null; }
        }
        static fromBase64String(value) { return this.fromData(HanlinData.fromBase64String(value)); }
      }

      function cryptoCall(operation, payload) {
        return decodeNativeResult(__hanlinNativeCrypto(operation, JSON.stringify(payload)));
      }
      function cryptoData(value, name) {
        if (!(value instanceof HanlinData) || value.size > 4 * 1024 * 1024) {
          throw new TypeError(`Crypto ${name} must be bounded Data`);
        }
        return value.toBase64String();
      }
      function cryptoDigest(operation, data) {
        return HanlinData.fromBase64String(cryptoCall(operation, { data: cryptoData(data, "data") }));
      }
      function cryptoHMAC(operation, data, key) {
        return HanlinData.fromBase64String(cryptoCall(operation, {
          data: cryptoData(data, "data"), key: cryptoData(key, "key")
        }));
      }
      const Crypto = Object.freeze({
        generateSymmetricKey(size = 256) {
          if (![128, 192, 256].includes(size)) throw new RangeError("Crypto key size must be 128, 192, or 256 bits");
          return HanlinData.fromBase64String(cryptoCall("generateKey", { size }));
        },
        md5(data) { return cryptoDigest("md5", data); },
        sha1(data) { return cryptoDigest("sha1", data); },
        sha256(data) { return cryptoDigest("sha256", data); },
        sha384(data) { return cryptoDigest("sha384", data); },
        sha512(data) { return cryptoDigest("sha512", data); },
        hmacMD5(data, key) { return cryptoHMAC("hmacMD5", data, key); },
        hmacSHA1(data, key) { return cryptoHMAC("hmacSHA1", data, key); },
        hmacSHA224() { throw new Error("Crypto.hmacSHA224 is unavailable"); },
        hmacSHA256(data, key) { return cryptoHMAC("hmacSHA256", data, key); },
        hmacSHA384(data, key) { return cryptoHMAC("hmacSHA384", data, key); },
        hmacSHA512(data, key) { return cryptoHMAC("hmacSHA512", data, key); },
        encryptAESGCM(data, key, options = {}) {
          if (!options || typeof options !== "object" || Array.isArray(options)) throw new TypeError("Crypto AES options are invalid");
          try {
            const value = cryptoCall("encryptAESGCM", {
              data: cryptoData(data, "data"), key: cryptoData(key, "key"),
              iv: options.iv == null ? null : cryptoData(options.iv, "iv"),
              aad: options.aad == null ? null : cryptoData(options.aad, "aad")
            });
            return HanlinData.fromBase64String(value);
          } catch (_) { return null; }
        },
        decryptAESGCM(data, key, aad = null) {
          try {
            const value = cryptoCall("decryptAESGCM", {
              data: cryptoData(data, "data"), key: cryptoData(key, "key"),
              aad: aad == null ? null : cryptoData(aad, "aad")
            });
            return HanlinData.fromBase64String(value);
          } catch (_) { return null; }
        }
      });
      const UUID = Object.freeze({ string() { return cryptoCall("uuid", {}); } });

      function normalizePath(path) {
        if (typeof path !== "string") throw new TypeError("Path must be a string");
        if (!path) return ".";
        const absolute = path.startsWith("/");
        const trailing = path.endsWith("/");
        const parts = [];
        for (const part of path.split("/")) {
          if (!part || part === ".") continue;
          if (part === "..") {
            if (parts.length && parts[parts.length - 1] !== "..") parts.pop();
            else if (!absolute) parts.push("..");
          } else parts.push(part);
        }
        let result = `${absolute ? "/" : ""}${parts.join("/")}`;
        if (!result) result = absolute ? "/" : ".";
        if (trailing && result !== "/" && result !== ".") result += "/";
        return result;
      }

      const Path = Object.freeze({
        sep: "/", delimiter: ":", normalize: normalizePath,
        isAbsolute(path) { if (typeof path !== "string") throw new TypeError("Path must be a string"); return path.startsWith("/"); },
        join(...parts) {
          if (parts.some(part => typeof part !== "string")) throw new TypeError("Path segments must be strings");
          return normalizePath(parts.filter(Boolean).join("/"));
        },
        dirname(path) {
          const normalized = normalizePath(path).replace(/\/+$/, "");
          if (normalized === "/") return "/";
          const index = normalized.lastIndexOf("/");
          if (index < 0) return ".";
          return index === 0 ? "/" : normalized.slice(0, index);
        },
        basename(path, extension = "") {
          const normalized = normalizePath(path).replace(/\/+$/, "");
          let base = normalized.slice(normalized.lastIndexOf("/") + 1);
          if (extension && base.endsWith(extension)) base = base.slice(0, -extension.length);
          return base;
        },
        extname(path) {
          const base = this.basename(path); const index = base.lastIndexOf(".");
          return index <= 0 ? "" : base.slice(index);
        },
        parse(path) {
          const root = this.isAbsolute(path) ? "/" : ""; const dir = this.dirname(path);
          const base = this.basename(path); const ext = this.extname(path);
          return { root, dir, base, ext, name: ext ? base.slice(0, -ext.length) : base };
        }
      });

      const fileInfo = decodeNativeResult(__hanlinNativeFileInfo());
      function filePayload(path, extra = {}) { return { path: normalizePath(path), ...extra }; }
      const FileManager = {
        ...fileInfo,
        mimeType(path) { return nativeCallSync("file.mimeType", filePayload(path)); },
        createDirectory(path, recursive = false) { return nativeCallAsync("file.createDirectory", filePayload(path, { recursive })); },
        createDirectorySync(path, recursive = false) { nativeCallSync("file.createDirectory", filePayload(path, { recursive })); },
        copyFile(path, newPath) { return nativeCallAsync("file.copy", filePayload(path, { newPath: normalizePath(newPath) })); },
        copyFileSync(path, newPath) { nativeCallSync("file.copy", filePayload(path, { newPath: normalizePath(newPath) })); },
        readDirectory(path, recursive = false) { return nativeCallAsync("file.readDirectory", filePayload(path, { recursive })); },
        readDirectorySync(path, recursive = false) { return nativeCallSync("file.readDirectory", filePayload(path, { recursive })); },
        exists(path) { return nativeCallAsync("file.exists", filePayload(path)); },
        existsSync(path) { return nativeCallSync("file.exists", filePayload(path)); },
        isFile(path) { return nativeCallAsync("file.isFile", filePayload(path)); },
        isFileSync(path) { return nativeCallSync("file.isFile", filePayload(path)); },
        isDirectory(path) { return nativeCallAsync("file.isDirectory", filePayload(path)); },
        isDirectorySync(path) { return nativeCallSync("file.isDirectory", filePayload(path)); },
        isLink(path) { return nativeCallAsync("file.isLink", filePayload(path)); },
        isLinkSync(path) { return nativeCallSync("file.isLink", filePayload(path)); },
        readAsData(path) { return nativeCallAsync("file.readData", filePayload(path)).then(value => HanlinData.fromBase64String(value)); },
        readAsDataSync(path) { return HanlinData.fromBase64String(nativeCallSync("file.readData", filePayload(path))); },
        readAsBytes(path) { return this.readAsData(path).then(value => value.toUint8Array()); },
        readAsBytesSync(path) { return this.readAsDataSync(path).toUint8Array(); },
        readAsString(path, encoding = "utf8") { return this.readAsData(path).then(value => value.toRawString(encoding)); },
        readAsStringSync(path, encoding = "utf8") { return this.readAsDataSync(path).toRawString(encoding); },
        writeAsData(path, data) { return nativeCallAsync("file.writeData", filePayload(path, { base64: data.toBase64String() })); },
        writeAsDataSync(path, data) { nativeCallSync("file.writeData", filePayload(path, { base64: data.toBase64String() })); },
        writeAsBytes(path, data) { return this.writeAsData(path, new HanlinData(data)); },
        writeAsBytesSync(path, data) { this.writeAsDataSync(path, new HanlinData(data)); },
        writeAsString(path, value, encoding = "utf8") { return this.writeAsData(path, HanlinData.fromRawString(value, encoding)); },
        writeAsStringSync(path, value, encoding = "utf8") { this.writeAsDataSync(path, HanlinData.fromRawString(value, encoding)); },
        appendData(path, data) { return nativeCallAsync("file.appendData", filePayload(path, { base64: data.toBase64String() })); },
        appendDataSync(path, data) { nativeCallSync("file.appendData", filePayload(path, { base64: data.toBase64String() })); },
        appendText(path, value, encoding = "utf8") { return this.appendData(path, HanlinData.fromRawString(value, encoding)); },
        appendTextSync(path, value, encoding = "utf8") { this.appendDataSync(path, HanlinData.fromRawString(value, encoding)); },
        stat(path) { return nativeCallAsync("file.stat", filePayload(path)); },
        statSync(path) { return nativeCallSync("file.stat", filePayload(path)); },
        rename(path, newPath) { return nativeCallAsync("file.rename", filePayload(path, { newPath: normalizePath(newPath) })); },
        renameSync(path, newPath) { nativeCallSync("file.rename", filePayload(path, { newPath: normalizePath(newPath) })); },
        remove(path) { return nativeCallAsync("file.remove", filePayload(path)); },
        removeSync(path) { nativeCallSync("file.remove", filePayload(path)); },
        isBinaryFile(path) { return this.readAsData(path).then(value => value.toIntArray().includes(0)); },
        isBinaryFileSync(path) { return this.readAsDataSync(path).toIntArray().includes(0); },
        isFileStoredIniCloud() { return false; }, isiCloudFileDownloaded() { return false; },
        downloadFileFromiCloud() { return Promise.resolve(false); },
        addFileBookmark(path, name = null) {
          return nativeCallSync("file.addBookmark", filePayload(path, { name }));
        },
        removeFileBookmark(name) { return nativeCallSync("file.removeBookmark", { name }); },
        bookmarkExists(name) { return nativeCallSync("file.bookmarkExists", { name }); },
        getAllFileBookmarks() { return nativeCallSync("file.allBookmarks", {}); },
        bookmarkedPath(name) { return nativeCallSync("file.bookmarkedPath", { name }); }
      };
      Object.defineProperties(FileManager, {
        iCloudDocumentsDirectory: { get() { throw new Error("HANLIN_FILE:iCloud_unavailable"); } },
        webDAVDocumentsDirectory: { get() { throw new Error("HANLIN_FILE:webdav_unavailable"); } }
      });
      Object.freeze(FileManager);

      class HanlinHeaders {
        constructor(initial = undefined) {
          this.store = new Map();
          if (initial instanceof HanlinHeaders) {
            for (const [name, value] of initial.rawEntries()) this.append(name, value);
          } else if (Array.isArray(initial)) {
            for (const pair of initial) {
              if (!Array.isArray(pair) || pair.length !== 2) throw new TypeError("Invalid header pair");
              this.append(pair[0], pair[1]);
            }
          } else if (initial && typeof initial === "object") {
            for (const [name, value] of Object.entries(initial)) this.append(name, value);
          }
        }
        normalizeName(name) {
          const value = String(name).trim().toLowerCase();
          if (!value || /[^!#$%&'*+.^_`|~0-9a-z-]/.test(value)) throw new TypeError("Invalid header name");
          return value;
        }
        normalizeValue(value) { return String(value).trim(); }
        append(name, value) {
          const key = this.normalizeName(name); const normalized = this.normalizeValue(value);
          const entry = this.store.get(key) ?? { name: String(name), values: [] };
          entry.values.push(normalized); this.store.set(key, entry);
        }
        set(name, value) { const key = this.normalizeName(name); this.store.set(key, { name: String(name), values: [this.normalizeValue(value)] }); }
        get(name) { const entry = this.store.get(this.normalizeName(name)); return entry ? entry.values.join(", ") : null; }
        getSetCookie() { return this.store.get("set-cookie")?.values.slice() ?? []; }
        has(name) { return this.store.has(this.normalizeName(name)); }
        delete(name) { this.store.delete(this.normalizeName(name)); }
        *rawEntries() { for (const entry of this.store.values()) for (const value of entry.values) yield [entry.name, value]; }
        entries() { return [...this.store].map(([key, entry]) => [key, entry.values.join(", ")]); }
        keys() { return this.entries().map(value => value[0]); }
        values() { return this.entries().map(value => value[1]); }
        forEach(callback, thisArg) { for (const [name, value] of this.entries()) callback.call(thisArg, value, name, this); }
        [Symbol.iterator]() { return this.entries()[Symbol.iterator](); }
        toObject() { const output = {}; for (const [name, value] of this.entries()) output[name] = value; return output; }
        toJson() { return this.toObject(); }
      }

      class HanlinBlob {
        constructor(parts = [], options = {}) {
          this.type = String(options.type ?? "").toLowerCase();
          this.dataValue = new HanlinData();
          for (const part of parts) this.dataValue.append(bodyData(part));
        }
        get size() { return this.dataValue.size; }
        arrayBuffer() { return Promise.resolve(this.dataValue.toArrayBuffer()); }
        bytes() { return Promise.resolve(this.dataValue.toUint8Array()); }
        text() { return Promise.resolve(this.dataValue.toDecodedString()); }
        data() { return Promise.resolve(this.dataValue.slice()); }
        slice(start = 0, end = this.size, type = "") { return new HanlinBlob([this.dataValue.slice(start, end)], { type }); }
      }

      class HanlinFormData {
        constructor() { this.items = []; }
        append(name, value, mimeType, filename) { this.items.push({ name: String(name), value, mimeType, filename }); }
        set(name, value, mimeType, filename) { this.delete(name); this.append(name, value, mimeType, filename); }
        get(name) { return this.items.find(item => item.name === String(name))?.value ?? null; }
        getAll(name) { return this.items.filter(item => item.name === String(name)).map(item => item.value); }
        has(name) { return this.items.some(item => item.name === String(name)); }
        delete(name) { this.items = this.items.filter(item => item.name !== String(name)); }
        forEach(callback, thisArg) { for (const item of this.items) callback.call(thisArg, item.value, item.name, this); }
        entries() { return this.items.map(item => [item.name, item.value]); }
        keys() { return this.items.map(item => item.name); }
        values() { return this.items.map(item => item.value); }
        [Symbol.iterator]() { return this.entries()[Symbol.iterator](); }
        toJson() {
          const output = {};
          for (const item of this.items) (output[item.name] ??= []).push(item.value);
          return output;
        }
        _encode() {
          const boundary = `hanlin-${Math.random().toString(16).slice(2)}-${Date.now()}`;
          const output = new HanlinData();
          for (const item of this.items) {
            output.append(HanlinData.fromRawString(`--${boundary}\r\nContent-Disposition: form-data; name="${item.name.replace(/["\r\n]/g, "")}"`));
            if (item.filename) output.append(HanlinData.fromRawString(`; filename="${String(item.filename).replace(/["\r\n]/g, "")}"`));
            if (item.mimeType) output.append(HanlinData.fromRawString(`\r\nContent-Type: ${item.mimeType}`));
            output.append(HanlinData.fromRawString("\r\n\r\n"));
            output.append(bodyData(item.value));
            output.append(HanlinData.fromRawString("\r\n"));
          }
          output.append(HanlinData.fromRawString(`--${boundary}--\r\n`));
          return { data: output, contentType: `multipart/form-data; boundary=${boundary}` };
        }
      }

      function bodyData(value) {
        if (value == null) return new HanlinData();
        if (value instanceof HanlinData) return value.slice();
        if (value instanceof HanlinBlob) return value.dataValue.slice();
        if (value instanceof Uint8Array) return new HanlinData(value);
        if (value instanceof ArrayBuffer) return new HanlinData(new Uint8Array(value));
        return HanlinData.fromRawString(String(value));
      }

      class HanlinRequest {
        constructor(input, init = {}) {
          const source = input instanceof HanlinRequest ? input : null;
          this.url = String(source?.url ?? input);
          this.method = String(init.method ?? source?.method ?? "GET").toUpperCase();
          this.headers = new HanlinHeaders(init.headers ?? source?.headers);
          this.signal = init.signal ?? source?.signal ?? null;
          this.timeout = init.timeout ?? source?.timeout;
          this.allowInsecureRequest = init.allowInsecureRequest ?? source?.allowInsecureRequest ?? false;
          this.debugLabel = init.debugLabel ?? source?.debugLabel;
          this.bodyUsed = false;
          const body = Object.hasOwn(init, "body") ? init.body : source?.bodyValue;
          if ((this.method === "GET" || this.method === "HEAD") && body != null) throw new TypeError("GET and HEAD requests cannot have a body");
          if (body instanceof HanlinFormData) {
            const encoded = body._encode(); this.bodyValue = encoded.data;
            if (!this.headers.has("content-type")) this.headers.set("content-type", encoded.contentType);
          } else this.bodyValue = body == null ? null : bodyData(body);
        }
        clone() { if (this.bodyUsed) throw new TypeError("Body has already been used"); return new HanlinRequest(this); }
        _consume() { if (this.bodyUsed) return Promise.reject(new TypeError("Body has already been used")); this.bodyUsed = true; return Promise.resolve(this.bodyValue ?? new HanlinData()); }
        arrayBuffer() { return this._consume().then(value => value.toArrayBuffer()); }
        data() { return this._consume(); }
        text() { return this._consume().then(value => value.toDecodedString()); }
        json() { return this.text().then(JSON.parse); }
      }

      class HanlinResponse {
        constructor(body = null, init = {}) {
          this.status = Number(init.status ?? 200); this.statusText = String(init.statusText ?? "");
          this.headers = new HanlinHeaders(init.headers); this.url = String(init.url ?? "");
          this.redirected = Boolean(init.redirected); this.type = "basic"; this.bodyUsed = false;
          this.bodyValue = body == null ? new HanlinData() : bodyData(body);
        }
        get ok() { return this.status >= 200 && this.status <= 299; }
        get cookies() { return this.headers.getSetCookie(); }
        clone() { if (this.bodyUsed) throw new TypeError("Body has already been used"); return new HanlinResponse(this.bodyValue.slice(), { status: this.status, statusText: this.statusText, headers: this.headers, url: this.url, redirected: this.redirected }); }
        _consume() { if (this.bodyUsed) return Promise.reject(new TypeError("Body has already been used")); this.bodyUsed = true; return Promise.resolve(this.bodyValue); }
        arrayBuffer() { return this._consume().then(value => value.toArrayBuffer()); }
        blob() { return this._consume().then(value => new HanlinBlob([value], { type: this.headers.get("content-type") ?? "" })); }
        bytes() { return this._consume().then(value => value.toUint8Array()); }
        data() { return this._consume().then(value => value.slice()); }
        text() { return this._consume().then(value => value.toDecodedString()); }
        json() { return this.text().then(JSON.parse); }
        static json(value, init = {}) { const headers = new HanlinHeaders(init.headers); if (!headers.has("content-type")) headers.set("content-type", "application/json"); return new HanlinResponse(JSON.stringify(value), { ...init, headers }); }
        static redirect(url, status = 302) { return new HanlinResponse(null, { status, headers: { location: String(url) } }); }
      }

      function hanlinFetch(input, init = undefined) {
        let request;
        try { request = new HanlinRequest(input, init); }
        catch (error) { return Promise.reject(error); }
        return nativeCallAsync("network.fetch", {
          url: request.url,
          method: request.method,
          headers: request.headers.toObject(),
          bodyBase64: request.bodyValue?.toBase64String() ?? null,
          timeout: request.timeout ?? null,
          allowInsecureRequest: request.allowInsecureRequest
        }, request.signal).then(result => new HanlinResponse(
          HanlinData.fromBase64String(result.bodyBase64) ?? new HanlinData(),
          { status: result.status, headers: result.headers, url: result.url }
        ));
      }

      const locationAccuracies = new Set([
        "best", "tenMeters", "hundredMeters", "kilometer", "threeKilometers",
        "bestForNavigation", "reduced"
      ]);
      let locationAccuracy = "best";
      const Location = {
        get accuracy() { return locationAccuracy; },
        requestCurrent(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            return Promise.reject(new TypeError("Location options must be an object"));
          }
          if (options.forceRequest !== undefined && typeof options.forceRequest !== "boolean") {
            return Promise.reject(new TypeError("Location forceRequest must be a Boolean"));
          }
          return nativeCallAsync("location.requestCurrent", {
            forceRequest: options.forceRequest ?? false
          });
        },
        geocodeAddress(options) {
          if (!options || typeof options.address !== "string") {
            return Promise.reject(new TypeError("Location geocoding requires an address"));
          }
          return nativeCallAsync("location.geocodeAddress", {
            address: options.address,
            locale: options.locale ?? null
          });
        },
        reverseGeocode(options) {
          if (!options || typeof options !== "object") {
            return Promise.reject(new TypeError("Location reverse geocoding requires coordinates"));
          }
          return nativeCallAsync("location.reverseGeocode", {
            latitude: options.latitude,
            longitude: options.longitude,
            locale: options.locale ?? null
          });
        },
        setAccuracy(accuracy) {
          if (!locationAccuracies.has(accuracy)) {
            return Promise.reject(new TypeError("Invalid Location accuracy"));
          }
          return nativeCallAsync("location.setAccuracy", { accuracy }).then(value => {
            locationAccuracy = accuracy;
            return value;
          });
        }
      };
      Object.freeze(Location);

      const dateComponentKeys = Object.freeze([
        "calendar", "timeZone", "era", "year", "yearForWeekOfYear", "quarter", "month",
        "weekOfMonth", "weekOfYear", "weekday", "weekdayOrdinal", "day", "hour", "minute",
        "second", "nanosecond"
      ]);
      class DateComponents {
        constructor(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            throw new TypeError("DateComponents options must be an object");
          }
          for (const key of dateComponentKeys) {
            if (Object.hasOwn(options, key)) this[key] = options[key];
          }
        }
        get date() {
          if (this.year == null || this.month == null || this.day == null) return null;
          const value = new Date(
            Number(this.year), Number(this.month) - 1, Number(this.day),
            Number(this.hour ?? 0), Number(this.minute ?? 0), Number(this.second ?? 0),
            Math.floor(Number(this.nanosecond ?? 0) / 1000000)
          );
          return Number.isNaN(value.getTime()) ? null : value;
        }
        get isValidDate() { return this.date != null; }
        toJSON() {
          const value = {};
          for (const key of dateComponentKeys) if (this[key] != null) value[key] = this[key];
          return value;
        }
        static fromDate(date) {
          const value = new Date(date);
          if (Number.isNaN(value.getTime())) throw new TypeError("A valid date is required");
          return new DateComponents({
            year: value.getFullYear(), month: value.getMonth() + 1, day: value.getDate(),
            weekday: value.getDay() + 1, hour: value.getHours(), minute: value.getMinutes(),
            second: value.getSeconds(), nanosecond: value.getMilliseconds() * 1000000
          });
        }
        static forHourly(date) { const value = this.fromDate(date); return new DateComponents({ minute: value.minute }); }
        static forDaily(date) { const value = this.fromDate(date); return new DateComponents({ hour: value.hour, minute: value.minute }); }
        static forWeekly(date) { const value = this.fromDate(date); return new DateComponents({ weekday: value.weekday, hour: value.hour, minute: value.minute }); }
        static forMonthly(date) { const value = this.fromDate(date); return new DateComponents({ day: value.day, hour: value.hour, minute: value.minute }); }
      }

      class HanlinCalendar {
        constructor(value) {
          const types = ["local", "calDAV", "exchange", "subscription", "birthday"];
          if (!types[value.type]) throw new Error("HANLIN_REMINDER:invalid_calendar_type");
          this.identifier = String(value.identifier);
          this.title = String(value.title ?? "");
          this.type = types[value.type];
          this.allowsContentModifications = value.allowsContentModifications === true;
          this.isForEvents = false;
          this.isForReminders = true;
          this.isSubscribed = false;
          this.allowedEntityTypes = "reminder";
          this.color = null;
          this.source = null;
          this.supportedEventAvailabilities = [];
        }
        static forReminders() {
          return nativeCallAsync("reminder.calendars", {}).then(values => values.map(value => new HanlinCalendar(value)));
        }
        static defaultForReminders() {
          return nativeCallAsync("reminder.defaultCalendar", {})
            .then(value => value == null ? null : new HanlinCalendar(value));
        }
      }

      function reminderDateMilliseconds(value, name) {
        if (value == null) return null;
        if (!(value instanceof Date) || !Number.isFinite(value.getTime())) {
          throw new TypeError(`Reminder ${name} must be a valid Date`);
        }
        return value.getTime();
      }
      function reminderQueryPayload(options = {}) {
        if (!options || typeof options !== "object" || Array.isArray(options)) {
          throw new TypeError("Reminder query options must be an object");
        }
        if (options.calendars != null && (!Array.isArray(options.calendars)
            || options.calendars.some(value => !(value instanceof HanlinCalendar)))) {
          throw new TypeError("Reminder calendars must be Calendar values");
        }
        return {
          startMilliseconds: reminderDateMilliseconds(options.startDate, "startDate"),
          endMilliseconds: reminderDateMilliseconds(options.endDate, "endDate"),
          calendarIdentifiers: options.calendars?.map(value => value.identifier) ?? []
        };
      }

      class Reminder {
        constructor(value = null) {
          this.identifier = value?.identifier ?? null;
          this.calendar = value?.calendar ? new HanlinCalendar(value.calendar) : null;
          this.title = value?.title ?? "";
          this.notes = value?.notes ?? null;
          this.isCompleted = value?.isCompleted === true;
          this.priority = value?.priority ?? 0;
          this.completionDate = value?.completionDateMilliseconds == null
            ? null : new Date(value.completionDateMilliseconds);
          this.dueDateComponents = value?.dueDateComponents == null
            ? null : new DateComponents({
                ...value.dueDateComponents,
                ...(value.timeZoneIdentifier == null ? {} : { timeZone: value.timeZoneIdentifier })
              });
          this.recurrenceRules = [];
          this.alarms = [];
        }
        save() {
          if (typeof this.title !== "string" || this.title.length === 0) {
            return Promise.reject(new TypeError("Reminder title is required"));
          }
          if (this.dueDateComponents != null && !(this.dueDateComponents instanceof DateComponents)) {
            return Promise.reject(new TypeError("Reminder dueDateComponents must be DateComponents"));
          }
          if (this.recurrenceRules.length || this.alarms.length) {
            return Promise.reject(new TypeError("The requested Reminder feature is not supported yet"));
          }
          let completionDateMilliseconds;
          try { completionDateMilliseconds = reminderDateMilliseconds(this.completionDate, "completionDate"); }
          catch (error) { return Promise.reject(error); }
          if (completionDateMilliseconds != null) this.isCompleted = true;
          return nativeCallAsync("reminder.save", {
            identifier: this.identifier,
            calendarIdentifier: this.calendar?.identifier ?? null,
            title: this.title,
            notes: this.notes,
            priority: this.priority,
            isCompleted: this.isCompleted,
            completionDateMilliseconds,
            dueDateComponents: this.dueDateComponents
          }).then(identifier => { this.identifier = identifier; });
        }
        remove() {
          if (typeof this.identifier !== "string" || !this.identifier) {
            return Promise.reject(new TypeError("A saved Reminder identifier is required"));
          }
          return nativeCallAsync("reminder.remove", { identifier: this.identifier });
        }
        static get(identifier) {
          if (typeof identifier !== "string" || !identifier) {
            return Promise.reject(new TypeError("A Reminder identifier is required"));
          }
          return nativeCallAsync("reminder.get", { identifier }).then(value => value == null ? null : new Reminder(value));
        }
        static getAll(calendars = null) {
          try {
            const payload = reminderQueryPayload({ calendars });
            return nativeCallAsync("reminder.getAll", payload).then(values => values.map(value => new Reminder(value)));
          } catch (error) { return Promise.reject(error); }
        }
        static getIncompletes(options = {}) {
          try {
            return nativeCallAsync("reminder.getIncompletes", reminderQueryPayload(options))
              .then(values => values.map(value => new Reminder(value)));
          } catch (error) { return Promise.reject(error); }
        }
        static getCompleteds(options = {}) {
          try {
            return nativeCallAsync("reminder.getCompleteds", reminderQueryPayload(options))
              .then(values => values.map(value => new Reminder(value)));
          } catch (error) { return Promise.reject(error); }
        }
        static getCalendars() { return HanlinCalendar.forReminders(); }
      }

      class CalendarNotificationTrigger {
        constructor(options) {
          if (!options || !(options.dateMatching instanceof DateComponents) || typeof options.repeats !== "boolean") {
            throw new TypeError("A CalendarNotificationTrigger requires DateComponents and repeats");
          }
          this.dateComponents = options.dateMatching;
          this.repeats = options.repeats;
          Object.freeze(this);
        }
        nextTriggerDate() { return this.dateComponents.date; }
        toJSON() { return { type: "calendar", dateMatching: this.dateComponents, repeats: this.repeats }; }
      }

      class TimeIntervalNotificationTrigger {
        constructor(options) {
          const interval = Number(options?.timeInterval);
          if (!Number.isFinite(interval) || interval <= 0 || typeof options?.repeats !== "boolean") {
            throw new TypeError("A TimeIntervalNotificationTrigger requires a positive interval and repeats");
          }
          this.timeInterval = interval;
          this.repeats = options.repeats;
          Object.freeze(this);
        }
        nextTriggerDate() { return new Date(Date.now() + this.timeInterval * 1000); }
        toJSON() { return { type: "timeInterval", timeInterval: this.timeInterval, repeats: this.repeats }; }
      }

      class HealthUnit {
        constructor(unitString) { this.unitString = String(unitString); Object.freeze(this); }
        multiplied(unit) { return new HealthUnit(`${this.unitString}*${unit?.unitString ?? unit}`); }
        divided(unit) { return new HealthUnit(`${this.unitString}/${unit?.unitString ?? unit}`); }
        static count() { return new HealthUnit("count"); }
        static minute() { return new HealthUnit("min"); }
        static hour() { return new HealthUnit("hr"); }
        static second() { return new HealthUnit("s"); }
        static meter() { return new HealthUnit("m"); }
        static kilocalorie() { return new HealthUnit("kcal"); }
        static countPerMinute() { return new HealthUnit("count/min"); }
      }

      function healthUnitMatches(actual, requested) {
        if (!(requested instanceof HealthUnit)) throw new TypeError("A HealthUnit is required");
        const normalize = value => String(value).replace(/\s+/g, "").replace("1/min", "count/min");
        return normalize(actual) === normalize(requested.unitString);
      }
      class HealthStatistics {
        constructor(value) {
          this.quantityType = value.quantityType;
          this.sources = null;
          this.startDate = new Date(value.startDate);
          this.endDate = new Date(value.endDate);
          this._unit = value.unit;
          this._sum = value.sum;
          this._average = value.average;
          Object.freeze(this);
        }
        sumQuantity(unit, source = undefined) {
          return source === undefined && healthUnitMatches(this._unit, unit) ? this._sum ?? null : null;
        }
        averageQuantity(unit, source = undefined) {
          return source === undefined && healthUnitMatches(this._unit, unit) ? this._average ?? null : null;
        }
        duration() { return null; }
        minimumQuantity() { return null; }
        maximumQuantity() { return null; }
        mostRecentQuantity() { return null; }
        mostRecentQuantityDateInterval() { return null; }
      }
      class HealthActivitySummary {
        constructor(value) {
          this.dateComponents = new DateComponents(value.dateComponents);
          this.activityMoveMode = value.activityMoveMode;
          this._values = value;
          Object.freeze(this);
        }
        _quantity(key, unit, expectedUnit) {
          if (!healthUnitMatches(expectedUnit, unit)) throw new TypeError("The HealthUnit is incompatible");
          return this._values[key];
        }
        activeEnergyBurned(unit) { return this._quantity("activeEnergyBurned", unit, "kcal"); }
        activeEnergyBurnedGoal(unit) { return this._quantity("activeEnergyBurnedGoal", unit, "kcal"); }
        appleMoveTime(unit) { return this._quantity("appleMoveTime", unit, "min"); }
        appleMoveTimeGoal(unit) { return this._quantity("appleMoveTimeGoal", unit, "min"); }
        appleExerciseTime(unit) { return this._quantity("appleExerciseTime", unit, "min"); }
        appleExerciseTimeGoal(unit) { return this._quantity("appleExerciseTimeGoal", unit, "min"); }
        appleStandHours(unit) { return this._quantity("appleStandHours", unit, "count"); }
        appleStandHoursGoal(unit) { return this._quantity("appleStandHoursGoal", unit, "count"); }
      }
      class HealthWorkout {
        constructor(value) {
          this.uuid = value.uuid;
          this.workoutActivityType = value.workoutActivityType;
          this.startDate = new Date(value.startDate);
          this.endDate = new Date(value.endDate);
          this.duration = value.duration;
          this.metadata = null;
          this.device = null;
          this.workoutEvents = null;
          this.allStatistics = Object.freeze(Object.fromEntries(Object.entries(value.allStatistics ?? {}).map(
            ([key, statistics]) => [key, statistics == null ? null : new HealthStatistics(statistics)]
          )));
          Object.freeze(this);
        }
      }
      const healthStatisticsOptions = new Set(["cumulativeSum", "discreteAverage"]);
      const Health = Object.freeze({
        isHealthDataAvailable: globalThis.__hanlinNativeHealthDataAvailable === true,
        queryStatistics(quantityType, options = {}) {
          if (typeof quantityType !== "string" || options == null || typeof options !== "object") {
            return Promise.reject(new TypeError("Health.queryStatistics requires a quantity type and options"));
          }
          const requested = options.statisticsOptions == null
            ? [] : Array.isArray(options.statisticsOptions) ? options.statisticsOptions : [options.statisticsOptions];
          if (!requested.length || requested.some(value => !healthStatisticsOptions.has(value))) {
            return Promise.reject(new TypeError("A Health statistics option is unsupported"));
          }
          const startDate = options.startDate == null ? new Date(0) : new Date(options.startDate);
          const endDate = options.endDate == null ? new Date() : new Date(options.endDate);
          if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime())) {
            return Promise.reject(new TypeError("Health statistics dates are invalid"));
          }
          return nativeCallAsync("health.queryStatistics", {
            quantityType, startDate: startDate.getTime(), endDate: endDate.getTime(),
            statisticsOptions: requested
          }).then(value => value == null ? null : new HealthStatistics(value));
        },
        queryActivitySummaries(options) {
          if (!options || !(options.start instanceof DateComponents) || !(options.end instanceof DateComponents)) {
            return Promise.reject(new TypeError("Health.queryActivitySummaries requires start and end DateComponents"));
          }
          return nativeCallAsync("health.queryActivitySummaries", {
            start: options.start, end: options.end
          }).then(values => values.map(value => new HealthActivitySummary(value)));
        },
        queryWorkouts(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            return Promise.reject(new TypeError("Health.queryWorkouts options must be an object"));
          }
          if (options.strictStartDate != null || options.strictEndDate != null || options.requestPermissions != null) {
            return Promise.reject(new TypeError("A requested Health workout option is not supported yet"));
          }
          const payload = {
            limit: options.limit,
            sortDescriptors: options.sortDescriptors,
          };
          if (options.startDate != null) {
            const date = new Date(options.startDate);
            if (Number.isNaN(date.getTime())) return Promise.reject(new TypeError("Health workout startDate is invalid"));
            payload.startDate = date.getTime();
          }
          if (options.endDate != null) {
            const date = new Date(options.endDate);
            if (Number.isNaN(date.getTime())) return Promise.reject(new TypeError("Health workout endDate is invalid"));
            payload.endDate = date.getTime();
          }
          return nativeCallAsync("health.queryWorkouts", payload).then(
            values => values.map(value => new HealthWorkout(value))
          );
        }
      });

      const unsupportedNotificationFields = ["sound", "iconImageData", "actions", "customUI", "tapAction"];
      const Notification = Object.freeze({
        current: null,
        schedule(options) {
          if (!options || typeof options !== "object" || typeof options.title !== "string" || !options.title.length) {
            return Promise.reject(new TypeError("Notification.schedule requires a title"));
          }
          if (unsupportedNotificationFields.some(key => options[key] != null && options[key] !== false)) {
            return Promise.reject(new TypeError("A requested Notification feature is not supported yet"));
          }
          return nativeCallAsync("notification.schedule", {
            title: options.title, subtitle: options.subtitle, body: options.body, badge: options.badge,
            silent: options.silent, interruptionLevel: options.interruptionLevel,
            userInfo: options.userInfo, threadIdentifier: options.threadIdentifier,
            trigger: options.trigger ?? null
          }).then(Boolean);
        },
        removeAllPendingsOfCurrentScript() {
          return nativeCallAsync("notification.removeAllPendingsOfCurrentScript").then(() => undefined);
        }
      });

      const hostKinds = Object.freeze({
        Text: "text", Image: "image", Button: "button", TextField: "textField",
        SecureField: "textField", HStack: "hStack", VStack: "vStack", ZStack: "zStack",
        ScrollView: "scrollView", Group: "group", Spacer: "spacer", Divider: "divider",
        ProgressView: "progress", NavigationStack: "navigationStack",
        NavigationSplitView: "navigationSplitView", ScrollViewReader: "scrollViewReader",
        NavigationLink: "navigationLink", NavigationDestination: "navigationDestination",
        TabView: "tabView", Tab: "tab",
        List: "scrollView", Form: "form", Section: "group", GroupBox: "groupBox",
        LazyVStack: "vStack", LazyVGrid: "lazyVGrid", Grid: "vStack", LazyHStack: "hStack",
        LazyHGrid: "hStack", ControlGroup: "controlGroup", Toolbar: "group", ToolbarItem: "group",
        Label: "label", Menu: "menu", Link: "link", Toggle: "toggle", Picker: "picker",
        Slider: "slider", DisclosureGroup: "disclosureGroup", BarChart: "barChart", Chart: "chart",
        RoundedRectangle: "roundedRectangle", Rectangle: "rectangle", Capsule: "capsule",
        Circle: "circle", ContentUnavailableView: "contentUnavailableView", EmptyView: "group", Markdown: "markdown",
        SVG: "svg",
        LiveActivityUI: "liveActivityUI",
        LiveActivityUIExpandedLeading: "liveActivityExpandedLeading",
        LiveActivityUIExpandedTrailing: "liveActivityExpandedTrailing",
        LiveActivityUIExpandedCenter: "liveActivityExpandedCenter",
        LiveActivityUIExpandedBottom: "liveActivityExpandedBottom"
      });

      function flatten(value, output = []) {
        if (Array.isArray(value)) value.forEach(item => flatten(item, output));
        else if (value !== null && value !== undefined && value !== false && value !== true) output.push(value);
        return output;
      }

      function component(type, properties, children) {
        return { __hanlinComponent: true, type, properties, children };
      }

      function createElement(type, properties, ...children) {
        const props = properties == null ? {} : { ...properties };
        const normalizedChildren = flatten(children);
        props.children = normalizedChildren.length === 1 ? normalizedChildren[0] : normalizedChildren;
        if (type === Fragment) return normalizedChildren;
        if (typeof type !== "function") throw new TypeError("HANLIN_UI:invalid_component");
        if (type.__hanlinKind) return {
          __hanlinHost: true, kind: type.__hanlinKind, hostName: type.__hanlinName,
          properties: props, children: normalizedChildren
        };
        return component(type, props, normalizedChildren);
      }

      function Fragment(properties) { return properties?.children ?? []; }

      for (const [name, kind] of Object.entries(hostKinds)) {
        const marker = function HanlinHostComponent() {};
        Object.defineProperty(marker, "__hanlinKind", { value: kind });
        Object.defineProperty(marker, "__hanlinName", { value: name });
        Object.defineProperty(globalThis, name, { configurable: false, enumerable: true, value: marker });
      }

      function nextState(initialValue) {
        const index = hookCursor++;
        if (!(index in state)) state[index] = typeof initialValue === "function" ? initialValue() : initialValue;
        return index;
      }

      function useState(initialValue) {
        const index = nextState(initialValue);
        return [state[index], value => {
          const next = typeof value === "function" ? value(state[index]) : value;
          if (Object.is(next, state[index])) return;
          state[index] = next;
          requestRender();
        }];
      }

      function useObservable(initialValue) {
        const index = hookCursor++;
        if (!(index in state)) state[index] = {
          value: typeof initialValue === "function" ? initialValue() : initialValue,
          subscribers: new Set()
        };
        const observableState = state[index];
        return Object.freeze({
          __hanlinObservable: true,
          get value() { return observableState.value; },
          setValue(value) {
            const next = typeof value === "function" ? value(observableState.value) : value;
            if (Object.is(next, observableState.value)) return;
            observableState.value = next;
            for (const subscriber of [...observableState.subscribers]) subscriber(next);
            requestRender();
          },
          subscribe(subscriber) {
            if (typeof subscriber !== "function") throw new TypeError("HANLIN_UI:observable_subscriber");
            observableState.subscribers.add(subscriber);
          },
          unsubscribe(subscriber) { observableState.subscribers.delete(subscriber); }
        });
      }

      function useRef(initialValue) {
        const index = nextState({ current: initialValue });
        return state[index];
      }

      function dependenciesChanged(left, right) {
        return !left || left.length !== right.length || right.some((value, index) => !Object.is(value, left[index]));
      }

      function useMemo(factory, dependencies = []) {
        const index = nextState(null);
        const previous = state[index];
        if (!previous || dependenciesChanged(previous.dependencies, dependencies)) {
          state[index] = { dependencies: [...dependencies], value: factory() };
        }
        return state[index].value;
      }

      function useCallback(callback, dependencies = []) { return useMemo(() => callback, dependencies); }

      function useReducer(reducer, initialState, initializer = undefined) {
        if (typeof reducer !== "function") throw new TypeError("HANLIN_UI:invalid_reducer");
        const index = hookCursor++;
        if (!(index in state)) {
          const reducerState = {
            value: typeof initializer === "function" ? initializer(initialState) : initialState,
            reducer,
            dispatch: null
          };
          reducerState.dispatch = action => {
            const next = reducerState.reducer(reducerState.value, action);
            if (Object.is(next, reducerState.value)) return;
            reducerState.value = next;
            requestRender();
          };
          state[index] = reducerState;
        }
        state[index].reducer = reducer;
        return [state[index].value, state[index].dispatch];
      }

      function useEffect(setup, dependencies = []) {
        const index = hookCursor++;
        const previous = effects.get(index);
        if (dependenciesChanged(previous?.dependencies, dependencies)) {
          previous?.dispose?.();
          const dispose = setup();
          effects.set(index, { dependencies: [...dependencies], dispose: typeof dispose === "function" ? dispose : null });
        }
      }

      function useEffectEvent(callback) { return (...argumentsList) => callback(...argumentsList); }
      function createContext(defaultValue) {
        const id = Symbol("HanlinContext");
        contexts.set(id, defaultValue);
        return Object.freeze({
          __hanlinContext: id,
          Provider: ({ value, children }) => { contexts.set(id, value); return children; }
        });
      }
      function useContext(context) { return contexts.get(context.__hanlinContext); }

      function registerHandler(callback) {
        const id = `event-${handlerCursor++}`;
        handlers.set(id, callback);
        return id;
      }

      function sanitize(value, depth = 0) {
        if (depth > 64) throw new TypeError("HANLIN_UI:property_depth");
        if (value === undefined || value === null) return null;
        if (typeof value === "function") return registerHandler(value);
        if (typeof value === "string" || typeof value === "boolean") return value;
        if (typeof value === "number") {
          if (!Number.isFinite(value)) throw new TypeError("HANLIN_UI:non_finite_number");
          return value;
        }
        if (typeof value === "bigint") return value.toString();
        if (value.__hanlinObservable) return sanitize(value.value, depth + 1);
        if (value instanceof Date) return value.toISOString();
        if (Array.isArray(value)) return value.map(item => sanitize(item, depth + 1));
        if (value.__hanlinComponent || value.__hanlinHost) return null;
        const output = {};
        for (const [key, member] of Object.entries(value)) output[key] = sanitize(member, depth + 1);
        return output;
      }

      function materialize(value) {
        if (value === null || value === undefined || value === false || value === true) return [];
        if (Array.isArray(value)) return flatten(value.map(materialize));
        if (typeof value === "string" || typeof value === "number" || typeof value === "bigint") {
          return [{ kind: "text", key: null, properties: { text: String(value) }, children: [] }];
        }
        if (value.__hanlinComponent) return materialize(value.type(value.properties));
        if (!value.__hanlinHost) throw new TypeError("HANLIN_UI:invalid_node");
        if (value.hostName === "NavigationDestination") {
          const builder = value.children.find(child => typeof child === "function");
          if (typeof builder === "function") navigationDestinationBuilders.push(builder);
          return [];
        }
        const configuredDestination = value.properties.navigationDestination;
        if (configuredDestination?.__hanlinHost
            && configuredDestination.hostName === "NavigationDestination") {
          const builder = configuredDestination.children.find(child => typeof child === "function");
          if (typeof builder === "function") navigationDestinationBuilders.push(builder);
        }
        let children = value.kind === "scrollViewReader"
          ? []
          : flatten(value.children.map(materialize));
        if (value.hostName === "Section") {
          children = [
            ...materialize(value.properties.header),
            ...children,
            ...materialize(value.properties.footer)
          ];
        }
        const properties = {};
        for (const [key, member] of Object.entries(value.properties)) {
          if (key !== "children") properties[key] = sanitize(member);
        }
        if (value.kind === "text" && properties.text == null) {
          properties.text = children.filter(child => child.kind === "text").map(child => child.properties.text).join("");
        }
        if (value.kind === "button") {
          properties.onPress = properties.action ?? properties.onPress ?? properties.onChanged ?? null;
          properties.title = properties.title ?? properties.label ?? "";
        }
        if (value.kind === "link") properties.url = String(value.properties.url ?? "");
        if (value.kind === "toggle") {
          const source = value.properties.value ?? value.properties.isOn;
          const current = source?.__hanlinObservable ? source.value : source;
          properties.value = current === true;
          properties.onChange = registerHandler(next => {
            if (source?.__hanlinObservable) source.setValue(next);
            if (typeof value.properties.onChanged === "function") value.properties.onChanged(next);
          });
        }
        if (value.kind === "textField") properties.onChange = properties.onChanged ?? properties.onChange ?? null;
        if (value.kind === "label") {
          properties.title = properties.title ?? "";
          properties.systemImage = properties.systemImage ?? "circle";
        }
        if (value.kind === "picker") {
          const source = value.properties.value ?? value.properties.selection;
          const current = source?.__hanlinObservable ? source.value : source;
          properties.value = current == null ? "" : String(current);
          properties.onChange = registerHandler(selectedValue => {
            if (source?.__hanlinObservable) source.setValue(selectedValue);
            if (typeof value.properties.onChanged === "function") value.properties.onChanged(selectedValue);
          });
        }
        if (value.kind === "contentUnavailableView") {
          const labelNodes = materialize(value.properties.label);
          const descriptionNodes = materialize(value.properties.description);
          const actionNodes = materialize(value.properties.actions);
          properties.labelCount = labelNodes.length;
          properties.descriptionCount = descriptionNodes.length;
          properties.actionCount = actionNodes.length;
          children = [...labelNodes, ...descriptionNodes, ...actionNodes, ...children];
        }
        if (value.kind === "groupBox") {
          const labelNodes = materialize(value.properties.label);
          properties.labelCount = labelNodes.length;
          children = [...labelNodes, ...children];
        }
        if (value.kind === "disclosureGroup") {
          const source = value.properties.isExpanded;
          const current = source?.__hanlinObservable ? source.value : source;
          const labelNodes = materialize(value.properties.label);
          properties.isExpanded = current === true;
          properties.labelCount = labelNodes.length;
          properties.onChange = registerHandler(next => {
            if (source?.__hanlinObservable) source.setValue(next);
            if (typeof value.properties.onChanged === "function") value.properties.onChanged(next);
          });
          children = [...labelNodes, ...children];
        }
        if (value.kind === "slider") {
          const source = value.properties.value;
          const current = source?.__hanlinObservable ? source.value : source;
          const labelNodes = materialize(value.properties.label);
          properties.value = Number(current ?? value.properties.min ?? 0);
          properties.labelCount = labelNodes.length;
          properties.onChange = registerHandler(next => {
            const number = Number(next);
            if (source?.__hanlinObservable) source.setValue(number);
            if (typeof value.properties.onChanged === "function") value.properties.onChanged(number);
          });
          properties.onEditingChange = typeof value.properties.onEditingChanged === "function"
            ? registerHandler(value.properties.onEditingChanged)
            : null;
          children = [...labelNodes, ...children];
        }
        if (value.kind === "navigationSplitView") {
          const visibility = value.properties.columnVisibility;
          const compactColumn = value.properties.preferredCompactColumn;
          const visibilityValue = visibility?.__hanlinObservable
            ? visibility.value : visibility?.value ?? visibility;
          const compactValue = compactColumn?.__hanlinObservable
            ? compactColumn.value : compactColumn?.value ?? compactColumn;
          const sidebarNodes = materialize(value.properties.sidebar);
          const contentNodes = materialize(value.properties.content);
          properties.columnVisibility = String(visibilityValue ?? "automatic");
          properties.preferredCompactColumn = String(compactValue ?? "detail");
          properties.sidebarCount = sidebarNodes.length;
          properties.contentCount = contentNodes.length;
          properties.onColumnVisibilityChange = registerHandler(next => {
            if (visibility?.__hanlinObservable) visibility.setValue(next);
            if (typeof visibility?.onChanged === "function") visibility.onChanged(next);
          });
          properties.onPreferredCompactColumnChange = registerHandler(next => {
            if (compactColumn?.__hanlinObservable) compactColumn.setValue(next);
            if (typeof compactColumn?.onChanged === "function") compactColumn.onChanged(next);
          });
          children = [...sidebarNodes, ...contentNodes, ...children];
        }
        if (value.kind === "scrollViewReader") {
          const builder = value.children.find(child => typeof child === "function");
          const proxy = Object.freeze({
            scrollTo(id, anchor = null) {
              scrollTarget = String(id);
              scrollAnchor = anchor == null ? null : String(anchor);
              scrollRevision += 1;
              requestRender();
            }
          });
          children = typeof builder === "function" ? materialize(builder(proxy)) : children;
          properties.scrollTarget = scrollTarget;
          properties.scrollAnchor = scrollAnchor;
          properties.scrollRevision = scrollRevision;
        }
        if (value.kind === "svg") {
          if (typeof value.properties.code === "string") {
            properties.code = value.properties.code;
          } else if (typeof value.properties.filePath === "string") {
            properties.code = FileManager.readAsStringSync(value.properties.filePath);
          } else {
            throw new TypeError("HANLIN_UI:svg_source");
          }
          if (properties.code.length > 2 * 1024 * 1024) {
            throw new TypeError("HANLIN_UI:svg_size");
          }
        }
        if (value.kind === "liveActivityUI") {
          const region = (kind, configured) => ({
            kind, key: null, properties: {}, children: materialize(configured)
          });
          children = [
            region("liveActivityContent", value.properties.content),
            region("liveActivityCompactLeading", value.properties.compactLeading),
            region("liveActivityCompactTrailing", value.properties.compactTrailing),
            region("liveActivityMinimal", value.properties.minimal),
            ...children
          ];
        }
        const routeDefinitions = [];
        if (value.kind === "navigationLink") {
          const route = value.properties.value == null
            ? `destination-${handlerCursor++}`
            : String(value.properties.value);
          const destination = value.properties.destination;
          const builder = navigationDestinationBuilders.at(-1);
          const destinationNodes = destination != null
            ? materialize(destination)
            : typeof builder === "function" && value.properties.value != null
              ? materialize(builder(String(value.properties.value)))
              : [];
          properties.route = route;
          if (destinationNodes.length > 0) {
            routeDefinitions.push({
              kind: "navigationDestination", key: `route-${route}`,
              properties: { route }, children: destinationNodes
            });
          }
        }
        if (value.kind === "navigationStack") {
          const source = value.properties.path;
          const path = source?.__hanlinObservable ? source.value : source;
          properties.path = Array.isArray(path) ? path.map(String) : [];
          properties.onPathChange = registerHandler(nextPath => {
            const normalized = Array.isArray(nextPath) ? nextPath.map(String) : [];
            if (source?.__hanlinObservable) source.setValue(normalized);
          });
          const builder = navigationDestinationBuilders.at(-1);
          if (typeof builder === "function") {
            for (const route of properties.path) {
              const destinationNodes = materialize(builder(route));
              if (destinationNodes.length > 0) {
                routeDefinitions.push({
                  kind: "navigationDestination", key: `route-${route}`,
                  properties: { route }, children: destinationNodes
                });
              }
            }
          }
        }
        if (value.kind === "tabView" && value.properties.selection?.__hanlinObservable) {
          properties.onChange = registerHandler(selectedValue => {
            const current = value.properties.selection.value;
            value.properties.selection.setValue(
              typeof current === "number" ? Number(selectedValue) : selectedValue
            );
          });
        }
        if (value.kind === "tab") properties.id = String(properties.value ?? properties.id ?? properties.title ?? "tab");
        const node = {
          kind: value.kind,
          key: value.properties.key == null ? null : String(value.properties.key),
          properties,
          children
        };
        const presentations = [];
        for (const [propertyName, style, contentName] of [
          ["sheet", "sheet", "content"],
          ["fullScreenCover", "fullScreen", "content"],
          ["confirmationDialog", "dialog", "actions"]
        ]) {
          const configured = value.properties[propertyName];
          const candidates = Array.isArray(configured) ? configured : configured ? [configured] : [];
          const active = candidates.find(candidate => {
            const presented = candidate?.isPresented;
            return presented?.__hanlinObservable ? presented.value === true : presented === true;
          });
          if (active) {
            const onDismiss = registerHandler(() => {
              if (active.isPresented?.__hanlinObservable) active.isPresented.setValue(false);
              if (typeof active.onChanged === "function") active.onChanged(false);
            });
            presentations.push({
              kind: "presentation", key: null,
              properties: {
                id: `${style}-${onDismiss}`, style, onDismiss,
                title: active.title ?? "", message: active.message ?? ""
              },
              children: materialize(active[contentName])
            });
            break;
          }
        }
        return [node, ...routeDefinitions, ...presentations];
      }

      function render() {
        if (rendering || presentedElement == null) { renderPending = true; return; }
        rendering = true;
        try {
          hookCursor = 0;
          handlerCursor = 0;
          handlers.clear();
          navigationDestinationBuilders = [];
          const nodes = materialize(presentedElement);
          const root = nodes.length === 1 ? nodes[0] : { kind: "fragment", key: null, properties: {}, children: nodes };
          __hanlinNativeRender(JSON.stringify(root));
        } finally {
          rendering = false;
          if (renderPending && !renderScheduled) {
            renderScheduled = true;
            queueMicrotask(() => {
              renderScheduled = false;
              if (!renderPending) return;
              renderPending = false;
              render();
            });
          }
        }
      }

      function requestRender() {
        if (rendering) { renderPending = true; return; }
        render();
      }

      function ForEach(properties) {
        const source = properties.data ?? properties.values ?? [];
        const data = source?.__hanlinObservable ? source.value : source;
        const builder = properties.builder ?? properties.children;
        if (!Array.isArray(data) || typeof builder !== "function") return [];
        return data.map((item, index) => builder(item, index));
      }

      const Navigation = Object.freeze({
        present(options) {
          globalThis.__hanlinHasPresentedUI = true;
          presentedElement = options && Object.hasOwn(options, "element") ? options.element : options;
          render();
          return new Promise(resolve => { dismissPresentation = resolve; });
        },
        useDismiss() { return value => { dismissPresentation?.(value); dismissPresentation = null; }; }
      });
      function storageCall(operation, payload = {}) {
        return decodeNativeResult(__hanlinNativeStorageSync(operation, JSON.stringify(payload)));
      }
      const Storage = Object.freeze({
        get(key, options = {}) {
          const response = storageCall("get", {key:String(key), shared:options.shared === true});
          return response.found ? JSON.parse(response.json) : null;
        },
        set(key, value, options = {}) {
          return storageCall("set", {key:String(key), json:JSON.stringify(value), shared:options.shared === true});
        },
        remove(key, options = {}) { storageCall("remove", {key:String(key), shared:options.shared === true}); },
        contains(key, options = {}) { return storageCall("contains", {key:String(key), shared:options.shared === true}); },
        keys(options = {}) { return storageCall("keys", {shared:options.shared === true}); },
        getData(key, options = {}) {
          const response = storageCall("getData", {key:String(key), shared:options.shared === true});
          return response.found ? HanlinData.fromBase64String(response.base64) : null;
        },
        setData(key, value, options = {}) {
          const data = value instanceof HanlinData ? value : new HanlinData(value);
          storageCall("setData", {key:String(key), base64:data.toBase64String(), shared:options.shared === true});
        },
        clear() { storageCall("clear"); }
      });
      const Assistant = Object.freeze({
        get isAvailable() {
          return typeof __hanlinNativeAssistantAvailable === "function"
            ? __hanlinNativeAssistantAvailable()
            : Boolean(__hanlinNativeAssistantAvailable);
        },
        isPresented: false,
        hasActiveConversation: false,
        requestStreaming(options) {
          if (!this.isAvailable) return Promise.reject(new Error("Assistant is not available"));
          try {
            if (!options || typeof options !== "object") throw new TypeError("Assistant options are required");
            const systemPrompt = options.systemPrompt == null ? null : String(options.systemPrompt);
            const messages = normalizeAssistantMessages(options.messages);
            const provider = normalizeAssistantProvider(options.provider);
            const modelId = options.modelId == null ? null : String(options.modelId);
            return Promise.resolve(startAssistantStream({
              kind: "streaming", systemPrompt, messages, provider, modelId
            }));
          } catch (error) { return Promise.reject(error); }
        },
        requestStructuredData(prompt, imagesOrSchema, schemaOrOptions, maybeOptions) {
          if (!this.isAvailable) return Promise.reject(new Error("Assistant is not available"));
          try {
            if (typeof prompt !== "string" || prompt.length === 0) {
              throw new TypeError("A non-empty Assistant prompt is required");
            }
            const hasImages = Array.isArray(imagesOrSchema);
            const images = hasImages ? imagesOrSchema : [];
            const schema = hasImages ? schemaOrOptions : imagesOrSchema;
            const options = (hasImages ? maybeOptions : schemaOrOptions) ?? {};
            if (!images.every(image => typeof image === "string"
                && image.startsWith("data:image/") && image.includes(";base64,"))) {
              throw new TypeError("Assistant images must be data URIs");
            }
            validateAssistantSchema(schema);
            const stream = startAssistantStream({
              kind: "structured_data",
              prompt,
              images,
              schema,
              provider: normalizeAssistantProvider(options.provider),
              modelId: options.modelId == null ? null : String(options.modelId)
            });
            return (async () => {
              let result;
              for await (const chunk of stream) {
                if (chunk?.type !== "structured" || result !== undefined) {
                  await stream.return();
                  throw new TypeError("The Assistant returned an invalid structured response");
                }
                result = chunk.content;
              }
              if (result === undefined) throw new TypeError("The Assistant returned no structured response");
              return result;
            })();
          } catch (error) { return Promise.reject(error); }
        },
        startConversation() {
          return Promise.reject(new Error("Assistant conversation UI is not available"));
        },
        present() { return Promise.reject(new Error("Assistant conversation UI is not available")); },
        dismiss() { return Promise.resolve(); },
        stopConversation() { return Promise.resolve(); }
      });
      let sqliteHandleCursor = 0;
      function sqliteArguments(value) {
        if (value == null) return null;
        if (value instanceof Date) return value.getTime();
        if (value instanceof HanlinData) return { __hanlinSQLiteData: value.toBase64String() };
        if (Array.isArray(value)) return value.map(sqliteArguments);
        if (typeof value === "object") {
          const output = {};
          for (const [key, member] of Object.entries(value)) output[key] = sqliteArguments(member);
          return output;
        }
        if (["string", "number", "boolean"].includes(typeof value)) return value;
        throw new TypeError("Unsupported SQLite argument type");
      }
      function reviveSQLite(value) {
        if (!Array.isArray(value)) return value;
        // Interpret private binary tags only as column values, never as a row
        // whose legitimate SQL column name happens to match the tag.
        return value.map(row => Object.fromEntries(Object.entries(row).map(([key, member]) => [key,
          member && typeof member === "object" && typeof member.__hanlinSQLiteData === "string"
            ? HanlinData.fromBase64String(member.__hanlinSQLiteData) : member
        ])));
      }
      class HanlinSQLiteDatabase {
        constructor(path, configuration) {
          this.path = path;
          this.configuration = configuration;
          this.handle = `sqlite-${++sqliteHandleCursor}`;
          this._pendingOperations = 0;
          __hanlinNativeSQLiteOwner(this.handle, this);
        }
        _call(operation, sql, argumentsValue) {
          if (typeof sql !== "string" || sql.length === 0) return Promise.reject(new TypeError("SQL is required"));
          const payload = {
            handle: this.handle, path: this.path, configuration: this.configuration,
            sql, arguments: sqliteArguments(argumentsValue)
          };
          this._pendingOperations++;
          // Both continuations retain the actual owner through the native call.
          return nativeCallAsync(operation, payload).then(
            value => { this._pendingOperations--; return reviveSQLite(value); },
            error => { this._pendingOperations--; throw error; }
          );
        }
        execute(sql, argumentsValue = null) { return this._call("sqlite.execute", sql, argumentsValue); }
        fetchAll(sql, argumentsValue = null) { return this._call("sqlite.fetchAll", sql, argumentsValue); }
        fetchSet(sql, argumentsValue = null) { return this.fetchAll(sql, argumentsValue); }
        async fetchOne(sql, argumentsValue = null) {
          const rows = await this.fetchAll(sql, argumentsValue);
          if (rows.length === 0) throw new Error("SQLite query returned no rows");
          return rows[0];
        }
        async transaction(steps) {
          const values = Array.isArray(steps) ? steps : [steps];
          await this.execute("BEGIN IMMEDIATE");
          try {
            for (const step of values) await this.execute(step.sql, step.args ?? null);
            await this.execute("COMMIT");
          } catch (error) {
            try { await this.execute("ROLLBACK"); } catch {}
            throw error;
          }
        }
      }
      const SQLite = Object.freeze({
        open(path, configuration = {}) {
          return new HanlinSQLiteDatabase(normalizePath(path), {
            foreignKeysEnabled: configuration.foreignKeysEnabled === true,
            readonly: configuration.readonly === true,
            label: configuration.label == null ? null : String(configuration.label),
            busyMode: typeof configuration.busyMode === "number" ? configuration.busyMode : "immediateError",
            journalMode: configuration.journalMode === "wal" ? "wal" : "default",
            maximumReaderCount: Number(configuration.maximumReaderCount ?? 1)
          });
        },
        openInMemory(name = "default", configuration = {}) {
          return new HanlinSQLiteDatabase(`:memory:${String(name)}`, configuration);
        }
      });
      const liveActivityBuilders = new Map();
      class HanlinLiveActivity {
        constructor(name, builder, activityId = null) {
          this.name = name;
          this.builder = builder;
          this._activityId = activityId;
          this._started = activityId != null;
          this._updateListeners = new Set();
        }
        get activityId() { return this._activityId ?? undefined; }
        get started() { return this._started; }
        _payload(state, options = {}) {
          const nodes = materialize(this.builder(state));
          if (nodes.length !== 1 || nodes[0].kind !== "liveActivityUI") {
            throw new TypeError("A Live Activity builder must return LiveActivityUI");
          }
          return { name: this.name, activityId: this._activityId, state, root: nodes[0], options };
        }
        async start(state, options = {}) {
          if (this._started) return false;
          const result = await nativeCallAsync("liveActivity.start", this._payload(state, options));
          if (!result || typeof result.activityId !== "string" || result.activityId.length === 0) return false;
          this._activityId = result.activityId;
          this._started = true;
          this._notify("active");
          return true;
        }
        async update(state, options = {}) {
          if (!this._started || !this._activityId) return false;
          const result = await nativeCallAsync("liveActivity.update", this._payload(state, options));
          if (result === true) this._notify("active");
          return result === true;
        }
        async end(state, options = {}) {
          if (!this._started || !this._activityId) return false;
          const result = await nativeCallAsync("liveActivity.end", this._payload(state, options));
          if (result === true) {
            this._started = false;
            this._notify("ended");
          }
          return result === true;
        }
        getActivityState() { return Promise.resolve(this._started ? "active" : this._activityId ? "ended" : null); }
        addUpdateListener(listener) {
          if (typeof listener !== "function") throw new TypeError("A Live Activity listener must be a function");
          this._updateListeners.add(listener);
        }
        removeUpdateListener(listener) { this._updateListeners.delete(listener); }
        _notify(state) { for (const listener of [...this._updateListeners]) listener(state); }
      }
      const LiveActivity = Object.freeze({
        register(name, builder) {
          if (typeof name !== "string" || name.length === 0 || name.length > 256 || typeof builder !== "function") {
            throw new TypeError("A Live Activity name and builder are required");
          }
          liveActivityBuilders.set(name, builder);
          return () => new HanlinLiveActivity(name, builder);
        },
        areActivitiesEnabled() {
          return nativeCallAsync("liveActivity.areActivitiesEnabled").then(Boolean, () => false);
        },
        from(activityId, name) {
          const builder = liveActivityBuilders.get(name);
          return Promise.resolve(builder && activityId ? new HanlinLiveActivity(name, builder, String(activityId)) : null);
        },
        getActivityState() { return Promise.resolve(null); },
        getAllActivities() { return Promise.resolve([]); },
        getAllActivitiesIds() { return Promise.resolve([]); },
        endAllActivities() { return Promise.resolve(false); },
        addActivitiesEnabledListener() {}, removeActivitiesEnabledListener() {},
        addActivityUpdateListener() {}, removeActivityUpdateListener() {}
      });
      class HanlinIntentValue {
        constructor(value, type) {
          this.value = value;
          this.type = type;
        }
        toJson() { return { type: this.type, value: this.value }; }
        toJSON() { return this.toJson(); }
      }
      class IntentTextValue extends HanlinIntentValue {
        constructor(value) { super(String(value), "text"); }
      }
      class IntentAttributedTextValue extends HanlinIntentValue {
        constructor(value) { super(String(value), "attributedText"); }
      }
      class IntentURLValue extends HanlinIntentValue {
        constructor(value) { super(String(value), "url"); }
      }
      class IntentJsonValue extends HanlinIntentValue {
        constructor(value) {
          if (value == null || typeof value !== "object") {
            throw new TypeError("Intent.json requires an object or array");
          }
          super(value, "json");
        }
      }
      class IntentFileValue extends HanlinIntentValue {
        constructor(value) { super(String(value), "file"); }
      }
      class IntentFileURLValue extends HanlinIntentValue {
        constructor(value) { super(String(value), "fileURL"); }
      }
      class IntentImageValue extends HanlinIntentValue {
        constructor(value) {
          if (!(value instanceof HanlinUIImage)) throw new TypeError("Intent.image requires a UIImage");
          super(value, "image");
        }
        toJson() { return { type: this.type, value: { base64: this.value.toBase64String() } }; }
      }
      class IntentViewValue extends HanlinIntentValue {
        constructor(value) { super(value, "IntentViewValue"); }
      }
      const EmbeddedResult = (() => {
        if (globalThis.__hanlinNativeEntrypointKind !== "embeddedResult") return null;
        let payload = null;
        try {
          if (typeof globalThis.__hanlinNativeEmbeddedPayloadJSON === "string") {
            payload = JSON.parse(globalThis.__hanlinNativeEmbeddedPayloadJSON);
          }
        } catch (_) {
          payload = globalThis.__hanlinNativeEmbeddedPayloadJSON;
        }
        return Object.freeze({
          handler: globalThis.__hanlinNativeEmbeddedHandler ?? "",
          payload: payload,
          resultReference: globalThis.__hanlinNativeEmbeddedResultReference ?? null,
          ownerID: globalThis.__hanlinNativeEmbeddedOwnerID ?? ""
        });
      })();
      globalThis.EmbeddedResult = EmbeddedResult;
      const intentInput = (() => {
        if (globalThis.__hanlinNativeEntrypointKind !== "intent"
            || typeof globalThis.__hanlinNativeIntentInputJSON !== "string") return {};
        try { return JSON.parse(globalThis.__hanlinNativeIntentInputJSON); }
        catch (_) { return {}; }
      })();
      let decodedIntentImages;
      const Intent = {
        shortcutParameter: intentInput.shortcutParameter,
        textsParameter: intentInput.textsParameter,
        urlsParameter: intentInput.urlsParameter,
        imagePathsParameter: intentInput.imagePathsParameter,
        fileURLsParameter: intentInput.fileURLsParameter,
        text(value) { return new IntentTextValue(value); },
        attributedText(value) { return new IntentAttributedTextValue(value); },
        url(value) { return new IntentURLValue(value); },
        json(value) { return new IntentJsonValue(value); },
        image(value) { return new IntentImageValue(value); },
        file(value) { return new IntentFileValue(value); },
        fileURL(value) { return new IntentFileURLValue(value); },
        view(node, value = null) {
          const nodes = materialize(node);
          if (nodes.length !== 1) return Promise.reject(new TypeError("Intent.view requires exactly one root view"));
          if (value != null && !(value instanceof HanlinIntentValue)) {
            return Promise.reject(new TypeError("Intent.view requires an Intent value"));
          }
          return Promise.resolve(new IntentViewValue({ view: nodes[0], value: value?.toJson() ?? null }));
        },
        requestConfirmation() {
          return Promise.reject(new Error("Intent confirmation requires an App Intents execution host"));
        },
        continueInForeground() {
          return Promise.reject(new Error("Foreground continuation requires an App Intents execution host"));
        }
      };
      Object.defineProperty(Intent, "imagesParameter", {
        enumerable: true,
        get() {
          if (decodedIntentImages !== undefined) return decodedIntentImages;
          decodedIntentImages = Array.isArray(Intent.imagePathsParameter)
            ? Intent.imagePathsParameter.map(path => HanlinUIImage.fromFile(path)).filter(Boolean)
            : undefined;
          return decodedIntentImages;
        }
      });
      Object.freeze(Intent);
      let scriptExited = false;
      const Script = Object.freeze({
        name: "Hanlin Scripting App", directory: FileManager.scriptsDirectory,
        queryParameters: {}, shareFiles: [],
        exit(result = null) {
          if (scriptExited) return;
          const value = result instanceof HanlinIntentValue ? result.toJson() : result;
          const json = JSON.stringify(value ?? null);
          if (json === undefined) throw new TypeError("Script.exit result must be serializable");
          if (!globalThis.__hanlinNativeScriptExit(json)) {
            throw new Error("The native host rejected the Script.exit result");
          }
          scriptExited = true;
        },
        minimize() {}, onResume() { return () => {}; }
      });
      const deviceSnapshot = globalThis.__hanlinNativeDeviceSnapshot ?? {};
      const Device = Object.freeze({
        ...deviceSnapshot,
        screen: Object.freeze({ ...(deviceSnapshot.screen ?? {}) }),
        preferredLanguages: Object.freeze([...(deviceSnapshot.preferredLanguages ?? [])]),
        systemLocales: Object.freeze([...(deviceSnapshot.systemLocales ?? [])])
      });
      function pasteboardCall(operation, payload = {}) {
        return nativeCallAsync(`pasteboard.${operation}`, payload);
      }
      function encodePasteboardItems(items) {
        if (!Array.isArray(items) || items.length > 64) {
          throw new TypeError("Pasteboard items must be an array containing at most 64 items");
        }
        return items.map(item => {
          if (!item || typeof item !== "object" || Array.isArray(item)) {
            throw new TypeError("Each Pasteboard item must be an object");
          }
          const entries = Object.entries(item);
          if (entries.length > 64) throw new TypeError("A Pasteboard item may contain at most 64 representations");
          return Object.fromEntries(entries.map(([identifier, value]) => {
            if (!identifier || identifier.length > 512 || identifier.includes("\0")) {
              throw new TypeError("Pasteboard representation identifiers must be bounded UTType strings");
            }
            if (typeof value === "string") return [identifier, { kind: "string", value }];
            if (value instanceof HanlinUIImage) {
              return [identifier, { kind: "image", value: value.toBase64String() }];
            }
            if (value instanceof HanlinData) {
              return [identifier, { kind: "data", value: value.toBase64String() }];
            }
            throw new TypeError("Pasteboard representations must be strings, UIImage, or Data values");
          }));
        });
      }
      function decodePasteboardItems(items) {
        if (items == null) return null;
        if (!Array.isArray(items)) throw new Error("HANLIN_PASTEBOARD:invalid_native_result");
        return items.map(item => Object.fromEntries(Object.entries(item).map(([identifier, representation]) => {
          if (!representation || typeof representation !== "object") {
            throw new Error("HANLIN_PASTEBOARD:invalid_native_result");
          }
          if (representation.kind === "string" && typeof representation.value === "string") {
            return [identifier, representation.value];
          }
          const data = typeof representation.value === "string"
            ? HanlinData.fromBase64String(representation.value) : null;
          if (!data) throw new Error("HANLIN_PASTEBOARD:invalid_native_result");
          if (representation.kind === "data") return [identifier, data];
          if (representation.kind === "image") {
            const image = HanlinUIImage.fromData(data);
            if (image) return [identifier, image];
          }
          throw new Error("HANLIN_PASTEBOARD:invalid_native_result");
        })));
      }
      const Pasteboard = Object.freeze({
        get changeCount() { return pasteboardCall("changeCount"); },
        get hasStrings() { return pasteboardCall("hasStrings"); },
        get hasImages() { return pasteboardCall("hasImages"); },
        get hasURLs() { return pasteboardCall("hasURLs"); },
        get numberOfItems() { return pasteboardCall("numberOfItems"); },
        getString() { return pasteboardCall("getString"); },
        setString(value) {
          if (value != null && typeof value !== "string") return Promise.reject(new TypeError("Pasteboard string must be a string or null"));
          return pasteboardCall("setString", { value });
        },
        getStrings() { return pasteboardCall("getStrings"); },
        setStrings(value) {
          if (value != null && (!Array.isArray(value) || value.some(item => typeof item !== "string"))) {
            return Promise.reject(new TypeError("Pasteboard strings must be an array of strings or null"));
          }
          return pasteboardCall("setStrings", { value });
        },
        getURL() { return pasteboardCall("getURL"); },
        setURL(value) {
          if (value != null && typeof value !== "string") return Promise.reject(new TypeError("Pasteboard URL must be a string or null"));
          return pasteboardCall("setURL", { value });
        },
        getURLs() { return pasteboardCall("getURLs"); },
        setURLs(value) {
          if (value != null && (!Array.isArray(value) || value.some(item => typeof item !== "string"))) {
            return Promise.reject(new TypeError("Pasteboard URLs must be an array of strings or null"));
          }
          return pasteboardCall("setURLs", { value });
        },
        getImage() {
          return pasteboardCall("getImage").then(value => value == null
            ? null : HanlinUIImage.fromData(HanlinData.fromBase64String(value)));
        },
        setImage(value) {
          if (value != null && !(value instanceof HanlinUIImage)) {
            return Promise.reject(new TypeError("Pasteboard image must be a UIImage or null"));
          }
          return pasteboardCall("setImage", { value: value?.toBase64String() ?? null });
        },
        getImages() {
          return pasteboardCall("getImages").then(values => values?.map(value =>
            HanlinUIImage.fromData(HanlinData.fromBase64String(value))) ?? null);
        },
        setImages(values) {
          if (values != null && (!Array.isArray(values) || values.some(value => !(value instanceof HanlinUIImage)))) {
            return Promise.reject(new TypeError("Pasteboard images must be an array of UIImage values or null"));
          }
          return pasteboardCall("setImages", { values: values?.map(value => value.toBase64String()) ?? null });
        },
        addItems(items) {
          try { return pasteboardCall("addItems", { items: encodePasteboardItems(items) }); }
          catch (error) { return Promise.reject(error); }
        },
        setItems(items, options = {}) {
          try {
            if (!options || typeof options !== "object" || Array.isArray(options)) {
              throw new TypeError("Pasteboard options must be an object");
            }
            if (options.localOnly != null && typeof options.localOnly !== "boolean") {
              throw new TypeError("Pasteboard localOnly must be a Boolean");
            }
            if (options.expirationDate != null
                && (!(options.expirationDate instanceof Date) || !Number.isFinite(options.expirationDate.getTime()))) {
              throw new TypeError("Pasteboard expirationDate must be a valid Date");
            }
            return pasteboardCall("setItems", {
              items: encodePasteboardItems(items),
              localOnly: options.localOnly ?? null,
              expirationMilliseconds: options.expirationDate?.getTime() ?? null
            });
          } catch (error) { return Promise.reject(error); }
        },
        getItems() { return pasteboardCall("getItems").then(decodePasteboardItems); },
        onChanged: null,
        onRemoved: null
      });
      const Clipboard = Object.freeze({
        copyText(text) {
          if (typeof text !== "string") return Promise.reject(new TypeError("Clipboard text must be a string"));
          return Pasteboard.setString(text);
        },
        getText() { return Pasteboard.getString(); }
      });
      const DocumentPicker = Object.freeze({
        pickFiles(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            return Promise.reject(new TypeError("DocumentPicker options must be an object"));
          }
          return nativeCallAsync("documentPicker.pickFiles", {
            allowsMultipleSelection: options.allowsMultipleSelection ?? false,
            shouldShowFileExtensions: options.shouldShowFileExtensions ?? true,
            types: options.types ?? [],
            initialDirectory: options.initialDirectory ?? null
          });
        },
        pickDirectory(initialDirectory = null) {
          if (initialDirectory != null && typeof initialDirectory !== "string") {
            return Promise.reject(new TypeError("DocumentPicker initialDirectory must be a string or null"));
          }
          return nativeCallAsync("documentPicker.pickDirectory", { initialDirectory });
        },
        stopAcessingSecurityScopedResources() {
          nativeCallAsync("documentPicker.stopAccessingSecurityScopedResources", {}).catch(() => {});
        },
        pickFileBookmark(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            return Promise.reject(new TypeError("DocumentPicker bookmark options must be an object"));
          }
          return nativeCallAsync("documentPicker.pickFileBookmark", {
            preferredName: options.preferredName ?? null,
            initialDirectory: options.initialDirectory ?? null,
            shouldShowFileExtensions: options.shouldShowFileExtensions ?? true,
            types: options.types ?? []
          });
        },
        pickDirectoryBookmark(options = {}) {
          if (options == null || typeof options !== "object" || Array.isArray(options)) {
            return Promise.reject(new TypeError("DocumentPicker bookmark options must be an object"));
          }
          return nativeCallAsync("documentPicker.pickDirectoryBookmark", {
            preferredName: options.preferredName ?? null,
            initialDirectory: options.initialDirectory ?? null
          });
        },
        exportFiles(options) {
          if (!options || typeof options !== "object" || Array.isArray(options) || !Array.isArray(options.files)) {
            return Promise.reject(new TypeError("DocumentPicker export options require files"));
          }
          const files = options.files.map(file => {
            if (!file || typeof file !== "object" || typeof file.name !== "string" || !(file.data instanceof HanlinData)) {
              throw new TypeError("Every exported file requires a name and Data value");
            }
            return { name: file.name, base64: file.data.toBase64String() };
          });
          return nativeCallAsync("documentPicker.exportFiles", {
            initialDirectory: options.initialDirectory ?? null,
            files
          });
        }
      });
      const QuickLook = Object.freeze({
        previewURLs(urls, fullscreen = false) {
          if (!Array.isArray(urls) || urls.some(url => typeof url !== "string") || typeof fullscreen !== "boolean") {
            return Promise.reject(new TypeError("QuickLook.previewURLs requires URL strings and a Boolean fullscreen value"));
          }
          return nativeCallAsync("quickLook.previewURLs", { urls, fullscreen });
        },
        previewText(text, fullscreen = false) {
          if (typeof text !== "string" || typeof fullscreen !== "boolean") {
            return Promise.reject(new TypeError("QuickLook.previewText requires text and a Boolean fullscreen value"));
          }
          return nativeCallAsync("quickLook.previewText", { text, fullscreen });
        },
        previewImage(image, fullscreen = false) {
          if (!(image instanceof HanlinUIImage) || typeof fullscreen !== "boolean") {
            return Promise.reject(new TypeError("QuickLook.previewImage requires a UIImage and a Boolean fullscreen value"));
          }
          return nativeCallAsync("quickLook.previewImage", {
            base64: image.toBase64String(), fullscreen
          });
        }
      });
      const Photos = Object.freeze({
        pickPhotos(count) {
          if (!Number.isInteger(count) || count < 1 || count > 100) {
            return Promise.reject(new TypeError("Photos.pickPhotos count must be an integer from 1 through 100"));
          }
          return nativeCallAsync("photos.pickPhotos", { count }).then(values =>
            values.map(value => HanlinUIImage.fromBase64String(value)).filter(Boolean)
          );
        },
        takePhoto() {
          return nativeCallAsync("photos.takePhoto", {}).then(value =>
            value == null ? null : HanlinUIImage.fromBase64String(value)
          );
        }
      });
      function normalizedDialogInput(input, prompt = false) {
        if (typeof input === "string") return prompt ? { title: input } : { message: input };
        if (!input || typeof input !== "object" || Array.isArray(input)) {
          throw new TypeError("Dialog options must be a string or object");
        }
        return { ...input };
      }
      const Dialog = Object.freeze({
        alert(input) {
          try { return nativeCallAsync("dialog.alert", normalizedDialogInput(input)); }
          catch (error) { return Promise.reject(error); }
        },
        confirm(input) {
          try { return nativeCallAsync("dialog.confirm", normalizedDialogInput(input)).then(Boolean); }
          catch (error) { return Promise.reject(error); }
        },
        prompt(input) {
          try { return nativeCallAsync("dialog.prompt", normalizedDialogInput(input, true)); }
          catch (error) { return Promise.reject(error); }
        },
        actionSheet(input) {
          try { return nativeCallAsync("dialog.actionSheet", normalizedDialogInput(input)); }
          catch (error) { return Promise.reject(error); }
        }
      });
      class EditorController {
        constructor(options = {}) {
          if (!options || typeof options !== "object" || Array.isArray(options)) {
            throw new TypeError("EditorController options must be an object");
          }
          const content = options.content ?? "";
          const ext = options.ext ?? "txt";
          if (typeof content !== "string" || content.length > 4 * 1024 * 1024
              || !["tsx", "ts", "js", "jsx", "txt", "md", "css", "html", "json"].includes(ext)
              || (options.readOnly != null && typeof options.readOnly !== "boolean")) {
            throw new TypeError("EditorController options are invalid");
          }
          this.ext = ext;
          this.readOnly = options.readOnly ?? false;
          this._content = content;
          this._selection = { start: 0, end: 0 };
          this._disposed = false;
          this._presentPromise = null;
          this._abortController = null;
          this._dismissRequested = false;
          this.onContentChanged = undefined;
        }
        get content() { return this._content; }
        set content(value) {
          if (this._disposed) throw new Error("EditorController has been disposed");
          if (typeof value !== "string" || value.length > 4 * 1024 * 1024) {
            throw new TypeError("Editor content must be a bounded string");
          }
          this._content = value;
          this._selection = { start: Math.min(this._selection.start, value.length), end: Math.min(this._selection.end, value.length) };
        }
        present(options = {}) {
          if (this._disposed) return Promise.reject(new Error("EditorController has been disposed"));
          if (this._presentPromise) return Promise.reject(new Error("EditorController is already presented"));
          if (!options || typeof options !== "object" || Array.isArray(options)
              || (options.fullscreen != null && typeof options.fullscreen !== "boolean")) {
            return Promise.reject(new TypeError("Editor presentation options are invalid"));
          }
          this._dismissRequested = false;
          this._abortController = new HanlinAbortController();
          const before = this._content;
          const request = nativeCallAsync("editor.present", {
            content: before,
            ext: this.ext,
            readOnly: this.readOnly,
            navigationTitle: options.navigationTitle ?? null,
            scriptName: options.scriptName ?? null,
            fullscreen: options.fullscreen ?? false
          }, this._abortController.signal).then(content => {
            this._content = content;
            if (content !== before && typeof this.onContentChanged === "function") this.onContentChanged(content);
          }).catch(error => {
            if (this._dismissRequested && error?.name === "AbortError") return;
            throw error;
          }).finally(() => {
            this._presentPromise = null;
            this._abortController = null;
            this._dismissRequested = false;
          });
          this._presentPromise = request;
          return request;
        }
        dismiss() {
          if (!this._presentPromise) return Promise.resolve();
          this._dismissRequested = true;
          this._abortController.abort();
          return this._presentPromise;
        }
        dispose() {
          if (this._disposed) return;
          this._disposed = true;
          if (this._presentPromise) {
            this._dismissRequested = true;
            this._abortController.abort();
          }
          this.onContentChanged = undefined;
        }
        appendContent(text) {
          if (typeof text !== "string") throw new TypeError("Editor text must be a string");
          this.content = this._content + text;
        }
        selectAll() { this._selection = { start: 0, end: this._content.length }; }
        setSelection(start, end) {
          if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end < start || end > this._content.length) {
            throw new RangeError("Editor selection is invalid");
          }
          this._selection = { start, end };
        }
        getSelectedText() {
          if (this._disposed) return Promise.reject(new Error("EditorController has been disposed"));
          return Promise.resolve(this._content.slice(this._selection.start, this._selection.end));
        }
        replaceSelection(text) {
          if (typeof text !== "string") throw new TypeError("Editor replacement must be a string");
          const { start, end } = this._selection;
          this.content = this._content.slice(0, start) + text + this._content.slice(end);
          this._selection = { start: start + text.length, end: start + text.length };
        }
        searchText(query, options = {}) {
          if (typeof query !== "string" || !options || typeof options !== "object") {
            return Promise.reject(new TypeError("Editor search is invalid"));
          }
          try {
            const escaped = options.regexp ? query : query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
            const source = options.wholeWord ? `\\b(?:${escaped})\\b` : escaped;
            const expression = new RegExp(source, options.caseSensitive ? "g" : "gi");
            const ranges = [];
            let match;
            while ((match = expression.exec(this._content)) !== null) {
              const start = match.index; const end = start + match[0].length;
              ranges.push({ start, end, line: this._content.slice(0, start).split("\n").length });
              if (match[0].length === 0) expression.lastIndex += 1;
            }
            return Promise.resolve(ranges);
          } catch (error) { return Promise.reject(error); }
        }
        scrollToLine() { throw new Error("Editor viewport control is unavailable"); }
        scrollToPosition() { throw new Error("Editor viewport control is unavailable"); }
        scrollSelectionIntoView() { throw new Error("Editor viewport control is unavailable"); }
        undo() { throw new Error("Editor undo is unavailable"); }
        redo() { throw new Error("Editor redo is unavailable"); }
        toggleLineComment() { throw new Error("Editor comment toggling is unavailable"); }
        toggleBlockComment() { throw new Error("Editor comment toggling is unavailable"); }
      }
      const Safari = Object.freeze({
        openURL(url) {
          if (typeof url !== "string" || url.length === 0 || url.length > 8192) {
            return Promise.reject(new TypeError("Safari.openURL requires a bounded URL string"));
          }
          return nativeCallAsync("safari.openURL", { url }).then(Boolean);
        },
        present(url, fullscreen = true) {
          if (typeof url !== "string" || url.length === 0 || url.length > 8192 || typeof fullscreen !== "boolean") {
            return Promise.reject(new TypeError("Safari.present requires a bounded URL and Boolean fullscreen value"));
          }
          return nativeCallAsync("safari.present", { url, fullscreen });
        }
      });
      const appIntentRegistrations = new Map();
      const Widget = Object.freeze({
        family: typeof globalThis.__hanlinNativeWidgetFamily === "string"
          ? globalThis.__hanlinNativeWidgetFamily : "systemMedium",
        widgetParameter: typeof globalThis.__hanlinNativeWidgetParameter === "string"
          ? globalThis.__hanlinNativeWidgetParameter : "",
        reloadAll() { globalThis.__hanlinNativeWidgetReloadAll?.(); },
        present(element, reloadPolicy = null) {
          if (globalThis.__hanlinNativeEntrypointKind !== "widget") {
            throw new Error("Widget.present is only available to a widget entrypoint");
          }
          const nodes = materialize(element);
          if (nodes.length !== 1) throw new TypeError("Widget.present requires exactly one root view");
          const date = reloadPolicy?.date;
          const reloadDate = date instanceof Date && Number.isFinite(date.getTime())
            ? date.getTime() : null;
          if (!globalThis.__hanlinNativeWidgetPresent(JSON.stringify({ root: nodes[0], reloadDate }))) {
            throw new Error("The widget presentation was rejected");
          }
        }
      });
      const AppIntentProtocol = Object.freeze({ AppIntent: "AppIntent" });
      const AppIntentManager = Object.freeze({
        register(options) {
          if (!options || typeof options.name !== "string" || typeof options.perform !== "function") {
            throw new TypeError("An App Intent name and perform function are required");
          }
          const protocolName = String(options.protocol ?? AppIntentProtocol.AppIntent);
          if (globalThis.__hanlinNativeEntrypointKind === "appIntent") {
            if (!globalThis.__hanlinNativeAppIntentRegister(JSON.stringify({
              name: options.name, protocol: protocolName
            }))) throw new Error("The App Intent registration was rejected");
            appIntentRegistrations.set(options.name, options.perform);
          } else if (globalThis.__hanlinNativeEntrypointKind !== "widget") {
            throw new Error("AppIntentManager.register is only available to Widget and App Intent entrypoints");
          }
          const factory = parameters => Object.freeze({
            __hanlinAppIntent: true,
            name: options.name,
            parameters: parameters ?? {}
          });
          Object.defineProperties(factory, {
            intentName: { value: options.name }, protocol: { value: protocolName }
          });
          return Object.freeze(factory);
        }
      });

      Object.assign(globalThis, {
        createElement, Fragment, useState, useObservable, useReducer, useRef, useMemo, useCallback,
        useEffect, useEffectEvent, createContext, useContext, ForEach, Navigation,
        Data: HanlinData, UIImage: HanlinUIImage, Crypto, UUID, Path, FileManager, Headers: HanlinHeaders, Blob: HanlinBlob,
        FormData: HanlinFormData, Request: HanlinRequest, Response: HanlinResponse, Clipboard,
        fetch: hanlinFetch, DOMException: HanlinDOMException, AbortEvent: HanlinAbortEvent,
        AbortSignal: HanlinAbortSignal, AbortController: HanlinAbortController,
        Storage, SQLite, Assistant, Location, Health, HealthUnit, HealthStatistics,
        HealthActivitySummary, HealthWorkout,
        Notification, Reminder, Calendar: HanlinCalendar, DateComponents, CalendarNotificationTrigger, TimeIntervalNotificationTrigger,
        LiveActivity, Intent, IntentValue: HanlinIntentValue, IntentTextValue,
        IntentAttributedTextValue, IntentURLValue, IntentJsonValue, IntentFileValue,
        IntentFileURLValue, IntentImageValue, IntentViewValue,
        Script, Device, Pasteboard, DocumentPicker, QuickLook, Photos, Dialog,
        EditorController, Safari,
        Widget, AppIntentProtocol, AppIntentManager,
        Color: Object.freeze({}),
        __hanlinResolveNative: resolveNativeRequest,
        __hanlinAssistantReceive: receiveAssistantChunk,
        __hanlinHasPresentedUI: false,
        __hanlinDispatch(handlerID, payloadJSON) {
          const handler = handlers.get(handlerID);
          if (typeof handler !== "function") throw new Error("HANLIN_UI:unknown_handler");
          const result = handler(JSON.parse(payloadJSON));
          Promise.resolve(result).catch(() => {});
        },
        __hanlinInvokeAppIntent(requestID, name, parametersJSON) {
          const perform = appIntentRegistrations.get(name);
          if (typeof perform !== "function") {
            __hanlinNativeAppIntentComplete(requestID, false, "The App Intent is not registered");
            return;
          }
          let parameters;
          try { parameters = JSON.parse(parametersJSON); }
          catch (error) {
            __hanlinNativeAppIntentComplete(requestID, false, String(error?.message ?? error));
            return;
          }
          Promise.resolve().then(() => perform(parameters)).then(
            value => __hanlinNativeAppIntentComplete(requestID, true, JSON.stringify(value ?? null)),
            error => __hanlinNativeAppIntentComplete(requestID, false, String(error?.message ?? error))
          );
        },
        __hanlinDismiss() { dismissPresentation?.(null); dismissPresentation = null; },
        __hanlinDispose() {
          for (const effect of effects.values()) effect.dispose?.();
          for (const [requestID, pending] of nativeRequests) {
            pending.signal?.removeEventListener("abort", pending.onAbort);
            __hanlinCancelNative(requestID);
            pending.reject(abortError("The scripting session was disposed."));
          }
          for (const [requestID, stream] of assistantStreams) {
            __hanlinCancelNative(requestID);
            stream.fail(abortError("The scripting session was disposed."));
          }
          nativeRequests.clear(); assistantStreams.clear(); effects.clear(); handlers.clear(); presentedElement = null;
        }
      });
    })();
    """#
}
