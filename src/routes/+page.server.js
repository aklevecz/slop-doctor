import { bindings, listCases } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load() {
	const env = bindings();
	return { cases: await listCases(env.DB) };
}
