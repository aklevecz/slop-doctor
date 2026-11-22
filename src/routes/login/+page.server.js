import { fail, redirect } from '@sveltejs/kit';
import { adminConfigured, safeNext, signIn } from '$lib/server/auth.js';

/** @type {import('./$types').PageServerLoad} */
export function load({ locals, url, platform }) {
	const next = safeNext(url.searchParams.get('next'));
	if (locals.admin) redirect(303, next);
	return { next, configured: adminConfigured(platform) };
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: async (event) => {
		const fd = await event.request.formData();
		const ok = await signIn(event, String(fd.get('key') ?? ''));
		if (!ok) return fail(401, { error: 'That key didn’t match.' });
		redirect(303, safeNext(String(fd.get('next') ?? '')));
	}
};
