<script>
	import { enhance } from '$app/forms';

	let { data, form } = $props();
</script>

<svelte:head><title>Sign in · Slop Doctor</title></svelte:head>

<main>
	<h1>Sign in</h1>

	{#if data.configured}
		<form method="POST" use:enhance>
			<input type="hidden" name="next" value={data.next} />
			<label class="label" for="key">Admin key</label>
			<input id="key" name="key" type="password" autocomplete="current-password" required />
			{#if form?.error}<p class="error" role="alert">{form.error}</p>{/if}
			<button class="btn">Sign in</button>
		</form>
	{:else}
		<p role="alert">
			No admin key is set. Add <code>ADMIN_KEY</code> to <code>.dev.vars</code> locally, or run
			<code>wrangler secret put ADMIN_KEY</code> for the deployed app.
		</p>
	{/if}
</main>

<style>
	main {
		max-width: calc(360px + var(--gutter) * 2);
		padding: 24px var(--gutter) 64px;
		display: grid;
		gap: 20px;
	}
	form {
		display: grid;
		gap: 6px;
	}
	.btn {
		margin-top: 10px;
		justify-self: start;
	}
</style>
