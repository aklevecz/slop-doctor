<script>
	import '../app.css';

	let { data, children } = $props();
</script>

<header>
	<a class="brand" href="/">
		<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">
			<path d="M8.5 0h7v8.5H24v7h-8.5V24h-7v-8.5H0v-7h8.5z" fill="var(--red)" />
		</svg>
		<span>Slop Doctor</span>
	</a>
	<nav>
		{#if data.admin}
			<a class="btn" href="/admit">+ Admit<span class="wide">&nbsp;a case</span></a>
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
		gap: 16px;
		padding: 0 16px;
		border-bottom: var(--rule);
		background: var(--bg);
	}
	.brand {
		display: flex;
		align-items: center;
		gap: 10px;
		font-size: 22px;
		font-weight: 900;
		text-transform: uppercase;
		letter-spacing: -0.03em;
		line-height: 1;
		text-decoration: none;
		white-space: nowrap;
	}
	nav {
		display: flex;
		align-items: center;
		gap: 16px;
	}
	nav .btn {
		padding: 9px 14px;
		font-size: 12px;
		gap: 0;
	}
	.link {
		font: inherit;
		font-size: 12px;
		font-weight: 700;
		letter-spacing: 0.1em;
		text-transform: uppercase;
		color: var(--ink);
		background: none;
		border: none;
		border-bottom: 1px solid currentColor;
		padding: 0 0 1px;
		cursor: pointer;
		text-decoration: none;
		white-space: nowrap;
	}
	@media (max-width: 420px) {
		.wide {
			display: none;
		}
		.brand {
			font-size: 19px;
		}
	}
</style>
