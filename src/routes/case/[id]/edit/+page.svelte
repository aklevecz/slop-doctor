<script>
	import { enhance } from '$app/forms';
	import CaseForm from '$lib/components/CaseForm.svelte';
	import { caseNo } from '$lib/meta.js';

	let { data, form } = $props();
</script>

<svelte:head><title>Edit case {caseNo(data.c.id)} · Slop Doctor</title></svelte:head>

<main>
	<p class="label">Case No. {caseNo(data.c.id)}</p>
	<h1>Update the case file</h1>
	<p class="lede">Correct the record, or file the treatment once the slop is fixed.</p>

	<CaseForm existing={data.c} {form} action="?/save" />

	<form
		class="delete"
		method="POST"
		action="?/delete"
		use:enhance={({ cancel }) => {
			if (!confirm('Delete this case and its photos? This can’t be undone.')) cancel();
		}}
	>
		<div>
			<strong>Delete this case</strong>
			<p>Removes the record and its photos for good.</p>
		</div>
		<button class="btn danger">Delete case</button>
	</form>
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
	.delete {
		margin-top: 2rem;
		padding: 1rem 1.25rem;
		border: 1px solid var(--line);
		border-radius: 12px;
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 1rem;
		flex-wrap: wrap;
	}
	.delete p {
		color: var(--muted);
		font-size: 0.85rem;
	}
</style>
