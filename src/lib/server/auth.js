// Single-owner auth: one ADMIN_KEY secret, exchanged on /login for a session cookie.
// The cookie holds a hash derived from the key, never the key itself.

const COOKIE = 'sd_session';
const MAX_AGE = 60 * 60 * 24 * 30;

/** @param {string} key */
async function sessionToken(key) {
	const bytes = new TextEncoder().encode(`slop-doctor:session:${key}`);
	const digest = await crypto.subtle.digest('SHA-256', bytes);
	return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Constant-time comparison. @param {string} a @param {string} b */
function same(a, b) {
	if (a.length !== b.length) return false;
	let diff = 0;
	for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
	return diff === 0;
}

/** @param {App.Platform | undefined} platform */
function adminKey(platform) {
	const key = platform?.env?.ADMIN_KEY;
	return typeof key === 'string' && key.length > 0 ? key : null;
}

/** @param {App.Platform | undefined} platform */
export function adminConfigured(platform) {
	return adminKey(platform) !== null;
}

/** @param {import('@sveltejs/kit').RequestEvent} event */
export async function isAdmin(event) {
	const key = adminKey(event.platform);
	const cookie = event.cookies.get(COOKIE);
	if (!key || !cookie) return false;
	return same(cookie, await sessionToken(key));
}

/**
 * Checks the typed key and, if it matches, starts a session.
 * @param {import('@sveltejs/kit').RequestEvent} event
 * @param {string} attempt
 */
export async function signIn(event, attempt) {
	const key = adminKey(event.platform);
	if (!key) return false;
	// Compare hashes so the check doesn't leak the key's length.
	const [expected, given] = await Promise.all([sessionToken(key), sessionToken(attempt)]);
	if (!same(expected, given)) return false;
	event.cookies.set(COOKIE, expected, {
		path: '/',
		httpOnly: true,
		sameSite: 'lax',
		maxAge: MAX_AGE
	});
	return true;
}

/** @param {import('@sveltejs/kit').RequestEvent} event */
export function signOut(event) {
	event.cookies.delete(COOKIE, { path: '/' });
}

/** Only follow redirects back into this app. @param {string | null | undefined} next */
export function safeNext(next) {
	return next && next.startsWith('/') && !next.startsWith('//') && !next.includes('\\')
		? next
		: '/';
}
