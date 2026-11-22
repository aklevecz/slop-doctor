-- One row per piece of slop spotted in the real world.
CREATE TABLE IF NOT EXISTS cases (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	title TEXT NOT NULL,
	place TEXT NOT NULL DEFAULT '',
	lat REAL NOT NULL,
	lng REAL NOT NULL,
	kind TEXT NOT NULL DEFAULT 'other',
	-- spotted | treating | cured
	status TEXT NOT NULL DEFAULT 'spotted',
	-- YYYY-MM-DD
	spotted_on TEXT NOT NULL,
	treated_on TEXT,
	diagnosis TEXT NOT NULL DEFAULT '',
	treatment TEXT NOT NULL DEFAULT '',
	-- R2 object keys
	before_key TEXT,
	after_key TEXT,
	created_at INTEGER NOT NULL,
	updated_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_cases_status ON cases (status);
