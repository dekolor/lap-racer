import { spawn } from 'node:child_process';
import { existsSync, statSync } from 'node:fs';
import { constants, setPriority } from 'node:os';
import { join } from 'node:path';

const root = join(import.meta.dirname, '..');
const game = join(root, 'car-game');
const installed = join(process.env.LOCALAPPDATA ?? '', 'Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe');
const named = process.argv.slice(2);
const godot = named.length && statSync(named[0], { throwIfNoEntry: false })?.isFile() ? named.shift() : existsSync(installed) ? installed : 'godot';
const headless = ['--headless', '--audio-driver', 'Dummy', '--path', game];
const PROBLEM = /ERROR|rror:|FAIL/;

const driven = (group, file = 'game.gd') => ({
	command: godot,
	args: [...headless, '--fixed-fps', '60', '-s', join(root, 'tests', file), '--', group],
	needs: /^FINISHED \d+ checks, 0 failed/m,
});
const script = (...args) => ({ command: process.execPath, args: args.map((arg) => (arg.endsWith('.mjs') ? join(root, arg) : arg)) });

const GAME = {
	files: driven('files'),
	start: { command: godot, args: [...headless, '--fixed-fps', '60', '--quit-after', '300'] },
	handling: driven('handling'),
	'track-lap': driven('track-lap'),
	'pit-lap': driven('pit-lap'),
	crashes: driven('crashes'),
	recovery: driven('recovery'),
	sound: driven('sound'),
	'phone-controls': driven('controls', 'phone.gd'),
	'phone-laps': driven('laps', 'phone.gd'),
};
const SETS = { game: Object.keys(GAME), web: ['web'] };

function run(name, { command, args, needs, minutes = 5 }) {
	const started = Date.now();
	return new Promise((resolve) => {
		const child = spawn(command, args, { cwd: root });
		let output = '';
		let late = false;
		const timer = setTimeout(() => {
			late = true;
			child.kill();
		}, minutes * 60000);
		child.stdout.on('data', (data) => { output += data; });
		child.stderr.on('data', (data) => { output += data; });
		child.on('error', (problem) => { output += `ERROR: ${problem.message}\n`; });
		child.on('close', (code) => {
			clearTimeout(timer);
			const bad = output.split('\n').some((line) => PROBLEM.test(line));
			const passed = code === 0 && !late && !bad && (!needs || needs.test(output));
			console.log(`\n${passed ? 'PASSED' : 'FAILED'} ${name} in ${((Date.now() - started) / 1000).toFixed(0)} s${late ? ', stopped because it took too long' : ''}`);
			console.log(passed ? output.split('\n').filter((line) => /^(ok|FINISHED)/.test(line)).join('\n') : output.trim());
			resolve(passed);
		});
	});
}

async function runWeb() {
	return await run('browser build', { ...script('web/build.mjs', godot), minutes: 25 })
		&& await run('browser files', script('tests/web-files.mjs'))
		&& await run('browser page', script('tests/web-page.mjs'))
		&& await run('phone page', script('tests/web-page.mjs', 'phone'));
}

const wanted = [...new Set((named.length ? named : Object.keys(SETS)).flatMap((name) => SETS[name] ?? [name]))];
const unknown = wanted.filter((name) => name !== 'web' && !GAME[name]);
if (unknown.length) {
	console.log(`Unknown: ${unknown.join(', ')}. Use game, web or one of ${Object.keys(GAME).join(', ')}`);
	process.exit(2);
}

setPriority(0, constants.priority.PRIORITY_LOW);
const driving = wanted.filter((name) => name !== 'web');
const jobs = wanted.includes('web') ? [runWeb()] : [];
if (driving.length) {
	jobs.push(run('import', { command: godot, args: [...headless, '--import'], minutes: 15 })
		.then((ready) => ready && Promise.all(driving.map((name) => run(name, GAME[name]))).then((all) => all.every(Boolean))));
}
const results = await Promise.all(jobs);
const passed = results.every(Boolean);
console.log(passed ? '\nEverything passed' : '\nSomething failed');
process.exit(passed ? 0 : 1);
