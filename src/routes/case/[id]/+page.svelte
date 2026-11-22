<script>
	import BeforeAfter from '$lib/components/BeforeAfter.svelte';
	import SlopMap from '$lib/components/SlopMap.svelte';
	import { REPARE_URL, caseNo, formatDate, imageUrl, kindLabel, statusLabel } from '$lib/meta.js';

	let { data } = $props();
	let c = $derived(data.c);
	let before = $derived(imageUrl(c.before_key));
	let after = $derived(imageUrl(c.after_key));
	let osm = $derived(
		`https://www.openstreetmap.org/?mlat=${c.lat}&mlon=${c.lng}#map=18/${c.lat}/${c.lng}`
	);
</script>

<svelte:head>
	<title>Case {caseNo(c.id)}: {c.title} · Slop Doctor</title>
	<meta name="description" content={c.diagnosis.slice(0, 160) || `Slop case ${caseNo(c.id)}`} />
</svelte:head>

<main>
	<a class="back" href="/">← All cases</a>

	<header>
		<div class="topline">
			<span class="label">Case No. {caseNo(c.id)}</span>
			<span class="badge s-{c.status}">{statusLabel(c.status)}</span>
		</div>
		<h1>{c.title}</h1>
		<p class="meta">
			{kindLabel(c.kind)} · spotted {formatDate(c.spotted_on)}{c.place ? ` · ${c.place}` : ''}
		</p>
		{#if data.admin}
			<a class="btn ghost edit" href="/case/{c.id}/edit">Edit case</a>
		{/if}
	</header>

	<div class="cols">
		<div class="photos">
			<BeforeAfter {before} {after} alt={c.title} />
		</div>

		<div class="chart">
			<section>
				<h2 class="label">Diagnosis</h2>
				{#if c.diagnosis}
					<p class="prose">{c.diagnosis}</p>
				{:else}
					<p class="pending">No diagnosis written yet.</p>
				{/if}
			</section>

			<section>
				<h2 class="label">Treatment</h2>
				{#if c.treatment}
					<p class="prose">{c.treatment}</p>
				{:else if c.status === 'cured'}
					<p class="pending">Fixed, but no treatment notes written yet.</p>
				{:else if c.status === 'treating'}
					<p class="pending">A fix is in progress.</p>
				{:else}
					<p class="pending">Not treated yet.</p>
				{/if}
				{#if c.treated_on}
					<p class="meta">Treated {formatDate(c.treated_on)}</p>
				{/if}

				{#if data.admin && !after}
					<ol class="rx">
						<li>
							{#if before}
								<a href={before} download="slop-case-{caseNo(c.id)}">Download the photo</a>
							{:else}
								Add a photo of the slop
							{/if}
						</li>
						<li>
							<a href={REPARE_URL} target="_blank" rel="noopener">Fix it in Repare ↗</a>
						</li>
						<li><a href="/case/{c.id}/edit#after">File the fixed image and notes</a></li>
					</ol>
				{/if}
			</section>

			<section>
				<h2 class="label">Location</h2>
				<div class="minimap">
					<SlopMap cases={[c]} popups={false} singleZoom={16} />
				</div>
				<p class="meta">
					{#if c.place}{c.place} ·
					{/if}
					<a href={osm} target="_blank" rel="noopener">
						{c.lat.toFixed(5)}, {c.lng.toFixed(5)} ↗
					</a>
				</p>
			</section>
		</div>
	</div>
</main>

<style>
	main {
		max-width: 68rem;
		margin: 0 auto;
		padding: 1.25rem 1rem 4rem;
	}
	.back {
		font-size: 0.85rem;
		color: var(--muted);
		text-decoration: none;
	}
	.back:hover {
		color: var(--ink);
	}
	header {
		position: relative;
		margin: 1rem 0 1.5rem;
		padding-bottom: 1.25rem;
		border-bottom: 1px solid var(--line);
		display: grid;
		gap: 0.4rem;
	}
	.topline {
		display: flex;
		align-items: center;
		gap: 0.9rem;
		flex-wrap: wrap;
	}
	h1 {
		font-size: clamp(1.6rem, 4vw, 2.4rem);
		letter-spacing: -0.02em;
		overflow-wrap: anywhere;
	}
	.meta {
		font-size: 0.88rem;
		color: var(--muted);
	}
	.edit {
		justify-self: start;
		margin-top: 0.5rem;
	}
	.cols {
		display: grid;
		grid-template-columns: minmax(0, 1.25fr) minmax(0, 1fr);
		gap: 2rem;
		align-items: start;
	}
	.chart {
		display: grid;
		gap: 1.5rem;
	}
	section {
		display: grid;
		gap: 0.5rem;
	}
	h2.label {
		font-weight: 400;
	}
	.prose {
		white-space: pre-wrap;
		overflow-wrap: anywhere;
	}
	.pending {
		color: var(--muted);
		font-style: italic;
	}
	.rx {
		margin: 0.5rem 0 0;
		padding: 0.9rem 1rem 0.9rem 2.25rem;
		border: 1px solid var(--line);
		border-radius: 10px;
		background: var(--card);
		display: grid;
		gap: 0.3rem;
		font-size: 0.92rem;
	}
	.rx a {
		font-weight: 600;
	}
	.minimap {
		height: 220px;
		border: 1px solid var(--line);
		border-radius: 10px;
		overflow: hidden;
		isolation: isolate;
	}

	@media (max-width: 820px) {
		.cols {
			grid-template-columns: 1fr;
			gap: 1.5rem;
		}
	}
	@media (min-width: 821px) {
		.edit {
			position: absolute;
			right: 0;
			top: 0;
			margin: 0;
		}
	}
</style>
