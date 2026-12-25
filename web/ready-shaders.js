window.ReadyShaders = (() => {
	const GL = WebGL2RenderingContext.prototype;
	const COMPLETION_STATUS_KHR = 0x91B1;
	const DRAWS = ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements', 'beginTransformFeedback'];
	const catalogue = new Map();
	const finished = new Map();
	const known = new Set();
	const standIns = new WeakMap();
	const postponed = new WeakMap();
	const sources = new WeakMap();
	const plans = new WeakMap();
	const stats = { ready: 0, postponed: 0, late: 0, unknown: 0 };
	const real = {};
	const methods = [];
	for (const name in GL) {
		methods.push(name);
	}
	let active = null;

	class PromisedLocation {
		constructor(owner, name) {
			this.owner = owner;
			this.name = name;
		}
	}

	const keyOf = (texts, attributes, feedback) => [...texts, JSON.stringify(attributes), JSON.stringify(feedback)].join('\u0000');
	const inOrder = (attributes) => [...attributes].sort((a, b) => a[0] - b[0] || (a[1] < b[1] ? -1 : 1));

	function keepValues(values) {
		const index = values.findIndex((value) => ArrayBuffer.isView(value));
		if (index < 0) {
			return values;
		}
		const start = values[index + 1] ?? 0;
		const length = values[index + 2] || values[index].length - start;
		return [...values.slice(0, index), values[index].slice(start, start + length)];
	}

	function replace(name, make) {
		real[name] = GL[name];
		GL[name] = make(real[name]);
	}

	function planFor(program) {
		if (!plans.has(program)) {
			plans.set(program, { shaders: [], attributes: [], feedback: null });
		}
		return plans.get(program);
	}

	function linkNow(gl, program) {
		for (const shader of planFor(program).shaders) {
			const source = sources.get(shader);
			if (source?.skipped) {
				source.skipped = false;
				real.compileShader.call(gl, shader);
			}
		}
		real.linkProgram.call(gl, program);
	}

	function fulfil(gl, program) {
		const promise = postponed.get(program);
		postponed.delete(program);
		promise.done = true;
		stats.late += 1;
		linkNow(gl, program);
		real.useProgram.call(gl, program);
		promise.calls.forEach((call) => call());
		real.useProgram.call(gl, active ? standIns.get(active) ?? active : null);
	}

	function fulfilActive(gl) {
		if (active && postponed.has(active)) {
			const program = active;
			fulfil(gl, program);
			real.useProgram.call(gl, program);
		}
	}

	function locationOf(gl, location) {
		location.real ??= real.getUniformLocation.call(gl, location.owner.program, location.name);
		return location.real;
	}

	function interceptShaders() {
		replace('shaderSource', (original) => function (shader, text) {
			sources.set(shader, { text, skipped: false });
			original.call(this, shader, text);
		});
		replace('compileShader', (original) => function (shader) {
			const source = sources.get(shader);
			if (source && known.has(source.text)) {
				source.skipped = true;
			} else {
				original.call(this, shader);
			}
		});
		replace('getShaderParameter', (original) => function (shader, what) {
			return what === this.COMPILE_STATUS && sources.get(shader)?.skipped ? true : original.call(this, shader, what);
		});
		replace('getShaderInfoLog', (original) => function (shader) {
			return sources.get(shader)?.skipped ? '' : original.call(this, shader);
		});
		replace('attachShader', (original) => function (program, shader) {
			planFor(program).shaders.push(shader);
			original.call(this, program, shader);
		});
		replace('bindAttribLocation', (original) => function (program, index, name) {
			planFor(program).attributes.push([index, name]);
			original.call(this, program, index, name);
		});
		replace('transformFeedbackVaryings', (original) => function (program, names, mode) {
			planFor(program).feedback = [[...names], mode];
			original.call(this, program, names, mode);
		});
	}

	function interceptPrograms() {
		replace('linkProgram', (original) => function (program) {
			const plan = planFor(program);
			const attributes = inOrder(plan.attributes);
			const texts = [this.VERTEX_SHADER, this.FRAGMENT_SHADER].map((type) =>
				sources.get(plan.shaders.find((shader) => real.getShaderParameter.call(this, shader, this.SHADER_TYPE) === type))?.text);
			const key = keyOf(texts, attributes, plan.feedback);
			const entry = catalogue.get(key);
			const ready = finished.get(key);
			window.dispatchEvent(new CustomEvent('shaderlink', { detail: { program, key, texts, attributes, feedback: plan.feedback } }));
			if (ready) {
				finished.delete(key);
				stats.ready += 1;
				standIns.set(program, ready);
			} else if (entry) {
				stats.postponed += 1;
				postponed.set(program, { program, entry, calls: new Map(), locations: new Map(), done: false });
			} else {
				stats.unknown += 1;
				linkNow(this, program);
			}
		});
		replace('useProgram', (original) => function (program) {
			active = program;
			original.call(this, program && postponed.has(program) ? null : standIns.get(program) ?? program);
		});
		replace('getProgramParameter', (original) => function (program, what) {
			const promise = postponed.get(program);
			if (promise && what === this.LINK_STATUS) {
				return true;
			}
			if (promise && what === this.ACTIVE_UNIFORMS) {
				return promise.entry.uniforms.length;
			}
			if (promise) {
				fulfil(this, program);
			}
			return original.call(this, standIns.get(program) ?? program, what);
		});
		replace('getProgramInfoLog', (original) => function (program) {
			return postponed.has(program) ? '' : original.call(this, standIns.get(program) ?? program);
		});
		replace('getActiveUniform', (original) => function (program, index) {
			const promise = postponed.get(program);
			if (promise) {
				const [name, size, type] = promise.entry.uniforms[index];
				return { name, size, type };
			}
			return original.call(this, standIns.get(program) ?? program, index);
		});
		replace('getUniformLocation', (original) => function (program, name) {
			const promise = postponed.get(program);
			if (!promise) {
				return original.call(this, standIns.get(program) ?? program, name);
			}
			if (!promise.entry.names.has(name.replace(/\[\d+\]$/, ''))) {
				return null;
			}
			if (!promise.locations.has(name)) {
				promise.locations.set(name, new PromisedLocation(promise, name));
			}
			return promise.locations.get(name);
		});
		replace('getUniformBlockIndex', (original) => function (program, name) {
			const promise = postponed.get(program);
			if (promise && name in promise.entry.blocks) {
				return promise.entry.blocks[name];
			}
			if (promise) {
				fulfil(this, program);
			}
			return original.call(this, standIns.get(program) ?? program, name);
		});
		replace('uniformBlockBinding', (original) => function (program, index, binding) {
			const promise = postponed.get(program);
			if (promise) {
				const name = Object.keys(promise.entry.blocks).find((each) => promise.entry.blocks[each] === index);
				promise.calls.set(`block ${index}`, () => original.call(this, program, real.getUniformBlockIndex.call(this, program, name), binding));
				return;
			}
			original.call(this, standIns.get(program) ?? program, index, binding);
		});
		for (const name of ['getActiveAttrib', 'getAttribLocation', 'getActiveUniformBlockParameter', 'getActiveUniformBlockName',
			'getActiveUniforms', 'getUniform', 'getUniformIndices', 'getFragDataLocation', 'getTransformFeedbackVarying', 'validateProgram']) {
			replace(name, (original) => function (program, ...rest) {
				if (postponed.has(program)) {
					fulfil(this, program);
				}
				return original.call(this, standIns.get(program) ?? program, ...rest);
			});
		}
		replace('deleteProgram', (original) => function (program) {
			if (program && standIns.has(program)) {
				original.call(this, standIns.get(program));
			}
			original.call(this, program);
		});
	}

	function interceptDrawing() {
		const setters = methods.filter((name) => /^uniform(Matrix)?\d/.test(name));
		for (const name of setters) {
			replace(name, (original) => function (location, ...values) {
				if (!(location instanceof PromisedLocation)) {
					original.call(this, location, ...values);
				} else if (location.owner.done) {
					original.call(this, locationOf(this, location), ...values);
				} else {
					const kept = keepValues(values);
					const slot = `${location.name} ${kept.at(-1).length ?? 1}`;
					location.owner.calls.delete(slot);
					location.owner.calls.set(slot, () => original.call(this, locationOf(this, location), ...kept));
				}
			});
		}
		for (const name of DRAWS) {
			replace(name, (original) => function (...values) {
				fulfilActive(this);
				original.apply(this, values);
			});
		}
	}

	function asWrittenHere(gl) {
		const views = gl.getSupportedExtensions().includes('OVR_multiview2');
		const lights = Math.min(256, Math.floor(gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE) / 256));
		return (text) => {
			const fitting = text.replace(/^#define MAX_LIGHTS \d+$/m, `#define MAX_LIGHTS ${lights}`);
			return views ? fitting : fitting.replace(/(#ifdef USE_MULTIVIEW\n)#if defined\(GL_OVR_multiview2\)[^]*?#define ViewIndex gl_ViewID_OVR\n/, '$1#define EMULATE_MULTIVIEW\n');
		};
	}

	async function prepare(canvas, list, jobs, onProgress) {
		const gl = canvas.getContext('webgl2', list.context);
		if (!gl) {
			return;
		}
		list.extensions.forEach((name) => gl.getExtension(name));
		const parallel = gl.getExtension('KHR_parallel_shader_compile');
		const adapt = asWrittenHere(gl);
		const texts = list.shaders.map((lines) => adapt(lines.map((line) => list.lines[line]).join('\n')));
		texts.forEach((text) => known.add(text));
		const wanted = [];
		for (const [vertex, fragment, attributes, feedback, drawn, uniforms, blocks] of list.programs) {
			const key = keyOf([texts[vertex], texts[fragment]], attributes, feedback);
			const all = list.uniforms[uniforms];
			catalogue.set(key, { uniforms: all, names: new Set(all.map((uniform) => uniform[0].replace(/\[\d+\]$/, ''))), blocks: list.blocks[blocks] });
			if (drawn) {
				wanted.push({ key, vertex, fragment, attributes, feedback });
			}
		}
		const compiled = new Map();
		const shaderFor = (type, index) => {
			if (!compiled.has(index)) {
				const shader = gl.createShader(type);
				real.shaderSource.call(gl, shader, texts[index]);
				real.compileShader.call(gl, shader);
				compiled.set(index, shader);
			}
			return compiled.get(index);
		};
		let next = 0;
		let done = 0;
		let running = [];
		while (done < wanted.length) {
			while (running.length < jobs && next < wanted.length) {
				const job = wanted[next++];
				job.program = gl.createProgram();
				real.attachShader.call(gl, job.program, shaderFor(gl.VERTEX_SHADER, job.vertex));
				real.attachShader.call(gl, job.program, shaderFor(gl.FRAGMENT_SHADER, job.fragment));
				job.attributes.forEach(([index, name]) => real.bindAttribLocation.call(gl, job.program, index, name));
				if (job.feedback) {
					real.transformFeedbackVaryings.call(gl, job.program, ...job.feedback);
				}
				real.linkProgram.call(gl, job.program);
				running.push(job);
			}
			await new Promise((resolve) => { setTimeout(resolve, parallel ? 20 : 0); });
			running = running.filter((job) => {
				if (parallel && !real.getProgramParameter.call(gl, job.program, COMPLETION_STATUS_KHR)) {
					return true;
				}
				done += 1;
				if (real.getProgramParameter.call(gl, job.program, gl.LINK_STATUS)) {
					finished.set(job.key, job.program);
				}
				return false;
			});
			onProgress(done / wanted.length);
		}
	}

	function forgetUnused(canvas) {
		const gl = canvas.getContext('webgl2');
		finished.forEach((program) => real.deleteProgram.call(gl, program));
		finished.clear();
	}

	interceptShaders();
	interceptPrograms();
	interceptDrawing();
	return { prepare, forgetUnused, stats };
})();
