import { bindings, listCases } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ url }) {
	const env = bindings();
	// The origin lets the page build absolute URLs for link previews.
	return { cases: await listCases(env.DB), origin: url.origin };
}
