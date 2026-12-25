import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { constants, setPriority } from 'node:os';
import { copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';

const godot = process.argv[2] ?? 'godot';
const here = import.meta.dirname;
const root = join(here, '..');
const game = join(root, 'car-game');
const out = join(root, 'web-build');
const work = join(root, 'web-work');
const copy = join(work, 'car-game');
const phoneCopy = join(work, 'phone-game');
const PART_SIZE = 20 * 1024 * 1024;
const BIG_FILES = { 'phone.pck': 'application/octet-stream', 'index.pck': 'application/octet-stream', 'index.wasm': 'application/wasm' };
const SHRINK = { 'compress/mode': 4, 'compress/uastc_level': 0, 'compress/rdo_quality_loss': 3.0 };

const PHONE_SIZES = [[/_1k\./, 512], [/./, 1024]];
const PHONE_SKY = { 'compress/mode': 3, 'compress/high_quality': false, 'process/size_limit': 2048 };

const changed = (from, to) => !existsSync(to) || !readFileSync(from).equals(readFileSync(to));

function run(folder, ...args) {
	const result = spawnSync(godot, ['--headless', '--audio-driver', 'Dummy', '--path', folder, ...args], { encoding: 'utf8' });
	const problems = (result.stdout + result.stderr).split('\n').filter((line) => /ERROR|rror:/.test(line));
	if (result.status !== 0 || problems.length) {
		console.log(problems.join('\n') || 'Godot stopped with code ' + result.status);
		process.exit(1);
	}
}

function settingsFor(name, text, phone) {
	const sky = name.startsWith('sky.hdr');
	if (!text.includes('importer="texture"') || !text.includes('compress/mode=2') || (sky && !phone)) {
		return text;
	}
	const size = phone && { 'process/size_limit': PHONE_SIZES.find(([kind]) => kind.test(name))[1] };
	return Object.entries(sky ? PHONE_SKY : { ...SHRINK, ...size }).reduce((all, [name, value]) => all.replace(new RegExp(`^${name}=.*$`, 'm'), `${name}=${value}`), text)
		.replace(/^path(\.\w+)?=.*$/gm, '').replace(/^dest_files=.*$/m, 'dest_files=[]').replace(/^metadata=\{[^}]*\}/m, 'metadata={\n"vram_texture": false\n}');
}

function copyGame(from, to, phone) {
	mkdirSync(to, { recursive: true });
	for (const entry of readdirSync(from, { withFileTypes: true })) {
		const source = join(from, entry.name);
		const target = join(to, entry.name);
		if (['.godot', '.mcp'].includes(entry.name)) {
			continue;
		}
		if (entry.isDirectory()) {
			copyGame(source, target, phone);
		} else if (entry.name.endsWith('.import')) {
			const original = target + '.original';
			if (changed(source, original)) {
				copyFileSync(source, original);
				writeFileSync(target, settingsFor(entry.name, readFileSync(source, 'utf8'), phone));
			}
		} else if (changed(source, target)) {
			copyFileSync(source, target);
		}
	}
}

function splitBigFiles() {
	const folder = join(out, 'parts');
	rmSync(folder, { recursive: true, force: true });
	mkdirSync(folder);
	const list = {};
	for (const [name, type] of Object.entries(BIG_FILES)) {
		const whole = readFileSync(join(out, name));
		const packed = gzipSync(whole);
		const mark = createHash('sha256').update(packed).digest('hex').slice(0, 10);
		const parts = [];
		for (let start = 0; start < packed.length; start += PART_SIZE) {
			const part = `parts/${name}.${mark}.${parts.length}`;
			writeFileSync(join(out, part), packed.subarray(start, start + PART_SIZE));
			parts.push(part);
		}
		list[name] = { type, parts, size: whole.length };
		rmSync(join(out, name));
		console.log(name, (packed.length / 1048576).toFixed(1) + ' MB in', parts.length, 'parts');
	}
	writeFileSync(join(out, 'parts.json'), JSON.stringify(list));
}

setPriority(0, constants.priority.PRIORITY_LOW);
copyGame(game, copy, false);
copyGame(game, phoneCopy, true);
cpSync(join(root, 'export-files'), join(work, 'export-files'), { recursive: true });
mkdirSync(join(work, 'web'), { recursive: true });
mkdirSync(out, { recursive: true });
copyFileSync(join(here, 'shell.html'), join(work, 'web', 'shell.html'));
writeFileSync(join(work, '.gdignore'), '');
run(copy, '--import');
run(phoneCopy, '--import');
run(copy, '--export-release', 'Web', join(out, 'index.html'));
run(phoneCopy, '--export-pack', 'Web', join(out, 'phone.pck'));
for (const name of ['joined-files.js', 'ready-shaders.js', 'shaders.json', 'phone-shaders.json', 'phone.js', 'manifest.json', 'icon-180.png', 'icon-192.png', 'icon-512.png', '_headers']) {
	if (existsSync(join(here, name))) {
		copyFileSync(join(here, name), join(out, name));
	}
}
if (process.argv.includes('--record')) {
	copyFileSync(join(here, 'record.js'), join(out, 'record.js'));
	const page = join(out, 'index.html');
	writeFileSync(page, readFileSync(page, 'utf8').replace('<script src="ready-shaders.js">', '<script src="record.js"></script>\n<script src="ready-shaders.js">'));
}
splitBigFiles();
