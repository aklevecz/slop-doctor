-- Wrong sign-in keys, kept for a few minutes so repeated guessing can be refused.
CREATE TABLE IF NOT EXISTS login_failures (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	-- A hash of the client's address, never the address itself
	who TEXT NOT NULL,
	at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_login_failures_who ON login_failures (who, at);
