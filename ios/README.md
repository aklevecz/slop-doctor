# Slop Doctor for iOS

Native SwiftUI app (iOS 17+) for the same cases as the web app. It talks to the server's JSON
API (see "JSON API" in `../README.md`) and works the same way: anyone can browse the map and
case files; the owner signs in with the admin key to open cases and log fix attempts.

## Run it

Needs a Mac with Xcode 16 or newer.

1. Open `SlopDoctor.xcodeproj`.
2. To run on an iPhone: select the `SlopDoctor` target → Signing & Capabilities → pick your
   team (a free Apple ID works for your own phone; the app then needs reinstalling every
   7 days). Change the bundle identifier if Xcode says it is taken.
3. Pick the phone or a simulator and press Run.

The app uses https://slop-doctor.raptorz.workers.dev. To use a local server instead
(`npm run dev` in `slop-doctor/`), open ⋯ → Server settings and enter its address, such as
`http://localhost:5173` in the simulator or `http://<computer's LAN address>:5173` on a phone
(start it with `npm run dev -- --host` for that).

## What it does

- Map and list of all cases, with status filters and counts, search and sort.
- Case file: before/after slider, diagnosis, treatment log, location, share link, Repare link,
  photo download.
- Owner: new case from the camera or the photo library (the pin and date come from the
  photo's location data, or "Use my location"), edit and delete cases, add, edit and delete
  attempts.
- Photos are resized to 2000px JPEGs and re-encoded before upload, so their location data
  never leaves the phone; the only location stored is the pin.
- The sign-in token is kept in the Keychain. The admin key itself is never stored.

## Project

`project.yml` defines the project; `SlopDoctor.xcodeproj` is generated from it with
[XcodeGen](https://github.com/yonaskolb/XcodeGen). After adding or removing files, run
`xcodegen generate` here (version 2.48.0, as CI uses) and commit the result. CI fails if the two disagree.

- `SlopDoctor/` — the app: `Models`, `Networking` (API client, Keychain, image cache), `State`
  (`AppModel`), `Support`, `Views`.
- `SlopDoctorTests/` — unit tests (decoding, API requests, photo handling, formatting).
- `SlopDoctorUITests/` — one end-to-end test that drives the app against a real local server.

## Test

CI (`.github/workflows/slop-doctor.yml`) starts a local server with the demo cases and runs
both test targets on an iPhone simulator. To run them on a Mac, start the server
(`npm run setup && npm run seed && npm run dev` in `slop-doctor/`), then:

```sh
TEST_RUNNER_SLOPDOCTOR_SERVER=http://localhost:5173 \
TEST_RUNNER_SLOPDOCTOR_KEY=change-me \
TEST_RUNNER_SLOPDOCTOR_FIXTURES="$PWD/../tests/fixtures" \
xcodebuild test -project SlopDoctor.xcodeproj -scheme SlopDoctor \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Without `TEST_RUNNER_SLOPDOCTOR_SERVER` the end-to-end test is skipped and only the unit tests
run. The end-to-end test signs in with one wrong key on purpose; five wrong keys lock sign-in
for 15 minutes.
