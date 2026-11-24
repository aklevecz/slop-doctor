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

	// The view is linkable: ?status=cured narrows the list, ?q=menu searches it,
	// ?sort=oldest reverses it, and ?case=7 opens that case's popup.
	const linked = untrack(() => {
		const params = page.url.searchParams;
		const status = params.get('status');
		const id = Number(params.get('case'));
		return {
			status: STATUSES.some((s) => s.id === status) ? status : null,
			id: Number.isInteger(id) && id > 0 ? id : null,
			query: (params.get('q') ?? '').slice(0, 100),
			oldestFirst: params.get('sort') === 'oldest'
		};
	});

	/** @type {string | null} */
	let filter = $state(linked.status);
	/** The case whose popup is open. @type {number | null} */
	let openId = $state(linked.id);
	/** The case whose pin is highlighted (popup open, or its row hovered). @type {number | null} */
	let activeId = $state(null);
	let query = $state(linked.query);
	let oldestFirst = $state(linked.oldestFirst);

	/** Keeps the address bar in step without adding history entries or re-running the loader. */
	function sync() {
		// Read the real address: a shallow navigation doesn't update `page.url`.
		const url = new URL(location.href);
		if (filter) url.searchParams.set('status', filter);
		else url.searchParams.delete('status');
		if (openId) url.searchParams.set('case', String(openId));
		else url.searchParams.delete('case');
		if (query.trim()) url.searchParams.set('q', query.trim());
		else url.searchParams.delete('q');
		if (oldestFirst) url.searchParams.set('sort', 'oldest');
		else url.searchParams.delete('sort');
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

	/** @type {ReturnType<typeof setTimeout> | undefined} */
	let typing;
	/** While typing, update the address bar once the typing pauses. */
	function syncSoon() {
		clearTimeout(typing);
		typing = setTimeout(sync, 300);
	}

	function flipOrder() {
		oldestFirst = !oldestFirst;
		sync();
	}

	/** @type {SlopMap | undefined} */
	let map = $state();

	const about =
		'A map of slop spotted in the real world, with each case diagnosed, treated and documented.';
	// A pasted link to the map previews with the most recent case's photo.
	let cover = $derived(imageUrl(data.cases.find((c) => c.before_key)?.before_key));

	// Search matches every typed word against the case number, name, place, diagnosis and kind.
	let terms = $derived(query.toLowerCase().split(/\s+/).filter(Boolean));
	let matching = $derived(
		terms.length
			? data.cases.filter((c) => {
					const text =
						`${caseNo(c.id)} ${c.title} ${c.place} ${c.diagnosis} ${kindLabel(c.kind)}`.toLowerCase();
					return terms.every((term) => text.includes(term));
				})
			: data.cases
	);
	// Cases arrive newest first.
	let shown = $derived.by(() => {
		const list = filter ? matching.filter((c) => c.status === filter) : matching;
		return oldestFirst ? [...list].reverse() : list;
	});
	let counts = $derived(
		Object.fromEntries(
			STATUSES.map((s) => [s.id, matching.filter((c) => c.status === s.id).length])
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
				<span class="count">{matching.length}</span>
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

		{#if data.cases.length}
			<div class="tools">
				<label class="label" for="q">Search</label>
				<input
					id="q"
					type="search"
					maxlength="100"
					autocomplete="off"
					bind:value={query}
					oninput={syncSoon}
				/>
				<button onclick={flipOrder} aria-label="Order: {oldestFirst ? 'oldest' : 'newest'} first">
					{oldestFirst ? 'Oldest' : 'Newest'}
				</button>
			</div>
		{/if}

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
				<p class="label">{data.cases.length ? 'No cases match' : 'No cases yet'}</p>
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

	/* Search and order share one row under the filters. */
	.tools {
		display: grid;
		grid-template-columns: auto minmax(0, 1fr) auto;
		align-items: stretch;
		height: 40px;
		padding-left: var(--gutter);
		border-bottom: var(--rule);
	}
	.tools label {
		display: flex;
		align-items: center;
		padding-right: 10px;
	}
	.tools input {
		min-width: 0;
		font: inherit;
		/* 16px keeps phones from zooming the page when the field is focused. */
		font-size: 16px;
		color: var(--ink);
		background: var(--bg);
		border: none;
		border-radius: 0;
		padding: 0 8px 0 0;
	}
	.tools button {
		font: inherit;
		font-size: 11px;
		font-weight: 700;
		text-transform: uppercase;
		padding: 0 12px;
		border: none;
		border-left: var(--rule);
		border-radius: 0;
		background: var(--bg);
		color: var(--ink);
		cursor: pointer;
	}
	.tools button:hover {
		background: var(--ink);
		color: var(--bg);
	}
	.tools input:focus-visible,
	.tools button:focus-visible {
		outline-offset: -3px;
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
