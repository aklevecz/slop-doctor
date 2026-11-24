import { fail, redirect } from '@sveltejs/kit';
import {
	bindings,
	deleteImages,
	getCase,
	listAttempts,
	putImage,
	readCaseForm,
	readImage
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

		let before_key = existing.before_key;
		/** @type {string | null} */
		let added = null;
		try {
			if (before && !('error' in before)) {
				added = before_key = await putImage(env.IMAGES, existing.id, 'before', before);
			}
			await env.DB.prepare(
				`UPDATE cases SET title = ?, place = ?, lat = ?, lng = ?, kind = ?, spotted_on = ?,
				 diagnosis = ?, before_key = ?, updated_at = ? WHERE id = ?`
			)
				.bind(
					values.title,
					values.place,
					values.lat,
					values.lng,
					values.kind,
					values.spotted_on,
					values.diagnosis,
					before_key,
					Date.now(),
					existing.id
				)
				.run();
		} catch (err) {
			// The record still points at the old photo, so remove the new one.
			console.error('Saving the case failed', err);
			await deleteImages(env.IMAGES, [added]).catch(() => {});
			return fail(500, { errors: { form: 'The case couldn’t be saved. Try again.' }, values });
		}
		// Only drop the old photo once the record points at the new one.
		if (added) await deleteImages(env.IMAGES, [existing.before_key]);

		redirect(303, `/case/${existing.id}`);
	},

	delete: async ({ params, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to delete.' } });
		const env = bindings();
		const existing = await getCase(env.DB, params.id);
		const attempts = await listAttempts(env.DB, existing.id);
		await env.DB.batch([
			env.DB.prepare(`DELETE FROM attempts WHERE case_id = ?`).bind(existing.id),
			env.DB.prepare(`DELETE FROM cases WHERE id = ?`).bind(existing.id)
		]);
		await deleteImages(env.IMAGES, [existing.before_key, ...attempts.map((a) => a.image_key)]);
		redirect(303, '/');
	}
};
