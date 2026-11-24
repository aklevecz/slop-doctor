// Unit tests for the XML helpers behind the feed and sitemap.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { isoTime, xml } from '../src/lib/server/xml.js';

test('xml escapes markup and quotes', () => {
	assert.equal(
		xml(`<b>"Tom" & 'Jerry'</b>`),
		'&lt;b&gt;&quot;Tom&quot; &amp; &apos;Jerry&apos;&lt;/b&gt;'
	);
});

test('xml drops control characters that XML forbids but keeps tabs and newlines', () => {
	assert.equal(xml('a\u0000b\u0008c\u001Fd'), 'abcd');
	assert.equal(xml('line one\n\tline two'), 'line one\n\tline two');
});

test('xml copes with missing values', () => {
	assert.equal(xml(null), '');
	assert.equal(xml(undefined), '');
	assert.equal(xml(7), '7');
});

test('isoTime gives a UTC timestamp without milliseconds', () => {
	assert.equal(isoTime(Date.UTC(2026, 10, 24, 7, 5, 9, 123)), '2026-11-24T07:05:09Z');
});
