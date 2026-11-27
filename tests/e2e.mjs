// End-to-end check of the whole app in a real browser.
//
//   npm test                      build, then run against the production build in the local
//                                 Worker runtime (`wrangler dev`), using a throwaway database
//   node tests/e2e.mjs --dev      run against the Vite dev server instead
//
// It never touches your dev data: storage goes to .wrangler/test-state, which is wiped first.
// Map tiles are served from a fixture, so no request leaves the machine.
//
// Besides the user flows it enforces the design rules on every page: all text black or white,
// no letter-spacing, square corners, and nothing scrolling sideways.

import { spawn, spawnSync } from 'node:child_process';
import { existsSync, readFileSync, rmSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = fileURLToPath(new URL('..', import.meta.url));
const fixtures = fileURLToPath(new URL('./fixtures/', import.meta.url));
const dev = process.argv.includes('--dev');
const PORT = 5193;
const B = `http://localhost:${PORT}`;
// The production run injects its own key. The dev server reads ADMIN_KEY from .dev.vars.
const KEY = dev ? devKey() : 'slop-doctor-test-key';
const STATE = '.wrangler/test-state';

// ---------- tiny assertion harness ----------
let passed = 0;
/** @type {string[]} */
const failures = [];
function ok(/** @type {string} */ name, /** @type {unknown} */ condition, detail = '') {
	if (condition) passed++;
	else failures.push(detail ? `${name} :: ${detail}` : name);
	console.log(
		`${condition ? 'ok  ' : 'FAIL'} ${name}${!condition && detail ? ` :: ${detail}` : ''}`
	);
}

function devKey() {
	const file = `${root}/.dev.vars`;
	const match = existsSync(file) && readFileSync(file, 'utf8').match(/^ADMIN_KEY=(.+)$/m);
	if (!match) throw new Error('--dev needs ADMIN_KEY in .dev.vars (copy .dev.vars.example)');
	return match[1].trim().replace(/^["']|["']$/g, '');
}

// ---------- server ----------
function run(/** @type {string[]} */ args) {
	const result = spawnSync('npx', args, { cwd: root, encoding: 'utf8' });
	if (result.status !== 0)
		throw new Error(`npx ${args.join(' ')} failed:\n${result.stdout}${result.stderr}`);
}

async function startServer() {
	rmSync(`${root}/${STATE}`, { recursive: true, force: true });
	run(['wrangler', 'd1', 'migrations', 'apply', 'slop_doctor', '--local', '--persist-to', STATE]);

	const env = { ...process.env, SLOP_DOCTOR_PERSIST: STATE };
	const args = dev
		? ['vite', 'dev', '--port', String(PORT), '--strictPort']
		: [
				'wrangler',
				'dev',
				'--port',
				String(PORT),
				'--persist-to',
				STATE,
				'--var',
				`ADMIN_KEY:${KEY}`
			];
	const server = spawn('npx', args, {
		cwd: root,
		env,
		detached: true,
		stdio: ['ignore', 'pipe', 'pipe']
	});
	let log = '';
	server.stdout.on('data', (d) => (log += d));
	server.stderr.on('data', (d) => (log += d));

	const stop = () => {
		try {
			process.kill(-(/** @type {number} */ (server.pid)), 'SIGTERM');
		} catch {
			// already gone
		}
	};
	for (let i = 0; i < 120; i++) {
		if (server.exitCode !== null) break;
		try {
			const res = await fetch(B + '/login');
			if (res.ok) return { stop, log: () => log };
		} catch {
			// not up yet
		}
		await new Promise((r) => setTimeout(r, 500));
	}
	stop();
	throw new Error(`The server did not start:\n${log.slice(-2000)}`);
}

// ---------- in-page helpers (run inside the browser) ----------
function audit() {
	/** @type {string[]} */
	const bad = [];
	const seen = new Set();
	// Resolve the two theme colours to the form computed styles use.
	const probe = document.body.appendChild(document.createElement('i'));
	probe.style.color = 'var(--ink)';
	const ink = getComputedStyle(probe).color;
	probe.style.color = 'var(--bg)';
	const paper = getComputedStyle(probe).color;
	probe.remove();
	const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
	while (walker.nextNode()) {
		const node = walker.currentNode;
		const text = (node.textContent ?? '').trim();
		const el = node.parentElement;
		if (!text || !el || seen.has(el)) continue;
		seen.add(el);
		if (el.closest('script, style, .sr-only')) continue;
		const box = el.getBoundingClientRect();
		if (!box.width || !box.height) continue;
		const style = getComputedStyle(el);
		// Text is the ink colour or the background colour (on inverted buttons), or plain
		// black where it sits on a status colour.
		const allowed = [ink, paper, 'rgb(0, 0, 0)'];
		const blackOrWhite = allowed.includes(style.color);
		let opacity = 1;
		for (let e = /** @type {Element | null} */ (el); e; e = e.parentElement) {
			opacity *= Number(getComputedStyle(e).opacity);
		}
		const spacing = parseFloat(style.letterSpacing) || 0;
		if (!blackOrWhite || opacity < 1 || spacing > 0) {
			bad.push(
				`<${el.tagName.toLowerCase()} class="${el.className}"> "${text.slice(0, 24)}" ${style.color} opacity ${opacity} spacing ${style.letterSpacing}`
			);
		}
	}
	const rounded = [...document.querySelectorAll('body *')]
		.filter((e) => {
			if (!e.getBoundingClientRect().width || e.closest('svg, .leaflet-tile-pane')) return false;
			return parseFloat(getComputedStyle(e).borderTopLeftRadius) > 0;
		})
		.map((e) => `${e.tagName.toLowerCase()}.${e.className}`)
		.slice(0, 5);
	const doc = document.documentElement;
	return { bad, rounded, overflow: doc.scrollWidth - doc.clientWidth };
}

function edges(/** @type {string} */ selector) {
	return [...document.querySelectorAll(selector)].map((e) => {
		const r = e.getBoundingClientRect();
		return { l: Math.round(r.left), r: Math.round(r.right), t: Math.round(r.top) };
	});
}

// ---------- the run ----------
async function main() {
	const server = await startServer();
	const browser = await chromium.launch(
		existsSync('/opt/pw-browsers/chromium') && !process.env.PLAYWRIGHT_BROWSERS_PATH
			? { executablePath: '/opt/pw-browsers/chromium' }
			: {}
	);
	/** @type {string[]} */
	const errors = [];

	try {
		const context = async (
			/** @type {number} */ width,
			/** @type {number} */ height,
			extra = {}
		) => {
			const ctx = await browser.newContext({ viewport: { width, height }, ...extra });
			await ctx.route(/tile\.openstreetmap\.org/, (route) =>
				route.fulfill({ path: fixtures + 'tile.png', contentType: 'image/png' })
			);
			return ctx;
		};
		const watch = (/** @type {import('playwright').Page} */ p) => {
			p.on('console', (m) => {
				if (m.type() === 'error' && !/status of (400|401|404)/.test(m.text()))
					errors.push(m.text());
			});
			p.on('pageerror', (e) => errors.push(`page error: ${e.message.split('\n')[0]}`));
		};
		const settle = async (/** @type {import('playwright').Page} */ p) => {
			await p.waitForLoadState('networkidle');
			await p.waitForTimeout(350);
		};
		const design = async (
			/** @type {import('playwright').Page} */ p,
			/** @type {string} */ name
		) => {
			const a = await p.evaluate(audit);
			ok(
				`design, ${name}: text black or white, no letter-spacing`,
				a.bad.length === 0,
				a.bad.slice(0, 4).join(' ; ')
			);
			ok(`design, ${name}: square corners`, a.rounded.length === 0, a.rounded.join(', '));
			ok(`design, ${name}: no sideways scroll`, a.overflow === 0, String(a.overflow));
		};

		const ctx = await context(1280, 800, {
			geolocation: { latitude: 51.5074, longitude: -0.1278 },
			permissions: ['geolocation']
		});
		const page = await ctx.newPage();
		watch(page);
		// Deletes ask for confirmation.
		page.on('dialog', (d) => d.accept());
		const coords = () => page.locator('.field.map > .label').first().innerText();

		// ----- empty state, signed out -----
		await page.goto(B + '/');
		await page.waitForSelector('.leaflet-container');
		await settle(page);
		ok('empty state shown', /no cases yet/i.test(await page.locator('.empty').innerText()));
		ok(
			'signed-out header offers only Sign in',
			/^sign in$/i.test((await page.locator('header nav').innerText()).trim())
		);
		await design(page, 'home (empty)');

		// ----- sign in -----
		await page.goto(B + '/admit');
		ok('new-case page sends visitors to sign in', page.url().endsWith('/login?next=/admit'));
		await design(page, 'sign in');
		await page.fill('#key', 'wrong');
		await page.click('main button.btn');
		await page.waitForSelector('.error');
		ok('wrong key rejected', (await page.locator('.error').innerText()).includes('didn’t match'));
		await design(page, 'sign in (error)');
		await page.fill('#key', KEY);
		await page.click('main button.btn');
		await page.waitForURL('**/admit');
		ok('right key lands on the page that was asked for', page.url().endsWith('/admit'));
		await page.waitForSelector('.picker.leaflet-container');
		await settle(page);
		await design(page, 'new case');

		// ----- validation -----
		await page.fill('#title', 'Temp');
		await page.click('.actions button.btn');
		await page.waitForSelector('.error');
		const messages = await page.locator('.error').allInnerTexts();
		ok(
			'missing photo and missing location both reported',
			messages.some((t) => /photo/i.test(t)) && messages.some((t) => /pin/i.test(t)),
			messages.join(' | ')
		);
		ok('typed name survives a rejected submit', (await page.inputValue('#title')) === 'Temp');
		await design(page, 'new case (errors)');
		await page.setInputFiles('#before', fixtures + 'not-an-image.jpg');
		await page.waitForTimeout(400);
		await page.locator('.picker').click({ position: { x: 300, y: 150 } });
		ok('clicking the map sets coordinates', /-?\d+\.\d{5}, -?\d+\.\d{5}/.test(await coords()));
		await page.click('.actions button.btn');
		await page.waitForFunction(() =>
			[...document.querySelectorAll('.error')].some((e) => /JPEG/.test(e.textContent ?? ''))
		);
		ok('a file that is not an image is rejected', true);

		// ----- use my location -----
		await page.goto(B + '/admit');
		await page.waitForSelector('.picker.leaflet-container');
		await page.click('.sec-head button');
		await page.waitForFunction(() =>
			/51\.50740/.test(document.querySelector('.field.map > .label')?.textContent ?? '')
		);
		ok('"Use my location" places the pin', (await page.locator('.picker .sd-pin').count()) === 1);

		// ----- new case from a photo that carries GPS -----
		await page.goto(B + '/admit');
		await page.waitForSelector('.picker.leaflet-container');
		await page.setInputFiles('#before', fixtures + 'before-gps.jpg');
		await page.waitForSelector('.preview');
		await page.waitForFunction(() =>
			/34\.04760/.test(document.querySelector('.field.map > .label')?.textContent ?? '')
		);
		ok('photo GPS places the pin', (await coords()).includes('34.04760, -118.26040'));
		ok('photo date fills "spotted on"', (await page.inputValue('#spotted_on')) === '2026-10-03');
		await page.fill('#title', 'Six-fingered barista <b>poster</b>');
		await page.selectOption('#kind', 'poster');
		await page.fill('#diagnosis', 'Hands melt into the cup.\nLettering is gibberish.');
		await page.fill('#place', 'Bus shelter at 5th & Main');
		await page.click('.actions button.btn');
		await page.waitForURL(/\/case\/\d+$/);
		const caseUrl = page.url();
		const id1 = caseUrl.split('/').pop();
		await page.waitForSelector('.minimap .sd-pin');
		await settle(page);
		const firstPhoto = await page.evaluate(async () => {
			const img = /** @type {HTMLImageElement} */ (document.querySelector('.single img'));
			await img.decode();
			return { width: img.naturalWidth, height: img.naturalHeight, src: img.src };
		});
		ok(
			'photo resized to 2000px before upload',
			firstPhoto.width === 2000 && firstPhoto.height === 1333,
			`${firstPhoto.width}x${firstPhoto.height}`
		);
		const stored = await ctx.request.get(firstPhoto.src);
		ok(
			'stored photo carries no EXIF (location stripped)',
			!(await stored.body()).includes(Buffer.from('Exif'))
		);
		ok(
			'photo cached by browsers only, with nosniff',
			/^private.*immutable/.test(stored.headers()['cache-control']) &&
				stored.headers()['x-content-type-options'] === 'nosniff'
		);
		ok(
			'title rendered as text, not HTML',
			(await page.locator('h1').innerText()).includes('<B>POSTER</B>') &&
				(await page.locator('h1 b').count()) === 0
		);
		ok(
			'a new case starts as Spotted',
			/^spotted$/i.test(await page.locator('header .badge').innerText())
		);
		ok(
			'fix steps offered: download, Repare, add attempt',
			(await page.locator('.rx a').count()) === 3 &&
				(await page.locator('.rx a').nth(1).getAttribute('href')) === 'https://getrepare.com' &&
				(await page.locator('.rx a').nth(2).getAttribute('href')) === `/case/${id1}/attempt`
		);
		ok(
			'a case with no attempts shows an empty log',
			(await page.locator('.attempts li').count()) === 0
		);
		await design(page, 'case (spotted)');

		// ----- two more cases -----
		for (const [title, x, y] of /** @type {[string, number, number][]} */ ([
			['Melted menu board', 420, 120],
			['Billboard with eleven fingers', 200, 220]
		])) {
			await page.goto(B + '/admit');
			await page.waitForSelector('.picker.leaflet-container');
			await page.setInputFiles('#before', fixtures + 'second.jpg');
			await page.waitForSelector('.preview');
			await page.locator('.picker').click({ position: { x, y } });
			await page.fill('#title', title);
			await page.click('.actions button.btn');
			await page.waitForURL(/\/case\/\d+$/);
		}
		const id3 = page.url().split('/').pop();
		const id2 = String(Number(id3) - 1);

		// ----- treatment log: a failed attempt, then a fix -----
		/** Fills and saves the attempt form for a case. */
		const attempt = async (
			/** @type {string | undefined} */ id,
			/** @type {{ image?: string, worked: boolean, notes?: string }} */ a
		) => {
			await page.goto(B + `/case/${id}/attempt`);
			await page.waitForSelector('#image');
			// Let the page hydrate, or the file picker's handler isn't attached yet.
			await settle(page);
			if (a.image) {
				await page.setInputFiles('#image', fixtures + a.image);
				await page.waitForSelector('.preview');
			}
			await page.selectOption('#worked', a.worked ? '1' : '0');
			if (a.notes) await page.fill('#notes', a.notes);
			await page.click('.actions button.btn');
		};
		const status = async () => (await page.locator('header .badge').innerText()).toLowerCase();

		await page.goto(B + `/case/${id2}/attempt`);
		await page.waitForSelector('#image');
		await settle(page);
		await design(page, 'new attempt');
		const attemptCols = await page.evaluate(edges, 'label[for=image], .original');
		ok(
			'new attempt: form and original photo start level',
			attemptCols.length === 2 && attemptCols[0].t === attemptCols[1].t,
			JSON.stringify(attemptCols)
		);
		await page.click('.actions button.btn');
		await page.waitForSelector('.error');
		ok(
			'an attempt needs an image or notes',
			/image or some notes/.test(await page.locator('.error').innerText())
		);
		await attempt(id2, {
			image: 'south-gps.jpg',
			worked: false,
			notes: 'Regenerated the lettering. Still wrong.'
		});
		await page.waitForURL(/\/case\/\d+$/);
		ok(
			'an attempt that didn’t work puts the case In treatment',
			(await status()) === 'in treatment'
		);
		{
			// south-gps.jpg is small enough that it needs no resizing, and carries GPS data.
			const src = await page.locator('.thumb img').first().getAttribute('src');
			const body = await (await ctx.request.get(B + src)).body();
			ok(
				'a small photo that needs no resizing is stored without its EXIF location',
				!body.includes(Buffer.from('Exif')),
				String(src)
			);
		}
		await page.waitForSelector('.compare');
		ok(
			'a failed attempt’s image is compared as "Attempt 1", not "After"',
			/^attempt 1$/i.test(await page.locator('.compare .tag.right').innerText())
		);
		const attemptImage = await page.evaluate(
			() => /** @type {HTMLImageElement} */ (document.querySelector('.thumb img')).src
		);

		await attempt(id1, { worked: false, notes: 'Tried a manual patch. Hands still melted.' });
		await page.waitForURL(/\/case\/\d+$/);
		ok(
			'a notes-only attempt is logged without a comparison',
			(await page.locator('.attempts li').count()) === 1 &&
				(await page.locator('.compare').count()) === 0 &&
				(await status()) === 'in treatment'
		);
		await attempt(id1, { image: 'second.jpg', worked: false });
		await page.waitForURL(/\/case\/\d+$/);
		await attempt(id1, {
			image: 'after.jpg',
			worked: true,
			notes: 'Rebuilt the hands from the original render in Repare.'
		});
		await page.waitForURL(/\/case\/\d+$/);
		await page.waitForSelector('.compare');
		await settle(page);
		ok('an attempt that worked makes the case Cured', (await status()) === 'cured');
		ok(
			'the log lists every attempt in order',
			(await page.locator('.attempts li').count()) === 3 &&
				/attempt 1/i.test(await page.locator('.attempts li').first().innerText()),
			await page.locator('.attempts').innerText()
		);
		ok(
			'the fix is what the comparison shows by default',
			/^after$/i.test(await page.locator('.compare .tag.right').innerText()) &&
				(await page.locator('.thumb[aria-pressed=true]').count()) === 1 &&
				(await page.locator('.attempts li').nth(2).locator('.thumb[aria-pressed=true]').count()) ===
					1
		);
		ok(
			'treatment notes shown',
			(await page.locator('.chart').innerText()).includes('Rebuilt the hands')
		);
		await page.locator('.compare input[type=range]').fill('20');
		ok(
			'comparison slider moves',
			((await page.locator('.frame').getAttribute('style')) ?? '').includes('20%')
		);
		await design(page, 'case (cured)');

		// ----- editing attempts in place -----
		const row = (/** @type {number} */ n) => page.locator('.attempts li').nth(n - 1);
		const saveAttempt = async () => {
			await page.click('.actions button.btn');
			await page.waitForURL(/\/case\/\d+$/);
			await page.waitForSelector('.attempts li');
		};
		await row(1).locator('.edit').click();
		await page.waitForURL(/\/case\/\d+\/attempt\/\d+$/);
		await settle(page);
		ok(
			'edit attempt: form pre-filled with the saved attempt',
			(await page.inputValue('#notes')).includes('manual patch') &&
				(await page.inputValue('#worked')) === '0' &&
				/edit attempt 1/i.test(await page.locator('h1').innerText())
		);
		await design(page, 'edit attempt');
		await page.fill('#notes', 'Patched by hand. Fingers still fused.');
		await saveAttempt();
		ok(
			'edit attempt: changed notes are saved in place',
			(await row(1).innerText()).includes('Fingers still fused') &&
				(await page.locator('.attempts li').count()) === 3
		);

		const oldAttemptImage = await row(2).locator('.thumb img').getAttribute('src');
		await row(2).locator('.edit').click();
		await page.waitForSelector('#image');
		await settle(page);
		ok(
			'edit attempt: the saved image is shown',
			(await page.locator('.preview').getAttribute('src')) === oldAttemptImage
		);
		await page.setInputFiles('#image', fixtures + 'south-gps.jpg');
		await page.waitForFunction(
			(old) => document.querySelector('.preview')?.getAttribute('src') !== old,
			oldAttemptImage
		);
		await saveAttempt();
		ok(
			'edit attempt: a replaced image removes the old one from storage',
			(await row(2).locator('.thumb img').getAttribute('src')) !== oldAttemptImage &&
				(await ctx.request.get(B + oldAttemptImage)).status() === 404
		);

		await row(3).locator('.edit').click();
		await page.waitForSelector('#image');
		await settle(page);
		await page.selectOption('#worked', '0');
		await saveAttempt();
		ok(
			'edit attempt: un-marking the fix puts the case back In treatment',
			(await status()) === 'in treatment'
		);
		await row(3).locator('.edit').click();
		await page.waitForSelector('#image');
		await settle(page);
		await page.selectOption('#worked', '1');
		await saveAttempt();
		ok('edit attempt: marking it fixed again cures the case', (await status()) === 'cured');
		ok(
			'an attempt that does not belong to the case is a 404',
			(await ctx.request.get(B + `/case/${id1}/attempt/999999`)).status() === 404 &&
				(await ctx.request.get(B + `/case/${id3}/attempt/1`)).status() === 404
		);

		const shownBefore = await page.locator('.compare img').first().getAttribute('src');
		await page.locator('.attempts li').nth(1).locator('.thumb').click();
		ok(
			'picking an earlier attempt swaps the comparison',
			/^attempt 2$/i.test(await page.locator('.compare .tag.right').innerText()) &&
				(await page.locator('.compare img').first().getAttribute('src')) !== shownBefore
		);
		const failedImage = await page
			.locator('.attempts li')
			.nth(1)
			.locator('.thumb img')
			.getAttribute('src');
		await page.locator('.attempts li').nth(1).locator('.remove').click();
		await page.waitForFunction(() => document.querySelectorAll('.attempts li').length === 2);
		ok(
			'deleting an attempt removes it and its image',
			(await ctx.request.get(B + failedImage)).status() === 404 && (await status()) === 'cured'
		);
		await page.locator('.attempts li').nth(1).locator('.remove').click();
		await page.waitForFunction(() => document.querySelectorAll('.attempts li').length === 1);
		await page.waitForFunction(() =>
			/in treatment/i.test(document.querySelector('header .badge')?.textContent ?? '')
		);
		ok(
			'deleting the fix puts the case back In treatment',
			(await page.locator('.compare').count()) === 0
		);
		await attempt(id1, {
			image: 'after.jpg',
			worked: true,
			notes: 'Rebuilt the hands from the original render in Repare.'
		});
		await page.waitForURL(/\/case\/\d+$/);
		ok('re-adding the fix cures it again', (await status()) === 'cured');

		// ----- edit form -----
		await page.goto(caseUrl + '/edit');
		await page.waitForSelector('.picker .sd-pin');
		await settle(page);
		ok(
			'edit form pre-filled',
			(await page.inputValue('#title')).includes('Six-fingered') &&
				(await page.inputValue('#place')) === 'Bus shelter at 5th & Main' &&
				(await page.inputValue('#diagnosis')).includes('gibberish')
		);
		await design(page, 'edit case');

		// ----- replacing a photo removes the old one from storage -----
		await page.goto(caseUrl + '/edit');
		await page.waitForSelector('.picker .sd-pin');
		await page.setInputFiles('#before', fixtures + 'south-gps.jpg');
		await page.waitForTimeout(600);
		ok('replacing a photo keeps the existing pin', (await coords()).includes('34.04760'));
		await page.click('.actions button.btn');
		await page.waitForURL(/\/case\/\d+$/);
		ok(
			'replaced photo deleted from storage',
			(await ctx.request.get(firstPhoto.src)).status() === 404
		);

		// ----- home -----
		await page.goto(B + '/');
		await page.waitForSelector('.sd-pin');
		await settle(page);
		ok(
			'three pins and three rows',
			(await page.locator('.sd-pin').count()) === 3 &&
				(await page.locator('aside li').count()) === 3
		);
		const counts = (await page.locator('.filters .count').allInnerTexts()).join('');
		ok('filter counts are 3 / 1 / 1 / 1', counts === '3111', counts);
		const shapes = await page.evaluate(() =>
			[...document.querySelectorAll('.sd-pin')]
				.map(
					(p) =>
						`${(p.className.match(/s-(\w+)/) ?? [])[1]}:${p.querySelector('svg')?.firstElementChild?.tagName}`
				)
				.sort()
				.join(' ')
		);
		ok(
			'each status has its own shape',
			shapes === 'cured:rect spotted:circle treating:path',
			shapes
		);
		const filter = await page.evaluate(
			() =>
				getComputedStyle(/** @type {Element} */ (document.querySelector('.leaflet-tile-pane')))
					.filter
		);
		ok('map tiles are greyscale', filter.includes('grayscale(1)'), filter);
		await design(page, 'home');
		const left = await page.evaluate(
			edges,
			'header .brand, aside li img, .filters button:first-child .name, .tools label'
		);
		ok(
			'home: header, filters and list share the left gutter',
			left.every((e) => e.l === left[0].l),
			JSON.stringify(left)
		);
		await page.locator('aside li .locate').nth(1).click();
		await page.waitForSelector('.sd-popup');
		await settle(page);
		ok(
			'"show on map" opens that case’s popup',
			(await page.locator('.sd-popup strong').innerText()).length > 3 &&
				(await page.locator('.sd-pin.is-active').count()) === 1
		);
		await design(page, 'home (popup open)');
		const href = await page.locator('.sd-popup').getAttribute('href');
		await page.locator('.sd-popup').click();
		await page.waitForURL('**' + href);
		ok('popup links to the case', true);
		await page.goto(B + '/');
		await page.waitForSelector('.sd-pin');
		await page.locator('.filters button').nth(3).click();
		await page.waitForTimeout(300);
		ok(
			'filter narrows pins and list',
			(await page.locator('.sd-pin').count()) === 1 &&
				(await page.locator('aside li').count()) === 1
		);
		await page.locator('.filters button').nth(3).click();
		await page.waitForTimeout(300);
		ok('filter toggles back off', (await page.locator('aside li').count()) === 3);

		// ----- search and order -----
		const rows = () => page.locator('aside li').count();
		const search = async (/** @type {string} */ text, /** @type {number} */ expected) => {
			await page.fill('#q', text);
			await page.waitForFunction(
				(n) => document.querySelectorAll('aside li').length === n,
				expected
			);
		};
		await search('menu', 1);
		ok(
			'search narrows the list and the map to matching cases',
			(await page.locator('aside li').innerText()).toLowerCase().includes('melted menu board') &&
				(await page.locator('.sd-pin').count()) === 1
		);
		ok(
			'filter counts follow the search',
			(await page.locator('.filters .count').allInnerTexts()).join('') === '1010'
		);
		await page.waitForFunction(() => location.search === '?q=menu');
		ok('the search goes into the address bar', true);
		await search('FINGERS billboard', 1);
		ok('search matches every word, in any order and case', (await rows()) === 1);
		await search('5th', 1);
		ok(
			'search looks at the place name',
			(await page.locator('aside li').innerText()).toLowerCase().includes('six-fingered')
		);
		await search('gibberish', 1);
		ok('search looks at the diagnosis', (await rows()) === 1);
		await search(String(id3).padStart(3, '0'), 1);
		ok(
			'search looks at the case number',
			(await page.locator('aside li').innerText()).toLowerCase().includes('billboard')
		);
		await search('zzzz', 0);
		ok(
			'a search with no matches says so',
			/no cases match/i.test(await page.locator('.empty').innerText()) &&
				(await page.locator('.sd-pin').count()) === 0
		);
		await design(page, 'home (no matches)');
		await search('', 3);
		await page.waitForFunction(() => location.search === '');
		ok('clearing the search restores the list and the address bar', true);

		const firstRow = async () => (await page.locator('aside li').first().innerText()).toLowerCase();
		ok('newest first by default', !(await firstRow()).includes('six-fingered'), await firstRow());
		await page.click('.tools button');
		await page.waitForFunction(() => location.search === '?sort=oldest');
		ok(
			'the order button puts the oldest case first',
			(await firstRow()).includes('six-fingered') &&
				/oldest/i.test(await page.locator('.tools button').innerText())
		);
		const linkedSearch = await (await ctx.request.get(B + '/?q=finger&sort=oldest')).text();
		const linkedRows = [...linkedSearch.matchAll(/<h2[^>]*>(.*?)<\/h2>/g)].map((m) => m[1]);
		ok(
			'a linked search and order are applied before JavaScript runs',
			linkedRows.length === 2 && /Six-fingered/.test(linkedRows[0]),
			linkedRows.join(' | ')
		);
		await page.click('.tools button');
		await page.waitForFunction(() => location.search === '');
		ok('and flips back to newest first', !(await firstRow()).includes('six-fingered'));

		// ----- linkable views -----
		const query = () => new URL(page.url()).search;
		const entries = await page.evaluate(() => history.length);
		await page.locator('.filters button').nth(3).click();
		await page.waitForFunction(() => location.search === '?status=cured');
		ok('picking a filter puts it in the address bar', query() === '?status=cured', query());
		ok(
			'filtering adds no history entries',
			(await page.evaluate(() => history.length)) === entries
		);
		await page.goto(B + '/?status=cured');
		await page.waitForSelector('.sd-pin');
		ok(
			'a linked filter is applied on arrival',
			(await page.locator('aside li').count()) === 1 &&
				/cured/i.test(await page.locator('.filters button[aria-pressed=true]').innerText())
		);
		const serverRendered = await (await ctx.request.get(B + '/?status=cured')).text();
		ok(
			'a linked filter is applied before JavaScript runs',
			(serverRendered.match(/<li[\s>]/g) ?? []).length === 1
		);
		await page.locator('.filters button').first().click();
		await page.waitForFunction(() => location.search === '');
		ok('clearing the filter clears the address bar', query() === '');

		await page.locator('aside li .locate').first().click();
		await page.waitForSelector('.sd-popup');
		await page.waitForFunction(() => /^\?case=\d+$/.test(location.search));
		const linkedCase = query();
		ok('opening a case on the map puts it in the address bar', true);
		const linkedStatus = (await page.locator('.sd-popup .badge').innerText()).toLowerCase();
		const sameStatus = linkedStatus === 'cured' ? 3 : linkedStatus === 'spotted' ? 1 : 2;
		await page.locator('.filters button').nth(sameStatus).click();
		await page.waitForFunction(() => location.search.includes('status='));
		await page.waitForTimeout(300);
		ok(
			'the open case stays open when a filter still includes it',
			(await page.locator('.sd-popup').count()) === 1 && query().includes(linkedCase.slice(1))
		);
		await page
			.locator('.filters button')
			.nth(sameStatus === 3 ? 1 : 3)
			.click();
		await page.waitForFunction(() => !location.search.includes('case='));
		// Popups fade out before they leave the page.
		await page.waitForSelector('.sd-popup', { state: 'detached', timeout: 3000 }).catch(() => {});
		ok(
			'the open case closes when a filter hides it',
			(await page.locator('.sd-popup').count()) === 0
		);

		await page.goto(B + '/' + linkedCase);
		await page.waitForSelector('.sd-popup');
		ok(
			'a linked case opens its popup on arrival',
			(await page.locator('.sd-pin.is-active').count()) === 1 && query() === linkedCase
		);
		await page.locator('.leaflet-container').click({ position: { x: 40, y: 40 } });
		await page.waitForFunction(() => location.search === '');
		await page.waitForSelector('.sd-popup', { state: 'detached', timeout: 3000 }).catch(() => {});
		ok(
			'closing the popup clears it from the address bar',
			(await page.locator('.sd-popup').count()) === 0
		);
		await page.goto(B + '/?status=bogus&case=999999');
		await page.waitForSelector('.sd-pin');
		await page.waitForFunction(() => !location.search.includes('case='));
		ok(
			'an unknown filter or case in a link is ignored',
			(await page.locator('aside li').count()) === 3 &&
				(await page.locator('.sd-popup').count()) === 0
		);

		await page.locator('aside li a').first().hover();
		ok(
			'hovering a row highlights its pin',
			(await page.locator('.sd-pin.is-active').count()) === 1
		);
		await page.locator('header .brand').focus();
		await page.keyboard.press('Tab');
		await page.keyboard.press('Tab');
		const outline = await page.evaluate(() => {
			const s = getComputedStyle(/** @type {Element} */ (document.activeElement));
			return `${s.outlineStyle} ${s.outlineWidth}`;
		});
		ok('keyboard focus is visible', outline === 'solid 3px', outline);

		// ----- alignment -----
		for (const [name, path, selector] of [
			['case', `/case/${id1}`, 'main header, main .cols'],
			['new case', '/admit', 'form .cols, form .actions'],
			['edit case', `/case/${id1}/edit`, 'main .head, form .cols, form .actions']
		]) {
			await page.goto(B + path);
			await page.waitForSelector('.leaflet-container');
			await settle(page);
			const content = await page.evaluate(edges, selector);
			const [brand, nav] = await page.evaluate(edges, 'header .brand, header nav');
			ok(
				`${name}: content starts at the header’s left edge`,
				content.every((e) => e.l === brand.l),
				JSON.stringify(content)
			);
			ok(
				`${name}: content ends at the header’s right edge`,
				content.every((e) => e.r === nav.r),
				JSON.stringify(content)
			);
			if (name === 'case') {
				// Skip the print-only block, which takes no space on screen.
				const cols = (await page.evaluate(edges, 'main .cols > *')).filter((e) => e.r > e.l);
				ok('case: photo and details start level', cols[0].t === cols[1].t, JSON.stringify(cols));
			} else {
				const firsts = await page.evaluate(edges, 'label[for=before], .field.map > .label');
				ok(
					`${name}: both columns’ first fields line up`,
					firsts.length === 2 && firsts[0].t === firsts[1].t,
					JSON.stringify(firsts)
				);
			}
		}

		// ----- print layout -----
		await page.goto(B + `/case/${id1}`);
		await page.waitForSelector('.minimap .sd-pin');
		await settle(page);
		ok(
			'case page offers a Print button',
			(await page.getByRole('button', { name: 'Print' }).count()) === 1
		);
		const printed = async (/** @type {import('playwright').Page} */ p) => {
			await p.emulateMedia({ media: 'print' });
			const state = await p.evaluate(() => {
				const shown = (/** @type {string} */ sel) =>
					[...document.querySelectorAll(sel)].filter((e) => e.getClientRects().length > 0).length;
				return {
					buttons: shown('.btn'),
					nav: shown('header nav'),
					controls: shown('.leaflet-control-container, .minimap, .attempts form, .attempts .edit'),
					slider: shown('.compare'),
					pair: shown('.pair img'),
					address: [...document.querySelectorAll('.print-only')]
						.map((e) => e.textContent?.trim())
						.join(''),
					addressShown: shown('.print-only'),
					brand: shown('header .brand'),
					log: shown('.attempts li'),
					bg: getComputedStyle(document.body).backgroundColor,
					ink: getComputedStyle(document.body).color,
					columns: getComputedStyle(
						/** @type {Element} */ (document.querySelector('main .cols'))
					).gridTemplateColumns.split(' ').length
				};
			});
			await p.emulateMedia({ media: null });
			return state;
		};
		const paper = await printed(page);
		ok(
			'print: buttons, navigation, map and edit controls are left off the page',
			paper.buttons === 0 && paper.nav === 0 && paper.controls === 0,
			JSON.stringify(paper)
		);
		ok(
			'print: both photos are printed whole instead of the slider',
			paper.slider === 0 && paper.pair === 2,
			JSON.stringify(paper)
		);
		ok(
			'print: one column, with the title bar, the treatment log and the page address',
			paper.columns === 1 &&
				paper.brand === 1 &&
				paper.log >= 1 &&
				paper.addressShown === 1 &&
				paper.address === `${B}/case/${id1}`,
			JSON.stringify(paper)
		);
		ok(
			'the page address is not shown on screen',
			(await page.locator('.print-only').isVisible()) === false
		);
		const pdf = await page.pdf({ format: 'A4' });
		ok(
			'print: the case renders to a PDF',
			pdf.subarray(0, 5).toString() === '%PDF-' && pdf.length > 20000,
			`${pdf.length} bytes`
		);

		// ----- phones -----
		const phone = await context(390, 844);
		await phone.addCookies(await ctx.cookies());
		const mobile = await phone.newPage();
		watch(mobile);
		for (const [name, path] of [
			['home', '/'],
			['case', `/case/${id1}`],
			['new case', '/admit'],
			['edit case', `/case/${id1}/edit`],
			['new attempt', `/case/${id1}/attempt`]
		]) {
			await mobile.goto(B + path);
			await mobile.waitForSelector(name === 'new attempt' ? '#image' : '.leaflet-container');
			await settle(mobile);
			await design(mobile, `phone, ${name}`);
		}
		// ----- dark mode -----
		const night = await context(1280, 800, { colorScheme: 'dark' });
		await night.addCookies(await ctx.cookies());
		const dark = await night.newPage();
		watch(dark);
		const mode = (/** @type {import('playwright').Page} */ p) =>
			p.evaluate(() => ({
				mode: document.documentElement.dataset.mode,
				bg: getComputedStyle(document.body).backgroundColor,
				ink: getComputedStyle(document.body).color
			}));
		await dark.goto(B + '/');
		await dark.waitForSelector('.sd-pin');
		await settle(dark);
		const arrived = await mode(dark);
		ok(
			'dark mode follows the system setting on a first visit',
			arrived.mode === 'dark' &&
				arrived.bg === 'rgb(17, 17, 17)' &&
				arrived.ink === 'rgb(245, 245, 242)',
			JSON.stringify(arrived)
		);
		ok(
			'dark mode: map tiles are inverted greyscale',
			/grayscale\(1\).*invert\(1\)/.test(
				await dark.evaluate(
					() =>
						getComputedStyle(/** @type {Element} */ (document.querySelector('.leaflet-tile-pane')))
							.filter
				)
			)
		);
		ok(
			'dark mode: text on a status colour stays black',
			(await dark.evaluate(
				() =>
					getComputedStyle(/** @type {Element} */ (document.querySelector('aside .badge'))).color
			)) === 'rgb(0, 0, 0)'
		);
		const credit = await dark.evaluate(() => {
			const style = getComputedStyle(
				/** @type {Element} */ (document.querySelector('.leaflet-control-attribution'))
			);
			return { bg: style.backgroundColor, ink: style.color };
		});
		ok(
			'dark mode: the map credit is light text on a dark background',
			/17,? 17,? 17|0\.0666/.test(credit.bg) && credit.ink === 'rgb(245, 245, 242)',
			JSON.stringify(credit)
		);
		await design(dark, 'dark, home');
		await dark.locator('aside li .locate').first().click();
		await dark.waitForSelector('.sd-popup');
		await settle(dark);
		await design(dark, 'dark, home (popup open)');
		for (const [name, path, ready] of [
			['case', `/case/${id1}`, '.minimap .sd-pin'],
			['new case', '/admit', '.picker.leaflet-container'],
			['new attempt', `/case/${id1}/attempt`, '#image']
		]) {
			await dark.goto(B + path);
			await dark.waitForSelector(ready);
			await settle(dark);
			await design(dark, `dark, ${name}`);
		}
		await dark.goto(B + `/case/${id1}`);
		await dark.waitForSelector('.minimap .sd-pin');
		const darkPaper = await printed(dark);
		ok(
			'print: black on white even in dark mode',
			darkPaper.bg === 'rgb(255, 255, 255)' && darkPaper.ink === 'rgb(0, 0, 0)',
			JSON.stringify(darkPaper)
		);
		await dark.goto(B + `/case/${id1}/attempt`);
		await dark.waitForSelector('#image');
		await settle(dark);
		await dark.click('header .mode');
		const switched = await mode(dark);
		ok(
			'the header toggle switches to light',
			switched.mode === 'light' &&
				switched.bg === 'rgb(255, 255, 255)' &&
				switched.ink === 'rgb(0, 0, 0)',
			JSON.stringify(switched)
		);
		await dark.reload();
		await dark.waitForSelector('#image');
		// Let the page hydrate before clicking the toggle again.
		await settle(dark);
		ok('the chosen mode is remembered across a reload', (await mode(dark)).mode === 'light');
		await dark.click('header .mode');
		await dark.goto(B + '/');
		ok('and toggles back', (await mode(dark)).mode === 'dark');
		ok('light is the default when the system is light', (await mode(page)).mode === 'light');

		const narrow = await context(320, 640);
		await narrow.addCookies(await ctx.cookies());
		const tiny = await narrow.newPage();
		for (const path of ['/', `/case/${id1}`, '/admit']) {
			await tiny.goto(B + path);
			await tiny.waitForSelector('.leaflet-container');
			await settle(tiny);
			const overflow = await tiny.evaluate(
				() => document.documentElement.scrollWidth - document.documentElement.clientWidth
			);
			ok(`320px wide, ${path}: no sideways scroll`, overflow === 0, String(overflow));
		}

		// ----- what a visitor can and cannot do -----
		const anon = await context(1280, 800);
		const visitor = await anon.newPage();

		// ----- link previews (what a crawler sees, with no JavaScript) -----
		const meta = async (/** @type {string} */ path) => {
			const html = await (await anon.request.get(B + path)).text();
			const head = html.slice(0, html.indexOf('</head>'));
			/** @type {Record<string, string>} */
			const tags = {};
			for (const m of head.matchAll(/<meta (?:property|name)="([^"]+)" content="([^"]*)"/g))
				tags[m[1]] = m[2];
			tags.canonical = (head.match(/<link rel="canonical" href="([^"]*)"/) ?? [])[1] ?? '';
			return tags;
		};
		const shared = await meta(`/case/${id1}`);
		ok(
			'case preview: title carries the case number and name, escaped',
			/^\d{3} Six-fingered barista &lt;b>poster&lt;\/b>$/.test(shared['og:title'] ?? ''),
			shared['og:title']
		);
		ok(
			'case preview: description is the diagnosis on one line',
			shared['og:description'] === 'Hands melt into the cup. Lettering is gibberish.' &&
				shared.description === shared['og:description'],
			shared['og:description']
		);
		ok(
			'case preview: absolute canonical URL',
			shared.canonical === `${B}/case/${id1}` && shared['og:url'] === shared.canonical,
			shared.canonical
		);
		const previewImage = await anon.request.get(shared['og:image'] ?? B + '/missing');
		ok(
			'case preview: image is an absolute URL that serves a photo',
			(shared['og:image'] ?? '').startsWith(B + '/img/') &&
				previewImage.status() === 200 &&
				/^image\//.test(previewImage.headers()['content-type']),
			shared['og:image']
		);
		ok('case preview: large image card', shared['twitter:card'] === 'summary_large_image');
		const bare = await meta(`/case/${id3}`);
		ok(
			'case preview: falls back to status and kind when there is no diagnosis',
			bare['og:description'] === 'Spotted · Other',
			bare['og:description']
		);
		// ----- feed, sitemap, robots -----
		await visitor.goto(B + '/');
		/** Fetches an XML document in the browser and reports what a strict parser makes of it. */
		const readXml = (/** @type {string} */ path) =>
			visitor.evaluate(async (path) => {
				const res = await fetch(path);
				const doc = new DOMParser().parseFromString(await res.text(), 'application/xml');
				const all = (/** @type {string} */ tag) => [...doc.getElementsByTagName(tag)];
				return {
					type: res.headers.get('content-type') ?? '',
					wellFormed: all('parsererror').length === 0,
					root: doc.documentElement.localName,
					titles: all('entry').map((e) => e.getElementsByTagName('title')[0]?.textContent ?? ''),
					links: all('entry').map(
						(e) => e.querySelector('link[rel="alternate"]')?.getAttribute('href') ?? ''
					),
					enclosures: all('entry').map(
						(e) => e.querySelector('link[rel="enclosure"]')?.getAttribute('href') ?? ''
					),
					summaries: all('summary').map((e) => e.textContent ?? ''),
					locs: all('loc').map((e) => e.textContent ?? '')
				};
			}, path);
		const feed = await readXml('/feed.xml');
		ok(
			'feed: well-formed Atom with one entry per case',
			feed.wellFormed &&
				feed.root === 'feed' &&
				feed.type.startsWith('application/atom+xml') &&
				feed.titles.length === 3,
			JSON.stringify(feed).slice(0, 300)
		);
		ok(
			'feed: markup in a case name survives as text',
			feed.titles.some((t) => /^\d{3} Six-fingered barista <b>poster<\/b>$/.test(t)),
			feed.titles.join(' | ')
		);
		ok(
			'feed: entries link to their case and photo with absolute URLs',
			feed.links.every((l) => l.startsWith(B + '/case/')) &&
				feed.enclosures.every((l) => l.startsWith(B + '/img/')),
			feed.links.concat(feed.enclosures).join(' ')
		);
		ok(
			'feed: summaries carry the status and the diagnosis',
			feed.summaries.some(
				(t) => t.startsWith('Cured · Poster or flyer') && t.includes('Hands melt into the cup.')
			),
			feed.summaries.join(' | ')
		);
		const sitemap = await readXml('/sitemap.xml');
		ok(
			'sitemap: lists the map and every case',
			sitemap.wellFormed &&
				sitemap.root === 'urlset' &&
				sitemap.locs.length === 4 &&
				sitemap.locs[0] === B + '/' &&
				sitemap.locs.includes(`${B}/case/${id1}`),
			sitemap.locs.join(' ')
		);
		const robots = await (await anon.request.get(B + '/robots.txt')).text();
		ok(
			'robots.txt points at the sitemap and away from sign-in pages',
			robots.includes(`Sitemap: ${B}/sitemap.xml`) && robots.includes('Disallow: /login'),
			robots
		);
		ok(
			'pages advertise the feed',
			(await visitor
				.locator('link[rel="alternate"][type="application/atom+xml"]')
				.getAttribute('href')) === '/feed.xml'
		);

		const front = await meta('/');
		ok(
			'home preview: title, description and the newest case photo',
			front['og:title'] === 'Slop Doctor' &&
				(front['og:description'] ?? '').length > 20 &&
				(front['og:image'] ?? '').startsWith(B + '/img/') &&
				front.canonical === `${B}/`,
			JSON.stringify(front)
		);

		await visitor.goto(caseUrl);
		ok(
			'visitors see no edit or fix controls',
			(await visitor.locator('a[href$="/edit"]').count()) === 0 &&
				(await visitor.locator('.rx').count()) === 0
		);
		await visitor.goto(caseUrl + '/edit');
		ok('visitor is sent from the edit page to sign in', visitor.url().includes('/login?next='));
		const post = async (/** @type {string} */ path, /** @type {Record<string, string>} */ body) =>
			(
				await (
					await anon.request.post(B + path, { headers: { origin: B }, multipart: body })
				).text()
			).slice(0, 80);
		ok(
			'visitor cannot delete',
			(await post(`/case/${id1}/edit?/delete`, { a: '1' })).includes('"status":401')
		);
		ok(
			'visitor cannot save',
			(await post(`/case/${id1}/edit?/save`, { title: 'x' })).includes('"status":401')
		);
		ok(
			'visitor cannot add an attempt',
			(await post(`/case/${id1}/attempt`, { attempted_on: '2026-11-01', notes: 'x' })).includes(
				'"status":401'
			)
		);
		ok(
			'visitor cannot edit an attempt',
			(await post(`/case/${id1}/attempt/1`, { attempted_on: '2026-11-01', notes: 'x' })).includes(
				'"status":401'
			) &&
				(await anon.request.get(B + `/case/${id1}/attempt/1`, { maxRedirects: 0 })).status() === 303
		);
		ok(
			'visitor cannot delete an attempt',
			(await post(`/case/${id1}?/deleteAttempt`, { attempt: '1' })).includes('"status":401')
		);
		ok(
			'visitor cannot add a case',
			(await post('/admit', { title: 'x' })).includes('"status":401')
		);
		if (dev) {
			console.log(
				'skip cross-site form post check (SvelteKit only enforces it in production builds)'
			);
		} else {
			const crossSite = await anon.request.post(B + '/login', {
				headers: { origin: 'https://evil.example' },
				form: { key: 'not-the-key' }
			});
			ok('cross-site form posts refused', crossSite.status() === 403, String(crossSite.status()));
		}
		for (const path of [
			'/case/0',
			'/case/abc',
			'/case/0x10',
			'/case/1e3',
			'/case/999999',
			'/img/cases/../../etc/passwd',
			'/img/cases/1/before-zzzzzzzz.jpg',
			'/img/other/1/before-aaaaaaaa.jpg'
		]) {
			const status = (await anon.request.get(B + path)).status();
			ok(`${path} is a 404`, status === 404, String(status));
		}
		await visitor.goto(B + '/login?next=//evil.example');
		ok(
			'sign-in will not redirect off-site',
			(await visitor.locator('input[name=next]').inputValue()) === '/'
		);
		const invalid = await (
			await ctx.request.post(B + `/case/${id1}/edit?/save`, {
				headers: { origin: B },
				multipart: {
					title: 'T',
					lat: '95',
					lng: '10',
					spotted_on: '2026-02-31',
					kind: 'bogus'
				}
			})
		).text();
		ok(
			'server rejects an impossible date and an out-of-range pin',
			invalid.includes('"status":400') && /date/i.test(invalid) && /pin/i.test(invalid),
			invalid.slice(0, 160)
		);

		// ----- JSON API (the iOS app) -----
		// Plain fetch from Node, like a native app: no Origin header and no cookies.
		{
			const api = async (
				/** @type {string} */ method,
				/** @type {string} */ path,
				/** @type {{ token?: string, body?: unknown, type?: string, headers?: Record<string, string> }} */ o = {}
			) => {
				/** @type {Record<string, string>} */
				const headers = { ...o.headers };
				if (o.token) headers.authorization = `Bearer ${o.token}`;
				// Like the app, every changing request says it is JSON, even a DELETE with no body:
				// SvelteKit refuses a cross-site DELETE that has no Content-Type.
				if (method !== 'GET') headers['content-type'] = o.type ?? 'application/json';
				const res = await fetch(B + path, {
					method,
					headers,
					body:
						o.body === undefined
							? undefined
							: typeof o.body === 'string' || o.body instanceof Uint8Array
								? o.body
								: JSON.stringify(o.body)
				});
				const text = await res.text();
				/** @type {any} */
				let json = null;
				try {
					json = JSON.parse(text);
				} catch {
					// not JSON
				}
				return { status: res.status, json, text, headers: res.headers };
			};
			const b64 = (/** @type {string} */ name) => readFileSync(fixtures + name).toString('base64');
			const imageStatus = async (/** @type {string} */ url) => (await fetch(B + url)).status;
			const fields = {
				title: 'API case',
				place: 'Corner of 1st & Spring',
				lat: 34.0522,
				lng: -118.2437,
				kind: 'signage',
				spotted_on: '2026-11-20',
				diagnosis: 'Letters melt into the awning.'
			};

			const list = await api('GET', '/api/cases');
			ok(
				'api: lists cases with photo URLs',
				list.status === 200 &&
					Array.isArray(list.json?.cases) &&
					list.json.cases.length > 0 &&
					list.json.cases.every((/** @type {any} */ c) => /^\/img\/cases\//.test(c.before_url)),
				list.text.slice(0, 160)
			);
			ok('api: responses are not cached', list.headers.get('cache-control') === 'no-store');
			const before = list.json.cases.length;

			ok(
				'api: no token means not signed in',
				(await api('GET', '/api/session')).json?.admin === false
			);
			const wrong = await api('POST', '/api/session', { body: { key: 'nope' } });
			ok(
				'api: wrong key refused',
				wrong.status === 401 && /didn’t match/.test(wrong.json?.error),
				wrong.text
			);
			const signedIn = await api('POST', '/api/session', { body: { key: KEY } });
			const token = signedIn.json?.token;
			ok(
				'api: right key returns a token',
				signedIn.status === 200 && /^[0-9a-f]{64}$/.test(token ?? ''),
				signedIn.text.slice(0, 120)
			);
			ok(
				'api: token is recognised',
				(await api('GET', '/api/session', { token })).json?.admin === true
			);
			ok(
				'api: a made-up token is not',
				(await api('GET', '/api/session', { token: 'a'.repeat(64) })).json?.admin === false
			);

			const anonCreate = await api('POST', '/api/cases', {
				body: { ...fields, before: b64('after.jpg') }
			});
			ok('api: creating needs a token', anonCreate.status === 401, anonCreate.text);
			const cookie = (await ctx.cookies()).find((c) => c.name === 'sd_session');
			const cookieCreate = await api('POST', '/api/cases', {
				body: { ...fields, before: b64('after.jpg') },
				headers: { cookie: `sd_session=${cookie?.value}` }
			});
			ok(
				'api: the web session cookie is not accepted',
				cookieCreate.status === 401,
				cookieCreate.text
			);
			const xml = await api('POST', '/api/cases', {
				token,
				body: '<case/>',
				type: 'application/xml'
			});
			ok('api: non-JSON bodies refused', xml.status === 415, xml.text);
			const broken = await api('POST', '/api/cases', { token, body: '{"title":' });
			ok('api: malformed JSON refused', broken.status === 400, broken.text);

			const chunk = new Uint8Array(1024 * 1024).fill(97);
			let sent = 0;
			const streamed = await fetch(B + '/api/session', {
				method: 'POST',
				headers: { 'content-type': 'application/json' },
				// @ts-ignore Node needs this for a streamed request body
				duplex: 'half',
				body: new ReadableStream({
					pull(controller) {
						if (sent++ < 16) controller.enqueue(chunk);
						else controller.close();
					}
				})
			}).catch((e) => ({ status: `error ${e.message}` }));
			ok(
				'api: a streamed body without Content-Length is cut off at the limit',
				streamed.status === 413,
				String(streamed.status)
			);
			const notUtf8 = await api('POST', '/api/session', { body: Buffer.from([0x7b, 0xff, 0x7d]) });
			ok('api: invalid UTF-8 refused', notUtf8.status === 400, notUtf8.text);
			const empty = await api('POST', '/api/cases', { token, body: {} });
			ok(
				'api: validation names each missing field',
				empty.status === 400 &&
					['title', 'location', 'spotted_on', 'before'].every((f) => empty.json?.errors?.[f]) &&
					typeof empty.json?.error === 'string',
				empty.text
			);
			const badPin = await api('POST', '/api/cases', {
				token,
				body: { ...fields, lat: 95, spotted_on: '2026-02-31', before: b64('after.jpg') }
			});
			ok(
				'api: impossible date and out-of-range pin refused',
				badPin.status === 400 && badPin.json?.errors?.location && badPin.json?.errors?.spotted_on,
				badPin.text
			);
			const garbage = await api('POST', '/api/cases', {
				token,
				body: { ...fields, before: 'not base64!' }
			});
			ok(
				'api: invalid base64 refused',
				garbage.status === 400 && garbage.json?.errors?.before,
				garbage.text
			);
			const notImage = await api('POST', '/api/cases', {
				token,
				body: { ...fields, before: b64('not-an-image.jpg') }
			});
			ok(
				'api: a file that is not an image is refused',
				notImage.status === 400 && /JPEG, PNG or WebP/.test(notImage.json?.errors?.before),
				notImage.text
			);
			ok(
				'api: failed creates leave no case behind',
				(await api('GET', '/api/cases')).json?.cases.length === before
			);

			const created = await api('POST', '/api/cases', {
				token,
				body: {
					...fields,
					title: `  ${'Ü'.repeat(130)}  `,
					kind: 'bogus',
					before: `data:image/jpeg;base64,${b64('after.jpg')}`
				}
			});
			const c = created.json?.case;
			ok(
				'api: creates a case',
				created.status === 201 &&
					c?.status === 'spotted' &&
					c.title === 'Ü'.repeat(120) &&
					c.kind === 'other' &&
					c.lat === fields.lat &&
					c.lng === fields.lng &&
					c.spotted_on === fields.spotted_on &&
					Array.isArray(created.json?.attempts) &&
					created.json.attempts.length === 0,
				created.text.slice(0, 200)
			);
			const photo = await fetch(B + c.before_url);
			ok(
				'api: the stored photo is the uploaded one',
				photo.status === 200 &&
					photo.headers.get('content-type') === 'image/jpeg' &&
					Buffer.from(await photo.arrayBuffer()).equals(readFileSync(fixtures + 'after.jpg'))
			);
			ok(
				'api: new case is listed',
				(await api('GET', '/api/cases')).json?.cases.some((/** @type {any} */ x) => x.id === c.id)
			);
			const got = await api('GET', `/api/cases/${c.id}`);
			ok(
				'api: reads one case',
				got.status === 200 && got.json?.case?.id === c.id,
				got.text.slice(0, 120)
			);

			const noAttempt = await api('POST', `/api/cases/${c.id}/attempts`, {
				token,
				body: { attempted_on: '2026-11-21', worked: false, notes: '  ' }
			});
			ok(
				'api: an attempt needs an image or notes',
				noAttempt.status === 400 && noAttempt.json?.errors?.form,
				noAttempt.text
			);
			const failed = await api('POST', `/api/cases/${c.id}/attempts`, {
				token,
				body: { attempted_on: '2026-11-21', worked: false, notes: 'Inpainted the awning. Worse.' }
			});
			ok(
				'api: a failed attempt puts the case in treatment',
				failed.status === 201 &&
					failed.json?.case?.status === 'treating' &&
					failed.json?.attempts.length === 1 &&
					failed.json.attempts[0].worked === false &&
					failed.json.attempts[0].image_url === null,
				failed.text.slice(0, 200)
			);
			const fixed = await api('POST', `/api/cases/${c.id}/attempts`, {
				token,
				body: { attempted_on: '2026-11-22', worked: true, notes: '', image: b64('second.jpg') }
			});
			const fix = fixed.json?.attempts?.[1];
			ok(
				'api: a working attempt cures the case',
				fixed.status === 201 && fixed.json?.case?.status === 'cured' && fix?.worked === true,
				fixed.text.slice(0, 200)
			);
			ok('api: the attempt image is served', (await imageStatus(fix.image_url)) === 200);

			const reimaged = await api('PUT', `/api/cases/${c.id}/attempts/${fix.id}`, {
				token,
				body: {
					attempted_on: '2026-11-23',
					worked: true,
					notes: 'Redone.',
					image: b64('after.jpg')
				}
			});
			const fix2 = reimaged.json?.attempts?.find((/** @type {any} */ a) => a.id === fix.id);
			ok(
				'api: editing an attempt saves it and swaps its image',
				reimaged.status === 200 &&
					fix2?.attempted_on === '2026-11-23' &&
					fix2.notes === 'Redone.' &&
					fix2.image_url !== fix.image_url &&
					(await imageStatus(fix2.image_url)) === 200 &&
					(await imageStatus(fix.image_url)) === 404,
				reimaged.text.slice(0, 200)
			);
			const keepsImage = await api('PUT', `/api/cases/${c.id}/attempts/${fix.id}`, {
				token,
				body: { attempted_on: '2026-11-23', worked: false, notes: '' }
			});
			ok(
				'api: editing without an image keeps the old one; status follows',
				keepsImage.status === 200 &&
					keepsImage.json?.case?.status === 'treating' &&
					keepsImage.json.attempts.find((/** @type {any} */ a) => a.id === fix.id)?.image_url ===
						fix2.image_url,
				keepsImage.text.slice(0, 200)
			);
			const otherAttempt = await api('PUT', `/api/cases/${c.id}/attempts/999999`, {
				token,
				body: { attempted_on: '2026-11-23', notes: 'x' }
			});
			ok(
				'api: unknown attempt is a JSON 404',
				otherAttempt.status === 404 && otherAttempt.json?.error,
				otherAttempt.text
			);
			const removed = await api('DELETE', `/api/cases/${c.id}/attempts/${fix.id}`, { token });
			ok(
				'api: deleting an attempt removes it and its image',
				removed.status === 200 &&
					removed.json?.attempts.length === 1 &&
					removed.json.case.status === 'treating' &&
					(await imageStatus(fix2.image_url)) === 404,
				removed.text.slice(0, 200)
			);
			ok(
				'api: deleting needs a token',
				(await api('DELETE', `/api/cases/${c.id}/attempts/${failed.json.attempts[0].id}`))
					.status === 401
			);

			const edited = await api('PUT', `/api/cases/${c.id}`, {
				token,
				body: { ...fields, title: 'API case, renamed', kind: 'menu', before: b64('second.jpg') }
			});
			ok(
				'api: editing a case saves it and swaps its photo',
				edited.status === 200 &&
					edited.json?.case?.title === 'API case, renamed' &&
					edited.json.case.kind === 'menu' &&
					edited.json.case.status === 'treating' &&
					edited.json.case.before_url !== c.before_url &&
					(await imageStatus(edited.json.case.before_url)) === 200 &&
					(await imageStatus(c.before_url)) === 404,
				edited.text.slice(0, 200)
			);
			const badEdit = await api('PUT', `/api/cases/${c.id}`, {
				token,
				body: { ...fields, title: ' ' }
			});
			ok(
				'api: a bad edit is refused and changes nothing',
				badEdit.status === 400 &&
					badEdit.json?.errors?.title &&
					(await api('GET', `/api/cases/${c.id}`)).json?.case?.title === 'API case, renamed'
			);

			for (const path of ['/api/cases/999999', '/api/cases/abc', '/api/cases/0']) {
				const r = await api('GET', path);
				ok(
					`api: ${path} is a JSON 404`,
					r.status === 404 && typeof r.json?.error === 'string',
					r.text.slice(0, 80)
				);
			}

			const lastImage = edited.json.case.before_url;
			const gone = await api('DELETE', `/api/cases/${c.id}`, { token });
			ok(
				'api: deleting a case removes it and its photos',
				gone.status === 200 &&
					gone.json?.deleted === c.id &&
					(await api('GET', `/api/cases/${c.id}`)).status === 404 &&
					(await imageStatus(lastImage)) === 404 &&
					(await api('GET', '/api/cases')).json?.cases.length === before,
				gone.text
			);
		}

		// ----- not found -----
		await page.goto(B + '/case/999999');
		await settle(page);
		ok('404 page renders', (await page.locator('h1').innerText()).includes('404'));
		await design(page, 'not found');

		// ----- delete, sign out -----
		const secondPhoto = await page.evaluate(
			async (id) =>
				((await (await fetch(`/case/${id}`)).text()).match(/\/img\/cases\/[^"]+/) ?? [''])[0],
			id2
		);
		await page.goto(B + `/case/${id2}/edit`);
		await page.waitForSelector('.picker.leaflet-container');
		await page.click('.head button');
		await page.waitForURL(B + '/');
		await page.waitForSelector('aside li');
		ok(
			'delete removes the case',
			(await page.locator('aside li').count()) === 2 &&
				(await ctx.request.get(B + `/case/${id2}`)).status() === 404
		);
		ok(
			'delete removes its photo',
			secondPhoto !== '' && (await ctx.request.get(B + secondPhoto)).status() === 404
		);
		ok(
			'delete removes its attempts’ images',
			(await ctx.request.get(attemptImage)).status() === 404
		);
		await page.click('header form button');
		await page.waitForSelector('header a[href="/login"]');
		ok(
			'sign out works',
			(await ctx.request.get(B + '/admit', { maxRedirects: 0 })).status() === 303
		);

		// ----- sign-in rate limit (last, because it locks this machine's address out) -----
		const tryKey = async (
			/** @type {string} */ key,
			/** @type {Record<string, string>} */ headers = {}
		) =>
			(
				await (
					await anon.request.post(B + '/login', {
						headers: { origin: B, ...headers },
						form: { key }
					})
				).text()
			).slice(0, 200);
		const replies = [];
		for (let i = 0; i < 5; i++) replies.push(await tryKey(`wrong-${i}`));
		ok(
			'the first wrong keys are simply rejected',
			replies.slice(0, 4).every((r) => r.includes('"status":401') && r.includes('didn’t match')),
			replies[0]
		);
		ok(
			'the fifth wrong key locks sign-in for that address',
			replies[4].includes('"status":429') && /Too many wrong keys.*15 minutes/.test(replies[4]),
			replies[4]
		);
		const locked = await tryKey(KEY);
		ok(
			'while locked, even the right key is refused',
			locked.includes('"status":429') && /Try again in \d+ minutes?/.test(locked),
			locked
		);
		ok(
			'someone already signed in elsewhere is unaffected by the lock',
			(await ctx.request.get(B + '/')).status() === 200
		);
		if (dev) {
			console.log('skip per-address check (the dev server cannot be given another client address)');
		} else {
			const elsewhere = await tryKey(KEY, { 'cf-connecting-ip': '203.0.113.9' });
			ok('another address can still sign in', elsewhere.includes('"type":"redirect"'), elsewhere);
		}

		ok('no browser errors', errors.length === 0, errors.join(' | '));
	} finally {
		await browser.close();
		server.stop();
	}

	console.log(
		`\n${passed} passed, ${failures.length} failed (${dev ? 'dev server' : 'production build'})`
	);
	for (const failure of failures) console.log(`  ✗ ${failure}`);
	process.exit(failures.length ? 1 : 0);
}

main().catch((error) => {
	console.error(error);
	process.exit(2);
});
