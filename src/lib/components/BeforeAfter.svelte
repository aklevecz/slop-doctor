<script>
	/** @type {{ before: string | null, after: string | null, alt: string }} */
	let { before, after, alt } = $props();

	// Percentage of the width showing the "before" photo.
	let split = $state(50);
</script>

{#if before && after}
	<figure class="compare">
		<div class="frame" style="--split: {split}%">
			<img src={after} alt="After treatment: {alt}" />
			<img class="top" src={before} alt="Before treatment: {alt}" />
			<span class="tag left" aria-hidden="true">Before</span>
			<span class="tag right" aria-hidden="true">After</span>
			<span class="divider" aria-hidden="true"></span>
			<input
				type="range"
				min="0"
				max="100"
				step="0.5"
				bind:value={split}
				aria-label="Slide to compare before and after"
			/>
		</div>
		<figcaption class="label">Drag to compare before and after</figcaption>
	</figure>
{:else if before}
	<figure class="single">
		<img src={before} alt="The slop as spotted: {alt}" />
		<figcaption class="label">As spotted</figcaption>
	</figure>
{:else}
	<div class="none label">No photo on file</div>
{/if}

<style>
	figure {
		margin: 0;
		display: grid;
		gap: 0.5rem;
	}
	.frame {
		position: relative;
		border-radius: 10px;
		overflow: hidden;
		border: 1px solid var(--line);
		background: #e6e2d6;
		/* The slider handles the horizontal drag itself. */
		touch-action: pan-y;
	}
	.frame img {
		width: 100%;
		height: auto;
	}
	.frame img.top {
		position: absolute;
		inset: 0;
		height: 100%;
		object-fit: cover;
		clip-path: inset(0 calc(100% - var(--split)) 0 0);
	}
	.divider {
		position: absolute;
		top: 0;
		bottom: 0;
		left: var(--split);
		width: 2px;
		margin-left: -1px;
		background: #fff;
		box-shadow: 0 0 0 1px rgb(0 0 0 / 0.25);
		pointer-events: none;
	}
	.divider::after {
		content: '↔';
		position: absolute;
		top: 50%;
		left: 50%;
		translate: -50% -50%;
		width: 2rem;
		height: 2rem;
		border-radius: 50%;
		background: #fff;
		color: var(--ink);
		display: grid;
		place-items: center;
		font-size: 0.9rem;
		box-shadow: 0 1px 4px rgb(0 0 0 / 0.35);
	}
	.tag {
		position: absolute;
		top: 0.6rem;
		font-family: var(--font-mono);
		font-size: 0.65rem;
		letter-spacing: 0.08em;
		text-transform: uppercase;
		background: rgb(0 0 0 / 0.6);
		color: #fff;
		padding: 0.2rem 0.45rem;
		border-radius: 4px;
		pointer-events: none;
	}
	.tag.left {
		left: 0.6rem;
	}
	.tag.right {
		right: 0.6rem;
	}
	input[type='range'] {
		position: absolute;
		inset: 0;
		width: 100%;
		height: 100%;
		margin: 0;
		opacity: 0;
		cursor: ew-resize;
	}
	.frame:has(input:focus-visible) {
		outline: 2px solid var(--green);
		outline-offset: 2px;
	}
	.single img {
		width: 100%;
		border-radius: 10px;
		border: 1px solid var(--line);
	}
	.none {
		border: 1px dashed var(--line);
		border-radius: 10px;
		padding: 3rem 1rem;
		text-align: center;
	}
</style>
