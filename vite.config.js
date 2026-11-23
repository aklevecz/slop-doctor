import adapter from '@sveltejs/adapter-cloudflare';
import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';

export default defineConfig({
	plugins: [
		// SvelteKit 3 takes its config here; there is no svelte.config.js.
		// adapter-cloudflare builds a Worker with Static Assets from wrangler.jsonc.
		sveltekit({ adapter: adapter() })
	],
	// Leaflet is loaded lazily in the browser; pre-bundle it so the dev server
	// doesn't discover it mid-session and reload the page.
	optimizeDeps: { include: ['leaflet'] }
});
