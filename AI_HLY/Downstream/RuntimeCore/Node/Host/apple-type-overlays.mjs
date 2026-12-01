// Type-only projections for the original compiler and editor. Native schemas
// arrive from HanlinAppleCapabilityCatalog.typeScriptDeclarations(); this module
// never registers or executes a service.
import path from 'node:path';
import {createHash} from 'node:crypto';
import {workspaceTypeDeclarations} from './workspace-types.mjs';

const digest = value => createHash('sha256').update(value).digest('hex');
const fallback = [
  'export interface HanlinAppleOperationMap { [operationID: string]: { parameters: Record<string, unknown>; result: unknown }; }',
  'export type HanlinAppleOperationID = Extract<keyof HanlinAppleOperationMap, string>;',
  "export type HanlinAppleParameters<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['parameters'];",
  "export type HanlinAppleResult<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['result'];",
  'export interface HanlinAppleCapabilityQuery { text?: string; family?: string; framework?: string; consumer?: string; implementedOnly?: boolean; }',
].join('\n');

export function appleTypeOverlays({root, declarations, appleModule, synchronousGlobal = false} = {}) {
  if (typeof root !== 'string' || !path.isAbsolute(root)) throw new TypeError('A scoped absolute editor root is required.');
  if (declarations !== undefined && typeof declarations !== 'string') throw new TypeError('Generated Apple declarations must be text.');
  const types = declarations?.trim() || fallback;
  const runtime = [
    'declare module "hanlin:runtime" {',
    types,
    workspaceTypeDeclarations,
    'export interface HanlinAppleDiscoveryRecord { operationID: string; family: string; frameworks: string[]; requestSchemaJSON: string; responseSchemaJSON: string; exposure: Record<string, string>; [key: string]: unknown; }',
    'export interface HanlinAppleRuntimeServices {',
    '  invoke<K extends HanlinAppleOperationID>(operationID: K, ...args: {} extends HanlinAppleParameters<K> ? [parameters?: HanlinAppleParameters<K>, options?: {schemaRevision?: number}] : [parameters: HanlinAppleParameters<K>, options?: {schemaRevision?: number}]): Promise<HanlinAppleResult<K>>;',
    '  catalog(query?: HanlinAppleCapabilityQuery): Promise<HanlinAppleDiscoveryRecord[]>;',
    '}',
    'export const apple: HanlinAppleRuntimeServices;',
    'export const workspace: AgentWorkspaceServices;',
    '}',
    '',
  ].join('\n');
  const texts = [['runtime', runtime]];
  if (appleModule !== undefined) {
    if (typeof appleModule !== 'string' || !path.isAbsolute(appleModule)) throw new TypeError('A resolved original Apple module is required.');
    const moduleID = appleModule.replace(/(?:\.d)?\.[cm]?tsx?$/, '');
    texts.push(['miniapp', [
      'import type * as Catalog from "hanlin:runtime";',
      'import type {} from ' + JSON.stringify(moduleID) + ';',
      'declare module ' + JSON.stringify(moduleID) + ' {',
      '  interface AppleNativeServices {',
      '    invoke<K extends Catalog.HanlinAppleOperationID>(operationID: K, ...args: {} extends Catalog.HanlinAppleParameters<K> ? [parameters?: Catalog.HanlinAppleParameters<K>, options?: {schemaRevision?: number}] : [parameters: Catalog.HanlinAppleParameters<K>, options?: {schemaRevision?: number}]): Promise<Catalog.HanlinAppleResult<K>>;',
      '  }',
      '}',
      '',
    ].join('\n')]);
  }
  if (synchronousGlobal) {
    texts.push(['jsc', [
      'declare const apple: {',
      '  invoke<K extends import("hanlin:runtime").HanlinAppleOperationID>(operationID: K, ...args: {} extends import("hanlin:runtime").HanlinAppleParameters<K> ? [parameters?: import("hanlin:runtime").HanlinAppleParameters<K>, schemaRevision?: number] : [parameters: import("hanlin:runtime").HanlinAppleParameters<K>, schemaRevision?: number]): import("hanlin:runtime").HanlinAppleResult<K>;',
      '  catalog(query?: import("hanlin:runtime").HanlinAppleCapabilityQuery): import("hanlin:runtime").HanlinAppleDiscoveryRecord[];',
      '};',
      'declare const workspace: { invoke<C extends import("hanlin:runtime").AgentWorkspaceCommand>(command: C): import("hanlin:runtime").AgentWorkspaceResponse<C>; };',
      'declare const console: { log(...values: unknown[]): void; warn(...values: unknown[]): void; error(...values: unknown[]): void; };',
      '',
    ].join('\n')]);
  }
  // The identity includes every projected byte, including canonical module
  // identity. A later catalog cannot reuse an earlier language-service snapshot.
  const version = digest(texts.map(([kind, text]) => kind + '\0' + text).join('\0'));
  return texts.map(([kind, text]) => ({
    file: path.join(root, '.hanlin-authoring', 'apple-types', version, kind + '.d.ts'),
    text, version,
  }));
}
