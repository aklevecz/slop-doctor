import { fail, redirect } from '@sveltejs/kit';
import {
	bindings,
	deleteImages,
	getCase,
	putImage,
	readCaseForm,
	readImage
} from '$lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, locals, platform }) {
	if (!locals.admin) redirect(303, `/login?next=/case/${encodeURIComponent(params.id)}/edit`);
	const env = bindings(platform);
	return { c: await getCase(env.DB, params.id) };
}

/** @type {import('./$types').Actions} */
export const actions = {
	save: async ({ request, params, locals, platform }) => {
		if (!locals.admin) return fail(401, { errors: { title: 'Sign in again to save.' } });
		const env = bindings(platform);
		const existing = await getCase(env.DB, params.id);
		const fd = await request.formData();
		const { values, errors } = readCaseForm(fd);

		const before = await readImage(fd.get('before'));
		const after = await readImage(fd.get('after'));
		if (before && 'error' in before) errors.before = before.error;
		if (after && 'error' in after) errors.after = after.error;
		if (Object.keys(errors).length) return fail(400, { errors, values });

		let before_key = existing.before_key;
		let after_key = existing.after_key;
		/** @type {(string | null)[]} */
		const replaced = [];
		if (before && !('error' in before)) {
			replaced.push(before_key);
			before_key = await putImage(env.IMAGES, existing.id, 'before', before);
		}
		if (after && !('error' in after)) {
			replaced.push(after_key);
			after_key = await putImage(env.IMAGES, existing.id, 'after', after);
		}

		await env.DB.prepare(
			`UPDATE cases SET title = ?, place = ?, lat = ?, lng = ?, kind = ?, status = ?, spotted_on = ?,
			 treated_on = ?, diagnosis = ?, treatment = ?, before_key = ?, after_key = ?, updated_at = ?
			 WHERE id = ?`
		)
			.bind(
				values.title,
				values.place,
				values.lat,
				values.lng,
				values.kind,
				values.status,
				values.spotted_on,
				values.treated_on,
				values.diagnosis,
				values.treatment,
				before_key,
				after_key,
				Date.now(),
				existing.id
			)
			.run();
		// Only drop the old photos once the record points at the new ones.
		await deleteImages(env.IMAGES, replaced);

		redirect(303, `/case/${existing.id}`);
	},

	delete: async ({ params, locals, platform }) => {
		if (!locals.admin) return fail(401, { errors: { title: 'Sign in again to delete.' } });
		const env = bindings(platform);
		const existing = await getCase(env.DB, params.id);
		await env.DB.prepare(`DELETE FROM cases WHERE id = ?`).bind(existing.id).run();
		await deleteImages(env.IMAGES, [existing.before_key, existing.after_key]);
		redirect(303, '/');
	}
};
