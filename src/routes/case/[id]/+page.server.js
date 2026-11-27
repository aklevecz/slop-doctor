import { fail } from '@sveltejs/kit';
import { bindings, getCase, listAttempts, removeAttempt } from '#lib/server/cases.js';

/** @type {import('./$types').PageServerLoad} */
export async function load({ params, url }) {
	const env = bindings();
	const c = await getCase(env.DB, params.id);
	// The origin lets the page build absolute URLs for link previews.
	return { c, attempts: await listAttempts(env.DB, c.id), origin: url.origin };
}

/** @type {import('./$types').Actions} */
export const actions = {
	deleteAttempt: async ({ request, params, locals }) => {
		if (!locals.admin) return fail(401, { error: 'Sign in again to delete.' });
		const env = bindings();
		const c = await getCase(env.DB, params.id);
		const attemptId = Number((await request.formData()).get('attempt'));
		const attempt = (await listAttempts(env.DB, c.id)).find((a) => a.id === attemptId);
		if (!attempt) return fail(404, { error: 'That attempt is already gone.' });

		await removeAttempt(env, c, attempt);
		return { deleted: attempt.id };
	}
};
