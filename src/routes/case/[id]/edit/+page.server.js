import { fail, redirect } from '@sveltejs/kit';
import {
	bindings,
	deleteCase,
	getCase,
	readCaseForm,
	readImage,
	updateCase
} from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, locals }) {
	if (!locals.admin) redirect(303, `/login?next=/case/${encodeURIComponent(params.id)}/edit`);
	const env = bindings();
	return { c: await getCase(env.DB, params.id) };
}

/** @type {import('./$types').Actions} */
export const actions = {
	save: async ({ request, params, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to save.' } });
		const env = bindings();
		const existing = await getCase(env.DB, params.id);
		const fd = await request.formData();
		const { values, errors } = readCaseForm(fd);

		const before = await readImage(fd.get('before'));
		if (before && 'error' in before) errors.before = before.error;
		if (Object.keys(errors).length) return fail(400, { errors, values });

		const saved = await updateCase(
			env,
			existing,
			values,
			before && !('error' in before) ? before : null
		);
		if (!saved) {
			return fail(500, { errors: { form: 'The case couldn’t be saved. Try again.' }, values });
		}

		redirect(303, `/case/${existing.id}`);
	},

	delete: async ({ params, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to delete.' } });
		const env = bindings();
		const existing = await getCase(env.DB, params.id);
		await deleteCase(env, existing);
		redirect(303, '/');
	}
};
