import { fail, redirect } from '@sveltejs/kit';
import { adminConfigured, safeNext, signIn } from '#lib/server/auth.js';

/** @type {import('./$types').PageServerLoad} */
export function load({ locals, url }) {
	const next = safeNext(url.searchParams.get('next'));
	if (locals.admin) redirect(303, next);
	return { next, configured: adminConfigured() };
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: async (event) => {
		const fd = await event.request.formData();
		const result = await signIn(event, String(fd.get('key') ?? ''));
		if (!result.ok) {
			const wait = `${result.minutes} minute${result.minutes === 1 ? '' : 's'}`;
			return result.locked
				? fail(429, { error: `Too many wrong keys. Try again in ${wait}.` })
				: fail(401, { error: 'That key didn’t match.' });
		}
		redirect(303, safeNext(String(fd.get('next') ?? '')));
	}
};
