import { bindings, listCases } from '#lib/server/cases.js';
import { isoTime, xml, xmlResponse } from '#lib/server/xml.js';

/** The map and every case page, for search engines. */
/** @type {import('./$types').RequestHandler} */
export async function GET({ url }) {
	const env = bindings();
	const cases = await listCases(env.DB);
	const newest = cases.length ? Math.max(...cases.map((c) => c.updated_at)) : Date.now();

	const pages = [
		{ loc: `${url.origin}/`, lastmod: newest },
		...cases.map((c) => ({ loc: `${url.origin}/case/${c.id}`, lastmod: c.updated_at }))
	];
	return xmlResponse(
		`<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${pages
	.map((p) => `	<url><loc>${xml(p.loc)}</loc><lastmod>${isoTime(p.lastmod)}</lastmod></url>`)
	.join('\n')}
</urlset>
`,
		'application/xml'
	);
}
