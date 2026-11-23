<script>
	import { enhance } from '$app/forms';
	import CaseForm from '$lib/components/CaseForm.svelte';
	import { caseNo } from '$lib/meta.js';

	let { data, form } = $props();
</script>

<svelte:head><title>Edit case {caseNo(data.c.id)} · Slop Doctor</title></svelte:head>

<main>
	<div class="head">
		<h1>Edit case <span class="no">{caseNo(data.c.id)}</span></h1>
		<form
			method="POST"
			action="?/delete"
			use:enhance={({ cancel }) => {
				if (!confirm('Delete this case and its photos? This can’t be undone.')) cancel();
			}}
		>
			<button class="btn danger">Delete case</button>
		</form>
	</div>

	<CaseForm existing={data.c} {form} action="?/save" />
</main>

<style>
	main {
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 20px;
	}
	.head {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 16px;
		flex-wrap: wrap;
	}
	.no {
		color: var(--muted);
	}
</style>
