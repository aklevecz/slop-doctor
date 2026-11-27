import { fail, redirect } from '@sveltejs/kit';
import { addAttempt, bindings, getCase, readAttemptForm, readImage } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, locals }) {
	if (!locals.admin) redirect(303, `/login?next=/case/${encodeURIComponent(params.id)}/attempt`);
	const env = bindings();
	return { c: await getCase(env.DB, params.id) };
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: async ({ request, params, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to save.' } });
		const env = bindings();
		const c = await getCase(env.DB, params.id);
		const fd = await request.formData();
		const { values, errors } = readAttemptForm(fd);

		const image = await readImage(fd.get('image'));
		if (image && 'error' in image) errors.image = image.error;
		if (!image && !values.notes) errors.form = 'Add a result image or some notes.';
		if (Object.keys(errors).length) return fail(400, { errors, values });

		const saved = await addAttempt(env, c, values, image && !('error' in image) ? image : null);
		if (saved === null) {
			return fail(500, { errors: { form: 'The attempt couldn’t be saved. Try again.' }, values });
		}

		redirect(303, `/case/${c.id}`);
	}
};
