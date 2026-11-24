import { error } from '@sveltejs/kit';
import { bindings } from '#lib/server/cases.js';

/**
 * Serves case photos out of R2. Keys are unique per upload, so browsers can keep them forever.
 * `private` keeps them out of Cloudflare's shared cache, which would otherwise go on serving
 * a photo after its case was deleted.
 */
/** @type {import('./$types').RequestHandler} */
export async function GET({ params, request }) {
	const env = bindings();
	if (!/^cases\/\d+\/(before|after|attempt)-[\w-]+\.(jpg|png|webp)$/.test(params.key)) {
		error(404, 'Not found');
	}
	const object = await env.IMAGES.get(params.key);
	if (!object) error(404, 'Not found');

	const headers = new Headers({
		'content-type': object.httpMetadata?.contentType ?? 'application/octet-stream',
		'cache-control': 'private, max-age=31536000, immutable',
		'x-content-type-options': 'nosniff',
		etag: object.httpEtag
	});
	if (request.headers.get('if-none-match') === object.httpEtag) {
		return new Response(null, { status: 304, headers });
	}
	return new Response(/** @type {BodyInit} */ (object.body), { headers });
}
