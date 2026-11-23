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
		gap: 10px;
	}
	.frame {
		position: relative;
		overflow: hidden;
		border: var(--rule);
		background: #e9e9e9;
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
		width: 40px;
		height: 40px;
		background: var(--ink);
		color: var(--bg);
		border: 2px solid var(--bg);
		display: grid;
		place-items: center;
		font-size: 16px;
		font-weight: 700;
	}
	.tag {
		position: absolute;
		top: 0;
		font-size: 11px;
		font-weight: 700;
		letter-spacing: 0.1em;
		text-transform: uppercase;
		line-height: 1;
		background: var(--ink);
		color: var(--bg);
		padding: 8px 10px;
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
	.none {
		border: var(--rule);
		padding: 64px 16px;
		text-align: center;
	}
</style>
