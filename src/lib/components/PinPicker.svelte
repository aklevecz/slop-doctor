<script>
	import 'leaflet/dist/leaflet.css';
	import { onMount } from 'svelte';
	import { TILE_ATTRIBUTION, TILE_URL, shapeSvg } from '#lib/meta.js';

	/** @type {{ lat: number | null, lng: number | null }} */
	let { lat = $bindable(null), lng = $bindable(null) } = $props();

	/** @type {HTMLDivElement} */
	let el;
	/** @type {typeof import('leaflet') | undefined} */
	let L;
	/** @type {import('leaflet').Map | undefined} */
	let map;
	/** @type {import('leaflet').Marker | undefined} */
	let marker;
	let ready = $state(false);

	const round = (/** @type {number} */ n) => Math.round(n * 1e6) / 1e6;

	onMount(() => {
		let gone = false;
		(async () => {
			const leaflet = (await import('leaflet')).default;
			if (gone) return;
			L = leaflet;
			map = L.map(el, { worldCopyJump: true }).setView([20, 0], 2);
			L.tileLayer(TILE_URL, { maxZoom: 19, attribution: TILE_ATTRIBUTION }).addTo(map);
			map.on('click', (e) => {
				const p = e.latlng.wrap();
				lat = round(p.lat);
				lng = round(p.lng);
			});
			ready = true;
		})();
		return () => {
			gone = true;
			map?.remove();
		};
	});

	// Keep the pin in step with lat/lng, wherever they were set from.
	$effect(() => {
		if (!ready || !L || !map) return;
		if (lat === null || lng === null) {
			marker?.remove();
			marker = undefined;
			return;
		}
		/** @type {[number, number]} */
		const at = [lat, lng];
		if (!marker) {
			marker = L.marker(at, {
				draggable: true,
				icon: L.divIcon({
					className: 'sd-pin s-spotted',
					html: shapeSvg('spotted'),
					iconSize: [22, 22],
					iconAnchor: [11, 11]
				})
			}).addTo(map);
			marker.on('dragend', () => {
				const p = /** @type {import('leaflet').Marker} */ (marker).getLatLng().wrap();
				lat = round(p.lat);
				lng = round(p.lng);
			});
			map.setView(at, Math.max(map.getZoom(), 16));
		} else {
			marker.setLatLng(at);
			if (!map.getBounds().contains(at)) map.setView(at, Math.max(map.getZoom(), 16));
		}
	});
</script>

<div class="picker" bind:this={el} role="region" aria-label="Map: click to place the pin"></div>

<style>
	/* Named twice to outrank Leaflet's own grab cursor on the same element. */
	.picker.picker {
		width: 100%;
		height: 100%;
		min-height: 320px;
		border: var(--rule);
		cursor: crosshair;
		isolation: isolate;
	}
</style>
