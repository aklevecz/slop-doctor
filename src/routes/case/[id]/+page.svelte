<script>
	import BeforeAfter from '#lib/components/BeforeAfter.svelte';
	import SlopMap from '#lib/components/SlopMap.svelte';
	import {
		REPARE_URL,
		caseNo,
		formatDate,
		imageUrl,
		kindLabel,
		statusLabel,
		summarise
	} from '#lib/meta.js';

	let { data } = $props();
	let c = $derived(data.c);
	let before = $derived(imageUrl(c.before_key));
	let after = $derived(imageUrl(c.after_key));
	let osm = $derived(
		`https://www.openstreetmap.org/?mlat=${c.lat}&mlon=${c.lng}#map=18/${c.lat}/${c.lng}`
	);

	// What a pasted link shows: the case name, what's wrong with it, and the photo of the slop.
	let shareTitle = $derived(`${caseNo(c.id)} ${c.title}`);
	let shareText = $derived(
		summarise(c.diagnosis) ||
			[statusLabel(c.status), kindLabel(c.kind), c.place].filter(Boolean).join(' · ')
	);
	let shareUrl = $derived(`${data.origin}/case/${c.id}`);
</script>

<svelte:head>
	<title>{shareTitle} · Slop Doctor</title>
	<meta name="description" content={shareText} />
	<link rel="canonical" href={shareUrl} />
	<meta property="og:site_name" content="Slop Doctor" />
	<meta property="og:type" content="article" />
	<meta property="og:title" content={shareTitle} />
	<meta property="og:description" content={shareText} />
	<meta property="og:url" content={shareUrl} />
	{#if before}
		<meta property="og:image" content={data.origin + before} />
		<meta property="og:image:alt" content="The slop as spotted: {c.title}" />
		<meta name="twitter:card" content="summary_large_image" />
	{:else}
		<meta name="twitter:card" content="summary" />
	{/if}
</svelte:head>

<main>
	<header>
		<div class="head">
			<h1>{caseNo(c.id)} {c.title}</h1>
			{#if data.admin}
				<a class="btn ghost" href="/case/{c.id}/edit">Edit</a>
			{/if}
		</div>
		<div class="meta">
			<span class="badge s-{c.status}">{statusLabel(c.status)}</span>
			<span class="label">
				{kindLabel(c.kind)} · {formatDate(c.spotted_on)}{c.place ? ` · ${c.place}` : ''}
			</span>
		</div>
	</header>

	<div class="cols">
		<BeforeAfter {before} {after} alt={c.title} />

		<div class="chart">
			<section>
				<h2 class="label">Diagnosis</h2>
				{#if c.diagnosis}
					<p class="prose">{c.diagnosis}</p>
				{:else}
					<p>—</p>
				{/if}
			</section>

			<section>
				<h2 class="label">
					Treatment{c.treated_on ? ` · ${formatDate(c.treated_on)}` : ''}
				</h2>
				{#if c.treatment}
					<p class="prose">{c.treatment}</p>
				{:else if !(data.admin && !after)}
					<p>—</p>
				{/if}

				{#if data.admin && !after}
					<div class="rx">
						{#if before}
							<a class="btn ghost" href={before} download="slop-case-{caseNo(c.id)}">
								Download photo
							</a>
						{/if}
						<a class="btn ghost" href={REPARE_URL} target="_blank" rel="noopener">
							Open Repare ↗
						</a>
						<a class="btn" href="/case/{c.id}/edit#after">Add fixed image</a>
					</div>
				{/if}
			</section>

			<section>
				<h2 class="label">Location</h2>
				<div class="minimap">
					<SlopMap cases={[c]} popups={false} singleZoom={16} />
				</div>
				<p class="label">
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
		padding: 24px var(--gutter) 64px;
	}
	header {
		display: grid;
		gap: 10px;
		padding-bottom: 20px;
		border-bottom: var(--rule);
		margin-bottom: 20px;
	}
	.head {
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: 16px;
	}
	.meta {
		display: flex;
		align-items: center;
		gap: 8px;
		flex-wrap: wrap;
	}
	.cols {
		display: grid;
		grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
		gap: 24px;
		align-items: start;
	}
	.chart {
		display: grid;
	}
	section {
		display: grid;
		gap: 8px;
		padding: 16px 0 20px;
		border-top: var(--rule);
	}
	section:first-child {
		border-top: none;
		padding-top: 0;
	}
	.prose {
		white-space: pre-wrap;
		overflow-wrap: anywhere;
	}
	.rx {
		display: flex;
		flex-wrap: wrap;
		gap: 8px;
	}
	.minimap {
		height: 220px;
		border: var(--rule);
		isolation: isolate;
	}
	.label a {
		color: var(--ink);
	}

	@media (max-width: 820px) {
		.cols {
			grid-template-columns: 1fr;
		}
	}
</style>
