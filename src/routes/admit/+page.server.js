import { fail, redirect } from '@sveltejs/kit';
import { bindings, createCase, readCaseForm, readImage } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export function load({ locals }) {
	if (!locals.admin) redirect(303, '/login?next=/admit');
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: async ({ request, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to save.' } });
		const env = bindings();
		const fd = await request.formData();
		const { values, errors } = readCaseForm(fd);

		const before = await readImage(fd.get('before'));
		if (!before) errors.before = 'Add a photo of the slop.';
		else if ('error' in before) errors.before = before.error;

		if (Object.keys(errors).length || !before || 'error' in before) {
			return fail(400, { errors, values });
		}

		const id = await createCase(env, values, before);
		if (id === null) {
			return fail(500, { errors: { form: 'The photo couldn’t be saved. Try again.' }, values });
		}

		redirect(303, `/case/${id}`);
	}
};
