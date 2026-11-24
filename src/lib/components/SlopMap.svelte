<script>
	import 'leaflet/dist/leaflet.css';
	import { onMount, untrack } from 'svelte';
	import {
		TILE_ATTRIBUTION,
		TILE_URL,
		caseNo,
		imageUrl,
		shapeSvg,
		statusLabel
	} from '#lib/meta.js';

	/**
	 * @type {{
	 *   cases: import('#lib/meta.js').Case[],
	 *   activeId?: number | null,
	 *   popups?: boolean,
	 *   singleZoom?: number,
	 *   initialId?: number | null,
	 *   onpopup?: (id: number | null) => void
	 * }}
	 */
	let {
		cases,
		activeId = $bindable(null),
		popups = true,
		singleZoom = 15,
		// A case to open as soon as its pin is on the map (from a link).
		initialId = null,
		// Told which case's popup is open, or null when it closes.
		onpopup
	} = $props();

	/** @type {HTMLDivElement} */
	let el;
	/** @type {typeof import('leaflet') | undefined} */
	let L;
	/** @type {import('leaflet').Map | undefined} */
	let map;
	/** @type {import('leaflet').LayerGroup | undefined} */
	let layer;
	/** @type {Map<number, import('leaflet').Marker>} */
	const markers = new Map();
	let ready = $state(false);
	let drawnOnce = false;
	let redrawing = false;
	/** The case whose popup is open. @type {number | null} */
	let openId = null;

	onMount(() => {
		let gone = false;
		(async () => {
			const leaflet = (await import('leaflet')).default;
			if (gone) return;
			L = leaflet;
			map = L.map(el, { zoomControl: false, worldCopyJump: true }).setView([20, 0], 2);
			L.control.zoom({ position: 'bottomright' }).addTo(map);
			L.tileLayer(TILE_URL, { maxZoom: 19, attribution: TILE_ATTRIBUTION }).addTo(map);
			layer = L.layerGroup().addTo(map);
			ready = true;
		})();
		return () => {
			gone = true;
			map?.remove();
		};
	});

	/** Popup content is built as DOM nodes so case text is never parsed as HTML. @param {import('#lib/meta.js').Case} c */
	function popupNode(c) {
		const a = document.createElement('a');
		a.className = 'sd-popup';
		a.href = `/case/${c.id}`;
		const src = imageUrl(c.before_key);
		if (src) {
			const img = document.createElement('img');
			img.src = src;
			img.alt = '';
			img.loading = 'lazy';
			a.appendChild(img);
		}
		const body = document.createElement('div');
		body.className = 'sd-popup-body';
		const badge = document.createElement('span');
		badge.className = `badge s-${c.status}`;
		badge.textContent = statusLabel(c.status);
		const title = document.createElement('strong');
		title.textContent = `${caseNo(c.id)} ${c.title}`;
		for (const node of [badge, title]) body.appendChild(node);
		a.appendChild(body);
		return a;
	}

	// Redraw the pins whenever the set of cases changes (e.g. a filter).
	$effect(() => {
		if (!ready) return;
		const list = cases;
		// Only the list above should re-run this; nothing the drawing touches should.
		untrack(() => draw(list));
	});

	/** @param {import('#lib/meta.js').Case[]} list */
	function draw(list) {
		if (!L || !map || !layer) return;
		redrawing = true;
		layer.clearLayers();
		redrawing = false;
		markers.clear();
		for (const c of list) {
			const marker = L.marker([c.lat, c.lng], {
				title: c.title,
				icon: L.divIcon({
					className: `sd-pin s-${c.status}`,
					html: shapeSvg(c.status),
					iconSize: [22, 22],
					iconAnchor: [11, 11],
					popupAnchor: [0, -14]
				})
			});
			if (popups) {
				marker.bindPopup(() => popupNode(c), { closeButton: false, maxWidth: 200 });
				marker.on('popupopen', () => {
					activeId = c.id;
					if (openId !== c.id) {
						openId = c.id;
						onpopup?.(c.id);
					}
				});
				marker.on('popupclose', () => {
					if (activeId === c.id) activeId = null;
					// Redrawing the pins closes popups too; that isn't the viewer closing one.
					if (redrawing) return;
					openId = null;
					onpopup?.(null);
				});
			}
			marker.addTo(layer);
			markers.set(c.id, marker);
		}
		if (list.length === 1) {
			map.setView([list[0].lat, list[0].lng], singleZoom);
		} else if (list.length > 1) {
			map.fitBounds(L.latLngBounds(list.map((c) => [c.lat, c.lng])).pad(0.2), { maxZoom: 16 });
		}

		// Carry the open popup across the redraw. On the first draw that is the linked case.
		const first = !drawnOnce;
		drawnOnce = true;
		const want = first ? initialId : openId;
		const marker = want === null ? undefined : markers.get(want);
		if (marker && popups) {
			if (first) focus(/** @type {number} */ (want));
			else marker.openPopup();
		} else if (want !== null) {
			// The case it pointed at isn't on the map (filtered out, or a bad link).
			openId = null;
			onpopup?.(null);
		}
	}

	// Enlarge the pin for whichever case is highlighted.
	$effect(() => {
		const id = activeId;
		if (!ready) return;
		for (const [caseId, marker] of markers) {
			marker.getElement()?.classList.toggle('is-active', caseId === id);
		}
	});

	/** Fly to a case's pin and open its popup. @param {number} id */
	export function focus(id) {
		const marker = markers.get(id);
		if (!map || !marker) return;
		map.setView(marker.getLatLng(), Math.max(map.getZoom(), 14));
		if (popups) marker.openPopup();
	}
</script>

<div class="map" bind:this={el} role="region" aria-label="Map of slop cases"></div>

<style>
	.map {
		width: 100%;
		height: 100%;
		min-height: 200px;
	}
</style>
