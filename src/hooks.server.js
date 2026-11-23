import { isAdmin } from '#lib/server/auth.js';

/** @type {import('@sveltejs/kit/hooks').Handle} */
export async function handle({ event, resolve }) {
	event.locals.admin = await isAdmin(event);
	return resolve(event);
}
