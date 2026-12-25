import { createServer } from 'node:http';
import { createReadStream, createWriteStream, existsSync, statSync } from 'node:fs';
import { join, extname, normalize, sep } from 'node:path';

const here = import.meta.dirname;
const root = join(here, '..', 'web-build');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png' };

createServer((request, response) => {
	const name = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
	if (request.method === 'PUT' && ['/shaders.json', '/phone-shaders.json'].includes(name)) {
		request.pipe(createWriteStream(join(here, name.slice(1)))).on('finish', () => response.writeHead(204).end());
		return;
	}
	const file = normalize(join(root, name === '/' ? 'index.html' : name));
	if (!file.startsWith(root + sep) || !existsSync(file) || !statSync(file).isFile()) {
		response.writeHead(404).end();
		return;
	}
	response.writeHead(200, { 'Content-Type': types[extname(file)] ?? 'application/octet-stream', 'Content-Length': statSync(file).size, 'Cache-Control': 'no-store' });
	createReadStream(file).pipe(response);
}).listen(Number(process.argv[2] ?? 8060), '127.0.0.1');
