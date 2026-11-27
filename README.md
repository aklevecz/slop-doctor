# Slop Doctor

A map of slop spotted in the real world. Each pin is a case: **identify** it (photo,
diagnosis, location), **fix** it in [Repare](https://getrepare.com), and **document** the
result as a case file with a before/after comparison.

This is a self-contained app that deploys as its own **Cloudflare Worker** (not Pages).
It lives inside the `arichive` repo but shares nothing with it, so it can be split into a
standalone repo later (`git subtree split --prefix=slop-doctor`).

## How a case moves

1. **Spotted** — sign in, hit _New case_, add a photo. If the photo carries GPS data the
   pin places itself (and the date fills in); otherwise click the map or use your location.
   Write the diagnosis: what's wrong with it.
2. **In treatment** — from the case page, download the photo, fix it in Repare, then
   _Add attempt_: the result image, the date, whether it worked, and notes. A case can have
   as many attempts as it takes, and the ones that didn't work stay on the record.
3. **Cured** — as soon as one attempt is marked _Fixed_. The case page shows the treatment
   log beside a draggable comparison of the original against the fix; clicking any attempt
   in the log compares that one instead.

A case's status is never set by hand. It follows the attempts: none is Spotted, some but
none that worked is In treatment, one that worked is Cured.

The case list can be searched (by case number, name, place, diagnosis or kind) and flipped
between newest and oldest first. Map views are linkable: `/?status=cured` opens the map
filtered, `/?q=menu` searched, `/?sort=oldest` reordered, and `/?case=7` with that case's
popup showing. The address bar follows along as you filter, search and click.

Documented cases are also published as an Atom feed at `/feed.xml`, and `/sitemap.xml`
lists every case page for search engines.

Every case page has a Print button. On paper (or saved as a PDF) a case comes out as a
plain black-on-white report: both photos side by side, the diagnosis, the treatment log and
the page's address, without the map or any controls.

Light and dark: the app follows the system setting on a first visit, and the toggle in the
header remembers a manual choice (the same behaviour as klevecz.net).

Anyone can browse the map and the case files. Only the holder of the admin key can admit,
edit or delete cases. Five wrong keys from one address lock sign-in for that address for 15
minutes; that slows guessing but is no substitute for a long random key.

## Stack

- **SvelteKit 3** (Svelte 5, Vite 8) + `@sveltejs/adapter-cloudflare` → Cloudflare **Worker with
  Static Assets**. Needs Node 22.17 or newer. The rest of this repo is still on SvelteKit 2, so a
  few things differ here: config lives in `vite.config.js` (there is no `svelte.config.js`),
  shared code is imported as `#lib/...`, and bindings come from
  `import { env } from 'cloudflare:workers'` rather than `event.platform`.
- **Leaflet** + OpenStreetMap tiles for the map (no API key; change `TILE_URL` in
  `src/lib/meta.js` to use another tile provider)
- **D1** (SQLite) — the case records
- **R2** — the before/after photos, served through `/img/...`. They are cached by browsers but
  not by Cloudflare's shared cache, so a deleted photo stops being served straight away.
- Photos are resized to 2000px JPEGs in the browser before upload, which also strips their
  EXIF data. The only location stored is the pin you chose.

## Run it locally

Needs Node 22.17 or newer. Nothing here touches Cloudflare: the database and photos live in
`.wrangler/` on your machine.

```sh
cd slop-doctor
npm install
npm run setup          # creates .dev.vars and the local database; safe to re-run
npm run seed           # optional: three demo cases so the map isn't empty
npm run dev            # then open the URL it prints
```

Sign in with the key in `.dev.vars` (`change-me` unless you edit it) to add and edit cases.
The demo cases are named "Demo: …" and use placeholder photos; delete them from each case's
Edit page, or remove `.wrangler/state` and run `npm run setup` again to start empty.

## Develop

```sh
npm run setup          # again after pulling new files in migrations/
npm run dev            # Vite dev server with local D1 + R2 (stored under .wrangler/)
npm run preview        # builds, then `wrangler dev`: the production build in the real Worker runtime
npm run check          # type-check
```

## Test

```sh
npm test               # builds, runs the unit tests, then the browser suite on the production build
npm run test:dev       # the same browser suite against the Vite dev server (needs .dev.vars)
```

The browser suite (`tests/e2e.mjs`) drives every flow in headless Chromium: sign in, add a
case, file a fix, filter and locate on the map, delete, and what a signed-out visitor can
and cannot do. It also enforces the design rules on every page (all text black or white, no
letter-spacing, square corners, shared left and right edges, no sideways scroll) at desktop
and phone widths.

It uses its own database and bucket under `.wrangler/test-state`, wiped at the start of each
run, and serves map tiles from a fixture, so it never touches dev data or the network. On a
machine without Chromium, run `npx playwright install chromium` once.

## JSON API

The iOS app (`ios/`) uses a small JSON API. Reading is open to everyone; changes need the
owner's token.

| Request | Body | Reply |
| --- | --- | --- |
| `POST /api/session` | `{ key }` | `{ token }`, or 401/429 `{ error }` |
| `GET /api/session` | | `{ admin }`: whether the bearer token still works |
| `GET /api/cases` | | `{ cases }` |
| `GET /api/cases/:id` | | `{ case, attempts }` |
| `POST /api/cases` | case fields + `before` | 201 `{ case, attempts }` |
| `PUT /api/cases/:id` | case fields, `before` optional | `{ case, attempts }` |
| `DELETE /api/cases/:id` | | `{ deleted }` |
| `POST /api/cases/:id/attempts` | `attempted_on`, `worked`, `notes`, `image` optional | 201 `{ case, attempts }` |
| `PUT /api/cases/:id/attempts/:attempt` | same; `image` optional | `{ case, attempts }` |
| `DELETE /api/cases/:id/attempts/:attempt` | | `{ case, attempts }` |

- Case fields: `title`, `place`, `lat`, `lng`, `kind`, `spotted_on` (YYYY-MM-DD), `diagnosis`.
  They are checked exactly as the web forms check them.
- Photos travel as base64 strings (`before`, `image`): JPEG, PNG or WebP, up to 10 MB.
  Replies give photo paths as `before_url` / `image_url` (`/img/...`).
- Every changing request sends `Authorization: Bearer <token>` and
  `Content-Type: application/json`, including a DELETE with no body. The token is a hash of
  `ADMIN_KEY`, so changing the key signs every app out. The API never accepts the web
  session cookie.
- Failures reply `{ error, errors? }`, where `errors` maps a field to its message.

## Deploy

One-time setup on your Cloudflare account:

```sh
# 1. Create the D1 database, then paste the printed database_id into wrangler.jsonc
npx wrangler d1 create slop_doctor

# 2. Create the R2 bucket for photos
npx wrangler r2 bucket create slop-doctor-images

# 3. Apply the schema to the deployed database
npm run db:migrate

# 4. Set the admin key (the password you type on /login). Use a long random string.
npx wrangler secret put ADMIN_KEY
```

Then, each time:

```sh
npm run deploy         # builds, then `wrangler deploy` → Cloudflare Worker
```

The build copies `wrangler.jsonc` into its output, so put the real `database_id` in before
deploying. Run `npm run db:migrate` again whenever a new file appears in `migrations/`.

## Layout

- `src/routes/+page.svelte` — the map and case list
- `src/routes/case/[id]` — a case file with its treatment log; `edit/` corrects the record,
  `attempt/` logs a fix attempt and `attempt/[attempt]` edits one
- `src/routes/admit` — intake form for a new case
- `src/routes/login`, `logout` — admin session (a cookie derived from `ADMIN_KEY`)
- `src/routes/img/[...key]` — serves photos from R2
- `src/routes/api` — the JSON API; `src/lib/server/api.js` holds its helpers
- `ios/` — the native iOS app (SwiftUI); see `ios/README.md`
- `src/routes/feed.xml`, `sitemap.xml`, `robots.txt` — an Atom feed of recently changed
  cases, and a sitemap for search engines
- `src/lib/server/` — D1/R2 access, form validation, auth
- `migrations/` — D1 schema
- `tests/` — unit tests, the browser suite and its fixtures
- `scripts/` — `setup` (local database and `.dev.vars`) and `seed` (demo cases)
