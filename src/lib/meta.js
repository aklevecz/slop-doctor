// Shared vocabulary for the client and the server.

/** Where the fixing happens. */
export const REPARE_URL = 'https://getrepare.com';

/** Raster tiles for the maps. Swap for another provider here. */
export const TILE_URL = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
export const TILE_ATTRIBUTION =
	'&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors';

/** @typedef {'spotted' | 'treating' | 'cured'} Status */

/** @type {{ id: Status, label: string }[]} */
export const STATUSES = [
	{ id: 'spotted', label: 'Spotted' },
	{ id: 'treating', label: 'In treatment' },
	{ id: 'cured', label: 'Cured' }
];

export const KINDS = [
	{ id: 'billboard', label: 'Billboard' },
	{ id: 'poster', label: 'Poster or flyer' },
	{ id: 'signage', label: 'Storefront or signage' },
	{ id: 'menu', label: 'Menu' },
	{ id: 'packaging', label: 'Packaging' },
	{ id: 'mural', label: 'Mural or wrap' },
	{ id: 'screen', label: 'Screen or display' },
	{ id: 'other', label: 'Other' }
];

/**
 * @typedef {Object} Case
 * @property {number} id
 * @property {string} title
 * @property {string} place
 * @property {number} lat
 * @property {number} lng
 * @property {string} kind
 * @property {Status} status
 * @property {string} spotted_on
 * @property {string} diagnosis
 * @property {string | null} before_key
 * @property {number} created_at
 * @property {number} updated_at
 */

/**
 * One try at fixing a case. A case's status follows its attempts:
 * none = spotted, some but none worked = in treatment, one worked = cured.
 * @typedef {Object} Attempt
 * @property {number} id
 * @property {number} case_id
 * @property {string} attempted_on
 * @property {number} worked 1 when this attempt fixed it
 * @property {string} notes
 * @property {string | null} image_key
 * @property {number} created_at
 */

const SHAPES = {
	spotted: '<circle cx="14" cy="14" r="11" />',
	treating: '<path d="M14 3 26 24.5H2z" />',
	cured: '<rect x="3.5" y="3.5" width="21" height="21" />'
};

/**
 * The status mark as an inline SVG: circle, triangle or square. It takes its colour
 * from the nearest `.s-<status>` class. Static markup, safe to inject.
 * @param {string} status
 */
export function shapeSvg(status) {
	const inner = SHAPES[/** @type {Status} */ (status)] ?? SHAPES.spotted;
	return `<svg class="shape" viewBox="0 0 28 28" width="14" height="14" aria-hidden="true">${inner}</svg>`;
}

/** @param {string} id */
export function statusLabel(id) {
	return STATUSES.find((s) => s.id === id)?.label ?? id;
}

/** @param {string} id */
export function kindLabel(id) {
	return KINDS.find((k) => k.id === id)?.label ?? 'Other';
}

/** "7" → "007" @param {number} id */
export function caseNo(id) {
	return String(id).padStart(3, '0');
}

/** @param {string | null | undefined} key */
export function imageUrl(key) {
	return key ? `/img/${key}` : null;
}

/** "2026-11-22" → "Nov 22, 2026" @param {string | null | undefined} ymd */
export function formatDate(ymd) {
	if (!ymd || !/^\d{4}-\d{2}-\d{2}$/.test(ymd)) return '';
	return new Date(`${ymd}T00:00:00Z`).toLocaleDateString('en-US', {
		year: 'numeric',
		month: 'short',
		day: 'numeric',
		timeZone: 'UTC'
	});
}

/**
 * One line of plain text for link previews and search results: whitespace collapsed,
 * cut at a word boundary.
 * @param {string} text
 * @param {number} [max]
 */
export function summarise(text, max = 200) {
	const line = text.replace(/\s+/g, ' ').trim();
	if (line.length <= max) return line;
	const cut = line.slice(0, max);
	// Back up to the last space unless that would throw away most of the line.
	const space = cut.lastIndexOf(' ');
	return `${cut.slice(0, space > max - 40 ? space : max).trimEnd()}…`;
}

/** Today in the viewer's own timezone, as YYYY-MM-DD. */
export function today() {
	const d = new Date();
	const p = (/** @type {number} */ n) => String(n).padStart(2, '0');
	return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}
