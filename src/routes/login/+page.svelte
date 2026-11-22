<script>
	import { enhance } from '$app/forms';

	let { data, form } = $props();
</script>

<svelte:head><title>Sign in · Slop Doctor</title></svelte:head>

<main>
	<h1>Staff entrance</h1>
	<p class="lede">Sign in to admit new cases and record treatments.</p>

	{#if data.configured}
		<form method="POST" use:enhance>
			<input type="hidden" name="next" value={data.next} />
			<label class="label" for="key">Admin key</label>
			<input id="key" name="key" type="password" autocomplete="current-password" required />
			{#if form?.error}<p class="error" role="alert">{form.error}</p>{/if}
			<button class="btn">Sign in</button>
		</form>
	{:else}
		<p class="error" role="alert">
			No admin key is set, so nobody can sign in yet. Add <code>ADMIN_KEY</code> to
			<code>.dev.vars</code> locally, or run <code>wrangler secret put ADMIN_KEY</code> for the deployed
			app.
		</p>
	{/if}
</main>

<style>
	main {
		max-width: 24rem;
		margin: 0 auto;
		padding: 3.5rem 1rem;
		display: grid;
		gap: 0.75rem;
	}
	.lede {
		color: var(--muted);
	}
	form {
		display: grid;
		gap: 0.5rem;
		margin-top: 0.75rem;
	}
	.btn {
		margin-top: 0.5rem;
	}
	.error {
		color: var(--spotted);
		font-size: 0.9rem;
		font-weight: 600;
	}
</style>
