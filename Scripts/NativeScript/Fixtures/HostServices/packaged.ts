// Consume the shipped package.json/types entry, not Scripts/NativeScript/host-services.ts.
import {
  createHostServices, type MiniAppAssistant
} from '../../../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services';

const host = createHostServices();
const assistant: MiniAppAssistant = host.assistant;
void assistant.generate({messages: [{role: 'user', content: 'typed packaged facade'}]});
// A missing declaration must not silently erase the public assistant type.
// @ts-expect-error The original assistant facade is not a numeric value.
const invalidAssistant: number = host.assistant;
void invalidAssistant;

host.registerRequestHandler('probe', 'inter-app.share', async ({caller, parameters}) => ({caller, parameters}));
// @ts-expect-error An action result must remain a canonical JSON value.
host.registerRequestHandler('invalid', 'inter-app.share', () => undefined);
// @ts-expect-error Action metadata keeps the declared capability typed.
host.registerRequestHandler('invalid', 42, () => null);

async function restorePackagedArtifact(reference: string, expectedLatestVersion: number) {
  const response = await host.workspace.invoke({operation: 'restore', reference,
    expectedLatestVersion, fileName: 'restored.txt'});
  const operation: 'restore' = response.operation;
  const effect: 'confirmedCommitted' = response.effectState;
  const savedPath: string = response.result.file.virtualPath;
  const version: number | undefined = response.result.artifact?.version;
  // @ts-expect-error A committed file receipt is not an artifact descriptor.
  const notAnArtifact: string = response.result.id;
  return {operation, effect, savedPath, version, notAnArtifact};
}
void restorePackagedArtifact;

// Check the same Live Activity contract through the shipped package entry.
import type {NativeSurfaceNode} from '../../../../Packages/HanlinNativeScriptRuntime/Sources/HanlinNativeScriptRuntime/Resources/NativeScriptSharedRuntime/@hanlin/host-services';
const packagedActivityRoot: NativeSurfaceNode = {
  kind: 'liveActivityUI',
  children: [
    {kind: 'liveActivityContent', children: [{kind: 'text', properties: {text: 'Live Activity'}}]},
    {kind: 'liveActivityCompactLeading', children: [{kind: 'text', properties: {text: '3'}}]},
    {kind: 'liveActivityCompactTrailing', children: [{kind: 'text', properties: {text: 'tasks'}}]},
    {kind: 'liveActivityMinimal', children: [{kind: 'text', properties: {text: '3'}}]},
  ],
};
void host.liveActivities.start({root: packagedActivityRoot, state: 3});
void host.liveActivities.start({scriptWidgetEntrypointID: 'scriptWidget', state: {count: 3}});
const packagedMixedEntrypoint = {root: packagedActivityRoot, scriptWidgetEntrypointID: 'scriptWidget', state: 3};
// @ts-expect-error The shipped facade must not admit scalar state through a mixed entrypoint request.
void host.liveActivities.start(packagedMixedEntrypoint);
const packagedMixedInstance = {root: packagedActivityRoot, widgetInstanceID: 'scriptWidget-instance', state: 3};
// @ts-expect-error The shipped facade must not admit scalar state through a mixed instance request.
void host.liveActivities.start(packagedMixedInstance);
