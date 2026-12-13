import {hostServices} from '@hanlin/expo-ui';
import {decodeState, encodeState, type ReadingState} from './model';

// The original broker supplies the installed-package scope; never construct a
// global path or substitute UserDefaults when access is denied.
export const STATE_FILE = 'reading-study-v1.json';
export async function loadState(): Promise<ReadingState | null> {
  const bytes = await hostServices.readFile(STATE_FILE, 'state');
  return bytes === null ? null : decodeState(bytes);
}
export async function saveState(state: ReadingState): Promise<void> {
  await hostServices.writeFile(STATE_FILE, encodeState(state), 'state');
}
