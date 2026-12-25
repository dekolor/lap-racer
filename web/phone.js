window.Phone = (() => {
	const asked = new URLSearchParams(location.search);
	const coarse = matchMedia('(pointer: coarse)').matches && navigator.maxTouchPoints > 0;
	const light = asked.has('phone') || (coarse && !asked.has('computer'));
	const MOST_PIXELS_PER_POINT = 2;
	const MOTION_WAIT = 1500;
	const SAVED = 'lap-racer-controls';
	const OPTIONS = { steering: ['touch', 'tilt'], sensitivity: ['low', 'normal', 'high'], gas: ['automatic', 'pedal'], help: ['on', 'off'] };
	const choice = { steering: 'touch', sensitivity: 'normal', gas: 'automatic', help: 'on' };
	const sounds = [];
	const find = (id) => document.getElementById(id);
	const root = document.documentElement;
	const enterFull = root.requestFullscreen ?? root.webkitRequestFullscreen;
	const fullElement = () => document.fullscreenElement ?? document.webkitFullscreenElement;
	const canFill = Boolean(enterFull && (document.fullscreenEnabled ?? document.webkitFullscreenEnabled));
	const installed = navigator.standalone === true || matchMedia('(display-mode: standalone), (display-mode: fullscreen)').matches;
	let tell = null;
	let ready = false;
	let menuOpen = false;
	let upright = false;
	let paused = false;
	let filledOnce = false;
	let awake = null;
	let starting = false;

	try {
		const saved = JSON.parse(localStorage.getItem(SAVED)) ?? {};
		for (const name in OPTIONS) {
			if (OPTIONS[name].includes(saved[name])) {
				choice[name] = saved[name];
			}
		}
	} catch (problem) {
		console.warn(problem);
	}

	function remember() {
		try {
			localStorage.setItem(SAVED, JSON.stringify(choice));
		} catch (problem) {
			console.warn(problem);
		}
	}

	const send = (...news) => tell?.(...news);
	const sendChoice = () => send('choice', choice.steering, choice.gas === 'automatic', choice.help === 'on', choice.sensitivity);

	function sendScreen() {
		const edges = getComputedStyle(find('inset'));
		const inset = (side) => parseFloat(edges.getPropertyValue(`padding-${side}`)) || 0;
		send('screen', inset('left'), inset('top'), inset('right'), inset('bottom'), window.devicePixelRatio || 1);
	}

	function onMotion({ beta, gamma }) {
		if (beta !== null && gamma !== null) {
			send('tilt', beta, gamma, window.orientation ?? screen.orientation?.angle ?? 0);
		}
	}

	function motionArrives() {
		return new Promise((resolve) => {
			const finish = (works) => {
				clearTimeout(timer);
				window.removeEventListener('deviceorientation', check);
				resolve(works);
			};
			const check = ({ beta, gamma }) => {
				if (beta !== null && gamma !== null) {
					finish(true);
				}
			};
			const timer = setTimeout(finish, MOTION_WAIT, false);
			window.addEventListener('deviceorientation', check);
		});
	}

	async function startMotion() {
		window.removeEventListener('deviceorientation', onMotion);
		if (!('DeviceOrientationEvent' in window)) {
			return 'This device has no motion sensor';
		}
		if (typeof DeviceOrientationEvent.requestPermission === 'function') {
			const answer = await DeviceOrientationEvent.requestPermission().catch(() => 'denied');
			if (answer !== 'granted') {
				return 'Motion access was not allowed';
			}
		}
		if (!await motionArrives()) {
			return 'No motion sensor was found';
		}
		window.addEventListener('deviceorientation', onMotion);
		return '';
	}

	async function fill() {
		try {
			await enterFull.call(root, { navigationUI: 'hide' });
			await screen.orientation?.lock?.('landscape');
		} catch (problem) {
			console.warn(problem);
		}
	}

	async function empty() {
		try {
			await (document.exitFullscreen ?? document.webkitExitFullscreen).call(document);
		} catch (problem) {
			console.warn(problem);
		}
	}

	async function keepAwake() {
		try {
			awake = await navigator.wakeLock?.request('screen');
		} catch (problem) {
			console.warn(problem);
		}
	}

	function wakeSounds() {
		if (light && !document.hidden && !paused) {
			sounds.filter((sound) => sound.state !== 'running' && sound.state !== 'closed').forEach((sound) => sound.resume().catch(() => {}));
		}
	}

	function refresh() {
		const turnFirst = light && ready && !upright && !menuOpen && window.innerHeight > window.innerWidth;
		find('menu').hidden = !menuOpen;
		find('turn').hidden = !turnFirst;
		for (const row of document.querySelectorAll('[data-choice]')) {
			row.hidden = row.dataset.choice === 'sensitivity' && choice.steering !== 'tilt';
			row.querySelectorAll('button').forEach((button) => button.setAttribute('aria-pressed', button.dataset.value === choice[row.dataset.choice]));
		}
		find('full').hidden = !canFill;
		find('full').textContent = fullElement() ? 'Leave full screen' : 'Full screen';
		const tip = canFill || installed || !light ? '' : 'For the full screen: Share, then Add to Home Screen.';
		find('menu-note').textContent = choice.steering === 'tilt' ? 'Hold the phone the way you like, then tap Drive.' : tip;
		if (paused !== (menuOpen || turnFirst)) {
			paused = !paused;
			send('paused', paused);
		}
	}

	function openMenu(title = 'Paused') {
		if (ready && !starting) {
			menuOpen = true;
			find('menu-title').textContent = title;
			refresh();
		}
	}

	async function drive() {
		if (starting) {
			return;
		}
		starting = true;
		let problem = '';
		if (choice.steering === 'tilt') {
			find('menu-note').textContent = 'Starting the motion sensor';
			problem = await startMotion();
		} else {
			window.removeEventListener('deviceorientation', onMotion);
		}
		if (problem) {
			choice.steering = 'touch';
			remember();
		}
		if (light && canFill && !installed && !filledOnce) {
			filledOnce = true;
			await fill();
		}
		keepAwake();
		starting = false;
		menuOpen = document.hidden;
		sendChoice();
		sendScreen();
		refresh();
		find('canvas').focus();
		wakeSounds();
		if (problem) {
			send('note', `${problem}\nSteering by touch instead`);
		}
	}

	function pickChoice({ target }) {
		const row = target.closest('[data-choice]');
		if (row && target.dataset.value && !starting) {
			choice[row.dataset.choice] = target.dataset.value;
			remember();
			refresh();
		}
	}

	function listen(callback) {
		tell = callback;
		sendScreen();
		sendChoice();
	}

	document.addEventListener('DOMContentLoaded', () => {
		find('menu').addEventListener('click', pickChoice);
		find('drive').addEventListener('click', drive);
		find('full').addEventListener('click', () => (fullElement() ? empty() : fill()));
		find('upright').addEventListener('click', () => {
			upright = true;
			refresh();
		});
	});

	for (const name of ['resize', 'orientationchange', 'fullscreenchange', 'webkitfullscreenchange']) {
		window.addEventListener(name, () => {
			window.scrollTo(0, 0);
			sendScreen();
			refresh();
			setTimeout(sendScreen, 400);
		});
	}

	window.addEventListener('gameready', () => {
		ready = true;
		if (light) {
			openMenu('Ready to drive');
		}
	});

	if (light) {
		root.classList.add('phone');
		const pixels = Math.min(window.devicePixelRatio || 1, MOST_PIXELS_PER_POINT);
		Object.defineProperty(window, 'devicePixelRatio', { configurable: true, get: () => pixels });
		const RealAudio = window.AudioContext ?? window.webkitAudioContext;
		if (RealAudio) {
			window.AudioContext = class extends RealAudio {
				constructor(...options) {
					super(...options);
					sounds.push(this);
				}
			};
		}
		for (const name of ['touchend', 'click', 'keydown']) {
			window.addEventListener(name, wakeSounds, true);
		}
		for (const name of ['contextmenu', 'gesturestart', 'gesturechange', 'dblclick', 'selectstart']) {
			document.addEventListener(name, (event) => event.preventDefault(), { passive: false });
		}
		document.addEventListener('touchmove', (event) => event.target.closest?.('.sheet') || event.preventDefault(), { passive: false });
		document.addEventListener('visibilitychange', () => {
			if (document.hidden) {
				openMenu();
				sounds.forEach((sound) => sound.state === 'running' && sound.suspend().catch(() => {}));
			} else if (awake) {
				keepAwake();
			}
		});
	}

	return { light, listen, openMenu: () => openMenu(), stats: () => ({ choice: { ...choice }, paused, ready, canFill, installed, sounds: sounds.map((sound) => sound.state) }) };
})();
