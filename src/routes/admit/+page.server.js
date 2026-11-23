import { fail, redirect } from '@sveltejs/kit';
import { bindings, putImage, readCaseForm, readImage } from '#lib/server/cases.js';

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

		const now = Date.now();
		const row = await env.DB.prepare(
			`INSERT INTO cases (title, place, lat, lng, kind, status, spotted_on, diagnosis, created_at, updated_at)
			 VALUES (?, ?, ?, ?, ?, 'spotted', ?, ?, ?, ?) RETURNING id`
		)
			.bind(
				values.title,
				values.place,
				values.lat,
				values.lng,
				values.kind,
				values.spotted_on,
				values.diagnosis,
				now,
				now
			)
			.first();
		const id = Number(row?.id);

		try {
			const key = await putImage(env.IMAGES, id, 'before', before);
			await env.DB.prepare(`UPDATE cases SET before_key = ? WHERE id = ?`).bind(key, id).run();
		} catch (err) {
			// Don't leave a case on the map with no photo behind it.
			console.error('Photo upload failed', err);
			await env.DB.prepare(`DELETE FROM cases WHERE id = ?`).bind(id).run();
			return fail(500, { errors: { form: 'The photo couldn’t be saved. Try again.' }, values });
		}

		redirect(303, `/case/${id}`);
	}
};
