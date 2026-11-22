import { redirect } from '@sveltejs/kit';
import { signOut } from '$lib/server/auth.js';

export function load() {
	redirect(303, '/');
}

/** @type {import('./$types').Actions} */
export const actions = {
	default: (event) => {
		signOut(event);
		redirect(303, '/');
	}
};
