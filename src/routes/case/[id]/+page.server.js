import { bindings, getCase } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params }) {
	const env = bindings();
	return { c: await getCase(env.DB, params.id) };
}
