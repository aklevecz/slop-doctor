// One-time local setup: `npm run setup`.
// Creates .dev.vars if it's missing and brings the local database up to date.
// Safe to run again at any time; it never touches Cloudflare or existing data.

import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));

const [major, minor] = process.versions.node.split('.').map(Number);
if (major < 22 || (major === 22 && minor < 17)) {
	console.error(`Slop Doctor needs Node 22.17 or newer; this is ${process.versions.node}.`);
	process.exit(1);
}

const vars = `${root}.dev.vars`;
if (existsSync(vars)) {
	console.log('.dev.vars already exists, leaving it alone.');
} else {
	copyFileSync(`${root}.dev.vars.example`, vars);
	console.log('Created .dev.vars from .dev.vars.example.');
}
const key = (readFileSync(vars, 'utf8').match(/^ADMIN_KEY=(.+)$/m) ?? [])[1]?.trim();

console.log('Applying local database migrations…');
const migrate = spawnSync(
	'npx',
	['wrangler', 'd1', 'migrations', 'apply', 'slop_doctor', '--local'],
	{ cwd: root, stdio: 'inherit', shell: process.platform === 'win32' }
);
if (migrate.status !== 0) process.exit(migrate.status ?? 1);

console.log(`
Ready.

  npm run dev      start the app, then open the URL it prints
  npm run seed     optional: add three demo cases so the map isn't empty

Sign in with the admin key${key ? `: ${key}` : ' from .dev.vars'}
(change ADMIN_KEY in .dev.vars to use a different one)
`);
