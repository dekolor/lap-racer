(() => {
	const realFetch = window.fetch.bind(window);
	const list = realFetch('parts.json').then((answer) => (answer.ok ? answer.json() : {})).catch(() => ({}));

	async function* bytesOf(names) {
		for (const name of names) {
			const answer = await realFetch(name);
			if (!answer.ok) {
				throw new Error(`Failed loading file '${name}'`);
			}
			const reader = answer.body.getReader();
			for (let chunk = await reader.read(); !chunk.done; chunk = await reader.read()) {
				yield chunk.value;
			}
		}
	}

	function join(names, type) {
		const chunks = bytesOf(names);
		const joined = new ReadableStream({
			async pull(controller) {
				const { value, done } = await chunks.next();
				if (done) {
					controller.close();
				} else {
					controller.enqueue(value);
				}
			},
		});
		return new Response(joined.pipeThrough(new DecompressionStream('gzip')), { headers: { 'Content-Type': type } });
	}

	window.fetch = async (resource, options) => {
		const file = typeof resource === 'string' && (await list)[resource];
		return file ? join(file.parts, file.type) : realFetch(resource, options);
	};
})();
