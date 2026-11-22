import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';

export default defineConfig({
	plugins: [sveltekit()],
	// Leaflet is loaded lazily in the browser; pre-bundle it so the dev server
	// doesn't discover it mid-session and reload the page.
	optimizeDeps: { include: ['leaflet'] }
});
