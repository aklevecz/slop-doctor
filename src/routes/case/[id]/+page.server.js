import { bindings, getCase } from '$lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, platform }) {
	const env = bindings(platform);
	return { c: await getCase(env.DB, params.id) };
}
