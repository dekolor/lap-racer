if (new URLSearchParams(location.search).has('record')) {
	const context = {};
	const extensions = [];
	const programs = new Map();
	const entries = new WeakMap();
	let timer = 0;
	let current = null;
	let gl = null;
	const soon = () => {
		clearTimeout(timer);
		timer = setTimeout(save, 3000);
	};

	const getContext = HTMLCanvasElement.prototype.getContext;
	HTMLCanvasElement.prototype.getContext = function (type, attributes) {
		const result = getContext.call(this, type, attributes);
		if (type === 'webgl2' && this.id === 'canvas') {
			Object.assign(context, attributes);
			gl = result;
		}
		return result;
	};

	const GL = WebGL2RenderingContext.prototype;
	const getExtension = GL.getExtension;
	GL.getExtension = function (name) {
		if (this.canvas.id === 'canvas' && !extensions.includes(name)) {
			extensions.push(name);
		}
		return getExtension.call(this, name);
	};

	const after = (name, note) => {
		const original = GL[name];
		GL[name] = function (...values) {
			const result = original.apply(this, values);
			note(values, result);
			return result;
		};
	};

	window.addEventListener('shaderlink', ({ detail }) => {
		const entry = programs.get(detail.key) ?? { ...detail, drawn: false, blocks: {} };
		entry.program = detail.program;
		programs.set(detail.key, entry);
		entries.set(detail.program, entry);
		soon();
	});

	window.addEventListener('DOMContentLoaded', () => {
		after('useProgram', ([program]) => { current = program ? entries.get(program) : null; });
		after('getUniformBlockIndex', ([program, name], index) => { const entry = entries.get(program); if (entry) { entry.blocks[name] = index; } });
		for (const name of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements']) {
			after(name, () => {
				if (current && !current.drawn) {
					current.drawn = true;
					soon();
				}
			});
		}
	});

	const table = () => {
		const seen = new Map();
		return { seen, add: (value) => { const text = JSON.stringify(value); if (!seen.has(text)) { seen.set(text, seen.size); } return seen.get(text); }, list: () => [...seen.keys()].map((text) => JSON.parse(text)) };
	};

	async function save() {
		const lines = table();
		const shaders = table();
		const uniforms = table();
		const blocks = table();
		const list = [...programs.values()].map((entry) => {
			if (!entry.uniforms) {
				const count = gl.getProgramParameter(entry.program, gl.ACTIVE_UNIFORMS);
				entry.uniforms = Array.from({ length: count }, (_, i) => { const { name, size, type } = gl.getActiveUniform(entry.program, i); return [name, size, type]; });
			}
			const [vertex, fragment] = entry.texts.map((text) => shaders.add(text.split('\n').map(lines.add)));
			return [vertex, fragment, entry.attributes, entry.feedback, entry.drawn ? 1 : 0, uniforms.add(entry.uniforms), blocks.add(entry.blocks)];
		});
		const body = JSON.stringify({ context, extensions, lines: lines.list(), shaders: shaders.list(), uniforms: uniforms.list(), blocks: blocks.list(), programs: list });
		const answer = await fetch(Phone.light ? '/phone-shaders.json' : '/shaders.json', { method: 'PUT', body });
		console.log('RECORDED', list.length, 'programs', list.filter((entry) => entry[4]).length, 'drawn', answer.status);
	}
}
