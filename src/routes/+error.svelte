<script>
	import { page } from '$app/stores';
</script>

<svelte:head><title>{$page.status} · Slop Doctor</title></svelte:head>

<main>
	<p class="code">{$page.status}</p>
	<h1>{$page.status === 404 ? 'No such record' : 'Something went wrong'}</h1>
	<p>{$page.error?.message}</p>
	<a class="btn" href="/">Back to the map</a>
</main>

<style>
	main {
		max-width: 1120px;
		margin: 0 auto;
		padding: 48px 16px 96px;
		display: grid;
		gap: 16px;
		justify-items: start;
	}
	.code {
		font-size: clamp(96px, 22vw, 240px);
		font-weight: 900;
		line-height: 0.85;
		letter-spacing: -0.05em;
	}
	h1 {
		font-size: clamp(28px, 5vw, 56px);
	}
</style>
