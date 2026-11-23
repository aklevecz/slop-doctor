<script>
	import { page } from '$app/stores';
</script>

<svelte:head><title>{$page.status} · Slop Doctor</title></svelte:head>

<main>
	<h1>{$page.status} · {$page.status === 404 ? 'Not found' : 'Something went wrong'}</h1>
	<p>{$page.error?.message}</p>
	<a class="btn" href="/">Back to the map</a>
</main>

<style>
	main {
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 12px;
		justify-items: start;
	}
</style>
