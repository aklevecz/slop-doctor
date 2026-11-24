// Unit tests for the photo location reader. Run with `node --test tests/`.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { readExif } from '../src/lib/exif.js';

const fixture = async (/** @type {string} */ name) =>
	new Blob([await readFile(new URL(`./fixtures/${name}`, import.meta.url))]);

const near = (/** @type {number | null} */ got, /** @type {number} */ want) =>
	assert.ok(got !== null && Math.abs(got - want) < 1e-4, `${got} is not ${want}`);

test('reads north/west coordinates and the capture date', async () => {
	const exif = await readExif(await fixture('before-gps.jpg'));
	near(exif.lat, 34.0476);
	near(exif.lng, -118.2604);
	assert.equal(exif.date, '2026-10-03');
});

test('reads south/east coordinates', async () => {
	const exif = await readExif(await fixture('south-gps.jpg'));
	near(exif.lat, -33.8688);
	near(exif.lng, 151.2093);
	assert.equal(exif.date, null);
});

test('returns nulls for photos without location data', async () => {
	const none = { lat: null, lng: null, date: null };
	assert.deepEqual(await readExif(await fixture('after.jpg')), none);
	assert.deepEqual(await readExif(await fixture('plain.png')), none);
	assert.deepEqual(await readExif(await fixture('not-an-image.jpg')), none);
	assert.deepEqual(await readExif(new Blob([])), none);
});

test('survives a file cut off mid-header', async () => {
	const whole = await fixture('before-gps.jpg');
	for (const length of [3, 12, 40, 90, 200]) {
		const exif = await readExif(whole.slice(0, length));
		assert.equal(exif.lat, null);
		assert.equal(exif.lng, null);
	}
});
