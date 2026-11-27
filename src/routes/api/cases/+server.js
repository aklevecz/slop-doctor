import {
	caseFile,
	caseJson,
	endpoint,
	fields,
	firstError,
	problem,
	readBody,
	readPhoto,
	reply,
	unauthorized
} from '#lib/server/api.js';
import { bindings, createCase, getCase, listCases, readCaseForm } from '#lib/server/cases.js';

/**
 * Every case, newest sighting first.
 * @type {import('./$types').RequestHandler}
 */
export const GET = endpoint(async () => {
	const env = bindings();
	return reply({ cases: (await listCases(env.DB)).map(caseJson) });
});

/**
 * Opens a case: the case fields plus `before`, the photo as base64.
 * @type {import('./$types').RequestHandler}
 */
export const POST = endpoint(async ({ request }) => {
	const denied = await unauthorized(request);
	if (denied) return denied;
	const env = bindings();
	const read = await readBody(request);
	if ('failure' in read) return read.failure;

	const { values, errors } = readCaseForm(fields(read.body));
	const before = await readPhoto(read.body.before);
	if (!before) errors.before = 'Add a photo of the slop.';
	else if ('error' in before) errors.before = before.error;
	if (Object.keys(errors).length || !before || 'error' in before) {
		return problem(400, firstError(errors), errors);
	}

	const id = await createCase(env, values, before);
	if (id === null) return problem(500, 'The photo couldn’t be saved. Try again.');
	return reply(caseFile(await getCase(env.DB, String(id)), []), 201);
});
