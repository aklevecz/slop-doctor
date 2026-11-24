// Helpers for the XML the app serves (the feed and the sitemap).

/**
 * Makes text safe to put inside an XML element or attribute: escapes markup and drops the
 * control characters XML 1.0 forbids.
 * @param {unknown} value
 */
export function xml(value) {
	return String(value ?? '')
		.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]/g, '')
		.replace(/&/g, '&amp;')
		.replace(/</g, '&lt;')
		.replace(/>/g, '&gt;')
		.replace(/"/g, '&quot;')
		.replace(/'/g, '&apos;');
}

/** A timestamp in the form feeds and sitemaps expect. @param {number} ms */
export function isoTime(ms) {
	return new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');
}

/**
 * @param {string} body
 * @param {string} type
 */
export function xmlResponse(body, type) {
	return new Response(`<?xml version="1.0" encoding="UTF-8"?>\n${body}`, {
		headers: {
			'content-type': `${type}; charset=utf-8`,
			// Short enough that a deleted case drops out quickly.
			'cache-control': 'public, max-age=300'
		}
	});
}
