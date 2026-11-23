import { env } from 'cloudflare:workers';
import { error } from '@sveltejs/kit';
import { KINDS, STATUSES } from '#lib/meta.js';

/** @typedef {import('#lib/meta.js').Case} Case */

const MAX_IMAGE_BYTES = 10 * 1024 * 1024;

/** True for a real calendar date written YYYY-MM-DD (so not 2026-02-31). @param {string} s */
function isDate(s) {
	if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return false;
	const d = new Date(`${s}T00:00:00Z`);
	return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
}

/**
 * The Worker bindings, or a clear 503 when the app is run without them.
 */
export function bindings() {
	if (!env.DB || !env.IMAGES) {
		error(503, 'Storage is not available. Check the D1 and R2 bindings in wrangler.jsonc.');
	}
	return env;
}

/** @param {D1Database} db @returns {Promise<Case[]>} */
export async function listCases(db) {
	const { results } = await db
		.prepare(`SELECT * FROM cases ORDER BY spotted_on DESC, id DESC`)
		.all();
	return /** @type {Case[]} */ (/** @type {unknown} */ (results));
}

/** @param {D1Database} db @param {string} idParam @returns {Promise<Case>} */
export async function getCase(db, idParam) {
	if (!/^[1-9]\d{0,8}$/.test(idParam)) error(404, 'No such case');
	const id = Number(idParam);
	const row = await db.prepare(`SELECT * FROM cases WHERE id = ?`).bind(id).first();
	if (!row) error(404, 'No such case');
	return /** @type {Case} */ (/** @type {unknown} */ (row));
}

/**
 * Reads and validates the text fields of the case form.
 * @param {FormData} fd
 */
export function readCaseForm(fd) {
	/** @type {Record<string, string>} */
	const errors = {};
	const str = (/** @type {string} */ name, /** @type {number} */ max) =>
		String(fd.get(name) ?? '')
			.trim()
			.slice(0, max);

	const title = str('title', 120);
	if (!title) errors.title = 'Give the case a name.';

	const latRaw = str('lat', 32);
	const lngRaw = str('lng', 32);
	const lat = Number(latRaw);
	const lng = Number(lngRaw);
	if (
		!latRaw ||
		!lngRaw ||
		!Number.isFinite(lat) ||
		!Number.isFinite(lng) ||
		Math.abs(lat) > 90 ||
		Math.abs(lng) > 180
	) {
		errors.location = 'Drop a pin on the map to say where it is.';
	}
	const located = !errors.location;

	const spotted_on = str('spotted_on', 10);
	if (!isDate(spotted_on)) errors.spotted_on = 'Pick the date it was spotted.';

	const treatedRaw = str('treated_on', 10);
	const treated_on = isDate(treatedRaw) ? treatedRaw : null;

	const kindRaw = str('kind', 32);
	const kind = KINDS.some((k) => k.id === kindRaw) ? kindRaw : 'other';

	const statusRaw = str('status', 32);
	const status = STATUSES.some((s) => s.id === statusRaw) ? statusRaw : 'spotted';

	const values = {
		title,
		place: str('place', 160),
		lat: located ? lat : null,
		lng: located ? lng : null,
		kind,
		status,
		spotted_on,
		treated_on,
		diagnosis: str('diagnosis', 5000),
		treatment: str('treatment', 5000)
	};
	return { values, errors };
}

/**
 * Validates an uploaded photo by its actual bytes, not the claimed type.
 * Returns null when no file was sent.
 * @param {FormDataEntryValue | null} entry
 * @returns {Promise<{ error: string } | { body: ArrayBuffer, type: string, ext: string } | null>}
 */
export async function readImage(entry) {
	if (!entry || typeof entry === 'string' || entry.size === 0) return null;
	if (entry.size > MAX_IMAGE_BYTES) return { error: 'That photo is over 10 MB.' };
	const body = await entry.arrayBuffer();
	const b = new Uint8Array(body.slice(0, 12));
	const ascii = (/** @type {number} */ from, /** @type {number} */ to) =>
		String.fromCharCode(...b.slice(from, to));
	if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) {
		return { body, type: 'image/jpeg', ext: 'jpg' };
	}
	if (b[0] === 0x89 && ascii(1, 4) === 'PNG') return { body, type: 'image/png', ext: 'png' };
	if (ascii(0, 4) === 'RIFF' && ascii(8, 12) === 'WEBP') {
		return { body, type: 'image/webp', ext: 'webp' };
	}
	return { error: 'Photos need to be JPEG, PNG or WebP.' };
}

/**
 * Stores a photo under a fresh key and returns the key.
 * @param {R2Bucket} bucket
 * @param {number} caseId
 * @param {'before' | 'after'} slot
 * @param {{ body: ArrayBuffer, type: string, ext: string }} image
 */
export async function putImage(bucket, caseId, slot, image) {
	const key = `cases/${caseId}/${slot}-${crypto.randomUUID().slice(0, 8)}.${image.ext}`;
	await bucket.put(key, image.body, { httpMetadata: { contentType: image.type } });
	return key;
}

/** @param {R2Bucket} bucket @param {(string | null | undefined)[]} keys */
export async function deleteImages(bucket, keys) {
	const present = /** @type {string[]} */ (keys.filter(Boolean));
	if (present.length) await bucket.delete(present);
}
