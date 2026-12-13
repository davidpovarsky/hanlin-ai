import {hostServices} from '@hanlin/expo-ui';
import {decodeState, encodeState, type GameState} from './model';

// The original broker supplies the installed-package scope and files authority.
// A denied operation never falls back to a shared or global location.
export const STATE_FILE = 'lights-game-v1.json';
export async function loadState(): Promise<GameState | null> {
  const bytes = await hostServices.readFile(STATE_FILE, 'state');
  return bytes === null ? null : decodeState(bytes);
}
export async function saveState(state: GameState): Promise<void> {
  await hostServices.writeFile(STATE_FILE, encodeState(state), 'state');
}
