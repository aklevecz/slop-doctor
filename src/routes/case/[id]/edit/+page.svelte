<script>
	import { enhance } from '$app/forms';
	import CaseForm from '$lib/components/CaseForm.svelte';
	import { caseNo } from '$lib/meta.js';

	let { data, form } = $props();
</script>

<svelte:head><title>Edit case {caseNo(data.c.id)} · Slop Doctor</title></svelte:head>

<main>
	<header>
		<a class="label back" href="/case/{data.c.id}">← Case {caseNo(data.c.id)}</a>
		<h1>Update the case file</h1>
		<p class="thesis">Correct the record, or file the treatment once the slop is fixed.</p>
	</header>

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
			<h2>Delete this case</h2>
			<p>Removes the record and its photos for good.</p>
		</div>
		<button class="btn danger">Delete case</button>
	</form>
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
		font-size: clamp(40px, 8vw, 84px);
		letter-spacing: -0.04em;
	}
	.thesis {
		font-size: clamp(17px, 2.2vw, 21px);
		line-height: 1.4;
		max-width: 30em;
	}
	.delete {
		margin-top: 72px;
		padding: 20px;
		border: var(--rule);
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 16px;
		flex-wrap: wrap;
	}
	.delete h2 {
		font-size: 20px;
		margin-bottom: 6px;
	}
	.delete p {
		font-size: 14px;
	}
</style>
