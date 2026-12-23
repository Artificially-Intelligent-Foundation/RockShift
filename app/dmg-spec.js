#!/usr/bin/env node
// Prints the appdmg specification for the RockShift disk image: the app on the left, the Applications link on the
// right, over design/dmg/rockshift-background.png (appdmg adds rockshift-background@2x.png beside it as a Retina TIFF), toolbar hidden.
//
//   node app/dmg-spec.js <path to OpenSkydive.app>
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DMG } from '../design/src/dmg-layout.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const app = process.argv[2];
if (!app) {
  console.error('usage: node app/dmg-spec.js <path to OpenSkydive.app>');
  process.exit(2);
}
const appPath = resolve(app);

console.log(JSON.stringify({
  title: 'RockShift',
  icon: join(appPath, 'Contents/Resources/AppIcon.icns'),
  background: join(root, 'design/dmg/rockshift-background.png'),
  'icon-size': DMG.iconSize,
  format: 'UDZO',
  window: { position: DMG.position, size: { width: DMG.width, height: DMG.height } },
  contents: [
    { x: DMG.app.x, y: DMG.app.y, type: 'file', path: appPath },
    { x: DMG.applications.x, y: DMG.applications.y, type: 'link', path: '/Applications' },
  ],
}, null, 2));
