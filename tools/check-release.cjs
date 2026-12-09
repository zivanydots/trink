const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const parser = require('./luaparse.cjs');

const localVersion = process.argv[2];
if (localVersion && !/^\d+\.\d+\.\d+\.\d+$/.test(localVersion)) {
  throw new Error('Local builds require a four-part version');
}
const addon = localVersion
  ? path.resolve(__dirname, `../release/local-${localVersion}/Trink`)
  : path.resolve(__dirname, '../release/Trink');
const toc = fs.readFileSync(path.join(addon, 'Trink.toc'), 'utf8');
if (localVersion) assert(toc.includes(`## Version: ${localVersion}`),
  'Local release version does not match requested version');
assert(!/^Bindings\.xml\s*$/m.test(toc),
  'Bindings.xml must load through WoW\'s dedicated bindings loader, not the TOC');
const expected = new Set([
  'Trink.toc', 'Bindings.xml', 'LICENSE', 'Media/Icon.tga', 'Media/BagBadge.tga',
  'Libs/Ace3-LICENSE.txt', 'Libs/LibDBIcon-LICENSE.html',
]);
for (const line of toc.split(/\r?\n/)) {
  const file = line.trim().replaceAll('\\', '/');
  if (file.endsWith('.lua')) expected.add(file);
}

function list(directory) {
  return fs.readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    const full = path.join(directory, entry.name);
    return entry.isDirectory() ? list(full) : [path.relative(addon, full).replaceAll('\\', '/')];
  });
}

const actual = list(addon);
assert.deepStrictEqual(actual.sort(), [...expected].sort(), 'Release contains unexpected or missing files');
for (const file of actual) {
  if (!file.endsWith('.lua') || file.startsWith('Libs/')) continue;
  const source = fs.readFileSync(path.join(addon, file), 'utf8');
  assert.equal(parser.parse(source, { luaVersion: '5.1', comments: true }).comments.length,
    0, `${file} contains Lua comments`);
  assert(!source.includes('SCREENSHOT_ITEM'), `${file} contains the temporary screenshot override`);
}
assert(!fs.readFileSync(path.join(addon, 'Bindings.xml'), 'utf8').includes('<!--'),
  'Bindings.xml contains an XML comment');
assert(fs.readFileSync(path.join(addon, 'LICENSE'), 'utf8').startsWith('MIT License'),
  'MIT license is missing');
console.log(`Release content checked: ${actual.length} runtime and notice files; no first-party comments or screenshot overrides.`);
