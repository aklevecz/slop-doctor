import { isAdmin } from '$lib/server/auth.js';

/** @type {import('@sveltejs/kit').Handle} */
export async function handle({ event, resolve }) {
	event.locals.admin = await isAdmin(event);
	return resolve(event);
}
