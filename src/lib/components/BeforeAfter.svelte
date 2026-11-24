<script>
	/** @type {{ before: string | null, after: string | null, alt: string, afterLabel?: string }} */
	let { before, after, alt, afterLabel = 'After' } = $props();

	// Percentage of the width showing the "before" photo.
	let split = $state(50);
</script>

{#if before && after}
	<figure class="compare">
		<div class="frame" style="--split: {split}%">
			<img src={after} alt="{afterLabel}: {alt}" />
			<img class="top" src={before} alt="Before: {alt}" />
			<span class="tag left" aria-hidden="true">Before</span>
			<span class="tag right" aria-hidden="true">{afterLabel}</span>
			<span class="divider" aria-hidden="true"></span>
			<input
				type="range"
				min="0"
				max="100"
				step="0.5"
				bind:value={split}
				aria-label="Slide to compare before and {afterLabel.toLowerCase()}"
			/>
		</div>
	</figure>
	<!-- On paper a slider is no use: print the two photos whole, side by side. -->
	<div class="pair">
		<figure>
			<img src={before} alt="" />
			<figcaption class="label">Before</figcaption>
		</figure>
		<figure>
			<img src={after} alt="" />
			<figcaption class="label">{afterLabel}</figcaption>
		</figure>
	</div>
{:else if before}
	<figure class="single">
		<img src={before} alt="The slop as spotted: {alt}" />
	</figure>
{:else}
	<div class="none label">No photo on file</div>
{/if}

<style>
	figure {
		margin: 0;
		display: grid;
		gap: 10px;
	}
	.frame {
		position: relative;
		overflow: hidden;
		border: var(--rule);
		background: var(--blank);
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
		background: var(--ink);
		box-shadow: 0 0 0 1px var(--bg);
		pointer-events: none;
	}
	.divider::after {
		content: '↔';
		position: absolute;
		top: 50%;
		left: 50%;
		translate: -50% -50%;
		width: 32px;
		height: 32px;
		background: var(--ink);
		color: var(--bg);
		border: 2px solid var(--bg);
		display: grid;
		place-items: center;
		font-size: 14px;
		font-weight: 700;
	}
	.tag {
		position: absolute;
		top: 0;
		font-size: 10px;
		font-weight: 700;
		text-transform: uppercase;
		line-height: 1;
		background: var(--ink);
		color: var(--bg);
		padding: 6px 8px;
		pointer-events: none;
	}
	.tag.left {
		left: 0;
	}
	.tag.right {
		right: 0;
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
		outline: 3px solid var(--blue);
		outline-offset: 2px;
	}
	.single img {
		width: 100%;
		border: var(--rule);
	}
	.pair {
		display: none;
	}
	.pair img {
		width: 100%;
		border: var(--rule);
	}
	@media print {
		.compare {
			display: none;
		}
		.pair {
			display: grid;
			grid-template-columns: 1fr 1fr;
			gap: 12px;
			align-items: start;
		}
		.single img {
			max-height: 110mm;
			width: auto;
			max-width: 100%;
		}
	}
	.none {
		border: var(--rule);
		padding: 48px 16px;
		text-align: center;
	}
</style>
