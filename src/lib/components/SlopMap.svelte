<script>
	import 'leaflet/dist/leaflet.css';
	import { onMount } from 'svelte';
	import {
		TILE_ATTRIBUTION,
		TILE_URL,
		caseNo,
		imageUrl,
		shapeSvg,
		statusLabel
	} from '$lib/meta.js';

	/**
	 * @type {{ cases: import('$lib/meta.js').Case[], activeId?: number | null, popups?: boolean, singleZoom?: number }}
	 */
	let { cases, activeId = $bindable(null), popups = true, singleZoom = 15 } = $props();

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

	/** Popup content is built as DOM nodes so case text is never parsed as HTML. @param {import('$lib/meta.js').Case} c */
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
		badge.textContent = `${caseNo(c.id)} · ${statusLabel(c.status)}`;
		const title = document.createElement('strong');
		title.textContent = c.title;
		const open = document.createElement('span');
		open.className = 'sd-popup-open';
		open.textContent = 'Open case file →';
		for (const node of [badge, title, open]) body.appendChild(node);
		a.appendChild(body);
		return a;
	}

	// Redraw the pins whenever the set of cases changes (e.g. a filter).
	$effect(() => {
		if (!ready || !L || !map || !layer) return;
		const list = cases;
		layer.clearLayers();
		markers.clear();
		for (const c of list) {
			const marker = L.marker([c.lat, c.lng], {
				title: c.title,
				icon: L.divIcon({
					className: `sd-pin s-${c.status}`,
					html: shapeSvg(c.status),
					iconSize: [28, 28],
					iconAnchor: [14, 14],
					popupAnchor: [0, -18]
				})
			});
			if (popups) {
				marker.bindPopup(() => popupNode(c), { closeButton: false, maxWidth: 230 });
				marker.on('popupopen', () => (activeId = c.id));
				marker.on('popupclose', () => {
					if (activeId === c.id) activeId = null;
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
	});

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

<div class="map" bind:this={el} aria-label="Map of slop cases"></div>

<style>
	.map {
		width: 100%;
		height: 100%;
		min-height: 200px;
	}
</style>
