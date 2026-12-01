import {createHostServices} from '../../host-services';
import type {AgentWorkspaceArtifact, AgentWorkspaceCommand} from '../../host-services';
const host = createHostServices();
async function saveVersion(reference: string) {
  const read = await host.workspace.invoke({operation: 'read', reference, encoding: 'base64', offset: 0, limit: 4096});
  const bytes: string = read.result.content;
  const committed = await host.workspace.invoke({operation: 'create', title: 'שלום', dataBase64: bytes});
  const artifact: AgentWorkspaceArtifact = committed.result;
  const updated = await host.workspace.invoke({operation: 'update', reference: artifact.referenceID,
    expectedMetadataRevision: artifact.metadataRevision, title: 'Updated'});
  const sameID: string = updated.result.id;
  const list = await host.workspace.invoke({operation: 'list', includeAllVersions: true});
  const next: number | null = list.result.nextOffset;
  const commands: AgentWorkspaceCommand[] = [{operation: 'forget', reference: artifact.referenceID,
    expectedMetadataRevision: updated.result.metadataRevision}, {operation: 'cleanup'}];
  return {sameID, next, commands};
}
void saveVersion;
