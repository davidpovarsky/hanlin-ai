import { promises as fs } from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import Arborist from '@npmcli/arborist';
import pacote from 'pacote';
import semver from 'semver';
import { inspectArchiveSafety, inspectManifest, mergeCompatibilityReports } from './package-compatibility.mjs';
import { planLifecycle, planLifecycleTree, verifyLifecyclePlan } from './lifecycle-planner.mjs';
import {prepareOptionalBuildRetry} from './optional-lifecycle.mjs';
import { currentGlobalState, prepareGlobalTransaction, saveGlobalTransaction, loadGlobalTransaction,
  transactionRoot, publishGlobalTransaction, discardGlobalTransaction } from './global-package-state.mjs';

const NODE_VERSION = process.versions.node;

export async function previewGlobalPackage({ root, name, version, registry }) {
  const resolved = await resolve(name, version, path.join(root, 'cache', 'npm'),registry);
  const findings = inspectManifest(resolved.manifest, NODE_VERSION);
  return details(resolved, findings, null);
}

export async function listGlobalPackages({ root }) {
  const directory=(await currentGlobalState(root)).directory;
  const manifest = await readManifest(directory);
  const lock = await readLock(directory);
  return Promise.all(Object.entries(manifest.dependencies ?? {}).map(async ([name, version]) => {
    const packageRoot = path.join(directory, 'node_modules', ...name.split('/'));
    const installed = JSON.parse(await fs.readFile(path.join(packageRoot, 'package.json'), 'utf8'));
    const lockKey = `node_modules/${name}`;
    return {
      name, version: installed.version, requestedVersion: version, summary: installed.description ?? null,
      nodeRequirement: installed.engines?.node ?? null, packageRoot, size: await directorySize(packageRoot),
      dependencies: Object.keys(installed.dependencies ?? {}), integrity: lock.packages?.[lockKey]?.integrity ?? null,
      findings: inspectManifest(installed, NODE_VERSION), lifecycle: planLifecycle(installed, lock.packages?.[lockKey]?.integrity ?? null,{context:'registry'}),
    };
  }));
}

export async function stageGlobalPackage({ root, name, version, registry }) {
  const cache = path.join(root, 'cache', 'npm');
  const resolved = await resolve(name, version, cache,registry);
  const transaction=await prepareGlobalTransaction(root);
  const staging=transaction.directory;
  try {
  const current = await readManifest(staging);
  const previousPackages=(await readLock(staging)).packages??{};
  await prepareOptionalBuildRetry(staging,previousPackages);
  const next = { name: 'hanlin-global-packages', private: true, version: '1.0.0', dependencies: { ...(current.dependencies ?? {}), [resolved.manifest.name]: resolved.manifest.version } };
  await fs.writeFile(path.join(staging, 'package.json'), JSON.stringify(next, null, 2));
  const arborist = new Arborist({ path: staging, cache, registry, ignoreScripts: true, audit: false, fund: false });
  const tree=await arborist.reify({ omit: ['dev'], ignoreScripts: true });
  const packageRoot = path.join(staging, 'node_modules', ...resolved.manifest.name.split('/'));
  const archive = await inspectArchiveSafety(packageRoot);
  const compatibility = mergeCompatibilityReports({
    manifestFindings: inspectManifest(resolved.manifest, NODE_VERSION),
    archive,
  });
  const lifecycle = await planLifecycleTree(tree,{identity:{...resolved.manifest,integrity:resolved.integrity},previousPackages});
  if (compatibility.verdict === 'unsupported') throw new Error(compatibility.findings.filter(item => item.severity === 'unsupported').map(item => item.message).join('; '));
  await saveGlobalTransaction(root,{...transaction,plan:lifecycle,selectedPackage:resolved.manifest.name});
  return {
    transactionID: transaction.transactionID,
    packageRoot:staging,
    package: details(resolved, compatibility.findings, lifecycle, packageRoot),
  };
  } catch(error) {await discardGlobalTransaction(root,transaction.transactionID);throw error;}
}

export async function commitGlobalPackage({ root, transactionID }) {
  const transaction=await loadGlobalTransaction(root,transactionID);
  await verifyLifecyclePlan(transactionRoot(root,transactionID),transaction.plan);
  return publishGlobalTransaction(root,transactionID);
}

export async function rollbackGlobalPackage({ root, transactionID }) {
  return discardGlobalTransaction(root,transactionID);
}

