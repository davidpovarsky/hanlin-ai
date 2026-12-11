import { cleanup, reportFailure } from './read-access.mjs';

try {
  cleanup();
} catch (error) {
  reportFailure(error);
}
