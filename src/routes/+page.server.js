import { bindings, listCases } from '$lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ platform }) {
	const env = bindings(platform);
	return { cases: await listCases(env.DB) };
}
