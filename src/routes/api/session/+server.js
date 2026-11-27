import { checkKey, hasBearer } from '#lib/server/auth.js';
import { endpoint, problem, readBody, reply } from '#lib/server/api.js';

/**
 * Whether the request's bearer token is still good (it stops working when ADMIN_KEY changes).
 * @type {import('./$types').RequestHandler}
 */
export const GET = endpoint(async ({ request }) => reply({ admin: await hasBearer(request) }));

/**
 * Exchanges the admin key for a bearer token: `{ key }` → `{ token }`.
 * @type {import('./$types').RequestHandler}
 */
export const POST = endpoint(async (event) => {
	const read = await readBody(event.request);
	if ('failure' in read) return read.failure;
	const key = typeof read.body.key === 'string' ? read.body.key : '';
	const result = await checkKey(event, key);
	if (result.ok) return reply({ token: result.token });
	if (result.locked) {
		const wait = `${result.minutes} minute${result.minutes === 1 ? '' : 's'}`;
		return problem(429, `Too many wrong keys. Try again in ${wait}.`);
	}
	return problem(401, 'That key didn’t match.');
});
