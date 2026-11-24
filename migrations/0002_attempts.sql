-- A case can now record several fix attempts, not just one before/after.
CREATE TABLE IF NOT EXISTS attempts (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	case_id INTEGER NOT NULL REFERENCES cases (id) ON DELETE CASCADE,
	-- YYYY-MM-DD
	attempted_on TEXT NOT NULL,
	-- 1 when this attempt fixed it
	worked INTEGER NOT NULL DEFAULT 0,
	notes TEXT NOT NULL DEFAULT '',
	-- R2 object key of the result, if there was one
	image_key TEXT,
	created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_attempts_case ON attempts (case_id, attempted_on, id);

-- Carry each case's single treatment over as its first attempt.
INSERT INTO attempts (case_id, attempted_on, worked, notes, image_key, created_at)
SELECT
	id,
	COALESCE(treated_on, spotted_on),
	CASE WHEN status = 'cured' THEN 1 ELSE 0 END,
	treatment,
	after_key,
	updated_at
FROM cases
WHERE after_key IS NOT NULL OR treatment != '';

-- The case keeps only its status, which now follows the attempts:
-- none = spotted, some but none worked = treating, one worked = cured.
ALTER TABLE cases DROP COLUMN treatment;
ALTER TABLE cases DROP COLUMN after_key;
ALTER TABLE cases DROP COLUMN treated_on;
