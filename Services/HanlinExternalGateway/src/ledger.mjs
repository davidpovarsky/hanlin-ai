import { DatabaseSync } from 'node:sqlite';
import { mkdirSync, openSync, writeFileSync, readFileSync, closeSync, chmodSync, lstatSync, fsyncSync } from 'node:fs';
import { join } from 'node:path';
import { createHmac, randomBytes } from 'node:crypto';
import { canonical, fail } from './errors.mjs';

/** Durable metadata only: no tokens, arguments, documents, results or native receipts.
 * Reservation is committed before outbound delivery. An interrupted delivery is
 * deliberately uncertain after restart; the same request is never auto-executed. */
export class RequestLedger {
  constructor(directory, { clock = Date.now, maxEntries = 50000, retentionMs = 7 * 86400000 } = {}) {
    this.clock = clock; this.maxEntries = maxEntries; this.retentionMs = retentionMs;
    mkdirSync(directory, { recursive: true, mode: 0o700 });
    const keyPath = join(directory, 'request-key');
    try {
      const fd = openSync(keyPath, 'wx', 0o600);
      try { writeFileSync(fd, randomBytes(32)); fsyncSync(fd); } finally { closeSync(fd); }
    } catch (error) { if (error.code !== 'EEXIST') throw error; }
    if (!lstatSync(keyPath).isFile() || lstatSync(keyPath).isSymbolicLink() || (lstatSync(keyPath).mode & 0o077)) throw new Error('Invalid ledger key file');
    this.key = readFileSync(keyPath);
    if (this.key.length !== 32) throw new Error('Invalid ledger key');
    const databasePath = join(directory, 'requests.sqlite');
    try { if (lstatSync(databasePath).isSymbolicLink()) throw new Error('Invalid ledger database'); } catch (error) { if (error.code !== 'ENOENT') throw error; }
    this.db = new DatabaseSync(databasePath);
    chmodSync(databasePath, 0o600);
    try {
      this.db.exec('PRAGMA busy_timeout=1000; PRAGMA locking_mode=EXCLUSIVE; PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; CREATE TABLE IF NOT EXISTS requests (key TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, effect TEXT NOT NULL, status TEXT NOT NULL, is_write INTEGER NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);');
      // The host process may have died after dispatch. A restart cannot assert rollback.
      this.db.prepare("UPDATE requests SET effect = CASE WHEN is_write=1 THEN 'uncertain' ELSE 'confirmedNoEffect' END, status='interrupted', updated_at=? WHERE status='delivered'").run(clock());
      this.db.prepare("UPDATE requests SET effect='notDispatched', status='interrupted', updated_at=? WHERE status='reserved'").run(clock());
    } catch (error) { this.db.close(); this.key.fill(0); throw error; }
  }
  hash(value) { return createHmac('sha256', this.key).update(canonical(value)).digest('hex'); }
  identity(principal, requestID) { return this.hash([principal.tenantID, principal.subject, principal.accountID, principal.clientID, requestID]); }
  get(key) { return this.db.prepare('SELECT effect,status,is_write AS isWrite,created_at AS createdAt,updated_at AS updatedAt,fingerprint FROM requests WHERE key=?').get(key); }
  reserve(key, fingerprint, isWrite) {
    const old = this.get(key);
    if (old) fail(old.fingerprint === fingerprint ? 'duplicate_request' : 'idempotency_conflict', 409, { effectState: old.effect, status: old.status });
    this.db.prepare("DELETE FROM requests WHERE updated_at < ? AND status NOT IN ('reserved','delivered')").run(this.clock() - this.retentionMs);
    if (this.db.prepare('SELECT COUNT(*) AS count FROM requests').get().count >= this.maxEntries) fail('request_capacity', 503);
    this.db.prepare('INSERT INTO requests VALUES(?,?,?,?,?,?,?)').run(key, fingerprint, 'notDispatched', 'reserved', isWrite ? 1 : 0, this.clock(), this.clock());
  }
  mark(key, effect, status) { this.db.prepare('UPDATE requests SET effect=?,status=?,updated_at=? WHERE key=?').run(effect, status, this.clock(), key); }
  close() { this.db.exec('PRAGMA wal_checkpoint(TRUNCATE)'); this.db.close(); this.key.fill(0); }
}
