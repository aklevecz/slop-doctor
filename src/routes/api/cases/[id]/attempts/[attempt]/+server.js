import { error } from '@sveltejs/kit';
import {
	caseFile,
	endpoint,
	fields,
	firstError,
	problem,
	readBody,
	readPhoto,
	reply,
	unauthorized
} from '#lib/server/api.js';
import {
	bindings,
	getCase,
	listAttempts,
	readAttemptForm,
	removeAttempt,
	updateAttempt
} from '#lib/server/cases.js';

/**
 * The case and the attempt named in the URL.
 * @param {D1Database} db
 * @param {{ id: string, attempt: string }} params
 */
async function find(db, params) {
	const c = await getCase(db, params.id);
	const attempt = (await listAttempts(db, c.id)).find((a) => String(a.id) === params.attempt);
	if (!attempt) error(404, 'No such attempt');
	return { c, attempt };
}

/**
 * Saves an attempt's fields; `image` (base64) replaces its image when present.
 * @type {import('./$types').RequestHandler}
 */
export const PUT = endpoint(async ({ request, params }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	const { c, attempt } = await find(env.DB, params);
	const read = await readBody(request);
	if ('failure' in read) return read.failure;

	const { values, errors } = readAttemptForm(fields(read.body));
	const image = await readPhoto(read.body.image);
	if (image && 'error' in image) errors.image = image.error;
	if (!image && !attempt.image_key && !values.notes) {
		errors.form = 'Add a result image or some notes.';
	}
	if (Object.keys(errors).length) return problem(400, firstError(errors), errors);

	const saved = await updateAttempt(
		env,
		c,
		attempt,
		values,
		image && !('error' in image) ? image : null
	);
	if (!saved) return problem(500, 'The attempt couldn’t be saved. Try again.');
	const fresh = await getCase(env.DB, params.id);
	return reply(caseFile(fresh, await listAttempts(env.DB, fresh.id)));
});

/**
 * Removes an attempt and its image.
 * @type {import('./$types').RequestHandler}
 */
export const DELETE = endpoint(async ({ request, params }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	const { c, attempt } = await find(env.DB, params);
	await removeAttempt(env, c, attempt);
	const fresh = await getCase(env.DB, params.id);
	return reply(caseFile(fresh, await listAttempts(env.DB, fresh.id)));
});
