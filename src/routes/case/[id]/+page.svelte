<script>
	import BeforeAfter from '$lib/components/BeforeAfter.svelte';
	import SlopMap from '$lib/components/SlopMap.svelte';
	import {
		REPARE_URL,
		caseNo,
		formatDate,
		imageUrl,
		kindLabel,
		shapeSvg,
		statusLabel
	} from '$lib/meta.js';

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
	<header>
		<div class="bar">
			<a class="label back" href="/">← All cases</a>
			{#if data.admin}
				<a class="btn ghost" href="/case/{c.id}/edit">Edit case</a>
			{/if}
		</div>
		<div class="id">
			<span class="index">{caseNo(c.id)}</span>
			<span class="badge s-{c.status}">{@html shapeSvg(c.status)}{statusLabel(c.status)}</span>
		</div>
		<h1>{c.title}</h1>
		<p class="label">
			{kindLabel(c.kind)} · Spotted {formatDate(c.spotted_on)}{c.place ? ` · ${c.place}` : ''}
		</p>
	</header>

	<div class="cols">
		<div class="photos">
			<BeforeAfter {before} {after} alt={c.title} />
		</div>

		<div class="chart">
			<section>
				<div class="sec-head">
					<span class="n">01</span>
					<h2>Diagnosis</h2>
				</div>
				{#if c.diagnosis}
					<p class="prose">{c.diagnosis}</p>
				{:else}
					<p class="pending">No diagnosis written yet.</p>
				{/if}
			</section>

			<section>
				<div class="sec-head">
					<span class="n">02</span>
					<h2>Treatment</h2>
				</div>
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
					<p class="label">Treated {formatDate(c.treated_on)}</p>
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
				<div class="sec-head">
					<span class="n">03</span>
					<h2>Location</h2>
				</div>
				<div class="minimap">
					<SlopMap cases={[c]} popups={false} singleZoom={16} />
				</div>
				<p class="label">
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
		max-width: 1120px;
		margin: 0 auto;
		padding: 0 16px 96px;
	}
	header {
		padding: 24px 0 32px;
		border-bottom: var(--rule);
		margin-bottom: 32px;
		display: grid;
		gap: 16px;
	}
	.bar {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 16px;
		min-height: 44px;
	}
	.back {
		color: var(--ink);
		text-decoration: none;
	}
	.bar .btn {
		padding: 9px 14px;
		font-size: 12px;
	}
	.id {
		display: flex;
		align-items: center;
		gap: 14px;
		margin-top: 8px;
	}
	.index {
		font-size: clamp(40px, 6vw, 72px);
		font-weight: 900;
		line-height: 0.85;
		letter-spacing: -0.04em;
	}
	.id .badge {
		font-size: 13px;
		padding: 7px 10px;
	}
	h1 {
		font-size: clamp(40px, 8vw, 104px);
		letter-spacing: -0.04em;
	}
	.cols {
		display: grid;
		grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
		gap: 32px;
		align-items: start;
	}
	.chart {
		display: grid;
	}
	section {
		display: grid;
		gap: 14px;
		padding: 20px 0 32px;
		border-top: var(--rule);
	}
	section:first-child {
		border-top: none;
		padding-top: 0;
	}
	.prose {
		font-size: 17px;
		line-height: 1.5;
		white-space: pre-wrap;
		overflow-wrap: anywhere;
	}
	.pending {
		font-size: 17px;
		color: var(--muted);
	}
	.rx {
		list-style: none;
		counter-reset: rx;
		margin: 6px 0 0;
		padding: 0;
		border: var(--rule);
	}
	.rx li {
		counter-increment: rx;
		display: flex;
		align-items: center;
		gap: 14px;
		padding: 12px 14px;
		font-size: 13px;
		font-weight: 700;
		letter-spacing: 0.06em;
		text-transform: uppercase;
	}
	.rx li + li {
		border-top: var(--rule);
	}
	.rx li::before {
		content: counter(rx);
		font-size: 22px;
		font-weight: 900;
		line-height: 1;
		letter-spacing: -0.03em;
	}
	.rx a {
		text-decoration: none;
		border-bottom: 1px solid currentColor;
	}
	.minimap {
		height: 240px;
		border: var(--rule);
		isolation: isolate;
	}
	.label a {
		color: var(--ink);
	}

	@media (max-width: 820px) {
		.cols {
			grid-template-columns: 1fr;
			gap: 32px;
		}
	}
</style>
