/** @type {import('./$types').LayoutServerLoad} */
export function load({ locals }) {
	return { admin: locals.admin };
}
