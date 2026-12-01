import {createHostServices} from '../../host-services';
import type {AgentWorkspaceCommand} from '../../host-services';
const host = createHostServices();
host.workspace.invoke({operation: 'create', title: 'ambiguous', text: 'x', dataBase64: 'eA=='});
host.workspace.invoke({operation: 'update', reference: 'ref_missing_revision'});
const badEncoding: AgentWorkspaceCommand = {operation: 'read', reference: 'ref_example', encoding: 'utf16'};
const spoofedOwner: AgentWorkspaceCommand = {operation: 'list', owner: 'other-account'};
void badEncoding; void spoofedOwner;
