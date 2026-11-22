<script>
	import CaseForm from '$lib/components/CaseForm.svelte';

	let { form } = $props();
</script>

<svelte:head><title>Admit a case · Slop Doctor</title></svelte:head>

<main>
	<p class="label">Intake</p>
	<h1>Admit a case</h1>
	<p class="lede">Photograph the slop, say what’s wrong with it, and pin where you found it.</p>
	<CaseForm {form} />
</main>

<style>
	main {
		max-width: 44rem;
		margin: 0 auto;
		padding: 2rem 1rem 4rem;
		display: grid;
		gap: 0.5rem;
	}
	.lede {
		color: var(--muted);
		margin-bottom: 1rem;
	}
</style>
