<script>
	import SlopMap from '$lib/components/SlopMap.svelte';
	import { STATUSES, caseNo, formatDate, imageUrl, kindLabel, statusLabel } from '$lib/meta.js';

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
		<div class="intro">
			<h1>Slop, spotted in the wild</h1>
			<p>Every pin is a case: found, diagnosed, treated and written up.</p>
		</div>

		<div class="filters" role="group" aria-label="Filter cases by status">
			<button class="chip" aria-pressed={filter === null} onclick={() => (filter = null)}>
				All <span>{data.cases.length}</span>
			</button>
			{#each STATUSES as s}
				<button
					class="chip s-{s.id}"
					aria-pressed={filter === s.id}
					title={s.blurb}
					onclick={() => (filter = filter === s.id ? null : s.id)}
				>
					<i></i>{s.label} <span>{counts[s.id]}</span>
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
								<span class="badge s-{c.status}">No. {caseNo(c.id)} · {statusLabel(c.status)}</span>
								<strong>{c.title}</strong>
								<span class="meta">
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
							<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">
								<path
									d="M12 22s7-7.1 7-12a7 7 0 1 0-14 0c0 4.9 7 12 7 12z"
									fill="none"
									stroke="currentColor"
									stroke-width="2"
								/>
								<circle cx="12" cy="10" r="2.5" fill="currentColor" />
							</svg>
						</button>
					</li>
				{/each}
			</ul>
		{:else}
			<div class="empty">
				{#if data.cases.length}
					<p>No cases with that status.</p>
				{:else}
					<p><strong>No cases on file yet.</strong></p>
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
		grid-template-columns: 380px 1fr;
		height: calc(100dvh - var(--header-h));
	}
	aside {
		overflow-y: auto;
		border-right: 1px solid var(--line);
		background: var(--card);
	}
	.mapwrap {
		min-width: 0;
		/* Keep Leaflet's stacking inside the map so it never covers the page chrome. */
		isolation: isolate;
	}
	.intro {
		padding: 1.25rem 1rem 0.75rem;
		display: grid;
		gap: 0.3rem;
	}
	h1 {
		font-size: 1.35rem;
		letter-spacing: -0.01em;
	}
	.intro p {
		color: var(--muted);
		font-size: 0.9rem;
	}
	.filters {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		padding: 0.25rem 1rem 0.9rem;
		border-bottom: 1px solid var(--line);
	}
	.chip {
		display: inline-flex;
		align-items: center;
		gap: 0.35rem;
		font: inherit;
		font-size: 0.8rem;
		padding: 0.3rem 0.6rem;
		border-radius: 999px;
		border: 1px solid var(--line);
		background: #fff;
		color: var(--ink);
		cursor: pointer;
	}
	.chip i {
		width: 0.55rem;
		height: 0.55rem;
		border-radius: 50%;
		background: var(--status);
	}
	.chip span {
		font-family: var(--font-mono);
		font-size: 0.72rem;
		color: var(--muted);
	}
	.chip[aria-pressed='true'] {
		background: var(--ink);
		border-color: var(--ink);
		color: #fff;
	}
	.chip[aria-pressed='true'] span {
		color: #d6d6d6;
	}
	ul {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	li {
		display: flex;
		align-items: stretch;
		border-bottom: 1px solid var(--line);
	}
	li.active,
	li:hover {
		background: #fff;
	}
	li a {
		flex: 1;
		min-width: 0;
		display: flex;
		gap: 0.75rem;
		padding: 0.75rem 0 0.75rem 1rem;
		color: inherit;
		text-decoration: none;
	}
	li img,
	.noimg {
		width: 64px;
		height: 64px;
		flex: none;
		object-fit: cover;
		border-radius: 8px;
		border: 1px solid var(--line);
		background: #e6e2d6;
	}
	.text {
		min-width: 0;
		display: grid;
		gap: 0.15rem;
		align-content: center;
	}
	.text strong {
		font-size: 0.95rem;
		line-height: 1.25;
		overflow-wrap: anywhere;
	}
	.meta {
		font-size: 0.78rem;
		color: var(--muted);
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.locate {
		flex: none;
		width: 44px;
		border: none;
		background: none;
		color: var(--muted);
		cursor: pointer;
		display: grid;
		place-items: center;
	}
	.locate:hover {
		color: var(--green);
	}
	.empty {
		padding: 2rem 1rem;
		display: grid;
		gap: 0.5rem;
		justify-items: start;
		color: var(--muted);
		font-size: 0.92rem;
	}
	.empty strong {
		color: var(--ink);
	}
	.empty .btn {
		margin-top: 0.5rem;
	}

	@media (max-width: 760px) {
		main {
			grid-template-columns: 1fr;
			grid-template-rows: 46dvh auto;
			height: auto;
		}
		.mapwrap {
			grid-row: 1;
			border-bottom: 1px solid var(--line);
		}
		aside {
			grid-row: 2;
			overflow: visible;
			border-right: none;
		}
	}
</style>
