<script>
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { untrack } from 'svelte';
	import SlopMap from '#lib/components/SlopMap.svelte';
	import {
		STATUSES,
		caseNo,
		formatDate,
		imageUrl,
		kindLabel,
		shapeSvg,
		statusLabel
	} from '#lib/meta.js';

	let { data } = $props();

	// The view is linkable: ?status=cured narrows the list, ?case=7 opens that case's popup.
	const linked = untrack(() => {
		const status = page.url.searchParams.get('status');
		const id = Number(page.url.searchParams.get('case'));
		return {
			status: STATUSES.some((s) => s.id === status) ? status : null,
			id: Number.isInteger(id) && id > 0 ? id : null
		};
	});

	/** @type {string | null} */
	let filter = $state(linked.status);
	/** The case whose popup is open. @type {number | null} */
	let openId = $state(linked.id);
	/** The case whose pin is highlighted (popup open, or its row hovered). @type {number | null} */
	let activeId = $state(null);

	/** Keeps the address bar in step without adding history entries or re-running the loader. */
	function sync() {
		// Read the real address: a shallow navigation doesn't update `page.url`.
		const url = new URL(location.href);
		if (filter) url.searchParams.set('status', filter);
		else url.searchParams.delete('status');
		if (openId) url.searchParams.set('case', String(openId));
		else url.searchParams.delete('case');
		if (url.search !== location.search) goto(url, { shallow: true, replace: true });
	}

	/** @param {string | null} status */
	function setFilter(status) {
		filter = status;
		sync();
	}

	/** @param {number | null} id */
	function setOpen(id) {
		openId = id;
		sync();
	}
	/** @type {SlopMap | undefined} */
	let map = $state();

	const about =
		'A map of slop spotted in the real world, with each case diagnosed, treated and documented.';
	// A pasted link to the map previews with the most recent case's photo.
	let cover = $derived(imageUrl(data.cases.find((c) => c.before_key)?.before_key));

	let shown = $derived(filter ? data.cases.filter((c) => c.status === filter) : data.cases);
	let counts = $derived(
		Object.fromEntries(
			STATUSES.map((s) => [s.id, data.cases.filter((c) => c.status === s.id).length])
		)
	);
</script>

<svelte:head>
	<title>Slop Doctor</title>
	<meta name="description" content={about} />
	<link rel="canonical" href="{data.origin}/" />
	<meta property="og:site_name" content="Slop Doctor" />
	<meta property="og:type" content="website" />
	<meta property="og:title" content="Slop Doctor" />
	<meta property="og:description" content={about} />
	<meta property="og:url" content="{data.origin}/" />
	{#if cover}
		<meta property="og:image" content={data.origin + cover} />
		<meta name="twitter:card" content="summary_large_image" />
	{:else}
		<meta name="twitter:card" content="summary" />
	{/if}
</svelte:head>

<main>
	<aside>
		<h1 class="sr-only">Cases</h1>

		<div class="filters" role="group" aria-label="Filter cases by status">
			<button aria-pressed={filter === null} onclick={() => setFilter(null)}>
				<span class="name">All</span>
				<span class="count">{data.cases.length}</span>
			</button>
			{#each STATUSES as s}
				<button
					class="s-{s.id}"
					aria-pressed={filter === s.id}
					onclick={() => setFilter(filter === s.id ? null : s.id)}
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
								<h2>{caseNo(c.id)} {c.title}</h2>
								<div class="meta">
									<span class="badge s-{c.status}">{statusLabel(c.status)}</span>
									<span class="label">{kindLabel(c.kind)} · {formatDate(c.spotted_on)}</span>
								</div>
							</div>
						</a>
						<button
							class="locate"
							onclick={() => map?.focus(c.id)}
							aria-label="Show {c.title} on the map"
							title="Show on map"
						>
							<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true">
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
				<p class="label">{data.cases.length ? 'No cases with that status' : 'No cases yet'}</p>
				{#if !data.cases.length}
					<a class="btn" href={data.admin ? '/admit' : '/login?next=/admit'}>New case</a>
				{/if}
			</div>
		{/if}
	</aside>

	<div class="mapwrap">
		<SlopMap bind:this={map} cases={shown} bind:activeId initialId={linked.id} onpopup={setOpen} />
	</div>
</main>

<style>
	main {
		display: grid;
		grid-template-columns: 360px 1fr;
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

	/* 2x2 block of filter cells sharing their rules */
	.filters {
		display: grid;
		grid-template-columns: 1fr 1fr;
		border-bottom: var(--rule);
	}
	.filters button {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 8px;
		height: 40px;
		font: inherit;
		padding: 0 var(--gutter);
		border: none;
		border-radius: 0;
		background: var(--bg);
		color: var(--ink);
		cursor: pointer;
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
		gap: 7px;
		font-size: 11px;
		font-weight: 700;
		text-transform: uppercase;
	}
	.filters .name :global(.shape) {
		width: 11px;
		height: 11px;
	}
	.filters .count {
		font-size: 13px;
		font-weight: 900;
		font-variant-numeric: tabular-nums;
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
		display: grid;
		grid-template-columns: 52px minmax(0, 1fr);
		gap: 12px;
		align-items: center;
		padding: 12px 12px 12px var(--gutter);
		text-decoration: none;
	}
	li img,
	.noimg {
		width: 52px;
		height: 52px;
		object-fit: cover;
		border: var(--rule);
		background: var(--blank);
	}
	.text {
		min-width: 0;
		display: grid;
		gap: 6px;
	}
	li h2 {
		font-size: 13px;
		line-height: 1.2;
	}
	li.active h2,
	li a:hover h2 {
		text-decoration: underline;
		text-underline-offset: 2px;
	}
	.meta {
		display: flex;
		align-items: center;
		gap: 8px;
		min-width: 0;
	}
	.meta .label {
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.locate {
		flex: none;
		width: 40px;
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
		padding: 16px var(--gutter);
		display: grid;
		gap: 12px;
		justify-items: start;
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
