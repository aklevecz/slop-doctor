<script>
	import '../app.css';

	let { data, children } = $props();

	/** Flips light/dark and remembers the choice. The first value is set in app.html. */
	function toggleMode() {
		const next = document.documentElement.dataset.mode === 'dark' ? 'light' : 'dark';
		document.documentElement.dataset.mode = next;
		document
			.querySelector('meta[name="theme-color"]')
			?.setAttribute('content', next === 'dark' ? '#111111' : '#ffffff');
		try {
			localStorage.setItem('mode', next);
		} catch {
			// private browsing etc.: the mode still applies for this page view
		}
	}
</script>

<svelte:head>
	<link rel="alternate" type="application/atom+xml" title="Slop Doctor" href="/feed.xml" />
</svelte:head>

<header class:admin={data.admin}>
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
		<button class="btn ghost mode" onclick={toggleMode} aria-label="Toggle light/dark mode">
			<svg viewBox="0 0 16 16" width="13" height="13" aria-hidden="true">
				<circle cx="8" cy="8" r="6.75" fill="none" stroke="currentColor" stroke-width="2.5" />
				<path d="M8 1.25a6.75 6.75 0 0 1 0 13.5z" fill="currentColor" />
			</svg>
		</button>
	</nav>
</header>

{@render children()}

<style>
	header {
		height: var(--header-h);
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 8px;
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
	/* Square, the same height as the text buttons beside it. */
	nav .mode {
		padding: 0;
		width: 29px;
		align-self: stretch;
	}
	/* Signed in on the narrowest phones there are three buttons: keep the mark, drop the name. */
	@media print {
		header {
			height: auto;
			padding: 0 0 10px;
		}
	}
	@media (max-width: 380px) {
		header.admin .brand span {
			position: absolute;
			width: 1px;
			height: 1px;
			overflow: hidden;
			clip-path: inset(50%);
			white-space: nowrap;
		}
	}
</style>
