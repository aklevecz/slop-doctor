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
	deleteCase,
	getCase,
	listAttempts,
	readCaseForm,
	updateCase
} from '#lib/server/cases.js';

/**
 * A case with its treatment log.
 * @type {import('./$types').RequestHandler}
 */
export const GET = endpoint(async ({ params }) => {
	const env = bindings();
	const c = await getCase(env.DB, params.id);
	return reply(caseFile(c, await listAttempts(env.DB, c.id)));
});

/**
 * Saves all of a case's fields; `before` (base64) replaces the photo when present.
 * @type {import('./$types').RequestHandler}
 */
export const PUT = endpoint(async ({ request, params }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	const existing = await getCase(env.DB, params.id);
	const read = await readBody(request);
	if ('failure' in read) return read.failure;

	const { values, errors } = readCaseForm(fields(read.body));
	const before = await readPhoto(read.body.before);
	if (before && 'error' in before) errors.before = before.error;
	if (Object.keys(errors).length) return problem(400, firstError(errors), errors);

	const saved = await updateCase(
		env,
		existing,
		values,
		before && !('error' in before) ? before : null
	);
	if (!saved) return problem(500, 'The case couldn’t be saved. Try again.');
	const c = await getCase(env.DB, params.id);
	return reply(caseFile(c, await listAttempts(env.DB, c.id)));
});

/**
 * Deletes a case, its log and all its photos.
 * @type {import('./$types').RequestHandler}
 */
export const DELETE = endpoint(async ({ request, params }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	await deleteCase(env, await getCase(env.DB, params.id));
	return reply({ deleted: Number(params.id) });
});
