import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = join(import.meta.dirname, '..');
const phone = process.argv[2] === 'phone';
const shaderList = phone ? 'web/phone-shaders.json' : 'web/shaders.json';
const START_LIMIT = 4 * 60;
const BROWSERS = [
	process.env.CHROME,
	'/usr/bin/google-chrome',
	'/usr/bin/chromium',
	'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
	'C:/Program Files/Google/Chrome/Application/chrome.exe',
	'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
];
const browser = BROWSERS.find((path) => path && existsSync(path));
if (!browser) {
	console.log('FAIL  no Chrome, Chromium or Edge found, set CHROME to its path');
	process.exit(1);
}

const wait = (seconds) => new Promise((resolve) => { setTimeout(resolve, seconds * 1000); });
const freePort = () => new Promise((resolve) => {
	const probe = createServer().listen(0, '127.0.0.1', () => {
		const { port } = probe.address();
		probe.close(() => resolve(port));
	});
});

function withoutDrawing() {
	window.drawCalls = 0;
	window.addEventListener('gameready', () => { window.gameIsReady = true; });
	for (const name of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements']) {
		WebGL2RenderingContext.prototype[name] = () => { window.drawCalls += 1; };
	}
}

let failed = 0;
function check(what, passed, measured) {
	failed += passed ? 0 : 1;
	console.log(`${passed ? 'ok  ' : 'FAIL'}  ${what}: ${measured}`);
}

const port = await freePort();
const profile = mkdtempSync(join(tmpdir(), 'lap-racer-'));
const server = spawn(process.execPath, [join(root, 'web', 'serve.mjs'), String(port)], { stdio: 'inherit' });
const chrome = spawn(browser, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run',
	'--disable-background-networking', '--disable-component-update', '--mute-audio', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--window-size=640,400', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const browserAddress = await new Promise((resolve, reject) => {
	let text = '';
	chrome.stderr.on('data', (data) => {
		text += data;
		const found = text.match(/ws:\/\/\S+/);
		if (found) {
			resolve(found[0]);
		}
	});
	chrome.on('close', () => reject(new Error(`The browser stopped: ${text}`)));
});
const pages = await (await fetch(`http://${new URL(browserAddress).host}/json/list`)).json();
const socket = new WebSocket(pages.find((page) => page.type === 'page').webSocketDebuggerUrl);
await new Promise((resolve) => { socket.onopen = resolve; });

const problems = [];
const answers = new Map();
let last = 0;
socket.onmessage = ({ data }) => {
	const { id, result, error, method, params } = JSON.parse(data);
	if (id) {
		const { resolve, reject } = answers.get(id);
		error ? reject(new Error(error.message)) : resolve(result);
	} else if (method === 'Runtime.exceptionThrown') {
		problems.push(params.exceptionDetails.exception?.description ?? params.exceptionDetails.text);
	} else if (method === 'Runtime.consoleAPICalled' && ['error', 'assert'].includes(params.type)) {
		const text = params.args.map((arg) => arg.value ?? arg.description).join(' ');
		if (!/^(WARNING:|\s+at: )/.test(text)) {
			problems.push(text);
		}
	} else if (method === 'Log.entryAdded' && params.entry.level === 'error' && !params.entry.url?.endsWith('/favicon.ico')) {
		problems.push(`${params.entry.text} ${params.entry.url ?? ''}`);
	} else if (method === 'Inspector.targetCrashed') {
		problems.push('The page crashed');
	}
};
const send = (method, params = {}) => new Promise((resolve, reject) => {
	answers.set(++last, { resolve, reject });
	socket.send(JSON.stringify({ id: last, method, params }));
});
const ask = async (expression) => (await send('Runtime.evaluate', { expression, returnByValue: true })).result.value;

for (const domain of ['Runtime', 'Log', 'Page', 'Inspector']) {
	await send(`${domain}.enable`);
}
await send('Page.addScriptToEvaluateOnNewDocument', { source: `(${withoutDrawing})()` });
const started = Date.now();
await send('Page.navigate', { url: `http://127.0.0.1:${port}/${phone ? '?phone' : ''}` });
const seconds = () => Math.round((Date.now() - started) / 1000);
let ready = false;
while (!ready && !problems.length && seconds() < START_LIMIT) {
	await wait(1);
	ready = await ask('window.gameIsReady === true');
}
const note = await ask('document.getElementById("note")?.textContent');
check('the game starts', ready, ready ? `${seconds()} s` : `stopped after ${seconds()} s at "${note}"`);

if (ready) {
	if (phone) {
		check('the game waits behind the menu', await ask('Phone.stats().paused && !document.getElementById("menu").hidden'), true);
		await ask('document.getElementById("drive").click()');
		await wait(5);
		check('the Drive button starts the game', await ask('!Phone.stats().paused && document.getElementById("menu").hidden'), true);
	} else {
		const key = { key: 'w', code: 'KeyW', windowsVirtualKeyCode: 87 };
		await send('Input.dispatchKeyEvent', { type: 'keyDown', ...key });
		await wait(5);
		await send('Input.dispatchKeyEvent', { type: 'keyUp', ...key });
	}
	check('the loading screen is gone', await ask('getComputedStyle(document.getElementById("cover")).display === "none"'), true);
	const before = await ask('window.drawCalls');
	await wait(2);
	const after = await ask('window.drawCalls');
	check('the game keeps drawing', after > before, `${after - before} calls in 2 s`);
	const unknown = await ask('ReadyShaders.stats.unknown');
	check(`${shaderList} has every shader`, unknown === 0, unknown ? `${unknown} are new or changed, record it again as described in docs/testing-plan.md` : 'none missing');
}
check('no errors on the page', problems.length === 0, problems.length ? problems.join('\n').slice(0, 4000) : 'none');

send('Browser.close').catch(() => {});
await Promise.race([new Promise((resolve) => { chrome.on('close', resolve); }), wait(10)]);
chrome.kill();
server.kill();
try {
	rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
} catch {
	console.log(`Could not remove ${profile}`);
}
process.exit(failed ? 1 : 0);
