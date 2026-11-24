import { error, fail, redirect } from '@sveltejs/kit';
import {
	bindings,
	deleteImages,
	getCase,
	listAttempts,
	putImage,
	readAttemptForm,
	readImage,
	syncStatus
} from '#lib/server/cases.js';

/**
 * The attempt named in the URL, with its place in the case's log.
 * @param {D1Database} db
 * @param {{ id: string, attempt: string }} params
 */
async function find(db, params) {
	const c = await getCase(db, params.id);
	const attempts = await listAttempts(db, c.id);
	const index = attempts.findIndex((a) => String(a.id) === params.attempt);
	if (index < 0) error(404, 'No such attempt');
	return { c, attempt: attempts[index], number: index + 1 };
}

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, locals, url }) {
	if (!locals.admin) redirect(303, `/login?next=${encodeURIComponent(url.pathname)}`);
	return find(bindings().DB, params);
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: async ({ request, params, locals }) => {
		if (!locals.admin) return fail(401, { errors: { form: 'Sign in again to save.' } });
		const env = bindings();
		const { c, attempt } = await find(env.DB, params);
		const fd = await request.formData();
		const { values, errors } = readAttemptForm(fd);

		const image = await readImage(fd.get('image'));
		if (image && 'error' in image) errors.image = image.error;
		if (!image && !attempt.image_key && !values.notes) {
			errors.form = 'Add a result image or some notes.';
		}
		if (Object.keys(errors).length) return fail(400, { errors, values });

		/** @type {string | null} */
		let added = null;
		try {
			if (image && !('error' in image)) {
				added = await putImage(env.IMAGES, c.id, 'attempt', image);
			}
			await env.DB.prepare(
				`UPDATE attempts SET attempted_on = ?, worked = ?, notes = ?, image_key = ? WHERE id = ?`
			)
				.bind(
					values.attempted_on,
					values.worked,
					values.notes,
					added ?? attempt.image_key,
					attempt.id
				)
				.run();
			await syncStatus(env.DB, c.id);
		} catch (err) {
			// The record still points at the old image, so remove the new one.
			console.error('Saving the attempt failed', err);
			await deleteImages(env.IMAGES, [added]).catch(() => {});
			return fail(500, { errors: { form: 'The attempt couldn’t be saved. Try again.' }, values });
		}
		// Only drop the old image once the record points at the new one.
		if (added) await deleteImages(env.IMAGES, [attempt.image_key]);

		redirect(303, `/case/${c.id}`);
	}
};
