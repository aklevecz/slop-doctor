import { bindings, getCase } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, url }) {
	const env = bindings();
	// The origin lets the page build absolute URLs for link previews.
	return { c: await getCase(env.DB, params.id), origin: url.origin };
}
