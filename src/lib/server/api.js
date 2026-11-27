// Helpers for the JSON API under /api, used by the iOS app.
//
// Requests that change anything send `Authorization: Bearer <token>` (the token comes from
// POST /api/session) and `Content-Type: application/json`, a DELETE with no body included:
// SvelteKit refuses changing requests that carry no Origin header and no Content-Type, or a
// form Content-Type, as cross-site form posts. Photos travel
// inside the JSON as base64. Responses are JSON; failures are `{ error, errors? }`, where
// `errors` maps a field name to a message.

import { isHttpError, isRedirect, json } from '@sveltejs/kit';
import { imageUrl } from '#lib/meta.js';
import { hasBearer } from './auth.js';
import { readImage } from './cases.js';

/** Base64 makes a 10 MB photo about 13.4 MB; leave room for the other fields. */
const MAX_BODY_BYTES = 14 * 1024 * 1024;

/** @typedef {import('#lib/meta.js').Case} Case */
/** @typedef {import('#lib/meta.js').Attempt} Attempt */

/** @param {unknown} body @param {number} [status] */
export function reply(body, status = 200) {
	return json(body, { status, headers: { 'cache-control': 'no-store' } });
}

/** @param {number} status @param {string} message @param {Record<string, string>} [errors] */
export function problem(status, message, errors) {
	return reply(errors ? { error: message, errors } : { error: message }, status);
}

/**
 * Wraps an endpoint so thrown SvelteKit errors (such as getCase's 404) and crashes come back
 * as JSON rather than an HTML page.
 * @template {import('@sveltejs/kit').RequestEvent} E
 * @param {(event: E) => Promise<Response>} handler
 * @returns {(event: E) => Promise<Response>}
 */
export function endpoint(handler) {
	return async (event) => {
		try {
			return await handler(event);
		} catch (err) {
			if (isHttpError(err)) return problem(err.status, err.body.message);
			if (isRedirect(err)) throw err;
			console.error('API request failed', err);
			return problem(500, 'Something went wrong. Try again.');
		}
	};
}

/** A 401 reply unless the request carries the owner's bearer token. @param {Request} request */
export async function unauthorized(request) {
	return (await hasBearer(request)) ? null : problem(401, 'Sign in again.');
}

/**
 * Reads a JSON object body, or returns the reply explaining why it can't.
 * @param {Request} request
 * @returns {Promise<{ body: Record<string, unknown> } | { failure: Response }>}
 */
export async function readBody(request) {
	const type = request.headers.get('content-type') ?? '';
	if (!/^application\/json\b/i.test(type)) {
		return { failure: problem(415, 'Send JSON with Content-Type: application/json.') };
	}
	if (Number(request.headers.get('content-length') ?? 0) > MAX_BODY_BYTES) {
		return { failure: problem(413, 'That request is too large.') };
	}
	// Count bytes as they arrive and stop early, so a huge body (or one sent without a
	// Content-Length) is never held in memory whole.
	/** @type {Uint8Array[]} */
	const chunks = [];
	let size = 0;
	if (request.body) {
		const reader = request.body.getReader();
		for (;;) {
			const { done, value } = await reader.read();
			if (done) break;
			size += value.byteLength;
			if (size > MAX_BODY_BYTES) {
				await reader.cancel().catch(() => {});
				return { failure: problem(413, 'That request is too large.') };
			}
			chunks.push(value);
		}
	}
	const bytes = new Uint8Array(size);
	let offset = 0;
	for (const chunk of chunks) {
		bytes.set(chunk, offset);
		offset += chunk.byteLength;
	}
	let text;
	try {
		text = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
	} catch {
		return { failure: problem(400, 'That isn’t valid UTF-8.') };
	}
	let body;
	try {
		body = JSON.parse(text);
	} catch {
		return { failure: problem(400, 'That isn’t valid JSON.') };
	}
	if (!body || typeof body !== 'object' || Array.isArray(body)) {
		return { failure: problem(400, 'Send a JSON object.') };
	}
	return { body: /** @type {Record<string, unknown>} */ (body) };
}

/**
 * Lets the form validators (which read FormData) read a JSON body: numbers become strings
 * and true/false become "1"/"0", as a form would send them.
 * @param {Record<string, unknown>} body
 */
export function fields(body) {
	return /** @type {FormData} */ (
		/** @type {unknown} */ ({
			get(/** @type {string} */ name) {
				const value = body[name];
				if (value === true) return '1';
				if (value === false) return '0';
				if (typeof value === 'string' || typeof value === 'number') return String(value);
				return null;
			}
		})
	);
}

/**
 * Decodes a base64 photo field and checks it like an uploaded file.
 * Missing, null or empty means no photo.
 * @param {unknown} value
 */
export async function readPhoto(value) {
	if (value === undefined || value === null || value === '') return null;
	if (typeof value !== 'string') return { error: 'Send the photo as a base64 string.' };
	const base64 = value.replace(/^data:[^,]*,/, '').replace(/\s+/g, '');
	if (!/^[A-Za-z0-9+/]*={0,2}$/.test(base64) || base64.length % 4 === 1) {
		return { error: 'The photo isn’t valid base64.' };
	}
	let binary;
	try {
		binary = atob(base64);
	} catch {
		return { error: 'The photo isn’t valid base64.' };
	}
	const bytes = new Uint8Array(binary.length);
	for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
	return readImage(new File([bytes], 'photo'));
}

/** @param {Case} c */
export function caseJson(c) {
	return {
		id: c.id,
		title: c.title,
		place: c.place,
		lat: c.lat,
		lng: c.lng,
		kind: c.kind,
		status: c.status,
		spotted_on: c.spotted_on,
		diagnosis: c.diagnosis,
		before_url: imageUrl(c.before_key),
		created_at: c.created_at,
		updated_at: c.updated_at
	};
}

/** @param {Attempt} a */
export function attemptJson(a) {
	return {
		id: a.id,
		case_id: a.case_id,
		attempted_on: a.attempted_on,
		worked: a.worked === 1,
		notes: a.notes,
		image_url: imageUrl(a.image_key),
		created_at: a.created_at
	};
}

/** @param {Case} c @param {Attempt[]} attempts */
export function caseFile(c, attempts) {
	return { case: caseJson(c), attempts: attempts.map(attemptJson) };
}

/** First validation message, for clients that show only one. @param {Record<string, string>} errors */
export function firstError(errors) {
	return Object.values(errors)[0] ?? 'Check the form.';
}
