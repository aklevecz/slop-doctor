<script>
	import { enhance } from '$app/forms';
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
	let attempts = $derived(data.attempts);

	// The big comparison shows one attempt's result against the original: the one picked
	// from the log, or else the latest that worked, or else the latest with an image.
	/** @type {number | null} */
	let picked = $state(null);
	let withImage = $derived(attempts.filter((a) => a.image_key));
	let shown = $derived(
		withImage.find((a) => a.id === picked) ??
			withImage.findLast((a) => a.worked) ??
			withImage.at(-1) ??
			null
	);
	let after = $derived(imageUrl(shown?.image_key));
	let afterLabel = $derived(
		!shown || shown.worked ? 'After' : `Attempt ${attempts.indexOf(shown) + 1}`
	);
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
			<div class="actions">
				<button class="btn ghost" onclick={() => window.print()}>Print</button>
				{#if data.admin}
					<a class="btn ghost" href="/case/{c.id}/edit">Edit</a>
				{/if}
			</div>
		</div>
		<div class="meta">
			<span class="badge s-{c.status}">{statusLabel(c.status)}</span>
			<span class="label">
				{kindLabel(c.kind)} · {formatDate(c.spotted_on)}{c.place ? ` · ${c.place}` : ''}
			</span>
		</div>
	</header>

	<div class="cols">
		<BeforeAfter {before} {after} {afterLabel} alt={c.title} />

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
				<h2 class="label">Treatment</h2>
				{#if attempts.length}
					<ol class="attempts" class:thumbs={withImage.length > 0}>
						{#each attempts as a, i (a.id)}
							<li>
								{#if a.image_key}
									<button
										class="thumb"
										aria-pressed={shown?.id === a.id}
										aria-label="Compare attempt {i + 1} with the original"
										onclick={() => (picked = a.id)}
									>
										<img src={imageUrl(a.image_key)} alt="" loading="lazy" />
									</button>
								{/if}
								<div class="attempt">
									<div class="meta">
										<span class="badge {a.worked ? 's-cured' : 's-treating'}">
											{a.worked ? 'Fixed' : 'Didn’t work'}
										</span>
										<span class="label">Attempt {i + 1} · {formatDate(a.attempted_on)}</span>
										{#if data.admin}
											<a class="label edit" href="/case/{c.id}/attempt/{a.id}">Edit</a>
											<form
												method="POST"
												action="?/deleteAttempt"
												use:enhance={({ cancel }) => {
													if (!confirm(`Delete attempt ${i + 1}? This can’t be undone.`)) cancel();
												}}
											>
												<input type="hidden" name="attempt" value={a.id} />
												<button class="label remove">Delete</button>
											</form>
										{/if}
									</div>
									{#if a.notes}<p class="prose">{a.notes}</p>{/if}
								</div>
							</li>
						{/each}
					</ol>
				{:else if !data.admin}
					<p>—</p>
				{/if}

				{#if data.admin}
					<div class="rx">
						{#if before}
							<a class="btn ghost" href={before} download="slop-case-{caseNo(c.id)}">
								Download photo
							</a>
						{/if}
						<a class="btn ghost" href={REPARE_URL} target="_blank" rel="noopener">
							Open Repare ↗
						</a>
						<a class="btn" href="/case/{c.id}/attempt">Add attempt</a>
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

	<p class="label print-only">{shareUrl}</p>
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
	.attempts {
		list-style: none;
		margin: 0;
		padding: 0;
		display: grid;
		gap: 12px;
	}
	.attempts li {
		display: grid;
		gap: 12px;
		align-items: start;
	}
	/* With result images in the log, every row keeps the image column so notes line up. */
	.attempts.thumbs li {
		grid-template-columns: 64px minmax(0, 1fr);
	}
	.attempts.thumbs .attempt {
		grid-column: 2;
	}
	.thumb {
		grid-column: 1;
		padding: 0;
		border: var(--rule);
		border-radius: 0;
		background: var(--bg);
		cursor: pointer;
	}
	.thumb img {
		width: 60px;
		height: 60px;
		object-fit: cover;
	}
	/* The attempt on show in the comparison gets a solid bar under its image. */
	.thumb[aria-pressed='true'] {
		box-shadow: 0 4px 0 var(--ink);
	}
	.attempt {
		display: grid;
		gap: 6px;
		min-width: 0;
	}
	.edit {
		color: var(--ink);
	}
	.remove {
		font-family: inherit;
		padding: 0;
		border: none;
		border-bottom: 1px solid currentColor;
		border-radius: 0;
		background: none;
		color: var(--ink);
		cursor: pointer;
	}
	.rx {
		display: flex;
		flex-wrap: wrap;
		gap: 8px;
	}
	.attempts + .rx {
		margin-top: 8px;
	}
	.minimap {
		height: 220px;
		border: var(--rule);
		isolation: isolate;
	}
	.label a {
		color: var(--ink);
	}

	.actions {
		display: flex;
		gap: 8px;
		flex: none;
	}

	@media (max-width: 820px) {
		.cols {
			grid-template-columns: 1fr;
		}
	}

	/* On paper: one column, photos first, no map (tiles don't print reliably) and none of
	   the controls. The coordinates and the page's address are printed as text instead. */
	@media print {
		main {
			padding: 16px 0 0;
		}
		.cols {
			grid-template-columns: 1fr;
		}
		.minimap,
		.edit,
		.attempts form {
			display: none;
		}
		section,
		.attempts li {
			break-inside: avoid;
		}
		.attempts.thumbs li {
			grid-template-columns: 34mm minmax(0, 1fr);
		}
		.thumb {
			box-shadow: none !important;
		}
		.thumb img {
			width: 100%;
			height: auto;
		}
		.print-only {
			margin-top: 16px;
			padding-top: 8px;
			border-top: var(--rule);
			/* An address has to stay in its own letter case. */
			text-transform: none;
		}
	}
</style>
