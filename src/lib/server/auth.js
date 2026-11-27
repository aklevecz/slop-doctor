// Single-owner auth: one ADMIN_KEY secret, exchanged on /login for a session cookie, or on
// POST /api/session for a bearer token (the iOS app). Both hold a hash derived from the key,
// never the key itself.

import { env } from 'cloudflare:workers';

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

function adminKey() {
	const key = env.ADMIN_KEY;
	return typeof key === 'string' && key.length > 0 ? key : null;
}

export function adminConfigured() {
	return adminKey() !== null;
}

/** @param {import('@sveltejs/kit').RequestEvent} event */
export async function isAdmin(event) {
	const key = adminKey();
	const cookie = event.cookies.get(COOKIE);
	if (!key || !cookie) return false;
	return same(cookie, await sessionToken(key));
}

// Guessing is slowed down per client: after MAX_FAILURES wrong keys inside WINDOW, further
// tries from that address are refused until the oldest one ages out. There is deliberately no
// limit across all addresses, since that would let anyone lock the owner out.
const MAX_FAILURES = 5;
const WINDOW = 15 * 60 * 1000;

/** A stable, non-reversible stand-in for the client's address. @param {import('@sveltejs/kit').RequestEvent} event @param {string} key */
async function clientHash(event, key) {
	let address = 'unknown';
	try {
		address = event.getClientAddress() || 'unknown';
	} catch {
		// no address available (some local setups)
	}
	return sessionToken(`client:${key}:${address}`);
}

/**
 * Checks a key against ADMIN_KEY, refusing repeated wrong guesses from one client.
 * On a match returns the session token: the value of the web session cookie and of the
 * API's bearer token. It changes whenever ADMIN_KEY does, which signs everyone out.
 * @param {import('@sveltejs/kit').RequestEvent} event
 * @param {string} attempt
 * @returns {Promise<{ ok: true, token: string } | { ok: false, locked: boolean, minutes: number }>}
 */
export async function checkKey(event, attempt) {
	const key = adminKey();
	if (!key) return { ok: false, locked: false, minutes: 0 };

	const who = await clientHash(event, key);
	const now = Date.now();
	const recent = await env.DB.prepare(
		`SELECT COUNT(*) AS n, MIN(at) AS oldest FROM login_failures WHERE who = ? AND at > ?`
	)
		.bind(who, now - WINDOW)
		.first();
	const failures = Number(recent?.n ?? 0);
	if (failures >= MAX_FAILURES) {
		// Refused without looking at the key, so a locked-out guesser learns nothing.
		const wait = Number(recent?.oldest ?? now) + WINDOW - now;
		return { ok: false, locked: true, minutes: Math.max(1, Math.ceil(wait / 60000)) };
	}

	// Compare hashes so the check doesn't leak the key's length.
	const [expected, given] = await Promise.all([sessionToken(key), sessionToken(attempt)]);
	if (!same(expected, given)) {
		await env.DB.batch([
			env.DB.prepare(`DELETE FROM login_failures WHERE at <= ?`).bind(now - WINDOW),
			env.DB.prepare(`INSERT INTO login_failures (who, at) VALUES (?, ?)`).bind(who, now)
		]);
		return { ok: false, locked: failures + 1 >= MAX_FAILURES, minutes: WINDOW / 60000 };
	}

	await env.DB.prepare(`DELETE FROM login_failures WHERE who = ?`).bind(who).run();
	return { ok: true, token: expected };
}

/**
 * Checks the typed key and, if it matches, starts a session.
 * @param {import('@sveltejs/kit').RequestEvent} event
 * @param {string} attempt
 * @returns {Promise<{ ok: true } | { ok: false, locked: boolean, minutes: number }>}
 */
export async function signIn(event, attempt) {
	const result = await checkKey(event, attempt);
	if (!result.ok) return result;
	event.cookies.set(COOKIE, result.token, {
		path: '/',
		httpOnly: true,
		sameSite: 'lax',
		maxAge: MAX_AGE
	});
	return { ok: true };
}

/**
 * True when the request carries `Authorization: Bearer <token>` with the current session
 * token. The API uses only this, never the cookie, so a browser can't be tricked into
 * making API changes with the owner's session.
 * @param {Request} request
 */
export async function hasBearer(request) {
	const key = adminKey();
	const match = /^Bearer ([0-9a-f]{64})$/.exec(request.headers.get('authorization') ?? '');
	if (!key || !match) return false;
	return same(match[1], await sessionToken(key));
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
