import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { gunzipSync } from 'node:zlib';

const out = join(import.meta.dirname, '..', 'web-build');
const LARGEST = 25 * 1024 * 1024;
const STARTS = { 'phone.pck': 'GDPC', 'index.pck': 'GDPC', 'index.wasm': '\0asm' };
const read = (name) => readFileSync(join(out, name));
let failed = 0;

function check(what, passed, measured) {
	failed += passed ? 0 : 1;
	console.log(`${passed ? 'ok  ' : 'FAIL'}  ${what}: ${measured}`);
}

const files = readdirSync(out, { recursive: true }).map((name) => name.replaceAll('\\', '/')).filter((name) => statSync(join(out, name)).isFile());
for (const name of ['index.html', 'index.js', 'joined-files.js', 'ready-shaders.js', 'shaders.json', 'phone.js', 'phone-shaders.json', 'manifest.json', 'parts.json', '_headers']) {
	check('is there and not empty', files.includes(name) && read(name).length > 0, name);
}
for (const name of files) {
	const size = statSync(join(out, name)).size;
	check('is under 25 MB', size <= LARGEST, `${name}, ${(size / 1048576).toFixed(1)} MB`);
}

const declared = JSON.parse(read('index.html').toString().match(/"fileSizes":(\{[^}]*\})/)[1]);
const parts = JSON.parse(read('parts.json'));
declared['phone.pck'] = parts['phone.pck']?.size;
check('every big file is split', Object.keys(parts).sort().join() === Object.keys(declared).sort().join(), Object.keys(parts).join(', '));
for (const [name, size] of Object.entries(declared)) {
	const packed = Buffer.concat(parts[name].parts.map(read));
	const mark = createHash('sha256').update(packed).digest('hex').slice(0, 10);
	check('part names match their contents', parts[name].parts.every((part, i) => part === `parts/${name}.${mark}.${i}`), name);
	const whole = gunzipSync(packed);
	check('joined parts have the declared size', whole.length === size, `${name}, ${whole.length} of ${size} bytes`);
	check('joined parts are the right kind of file', whole.toString('latin1', 0, 4) === STARTS[name], name);
}
process.exit(failed ? 1 : 0);
