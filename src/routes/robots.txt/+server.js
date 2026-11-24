/** Points crawlers at the sitemap and away from the pages that only redirect to sign-in. */
/** @type {import('./$types').RequestHandler} */
export function GET({ url }) {
	const body = `User-agent: *
Disallow: /login
Disallow: /admit
Disallow: /case/*/edit
Disallow: /case/*/attempt

Sitemap: ${url.origin}/sitemap.xml
`;
	return new Response(body, {
		headers: {
			'content-type': 'text/plain; charset=utf-8',
			'cache-control': 'public, max-age=3600'
		}
	});
}
