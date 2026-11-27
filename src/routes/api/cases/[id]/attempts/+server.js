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
import { addAttempt, bindings, getCase, listAttempts, readAttemptForm } from '#lib/server/cases.js';

/**
 * Logs a fix attempt: `attempted_on`, `worked`, `notes` and `image` (base64, optional).
 * @type {import('./$types').RequestHandler}
 */
export const POST = endpoint(async ({ request, params }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	const c = await getCase(env.DB, params.id);
	const read = await readBody(request);
	if ('failure' in read) return read.failure;

	const { values, errors } = readAttemptForm(fields(read.body));
	const image = await readPhoto(read.body.image);
	if (image && 'error' in image) errors.image = image.error;
	if (!image && !values.notes) errors.form = 'Add a result image or some notes.';
	if (Object.keys(errors).length) return problem(400, firstError(errors), errors);

	const id = await addAttempt(env, c, values, image && !('error' in image) ? image : null);
	if (id === null) return problem(500, 'The attempt couldn’t be saved. Try again.');
	const fresh = await getCase(env.DB, params.id);
	return reply(caseFile(fresh, await listAttempts(env.DB, fresh.id)), 201);
});
