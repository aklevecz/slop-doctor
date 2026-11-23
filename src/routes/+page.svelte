<script>
	import SlopMap from '$lib/components/SlopMap.svelte';
	import {
		STATUSES,
		caseNo,
		formatDate,
		imageUrl,
		kindLabel,
		shapeSvg,
		statusLabel
	} from '$lib/meta.js';

	let { data } = $props();

	/** @type {string | null} */
	let filter = $state(null);
	/** @type {number | null} */
	let activeId = $state(null);
	/** @type {SlopMap | undefined} */
	let map = $state();

	let shown = $derived(filter ? data.cases.filter((c) => c.status === filter) : data.cases);
	let counts = $derived(
		Object.fromEntries(
			STATUSES.map((s) => [s.id, data.cases.filter((c) => c.status === s.id).length])
		)
	);
</script>

<svelte:head>
	<title>Slop Doctor</title>
	<meta
		name="description"
		content="A map of slop spotted in the real world, with each case diagnosed, treated and documented."
	/>
</svelte:head>

<main>
	<aside>
		<div class="masthead">
			<h1>Slop, spotted in the wild</h1>
			<p>Every mark on the map is a case: found, diagnosed, treated and written up.</p>
		</div>

		<div class="filters" role="group" aria-label="Filter cases by status">
			<button aria-pressed={filter === null} onclick={() => (filter = null)}>
				<span class="name">All cases</span>
				<span class="count">{data.cases.length}</span>
			</button>
			{#each STATUSES as s}
				<button
					class="s-{s.id}"
					aria-pressed={filter === s.id}
					title={s.blurb}
					onclick={() => (filter = filter === s.id ? null : s.id)}
				>
					<span class="name">{@html shapeSvg(s.id)}{s.label}</span>
					<span class="count">{counts[s.id]}</span>
				</button>
			{/each}
		</div>

		{#if shown.length}
			<ul>
				{#each shown as c (c.id)}
					<li class:active={activeId === c.id}>
						<a
							href="/case/{c.id}"
							onmouseenter={() => (activeId = c.id)}
							onmouseleave={() => (activeId = null)}
						>
							{#if c.before_key}
								<img src={imageUrl(c.before_key)} alt="" loading="lazy" />
							{:else}
								<div class="noimg"></div>
							{/if}
							<div class="text">
								<div class="top">
									<span class="index">{caseNo(c.id)}</span>
									<span class="badge s-{c.status}">{statusLabel(c.status)}</span>
								</div>
								<h2>{c.title}</h2>
								<span class="label meta">
									{kindLabel(c.kind)} · {formatDate(c.spotted_on)}{c.place ? ` · ${c.place}` : ''}
								</span>
							</div>
						</a>
						<button
							class="locate"
							onclick={() => map?.focus(c.id)}
							aria-label="Show {c.title} on the map"
							title="Show on map"
						>
							<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
								<circle
									cx="12"
									cy="12"
									r="7"
									fill="none"
									stroke="currentColor"
									stroke-width="2.5"
								/>
								<path d="M12 0v6M12 18v6M0 12h6M18 12h6" stroke="currentColor" stroke-width="2.5" />
							</svg>
						</button>
					</li>
				{/each}
			</ul>
		{:else}
			<div class="empty">
				{#if data.cases.length}
					<p class="label">No cases with that status.</p>
				{:else}
					<h2>No cases on file</h2>
					<p>
						{#if data.admin}
							Spot some slop, take a photo, and admit the first case.
						{:else}
							Sign in to admit the first case.
						{/if}
					</p>
					<a class="btn" href={data.admin ? '/admit' : '/login?next=/admit'}>Admit a case</a>
				{/if}
			</div>
		{/if}
	</aside>

	<div class="mapwrap">
		<SlopMap bind:this={map} cases={shown} bind:activeId />
	</div>
</main>

<style>
	main {
		display: grid;
		grid-template-columns: 420px 1fr;
		height: calc(100dvh - var(--header-h));
	}
	aside {
		overflow-y: auto;
		border-right: var(--rule);
	}
	.mapwrap {
		min-width: 0;
		/* Keep Leaflet's stacking inside the map so it never covers the page chrome. */
		isolation: isolate;
	}
	.masthead {
		padding: 28px 16px 24px;
		display: grid;
		gap: 14px;
	}
	h1 {
		font-size: clamp(40px, 4.4vw, 56px);
		letter-spacing: -0.03em;
	}
	.masthead p {
		font-size: 16px;
		line-height: 1.4;
		max-width: 24em;
	}

	/* 2x2 block of filter cells sharing their rules */
	.filters {
		display: grid;
		grid-template-columns: 1fr 1fr;
		border-top: var(--rule);
		border-bottom: var(--rule);
	}
	.filters button {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 8px;
		font: inherit;
		padding: 12px 16px;
		border: none;
		border-radius: 0;
		background: var(--bg);
		color: var(--ink);
		cursor: pointer;
		text-align: left;
	}
	.filters button:nth-child(odd) {
		border-right: var(--rule);
	}
	.filters button:nth-child(-n + 2) {
		border-bottom: var(--rule);
	}
	.filters .name {
		display: flex;
		align-items: center;
		gap: 8px;
		font-size: 12px;
		font-weight: 700;
		letter-spacing: 0.08em;
		text-transform: uppercase;
	}
	.filters .count {
		font-size: 22px;
		font-weight: 900;
		line-height: 1;
		letter-spacing: -0.03em;
	}
	.filters button:hover,
	.filters button[aria-pressed='true'] {
		background: var(--ink);
		color: var(--bg);
	}
	.filters button:focus-visible {
		outline-offset: -3px;
	}
	/* Keep the shape's outline visible on the inverted cell. */
	.filters button:hover :global(.shape *),
	.filters button[aria-pressed='true'] :global(.shape *) {
		stroke: var(--bg);
	}

	ul {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	li {
		display: flex;
		align-items: stretch;
		border-bottom: var(--rule);
	}
	li a {
		flex: 1;
		min-width: 0;
		display: flex;
		gap: 14px;
		padding: 16px 0 16px 16px;
		text-decoration: none;
	}
	li img,
	.noimg {
		width: 84px;
		height: 84px;
		flex: none;
		object-fit: cover;
		border: var(--rule);
		background: #e9e9e9;
	}
	.text {
		min-width: 0;
		display: grid;
		gap: 6px;
		align-content: start;
	}
	.top {
		display: flex;
		align-items: center;
		gap: 10px;
	}
	.index {
		font-size: 22px;
		font-weight: 900;
		line-height: 1;
		letter-spacing: -0.03em;
	}
	li h2 {
		font-size: 19px;
		line-height: 1;
	}
	li.active h2,
	li a:hover h2 {
		text-decoration: underline;
		text-decoration-thickness: 2px;
		text-underline-offset: 3px;
	}
	.meta {
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
		font-size: 11px;
	}
	.locate {
		flex: none;
		width: 52px;
		border: none;
		border-left: var(--rule);
		border-radius: 0;
		background: var(--bg);
		color: var(--ink);
		cursor: pointer;
		display: grid;
		place-items: center;
	}
	.locate:hover {
		background: var(--ink);
		color: var(--bg);
	}
	.locate:focus-visible {
		outline-offset: -3px;
	}
	.empty {
		padding: 28px 16px;
		display: grid;
		gap: 12px;
		justify-items: start;
	}
	.empty h2 {
		font-size: 26px;
	}

	@media (max-width: 800px) {
		main {
			grid-template-columns: 1fr;
			grid-template-rows: 46dvh auto;
			height: auto;
		}
		.mapwrap {
			grid-row: 1;
			border-bottom: var(--rule);
		}
		aside {
			grid-row: 2;
			overflow: visible;
			border-right: none;
		}
	}
</style>
