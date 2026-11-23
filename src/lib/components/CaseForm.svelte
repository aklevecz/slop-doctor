<script>
	import { enhance } from '$app/forms';
	import { onDestroy, untrack } from 'svelte';
	import PinPicker from './PinPicker.svelte';
	import { readExif } from '$lib/exif.js';
	import { downscale } from '$lib/image.js';
	import { KINDS, REPARE_URL, STATUSES, imageUrl, today } from '$lib/meta.js';

	/**
	 * @type {{
	 *   existing?: import('$lib/meta.js').Case | null,
	 *   form?: { errors?: Record<string, string>, values?: Record<string, any> } | null,
	 *   action?: string
	 * }}
	 */
	let { existing = null, form = null, action = '' } = $props();

	// The form is seeded once from the saved case (and any rejected submission), then owned here.
	const { editing, start, savedBefore, savedAfter } = untrack(() => ({
		editing: existing !== null,
		start: /** @type {Record<string, any>} */ ({ ...(existing ?? {}), ...(form?.values ?? {}) }),
		savedBefore: imageUrl(existing?.before_key),
		savedAfter: imageUrl(existing?.after_key)
	}));

	let title = $state(start.title ?? '');
	let place = $state(start.place ?? '');
	let kind = $state(start.kind ?? 'other');
	let status = $state(start.status ?? 'spotted');
	let spottedOn = $state(start.spotted_on ?? today());
	let treatedOn = $state(start.treated_on ?? '');
	let diagnosis = $state(start.diagnosis ?? '');
	let treatment = $state(start.treatment ?? '');
	/** @type {number | null} */
	let lat = $state(typeof start.lat === 'number' ? start.lat : null);
	/** @type {number | null} */
	let lng = $state(typeof start.lng === 'number' ? start.lng : null);

	/** @type {File | null} */
	let beforeFile = $state(null);
	/** @type {File | null} */
	let afterFile = $state(null);
	/** @type {string | null} */
	let beforePreview = $state(savedBefore);
	/** @type {string | null} */
	let afterPreview = $state(savedAfter);
	/** @type {string[]} */
	const objectUrls = [];

	let submitting = $state(false);
	let locating = $state(false);
	let note = $state('');
	let errors = $derived(form?.errors ?? {});

	onDestroy(() => objectUrls.forEach((u) => URL.revokeObjectURL(u)));

	/** @param {File} file */
	function preview(file) {
		const url = URL.createObjectURL(file);
		objectUrls.push(url);
		return url;
	}

	/** @param {Event & { currentTarget: HTMLInputElement }} e */
	async function pickBefore(e) {
		const file = e.currentTarget.files?.[0];
		if (!file) return;
		note = '';
		// Read where and when from the original; the resized copy has no EXIF.
		const exif = await readExif(file);
		if (exif.lat !== null && exif.lng !== null && lat === null) {
			lat = Math.round(exif.lat * 1e6) / 1e6;
			lng = Math.round(exif.lng * 1e6) / 1e6;
			note = 'Pinned from the photo’s location. Drag the pin to adjust.';
		}
		if (exif.date && !editing) spottedOn = exif.date;
		beforeFile = await downscale(file);
		beforePreview = preview(beforeFile);
	}

	/** @param {Event & { currentTarget: HTMLInputElement }} e */
	async function pickAfter(e) {
		const file = e.currentTarget.files?.[0];
		if (!file) return;
		afterFile = await downscale(file);
		afterPreview = preview(afterFile);
		// A fixed image on file means the case is treated; both stay editable.
		if (status !== 'cured') status = 'cured';
		if (!treatedOn) treatedOn = today();
	}

	function useMyLocation() {
		if (!navigator.geolocation) {
			note = 'This browser can’t share a location. Click the map instead.';
			return;
		}
		locating = true;
		note = '';
		navigator.geolocation.getCurrentPosition(
			(pos) => {
				lat = Math.round(pos.coords.latitude * 1e6) / 1e6;
				lng = Math.round(pos.coords.longitude * 1e6) / 1e6;
				locating = false;
			},
			() => {
				note = 'Couldn’t get your location. Click the map instead.';
				locating = false;
			},
			{ enableHighAccuracy: true, timeout: 10000 }
		);
	}
</script>

<form
	method="POST"
	{action}
	enctype="multipart/form-data"
	use:enhance={({ formData }) => {
		// Send the resized photos rather than the originals.
		if (beforeFile) formData.set('before', beforeFile);
		if (afterFile) formData.set('after', afterFile);
		submitting = true;
		return async ({ update }) => {
			await update({ reset: false });
			submitting = false;
		};
	}}
