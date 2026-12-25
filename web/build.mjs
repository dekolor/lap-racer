import { spawnSync } from 'node:child_process';
import { constants, setPriority } from 'node:os';
import { copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';

const godot = process.argv[2] ?? 'godot';
const here = import.meta.dirname;
const root = join(here, '..');
const game = join(root, 'car-game');
const out = join(root, 'web-build');
const work = join(root, 'web-work');
const copy = join(work, 'car-game');
const SHRINK = { 'compress/mode': 4, 'compress/uastc_level': 0, 'compress/rdo_quality_loss': 3.0 };

const changed = (from, to) => !existsSync(to) || !readFileSync(from).equals(readFileSync(to));

function run(...args) {
	const result = spawnSync(godot, ['--headless', '--audio-driver', 'Dummy', '--path', copy, ...args], { encoding: 'utf8' });
	const problems = (result.stdout + result.stderr).split('\n').filter((line) => /ERROR|rror:/.test(line));
	if (result.status !== 0 || problems.length) {
		console.log(problems.join('\n') || 'Godot stopped with code ' + result.status);
		process.exit(1);
	}
}

function forDownload(text) {
	if (!text.includes('importer="texture"') || !text.includes('compress/mode=2')) {
		return text;
	}
	return Object.entries(SHRINK).reduce((all, [name, value]) => all.replace(new RegExp(`^${name}=.*$`, 'm'), `${name}=${value}`), text)
		.replace(/^path(\.\w+)?=.*$/gm, '').replace(/^dest_files=.*$/m, 'dest_files=[]').replace(/^metadata=\{[^}]*\}/m, 'metadata={\n"vram_texture": false\n}');
}

function copyGame(from, to) {
	mkdirSync(to, { recursive: true });
	for (const entry of readdirSync(from, { withFileTypes: true })) {
		const source = join(from, entry.name);
		const target = join(to, entry.name);
		if (['.godot', '.mcp'].includes(entry.name)) {
			continue;
		}
		if (entry.isDirectory()) {
			copyGame(source, target);
		} else if (entry.name.endsWith('.import')) {
			const original = target + '.original';
			if (changed(source, original)) {
				copyFileSync(source, original);
				const hdr = basename(source).startsWith('sky.hdr');
				writeFileSync(target, hdr ? readFileSync(source, 'utf8') : forDownload(readFileSync(source, 'utf8')));
			}
		} else if (changed(source, target)) {
			copyFileSync(source, target);
		}
	}
}

setPriority(0, constants.priority.PRIORITY_LOW);
copyGame(game, copy);
cpSync(join(root, 'export-files'), join(work, 'export-files'), { recursive: true });
mkdirSync(join(work, 'web'), { recursive: true });
copyFileSync(join(here, 'shell.html'), join(work, 'web', 'shell.html'));
writeFileSync(join(work, '.gdignore'), '');
run('--import');
run('--export-release', 'Web', join(out, 'index.html'));
for (const name of ['ready-shaders.js', 'shaders.json']) {
	if (existsSync(join(here, name))) {
		copyFileSync(join(here, name), join(out, name));
	}
}
if (process.argv.includes('--record')) {
	copyFileSync(join(here, 'record.js'), join(out, 'record.js'));
	const page = join(out, 'index.html');
	writeFileSync(page, readFileSync(page, 'utf8').replace('<script src="ready-shaders.js">', '<script src="record.js"></script>\n<script src="ready-shaders.js">'));
}
for (const name of ['index.pck', 'index.wasm']) {
	console.log(name, (statSync(join(out, name)).size / 1048576).toFixed(1) + ' MB');
}
