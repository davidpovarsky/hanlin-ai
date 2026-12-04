import {hostServices} from '@hanlin/expo-ui';
import {decodeState, encodeState, type DashboardState} from './model';

// The original broker supplies the installed-package scope and files authority.
// A denied operation never falls back to a shared or global location.
export const STATE_FILE = 'study-dashboard-v1.json';
export async function loadState(): Promise<DashboardState | null> {
  const bytes = await hostServices.readFile(STATE_FILE, 'state');
  return bytes === null ? null : decodeState(bytes);
}
export async function saveState(state: DashboardState): Promise<void> {
  await hostServices.writeFile(STATE_FILE, encodeState(state), 'state');
}
