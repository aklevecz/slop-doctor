<script>
	import AttemptForm from '#lib/components/AttemptForm.svelte';
	import { caseNo } from '#lib/meta.js';

	let { data, form } = $props();
</script>

<svelte:head>
	<title>Edit attempt {data.number} on case {caseNo(data.c.id)} · Slop Doctor</title>
</svelte:head>

<main>
	<h1>Edit attempt {data.number} · {caseNo(data.c.id)} {data.c.title}</h1>
	<AttemptForm c={data.c} existing={data.attempt} {form} />
</main>

<style>
	main {
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 20px;
	}
</style>
