// Optional demo data for trying the app locally: `npm run seed`.
// Adds three clearly labelled demo cases (one of each status) with placeholder photos to
// the LOCAL database and bucket only. It refuses to run if there are already cases, unless
// you pass --force. To start over, delete .wrangler/state and run `npm run setup` again.

import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const fixtures = join(root, 'tests', 'fixtures');
const BUCKET = 'slop-doctor-images';

/** @param {string[]} args */
function wrangler(args) {
	const result = spawnSync('npx', ['wrangler', ...args], {
		cwd: root,
		encoding: 'utf8',
		shell: process.platform === 'win32'
	});
	if (result.status !== 0) {
		console.error(result.stdout + result.stderr);
		console.error('\nThat failed. Have you run `npm run setup`?');
		process.exit(1);
	}
	return result.stdout;
}

const counted = wrangler([
	'd1',
	'execute',
	'slop_doctor',
	'--local',
	'--json',
	'--command',
	'SELECT COUNT(*) AS n FROM cases'
]);
const existing = Number(JSON.parse(counted)[0]?.results?.[0]?.n ?? 0);
if (existing > 0 && !process.argv.includes('--force')) {
	console.log(
		`There ${existing === 1 ? 'is already 1 case' : `are already ${existing} cases`}; not adding demo data. Pass --force to add it anyway.`
	);
	process.exit(0);
}

// Photos. Keys only need to be unique; they don't have to carry the case's id.
const stamp = Date.now().toString(36);
const photos = {
	barista: [`cases/0/before-demo${stamp}a.jpg`, 'before-gps.jpg'],
	menu: [`cases/0/before-demo${stamp}b.jpg`, 'second.jpg'],
	billboard: [`cases/0/before-demo${stamp}c.jpg`, 'south-gps.jpg'],
	baristaFailed: [`cases/0/attempt-demo${stamp}d.jpg`, 'second.jpg'],
	baristaFixed: [`cases/0/attempt-demo${stamp}e.jpg`, 'after.jpg'],
	menuFailed: [`cases/0/attempt-demo${stamp}f.jpg`, 'south-gps.jpg']
};
console.log('Adding demo photos…');
for (const [key, file] of Object.values(photos)) {
	wrangler([
		'r2',
		'object',
		'put',
		`${BUCKET}/${key}`,
		'--local',
		'--file',
		join(fixtures, file),
		'--content-type',
		'image/jpeg'
	]);
}

const day = (/** @type {number} */ ago) =>
	new Date(Date.now() - ago * 86400000).toISOString().slice(0, 10);
const now = Date.now();
const q = (/** @type {string} */ s) => `'${s.replace(/'/g, "''")}'`;
const caseId = (/** @type {string} */ title) =>
	`(SELECT id FROM cases WHERE title = ${q(title)} ORDER BY id DESC LIMIT 1)`;

const barista = 'Demo: six-fingered barista poster';
const menu = 'Demo: melted menu board';
const billboard = 'Demo: billboard with eleven fingers';

const sql = `
INSERT INTO cases (title, place, lat, lng, kind, status, spotted_on, diagnosis, before_key, created_at, updated_at) VALUES
(${q(barista)}, 'Bus shelter at 5th & Main', 34.0476, -118.2604, 'poster', 'cured', ${q(day(21))}, ${q('Hands melt into the cup, and the lettering under the logo is gibberish.\nPlaceholder photo: this is demo data.')}, ${q(photos.barista[0])}, ${now - 3000}, ${now - 3000}),
(${q(menu)}, 'Taco stand on Sunset', 34.0778, -118.2606, 'menu', 'treating', ${q(day(9))}, ${q('Every dish photo is the same plate with a different caption. Prices drift between fonts.\nPlaceholder photo: this is demo data.')}, ${q(photos.menu[0])}, ${now - 2000}, ${now - 2000}),
(${q(billboard)}, 'Above the 101 at Alvarado', 34.0689, -118.2646, 'billboard', 'spotted', ${q(day(2))}, ${q('Count the fingers. Then count them again.\nPlaceholder photo: this is demo data.')}, ${q(photos.billboard[0])}, ${now - 1000}, ${now - 1000});

INSERT INTO attempts (case_id, attempted_on, worked, notes, image_key, created_at) VALUES
(${caseId(barista)}, ${q(day(18))}, 0, 'Regenerated the whole poster. The hands came back worse.', ${q(photos.baristaFailed[0])}, ${now - 900}),
(${caseId(barista)}, ${q(day(16))}, 0, 'Masked only the cup and tried again. No change.', NULL, ${now - 800}),
(${caseId(barista)}, ${q(day(14))}, 1, 'Rebuilt the hands from the original render in Repare.', ${q(photos.baristaFixed[0])}, ${now - 700}),
(${caseId(menu)}, ${q(day(5))}, 0, 'Swapped in real photos for two dishes. The rest still need doing.', ${q(photos.menuFailed[0])}, ${now - 600});
`;

console.log('Adding demo cases…');
const dir = mkdtempSync(join(tmpdir(), 'slop-doctor-seed-'));
try {
	const file = join(dir, 'seed.sql');
	writeFileSync(file, sql);
	wrangler(['d1', 'execute', 'slop_doctor', '--local', '--file', file]);
} finally {
	rmSync(dir, { recursive: true, force: true });
}

console.log(`
Added three demo cases (cured, in treatment, spotted) around Los Angeles.
Their names start with "Demo:" and their photos are placeholders.
Delete them from each case's Edit page when you're done, or remove .wrangler/state to start over.
`);
