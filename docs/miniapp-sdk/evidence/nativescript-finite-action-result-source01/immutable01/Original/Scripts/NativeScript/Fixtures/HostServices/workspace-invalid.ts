import {createHostServices} from '../../host-services';
import type {AgentWorkspaceCommand} from '../../host-services';
const host = createHostServices();
host.workspace.invoke({operation: 'create', title: 'ambiguous', text: 'x', dataBase64: 'eA=='});
host.workspace.invoke({operation: 'update', reference: 'ref_missing_revision'});
const badEncoding: AgentWorkspaceCommand = {operation: 'read', reference: 'ref_example', encoding: 'utf16'};
const spoofedOwner: AgentWorkspaceCommand = {operation: 'list', owner: 'other-account'};
void badEncoding; void spoofedOwner;
host.workspace.invoke({operation: 'restore', reference: 'ref_missing_review', fileName: 'restored.txt'});
host.workspace.invoke({operation: 'restore', reference: 'ref_missing_file', expectedLatestVersion: 1});
const badRestoreVersion: AgentWorkspaceCommand = {operation: 'restore', reference: 'ref_example',
  expectedLatestVersion: 'latest', fileName: 'restored.txt'};
const spoofedRestoreOwner: AgentWorkspaceCommand = {operation: 'restore', reference: 'ref_example',
  expectedLatestVersion: 1, fileName: 'restored.txt', owner: 'other-account'};
async function restoreReturnsAFileReceipt() {
  const response = await host.workspace.invoke({operation: 'restore', reference: 'ref_example',
    expectedLatestVersion: 1, fileName: 'restored.txt'});
  return response.result.id;
}
void badRestoreVersion; void spoofedRestoreOwner; void restoreReturnsAFileReceipt;
