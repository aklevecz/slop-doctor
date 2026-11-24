// Unit tests for the shared helpers. Run with `node --test tests/*.test.mjs`.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { caseNo, formatDate, summarise } from '../src/lib/meta.js';

test('summarise collapses whitespace onto one line', () => {
	assert.equal(
		summarise('  Hands melt.\n\nLettering   is gibberish. '),
		'Hands melt. Lettering is gibberish.'
	);
	assert.equal(summarise(''), '');
});

test('summarise cuts long text at a word boundary', () => {
	const long = 'word '.repeat(100);
	const short = summarise(long, 50);
	assert.ok(short.length <= 51, `${short.length} characters`);
	assert.ok(short.endsWith('word…'), short);
});

test('summarise still cuts text that has no spaces', () => {
	const short = summarise('x'.repeat(500), 50);
	assert.equal(short.length, 51);
});

test('case numbers are zero-padded to three digits', () => {
	assert.equal(caseNo(7), '007');
	assert.equal(caseNo(1234), '1234');
});

test('dates format without shifting a day across timezones', () => {
	assert.equal(formatDate('2026-01-01'), 'Jan 1, 2026');
	assert.equal(formatDate('not a date'), '');
	assert.equal(formatDate(null), '');
});
