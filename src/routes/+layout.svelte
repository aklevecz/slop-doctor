<script>
	import '../app.css';

	let { data, children } = $props();
</script>

<header>
	<a class="brand" href="/">
		<svg viewBox="0 0 32 32" width="26" height="26" aria-hidden="true">
			<rect width="32" height="32" rx="7" fill="var(--green)" />
			<path d="M13 7h6v6h6v6h-6v6h-6v-6H7v-6h6z" fill="#f3f0e8" />
		</svg>
		<span>Slop Doctor</span>
	</a>
	<nav>
		{#if data.admin}
			<a class="btn" href="/admit">+ Admit a case</a>
			<form method="POST" action="/logout">
				<button class="link">Sign out</button>
			</form>
		{:else}
			<a class="link" href="/login">Sign in</a>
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
		gap: 1rem;
		padding: 0 1rem;
		border-bottom: 1px solid var(--line);
		background: var(--card);
	}
	.brand {
		display: flex;
		align-items: center;
		gap: 0.55rem;
		font-weight: 700;
		font-size: 1.05rem;
		letter-spacing: -0.01em;
		color: var(--ink);
		text-decoration: none;
		white-space: nowrap;
	}
	nav {
		display: flex;
		align-items: center;
		gap: 0.9rem;
	}
	nav .btn {
		padding: 0.45rem 0.8rem;
		font-size: 0.85rem;
	}
	.link {
		font: inherit;
		font-size: 0.85rem;
		color: var(--muted);
		background: none;
		border: none;
		padding: 0.4rem 0;
		cursor: pointer;
		text-decoration: underline;
		text-underline-offset: 3px;
		white-space: nowrap;
	}
	.link:hover {
		color: var(--ink);
	}
</style>
