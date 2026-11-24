<script>
	import { enhance } from '$app/forms';
	import { onDestroy, untrack } from 'svelte';
	import { downscale } from '#lib/image.js';
	import { REPARE_URL, caseNo, imageUrl, today } from '#lib/meta.js';

	/**
	 * @type {{
	 *   c: import('#lib/meta.js').Case,
	 *   existing?: import('#lib/meta.js').Attempt | null,
	 *   form?: { errors?: Record<string, string>, values?: Record<string, any> } | null
	 * }}
	 */
	let { c, existing = null, form = null } = $props();
	let original = $derived(imageUrl(c.before_key));
	let errors = $derived(form?.errors ?? {});

	// Seeded once from the saved attempt (and any rejected submission), then owned here.
	const start = untrack(() => ({ ...(existing ?? {}), ...(form?.values ?? {}) }));
	const saved = untrack(() => imageUrl(existing?.image_key));

	let attemptedOn = $state(start.attempted_on ?? today());
	let worked = $state(start.worked === 0 ? '0' : '1');
	let notes = $state(start.notes ?? '');
	/** @type {File | null} */
	let image = $state(null);
	/** @type {string | null} */
	let preview = $state(saved);
	let submitting = $state(false);

	onDestroy(() => preview && preview !== saved && URL.revokeObjectURL(preview));

	/** @param {Event & { currentTarget: HTMLInputElement }} e */
	async function pick(e) {
		const file = e.currentTarget.files?.[0];
		if (!file) return;
		image = await downscale(file);
		if (preview && preview !== saved) URL.revokeObjectURL(preview);
		preview = URL.createObjectURL(image);
	}
</script>

<form
	method="POST"
	enctype="multipart/form-data"
	use:enhance={({ formData }) => {
		// Send the resized image rather than the original.
		if (image) formData.set('image', image);
		submitting = true;
		return async ({ update }) => {
			await update({ reset: false });
			submitting = false;
		};
	}}
>
	<div class="cols">
		<section>
			<h2>Attempt</h2>

			<div class="field">
				<label class="label" for="image">Result image</label>
				{#if preview}
					<img class="preview" src={preview} alt="The result of this attempt" />
				{/if}
				<input id="image" name="image" type="file" accept="image/*" onchange={pick} />
				{#if errors.image}<p class="error">{errors.image}</p>{/if}
			</div>

			<div class="row">
				<div class="field">
					<label class="label" for="worked">Outcome</label>
					<select id="worked" name="worked" bind:value={worked}>
						<option value="1">Fixed</option>
						<option value="0">Didn’t work</option>
					</select>
				</div>
				<div class="field">
					<label class="label" for="attempted_on">Date</label>
					<input
						id="attempted_on"
						name="attempted_on"
						type="date"
						required
						bind:value={attemptedOn}
					/>
					{#if errors.attempted_on}<p class="error">{errors.attempted_on}</p>{/if}
				</div>
			</div>

			<div class="field">
				<label class="label" for="notes">Notes</label>
				<textarea id="notes" name="notes" maxlength="5000" bind:value={notes}></textarea>
			</div>
		</section>

		<section>
			<div class="sec-head">
				<h2>Original</h2>
				<div class="tools">
					{#if original}
						<a class="btn ghost" href={original} download="slop-case-{caseNo(c.id)}">
							Download photo
						</a>
					{/if}
					<a class="btn ghost" href={REPARE_URL} target="_blank" rel="noopener">Open Repare ↗</a>
				</div>
			</div>
			{#if original}
				<img class="original" src={original} alt="The slop as spotted: {c.title}" />
			{/if}
		</section>
	</div>

	{#if errors.form}<p class="error" role="alert">{errors.form}</p>{/if}

	<div class="actions">
		<button class="btn" disabled={submitting}>{submitting ? 'Saving…' : 'Save'}</button>
		<a class="btn ghost" href="/case/{c.id}">Cancel</a>
	</div>
</form>

<style>
	form {
		display: grid;
		gap: 20px;
	}
	.cols {
		display: grid;
		grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
		gap: 24px;
		align-items: start;
	}
	section {
		border-top: var(--rule);
		padding-top: 12px;
		display: grid;
		gap: 16px;
	}
	/* Both columns start with a heading row of the same height, so their contents line up. */
	h2,
	.sec-head {
		min-height: 34px;
		display: flex;
		align-items: center;
	}
	.sec-head {
		justify-content: space-between;
		gap: 12px;
		flex-wrap: wrap;
	}
	.tools {
		display: flex;
		gap: 8px;
		flex-wrap: wrap;
	}
	.field {
		display: grid;
		gap: 6px;
		min-width: 0;
	}
	.row {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 16px;
	}
	.preview {
		max-height: 220px;
		width: auto;
		border: var(--rule);
		justify-self: start;
	}
	.original {
		width: 100%;
		border: var(--rule);
	}
	.actions {
		border-top: var(--rule);
		padding-top: 16px;
		display: flex;
		gap: 8px;
	}
	@media (max-width: 820px) {
		.cols {
			grid-template-columns: 1fr;
		}
	}
	@media (max-width: 480px) {
		.row {
			grid-template-columns: 1fr;
		}
	}
</style>
