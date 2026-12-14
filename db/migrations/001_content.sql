-- Speakly public catalog, MySQL-compatible TiDB 8.5+.
-- Select a dedicated database first. See docs/content-db.md for the preflight.
-- Do not disable FK checks. CHECK can be disabled on TiDB, so the importer
-- must also enforce the content invariants. No secrets or user data belong here.

CREATE TABLE IF NOT EXISTS content_items (
  id VARCHAR(160) NOT NULL,
  kind VARCHAR(32) NOT NULL,
  slug VARCHAR(120) NOT NULL,
  parent_id VARCHAR(160) NULL,
  title_en VARCHAR(255) NULL,
  title_vi VARCHAR(255) NULL,
  level VARCHAR(16) NULL,
  sort_order INT UNSIGNED NOT NULL,
  status ENUM('draft', 'published', 'archived') NOT NULL DEFAULT 'draft',
  version INT UNSIGNED NOT NULL DEFAULT 1,
  metadata JSON NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_item_kind_slug (kind, slug),
  KEY ix_item_page (kind, status, sort_order, id),
  KEY ix_item_parent (parent_id, kind, status, sort_order, id),
  CONSTRAINT fk_item_parent FOREIGN KEY (parent_id) REFERENCES content_items (id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT ck_item_title CHECK (title_en IS NOT NULL OR title_vi IS NOT NULL),
  CONSTRAINT ck_item_version CHECK (version > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- One row per line, lyric, cue or script turn. Positions are zero-based.
-- Milliseconds refer to the source timeline, not the start of a cropped clip.
CREATE TABLE IF NOT EXISTS content_segments (
  content_id VARCHAR(160) NOT NULL,
  position INT UNSIGNED NOT NULL,
  text_en TEXT NOT NULL,
  text_vi TEXT NULL,
  speaker VARCHAR(120) NULL,
  ipa TEXT NULL,
  tip_vi TEXT NULL,
  start_ms INT UNSIGNED NULL,
  end_ms INT UNSIGNED NULL,
  metadata JSON NULL,
  PRIMARY KEY (content_id, position),
  KEY ix_segment_time (content_id, start_ms, position),
  CONSTRAINT fk_segment_item FOREIGN KEY (content_id) REFERENCES content_items (id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT ck_segment_time CHECK (
    end_ms IS NULL OR (start_ms IS NOT NULL AND end_ms > start_ms)
  )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

CREATE TABLE IF NOT EXISTS content_exercises (
  content_id VARCHAR(160) NOT NULL,
  position INT UNSIGNED NOT NULL,
  kind VARCHAR(32) NOT NULL,
  prompt_en TEXT NULL,
  prompt_vi TEXT NULL,
  metadata JSON NULL,
  PRIMARY KEY (content_id, position),
  CONSTRAINT fk_exercise_item FOREIGN KEY (content_id) REFERENCES content_items (id)
    ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- Public file references and credits only. Bytes stay in static/object storage.
CREATE TABLE IF NOT EXISTS media_assets (
  id VARCHAR(160) NOT NULL,
  kind VARCHAR(32) NOT NULL,
  url VARCHAR(2048) NOT NULL,
  mime_type VARCHAR(127) NULL,
  duration_ms INT UNSIGNED NULL,
  metadata JSON NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

-- A file can serve several items. A position is unique within its role.
CREATE TABLE IF NOT EXISTS content_media (
  content_id VARCHAR(160) NOT NULL,
  role VARCHAR(32) NOT NULL,
  position INT UNSIGNED NOT NULL,
  asset_id VARCHAR(160) NOT NULL,
  PRIMARY KEY (content_id, role, position),
  KEY ix_content_media_asset (asset_id),
  CONSTRAINT fk_media_item FOREIGN KEY (content_id) REFERENCES content_items (id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_media_asset FOREIGN KEY (asset_id) REFERENCES media_assets (id)
    ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;
