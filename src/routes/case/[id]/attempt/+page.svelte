<script>
	import AttemptForm from '#lib/components/AttemptForm.svelte';
	import { caseNo } from '#lib/meta.js';

	let { data, form } = $props();
</script>

<svelte:head><title>New attempt on case {caseNo(data.c.id)} · Slop Doctor</title></svelte:head>

<main>
	<h1>New attempt · {caseNo(data.c.id)} {data.c.title}</h1>
	<AttemptForm c={data.c} {form} />
</main>

<style>
	main {
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 20px;
	}
</style>
