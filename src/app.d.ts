/// <reference types="@cloudflare/workers-types" />

// See https://svelte.dev/docs/kit/types#app.d.ts
declare global {
	namespace App {
		// interface Error {}
		interface Locals {
			/** True when the request carries a valid admin session cookie. */
			admin: boolean;
		}
		// interface PageData {}
		// interface PageState {}
	}

	/** The bindings from wrangler.jsonc, read with `import { env } from 'cloudflare:workers'`. */
	namespace Cloudflare {
		interface Env {
			DB: D1Database;
			IMAGES: R2Bucket;
			ADMIN_KEY?: string;
		}
	}
}

export {};
