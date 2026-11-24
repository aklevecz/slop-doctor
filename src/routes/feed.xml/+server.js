import { caseNo, imageUrl, kindLabel, statusLabel, summarise } from '#lib/meta.js';
import { bindings, listCases } from '#lib/server/cases.js';
import { isoTime, xml, xmlResponse } from '#lib/server/xml.js';

const FEED_SIZE = 50;

/** An Atom feed of the most recently changed cases. */
/** @type {import('./$types').RequestHandler} */
export async function GET({ url }) {
	const env = bindings();
	const cases = (await listCases(env.DB))
		.sort((a, b) => b.updated_at - a.updated_at)
		.slice(0, FEED_SIZE);
	const origin = url.origin;

	const entries = cases.map((c) => {
		const link = `${origin}/case/${c.id}`;
		const photo = imageUrl(c.before_key);
		const facts = [statusLabel(c.status), kindLabel(c.kind), c.place].filter(Boolean).join(' · ');
		const summary = [facts, summarise(c.diagnosis, 400)].filter(Boolean).join('. ');
		return `	<entry>
		<id>${xml(link)}</id>
		<title>${xml(`${caseNo(c.id)} ${c.title}`)}</title>
		<link rel="alternate" type="text/html" href="${xml(link)}" />${
			photo ? `\n\t\t<link rel="enclosure" href="${xml(origin + photo)}" />` : ''
		}
		<published>${isoTime(c.created_at)}</published>
		<updated>${isoTime(c.updated_at)}</updated>
		<category term="${xml(c.status)}" label="${xml(statusLabel(c.status))}" />
		<summary>${xml(summary)}</summary>
	</entry>`;
	});

	const updated = cases.length ? Math.max(...cases.map((c) => c.updated_at)) : Date.now();
	return xmlResponse(
		`<feed xmlns="http://www.w3.org/2005/Atom">
	<id>${xml(origin)}/</id>
	<title>Slop Doctor</title>
	<subtitle>Slop spotted in the real world, diagnosed, treated and documented.</subtitle>
	<link rel="self" type="application/atom+xml" href="${xml(origin)}/feed.xml" />
	<link rel="alternate" type="text/html" href="${xml(origin)}/" />
	<updated>${isoTime(updated)}</updated>
	<author><name>Slop Doctor</name></author>
${entries.join('\n')}
</feed>
`,
		'application/atom+xml'
	);
}