export async function installGlobalPackage({ root, name, version }) {
  const transaction = await stageGlobalPackage({ root, name, version });
  if (transaction.package.lifecycle?.actions?.length || transaction.package.lifecycle?.rejected?.length) {
    await rollbackGlobalPackage({ root, transactionID: transaction.transactionID });
    throw new Error('This package requires the native lifecycle executor; use staged installation.');
  }
  await commitGlobalPackage({ root, transactionID: transaction.transactionID });
  return (await listGlobalPackages({ root })).find(item => item.name === transaction.package.name) ?? transaction.package;
}

export async function stageUninstallGlobalPackage({ root, name }) {
  const transaction=await prepareGlobalTransaction(root);
  const staging=transaction.directory;
  try {
  const current = await readManifest(staging);
  const previousPackages=(await readLock(staging)).packages??{};
  await prepareOptionalBuildRetry(staging,previousPackages);
  const dependencies = { ...(current.dependencies ?? {}) };
  delete dependencies[name];
  await fs.writeFile(path.join(staging, 'package.json'), JSON.stringify({ name: 'hanlin-global-packages', private: true, version: '1.0.0', dependencies }, null, 2));
  const arborist = new Arborist({ path: staging, cache: path.join(root, 'cache', 'npm'), ignoreScripts: true, audit: false, fund: false });
  const tree=await arborist.reify({ omit: ['dev'], ignoreScripts: true });
  const lifecycle=await planLifecycleTree(tree,{identity:{name:'hanlin-global-packages',version:'1.0.0'},previousPackages});
  await saveGlobalTransaction(root,{...transaction,plan:lifecycle});
  return {transactionID:transaction.transactionID,packageRoot:staging,lifecycle};
  }catch(error){await discardGlobalTransaction(root,transaction.transactionID);throw error;}
}

export async function uninstallGlobalPackage({root,name}) {
  const transaction=await stageUninstallGlobalPackage({root,name});
  if(transaction.lifecycle.actions.length||!transaction.lifecycle.executable){
    await rollbackGlobalPackage({root,transactionID:transaction.transactionID});
    throw new Error('Updated dependencies require the native lifecycle executor; use staged removal.');
  }
  await commitGlobalPackage({root,transactionID:transaction.transactionID});
  return {removed:name};
}


// The same bare-name grammar used by the original installer. A module subpath,
// a version expression, a URL, or an import name in another ecosystem is not an
// observed installation target.
function validPackageName(name) {
  return typeof name === 'string' && /^(@[a-z0-9._-]+\/)?[a-z0-9][a-z0-9._-]*$/i.test(name);
}

async function packageWitness(target) {
  try {
    const entry = await fs.lstat(target);
    if (entry.isDirectory()) return {path:target,kind:'directory'};
    if (entry.isFile()) {
      const bytes = await fs.readFile(target);
      return {path:target,kind:'file',sha256:createHash('sha256').update(bytes).digest('hex')};
    }
    throw new Error('Package observation requires a regular file or directory.');
  } catch (error) {
    if (error.code === 'ENOENT') return {path:target,kind:'absent'};
    throw error;
  }
}

async function witnessesMatch(witnesses) {
  for (const witness of witnesses) {
    try {
      const current = await packageWitness(witness.path);
      if (current.kind !== witness.kind || current.sha256 !== witness.sha256) return false;
    } catch { return false; }
  }
  return true;
}

/** Read-only facts about explicit npm installation requirements. This uses the
 * original published generation, never resolves/imports package code, starts
 * an installer, creates an absent directory, or contacts a registry.
 * Package installation is independent from JS module resolution/execution.
 */
