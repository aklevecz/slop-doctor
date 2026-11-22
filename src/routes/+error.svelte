<script>
	import { page } from '$app/stores';
</script>

<svelte:head><title>{$page.status} · Slop Doctor</title></svelte:head>

<main>
	<p class="label">Error {$page.status}</p>
	<h1>{$page.status === 404 ? 'No such record' : 'Something went wrong'}</h1>
	<p>{$page.error?.message}</p>
	<a class="btn ghost" href="/">Back to the map</a>
</main>

<style>
	main {
		max-width: 32rem;
		margin: 0 auto;
		padding: 4rem 1rem;
		display: grid;
		gap: 0.75rem;
		justify-items: start;
	}
</style>
