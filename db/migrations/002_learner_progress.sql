-- Optional, private learner data. Apply once in a separate database using
-- a migration account. Never grant DDL or access to the public catalog reader.
CREATE TABLE IF NOT EXISTS learner_progress (
  owner_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  revision CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  snapshot JSON NOT NULL,
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (owner_hash) CLUSTERED
);