export async function inspectGlobalPackageRequirements({root,requirements}) {
  if (!Array.isArray(requirements) || requirements.some(item => !item
      || typeof item.name !== 'string'
      || (item.versionConstraint != null && typeof item.versionConstraint !== 'string'))) {
    throw new Error('Invalid npm requirement observation request.');
  }
  root = path.resolve(root);
  const report = {schemaVersion:1,scope:'node-global-packages',root,revision:null,
    observedAt:Date.now(),identity:[],facts:requirements.map(item => ({
      name:item.name,versionConstraint:item.versionConstraint ?? null,status:'unknown',
      resolvedVersion:null,resolvedPath:null,reason:'globalStateUnknown',witnesses:[],installationTarget:null
    }))};
  let state;
  try {
    state = await currentGlobalState(root);
    const identityPaths = [path.join(root,'packages','node-global-current.json'),state.directory,
      path.join(state.directory,'package.json'),path.join(state.directory,'package-lock.json')];
    if (state.revision !== 'legacy') identityPaths.push(path.join(state.directory,'.hanlin-package-published.json'));
    report.identity = await Promise.all(identityPaths.map(packageWitness));
    // Preserve the original metadata readers and their error semantics.
    const manifest = await readManifest(state.directory),lock = await readLock(state.directory);
    if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)
        || !lock || typeof lock !== 'object' || Array.isArray(lock)) throw new Error('Invalid package metadata.');
    report.revision = state.revision;
  } catch { return report; }

  for (const fact of report.facts) {
    if (!validPackageName(fact.name)) { fact.reason = 'unsupportedPackageName'; continue; }
    if (fact.versionConstraint != null) { fact.reason = 'versionConstraintNotObserved'; continue; }
    const directory = path.join(state.directory,'node_modules',...fact.name.split('/'));
    try {
      const entry = await packageWitness(directory);
      fact.witnesses.push(entry);
      if (entry.kind === 'absent') {
        fact.status = 'missing'; fact.reason = 'packageDirectoryAbsent';
        fact.installationTarget = {manager:'nodePackages',name:fact.name,versionConstraint:null};
        continue;
      }
      if (entry.kind !== 'directory') { fact.reason = 'packageDirectoryNotRegular'; continue; }
      const metadata = path.join(directory,'package.json');
      const witness = await packageWitness(metadata);
      fact.witnesses.push(witness);
      if (witness.kind !== 'file') { fact.reason = 'packageManifestMissing'; continue; }
      const installed = JSON.parse(await fs.readFile(metadata,'utf8'));
      if (installed.name !== fact.name) { fact.reason = 'packageNameMismatch'; continue; }
      if (typeof installed.version !== 'string' || !semver.valid(installed.version)) {
        fact.reason = 'packageVersionUnknown'; continue;
      }
      fact.status = 'available'; fact.reason = 'installedPackageMetadata';
      fact.resolvedVersion = installed.version; fact.resolvedPath = directory;
    } catch { fact.status = 'unknown'; fact.reason = 'packageMetadataUnreadable'; fact.installationTarget = null; }
  }
  // Reject a publication/file change during observation. A later passive
  // consumer checks these exact witnesses again before admitting any fact.
  if (!await witnessesMatch(report.identity)) {
    report.revision = null;
    for (const fact of report.facts) {
      fact.status = 'unknown'; fact.reason = 'globalStateChanged'; fact.installationTarget = null;
    }
  } else {
    for (const fact of report.facts) {
      if (!await witnessesMatch(fact.witnesses)) {
        fact.status = 'unknown'; fact.reason = 'packageMetadataChanged'; fact.installationTarget = null;
      }
    }
  }
  report.observedAt = Date.now();
  return report;
}

async function resolve(name, requested, cache,registry) {
  if (!validPackageName(name)) throw new Error('Invalid npm package name.');
  const packument = await pacote.packument(name, { cache,registry });
  let version = requested ? (packument['dist-tags']?.[requested] ?? requested) : packument['dist-tags']?.latest;
  if (!packument.versions?.[version] && semver.validRange(version)) version=semver.maxSatisfying(Object.keys(packument.versions??{}),version);
  if (!packument.versions?.[version]) throw new Error(`Version '${requested}' was not found.`);
  const requirement = packument.versions[version].engines?.node;
  if (requirement && !semver.satisfies(NODE_VERSION, requirement)) throw new Error(`Requires Node ${requirement}; embedded runtime is ${NODE_VERSION}.`);
  const manifest = packument.versions[version];
  return { manifest, integrity: manifest.dist?.integrity ?? null };
}

async function readManifest(directory) {
  try { return JSON.parse(await fs.readFile(path.join(directory, 'package.json'), 'utf8')); }
  catch (error) { if (error.code === 'ENOENT') return { dependencies: {} }; throw error; }
}
async function readLock(directory) {
  try { return JSON.parse(await fs.readFile(path.join(directory, 'package-lock.json'), 'utf8')); }
  catch (error) { if (error.code === 'ENOENT') return { packages: {} }; throw error; }
}
function details(resolved, findings, lifecycle, packageRoot = null) { return { name: resolved.manifest.name, version: resolved.manifest.version, summary: resolved.manifest.description ?? null, nodeRequirement: resolved.manifest.engines?.node ?? null, dependencies: Object.keys(resolved.manifest.dependencies ?? {}), integrity: resolved.integrity, findings, lifecycle, packageRoot }; }
async function directorySize(root) { let total = 0; const stack = [root]; while (stack.length) { const current = stack.pop(); for (const entry of await fs.readdir(current, { withFileTypes: true })) { const absolute = path.join(current, entry.name); if (entry.isDirectory()) stack.push(absolute); else if (entry.isFile()) total += (await fs.stat(absolute)).size; } } return total; }
