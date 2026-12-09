const fs = require('node:fs');
const path = require('node:path');
const { releaseBytes } = require('./release-source.cjs');

const project = path.resolve(__dirname, '..');
const source = path.join(project, 'Trink');
const localVersion = process.argv[2];
if (localVersion && !/^\d+\.\d+\.\d+\.\d+$/.test(localVersion)) {
  throw new Error('Local builds require a four-part version');
}
const target = localVersion
  ? path.join(project, 'release', `local-${localVersion}`, 'Trink')
  : path.join(project, 'release', 'Trink');
if (fs.existsSync(target)) throw new Error(`Release folder already exists: ${target}`);

const toc = fs.readFileSync(path.join(source, 'Trink.toc'), 'utf8');
const runtimeFiles = [
  'Trink.toc', 'Bindings.xml', 'LICENSE', 'Media/Icon.tga', 'Media/BagBadge.tga',
  'Libs/Ace3-LICENSE.txt', 'Libs/LibDBIcon-LICENSE.html',
];
for (const line of toc.split(/\r?\n/)) {
  const file = line.trim().replaceAll('\\', '/');
  if (file.endsWith('.lua')) runtimeFiles.push(file);
}
if (!runtimeFiles.some(file => file.endsWith('.lua'))) throw new Error('Trink.toc lists no Lua files');

for (const file of new Set(runtimeFiles)) {
  const from = path.resolve(source, file);
  if (!from.startsWith(source + path.sep) || !fs.statSync(from).isFile()) {
    throw new Error(`Invalid release file: ${file}`);
  }
  const to = path.join(target, file);
  fs.mkdirSync(path.dirname(to), { recursive: true });
  fs.writeFileSync(to, releaseBytes(from));
}
process.stdout.write(`Packaged ${target}: ${new Set(runtimeFiles).size} runtime and notice files\n`);
