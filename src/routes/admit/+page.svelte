<script>
	import CaseForm from '$lib/components/CaseForm.svelte';

	let { form } = $props();
</script>

<svelte:head><title>Admit a case · Slop Doctor</title></svelte:head>

<main>
	<header>
		<a class="label back" href="/">← All cases</a>
		<h1>Admit a case</h1>
		<p class="thesis">
			Photograph the slop, say what’s wrong with it, and mark where you found it.
		</p>
	</header>
	<CaseForm {form} />
</main>

<style>
	main {
		max-width: 800px;
		margin: 0 auto;
		padding: 0 16px 96px;
	}
	header {
		padding: 40px 0 32px;
		display: grid;
		gap: 16px;
		justify-items: start;
	}
	.back {
		color: var(--ink);
		text-decoration: none;
	}
	h1 {
		font-size: clamp(44px, 9vw, 96px);
		letter-spacing: -0.04em;
	}
	.thesis {
		font-size: clamp(17px, 2.2vw, 21px);
		line-height: 1.4;
		max-width: 30em;
	}
</style>
