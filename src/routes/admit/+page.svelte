<script>
	import CaseForm from '$lib/components/CaseForm.svelte';

	let { form } = $props();
</script>

<svelte:head><title>New case · Slop Doctor</title></svelte:head>

<main>
	<h1>New case</h1>
	<CaseForm {form} />
</main>

<style>
	main {
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 20px;
	}
</style>
