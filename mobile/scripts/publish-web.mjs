import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { cp, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = fileURLToPath(new URL('../../', import.meta.url));
const android = path.join(root, 'mobile/www');
const output = path.join(root, 'web-output');
const androidOutput = path.join(output, 'android-web');

async function encodeAssets(directory, prefix = '') {
  const assets = {};
  const entries = (await readdir(directory, { withFileTypes: true })).sort((a, b) => a.name.localeCompare(b.name, 'en'));
  for (const entry of entries) {
    const relative = prefix + entry.name;
    const absolute = path.join(directory, entry.name);
    if (entry.name === 'android-web-release.txt') continue;
    if (entry.isDirectory()) {
      Object.assign(assets, await encodeAssets(absolute, relative + '/'));
    } else if (entry.isFile()) {
      if (!/^(?:[a-zA-Z0-9_-]+\/)*[a-zA-Z0-9_.-]+\.(?:js|css|html|png|svg|txt|webmanifest|json)$/.test(relative)) {
        throw new Error('Unexpected Android web asset: ' + relative);
      }
      assets[relative] = (await readFile(absolute)).toString('base64');
    }
  }
  return assets;
}

await rm(output, { recursive: true, force: true });
await mkdir(androidOutput, { recursive: true });
for (const entry of await readdir(root, { withFileTypes: true })) {
  if (entry.isFile() && !/\.test\./.test(entry.name) && /\.(?:html|js|css|png|webp|svg|txt|webmanifest)$/.test(entry.name)) {
    await cp(path.join(root, entry.name), path.join(output, entry.name));
  }
}
await cp(path.join(root, 'assets'), path.join(output, 'assets'), { recursive: true });
await writeFile(path.join(output, 'web-version.json'), JSON.stringify({
  version: process.env.VERCEL_GIT_COMMIT_SHA || process.env.VERCEL_DEPLOYMENT_ID || String(Date.now()),
}));

const assets = await encodeAssets(android);
if (!assets['index.html'] || !assets['account-ui.js'] || !assets['native-push.js']) throw new Error('Incomplete Android web build');
const payload = gzipSync(Buffer.from(JSON.stringify(assets)), { level: 9 });
const sha256 = createHash('sha256').update(payload).digest('hex');
await writeFile(path.join(androidOutput, sha256 + '.bin'), payload);
await writeFile(path.join(android, 'android-web-release.txt'), sha256);
await writeFile(path.join(androidOutput, 'manifest.json'), JSON.stringify({ schema: 1, sha256, bytes: payload.length }));
console.log('Web site and Android web assets generated.');
