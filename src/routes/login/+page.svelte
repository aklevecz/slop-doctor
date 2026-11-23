<script>
	import { enhance } from '$app/forms';

	let { data, form } = $props();
</script>

<svelte:head><title>Sign in · Slop Doctor</title></svelte:head>

<main>
	<h1>Staff entrance</h1>
	<p class="thesis">Sign in to admit new cases and record treatments.</p>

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
		max-width: 1120px;
		margin: 0 auto;
		padding: 48px 16px 96px;
		display: grid;
		gap: 16px;
	}
	h1 {
		font-size: clamp(48px, 10vw, 120px);
		letter-spacing: -0.04em;
	}
	.thesis {
		font-size: clamp(17px, 2.2vw, 21px);
	}
	form {
		display: grid;
		gap: 8px;
		margin-top: 16px;
		padding-top: 24px;
		border-top: var(--rule);
		max-width: 26rem;
	}
	.btn {
		margin-top: 12px;
		justify-self: start;
	}
	.error {
		font-size: 14px;
		font-weight: 700;
		padding: 8px 10px;
		background: var(--red);
		border: 1px solid var(--ink);
		justify-self: start;
	}
</style>
