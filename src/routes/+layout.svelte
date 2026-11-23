<script>
	import '../app.css';

	let { data, children } = $props();
</script>

<header>
	<a class="brand" href="/">
		<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true">
			<path d="M8.5 0h7v8.5H24v7h-8.5V24h-7v-8.5H0v-7h8.5z" fill="var(--red)" />
		</svg>
		<span>Slop Doctor</span>
	</a>
	<nav>
		{#if data.admin}
			<a class="btn" href="/admit">New case</a>
			<form method="POST" action="/logout">
				<button class="btn ghost">Sign out</button>
			</form>
		{:else}
			<a class="btn ghost" href="/login">Sign in</a>
		{/if}
	</nav>
</header>

{@render children()}

<style>
	header {
		height: var(--header-h);
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 16px;
		padding: 0 var(--gutter);
		border-bottom: var(--rule);
	}
	.brand {
		display: flex;
		align-items: center;
		gap: 8px;
		font-size: 15px;
		font-weight: 900;
		text-transform: uppercase;
		letter-spacing: -0.01em;
		line-height: 1;
		text-decoration: none;
		white-space: nowrap;
	}
	nav {
		display: flex;
		align-items: center;
		gap: 8px;
	}
	nav .btn {
		padding: 6px 10px;
	}
</style>