>
	<section>
		<div class="sec-head">
			<span class="n">01</span>
			<h2>The slop</h2>
		</div>

		<div class="field">
			<label class="label" for="before">Photo {editing ? '(replace)' : ''}</label>
			{#if beforePreview}
				<img class="preview" src={beforePreview} alt="The slop as spotted" />
			{/if}
			<input id="before" name="before" type="file" accept="image/*" onchange={pickBefore} />
			{#if errors.before}<p class="error">{errors.before}</p>{/if}
		</div>

		<div class="field">
			<label class="label" for="title">Case name</label>
			<input
				id="title"
				name="title"
				type="text"
				maxlength="120"
				required
				bind:value={title}
				placeholder="Six-fingered barista, Main St café"
			/>
			{#if errors.title}<p class="error">{errors.title}</p>{/if}
		</div>

		<div class="row">
			<div class="field">
				<label class="label" for="kind">Kind</label>
				<select id="kind" name="kind" bind:value={kind}>
					{#each KINDS as k}
						<option value={k.id}>{k.label}</option>
					{/each}
				</select>
			</div>
			<div class="field">
				<label class="label" for="spotted_on">Spotted on</label>
				<input id="spotted_on" name="spotted_on" type="date" required bind:value={spottedOn} />
				{#if errors.spotted_on}<p class="error">{errors.spotted_on}</p>{/if}
			</div>
		</div>

		<div class="field">
			<label class="label" for="diagnosis">Diagnosis</label>
			<textarea
				id="diagnosis"
				name="diagnosis"
				maxlength="5000"
				bind:value={diagnosis}
				placeholder="What’s wrong with it: melted hands, nonsense lettering, a product that doesn’t match the real one…"
			></textarea>
		</div>
	</section>

	<section>
		<div class="sec-head">
			<span class="n">02</span>
			<h2>Where it is</h2>
		</div>
		<div class="field">
			<div class="locate">
				<span class="label">Click the map to mark the spot</span>
				<button type="button" class="btn ghost" onclick={useMyLocation} disabled={locating}>
					{locating ? 'Locating…' : 'Use my location'}
				</button>
			</div>
			<PinPicker bind:lat bind:lng />
			<input type="hidden" name="lat" value={lat ?? ''} />
			<input type="hidden" name="lng" value={lng ?? ''} />
			<p class="hint" aria-live="polite">
				{#if lat !== null && lng !== null}
					<span class="coords">{lat.toFixed(5)}, {lng.toFixed(5)}</span>
				{/if}
				{note}
			</p>
			{#if errors.location}<p class="error">{errors.location}</p>{/if}
		</div>
		<div class="field">
			<label class="label" for="place">Place name</label>
			<input
				id="place"
				name="place"
				type="text"
				maxlength="160"
				bind:value={place}
				placeholder="Bus shelter at 5th & Main"
			/>
		</div>
	</section>

	{#if editing}
		<section>
			<div class="sec-head">
				<span class="n">03</span>
				<h2>Treatment</h2>
			</div>
			<p class="hint">
				Fix the photo in <a href={REPARE_URL} target="_blank" rel="noopener">Repare ↗</a>, then
				file the result here.
			</p>

			<div class="row">
				<div class="field">
					<label class="label" for="status">Status</label>
					<select id="status" name="status" bind:value={status}>
						{#each STATUSES as s}
							<option value={s.id}>{s.label}</option>
						{/each}
					</select>
				</div>
				<div class="field">
					<label class="label" for="treated_on">Treated on</label>
					<input id="treated_on" name="treated_on" type="date" bind:value={treatedOn} />
				</div>
			</div>

			<div class="field">
				<label class="label" for="after">Fixed image {existing?.after_key ? '(replace)' : ''}</label
				>
				{#if afterPreview}
					<img class="preview" src={afterPreview} alt="The fixed version" />
				{/if}
				<input id="after" name="after" type="file" accept="image/*" onchange={pickAfter} />
				{#if errors.after}<p class="error">{errors.after}</p>{/if}
			</div>

			<div class="field">
				<label class="label" for="treatment">Treatment notes</label>
				<textarea
					id="treatment"
					name="treatment"
					maxlength="5000"
					bind:value={treatment}
					placeholder="What was done to fix it, what worked, what didn’t."
				></textarea>
			</div>
		</section>
	{/if}

	<div class="actions">
		<button class="btn" disabled={submitting}>
			{submitting ? 'Saving…' : editing ? 'Save case' : 'Admit case'}
		</button>
		<a class="btn ghost" href={editing && existing ? `/case/${existing.id}` : '/'}>Cancel</a>
	</div>
</form>

<style>
	form {
		display: grid;
	}
	section {
		border-top: var(--rule);
		padding: 24px 0 40px;
		display: grid;
		gap: 20px;
	}
	.field {
		display: grid;
		gap: 8px;
		min-width: 0;
	}
	.row {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 16px;
	}
	.locate {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 12px;
		flex-wrap: wrap;
	}
	.locate .btn {
		padding: 8px 12px;
		font-size: 11px;
	}
	.preview {
		max-height: 300px;
		width: auto;
		border: var(--rule);
		justify-self: start;
	}
	.hint {
		font-size: 15px;
		min-height: 1.5em;
	}
	.hint a {
		font-weight: 700;
	}
	.coords {
		font-weight: 900;
		letter-spacing: -0.01em;
		margin-right: 8px;
	}
	.error {
		font-size: 14px;
		font-weight: 700;
		padding: 6px 10px;
		background: var(--red);
		border: 1px solid var(--ink);
		justify-self: start;
	}
	.actions {
		border-top: var(--rule);
		padding-top: 24px;
		display: flex;
		gap: 12px;
		flex-wrap: wrap;
	}
	@media (max-width: 520px) {
		.row {
			grid-template-columns: 1fr;
		}
	}
</style>
