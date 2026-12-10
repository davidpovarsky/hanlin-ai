import {createHostServices} from '../../host-services';
const files = createHostServices().files;
files.readBase64(42);
files.readBase64('draft.json', 'global');
files.writeBase64('image.png', new Uint8Array());
