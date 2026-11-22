# Slop Doctor

A map of slop spotted in the real world. Each pin is a case: **identify** it (photo,
diagnosis, location), **fix** it in [Repare](https://getrepare.com), and **document** the
result as a case file with a before/after comparison.

This is a self-contained app that deploys as its own **Cloudflare Worker** (not Pages).
It lives inside the `arichive` repo but shares nothing with it, so it can be split into a
standalone repo later (`git subtree split --prefix=slop-doctor`).

## How a case moves

1. **Spotted** — sign in, hit _Admit a case_, add a photo. If the photo carries GPS data the
   pin places itself (and the date fills in); otherwise click the map or use your location.
   Write the diagnosis: what's wrong with it.
2. **In treatment** — the case page gives you the steps: download the photo, fix it in
   Repare, come back.
3. **Cured** — upload the fixed image and treatment notes on the edit page. The case page
   then shows a draggable before/after comparison alongside the write-up.

Anyone can browse the map and the case files. Only the holder of the admin key can admit,
edit or delete cases.

## Stack

- **SvelteKit** (Svelte 5) + `@sveltejs/adapter-cloudflare` → Cloudflare **Worker with Static Assets**
- **Leaflet** + OpenStreetMap tiles for the map (no API key; change `TILE_URL` in
  `src/lib/meta.js` to use another tile provider)
- **D1** (SQLite) — the case records
- **R2** — the before/after photos, served through `/img/...`
- Photos are resized to 2000px JPEGs in the browser before upload, which also strips their
  EXIF data. The only location stored is the pin you chose.

## One-time setup

```sh
cd slop-doctor
npm install

# 1. Create the D1 database, then paste the printed database_id into wrangler.jsonc
npx wrangler d1 create slop_doctor

# 2. Create the R2 bucket for photos
npx wrangler r2 bucket create slop-doctor-images

# 3. Apply the schema
npm run db:migrate          # remote (deployed DB)
npm run db:migrate:local    # local dev DB

# 4. Set the admin key (the password you type on /login). Use a long random string.
npx wrangler secret put ADMIN_KEY

# For local dev, create .dev.vars from the example and set a key there:
cp .dev.vars.example .dev.vars
```

## Develop

```sh
npm run dev            # Vite dev server with local D1 + R2 (stored under .wrangler/)
npm run preview        # = wrangler dev, the real Worker runtime; run `npm run build` first
npm run check          # type-check
```

Local development never touches the deployed database or bucket.

## Deploy

```sh
npm run deploy         # builds, then `wrangler deploy` → Cloudflare Worker
```

## Layout

- `src/routes/+page.svelte` — the map and case list
- `src/routes/case/[id]` — a case file; `edit/` records the treatment
- `src/routes/admit` — intake form for a new case
- `src/routes/login`, `logout` — admin session (a cookie derived from `ADMIN_KEY`)
- `src/routes/img/[...key]` — serves photos from R2
- `src/lib/server/` — D1/R2 access, form validation, auth
- `migrations/` — D1 schema
