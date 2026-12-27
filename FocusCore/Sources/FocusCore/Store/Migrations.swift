import GRDB

extension FocusDatabase {
    /// Once a migration has run on real data, never edit it. Add another.
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: schemaV1)
        }
        // No longer used: v1.2.0 planned goals for chosen weekdays. It has run on real data, so it stays.
        migrator.registerMigration("v2") { db in
            try db.execute(
                sql: """
                    ALTER TABLE weekly_plan
                    ADD COLUMN weekdays INTEGER NOT NULL DEFAULT 127 CHECK (weekdays BETWEEN 1 AND 127)
                    """)
        }
        return migrator
    }

    private static let schemaV1 = """
        CREATE TABLE goal (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          outcome TEXT NOT NULL DEFAULT '',
          due_day TEXT,
          color TEXT NOT NULL CHECK (color IN ('orange','purple','blue')),
          sort_order INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          archived_at INTEGER
        );

        -- The plan for a week is the latest row on or before that week's Monday.
        CREATE TABLE weekly_plan (
          goal_id INTEGER NOT NULL REFERENCES goal(id),
          from_week TEXT NOT NULL,
          minutes INTEGER NOT NULL CHECK (minutes >= 0),
          PRIMARY KEY (goal_id, from_week)
        );

        CREATE TABLE milestone (
          id INTEGER PRIMARY KEY,
          goal_id INTEGER NOT NULL REFERENCES goal(id),
          title TEXT NOT NULL,
          sort_order INTEGER NOT NULL,
          completed_at INTEGER
        );

        CREATE TABLE planned_block (
          id INTEGER PRIMARY KEY,
          goal_id INTEGER NOT NULL REFERENCES goal(id),
          title TEXT NOT NULL,
          day TEXT NOT NULL,
          start_minute INTEGER NOT NULL CHECK (start_minute BETWEEN 0 AND 1439),
          minutes INTEGER NOT NULL CHECK (minutes > 0 AND start_minute + minutes <= 1440)
        );
        CREATE INDEX planned_block_day ON planned_block(day);

        CREATE TABLE session (
          id INTEGER PRIMARY KEY,
          goal_id INTEGER NOT NULL REFERENCES goal(id),
          planned_block_id INTEGER REFERENCES planned_block(id) ON DELETE SET NULL,
          title TEXT NOT NULL,
          planned_seconds INTEGER NOT NULL CHECK (planned_seconds > 0),
          added_seconds INTEGER NOT NULL DEFAULT 0 CHECK (added_seconds >= 0),
          status TEXT NOT NULL CHECK (status IN ('running','paused','checkin','ended')),
          outcome TEXT CHECK (outcome IN ('done','extended','distracted')),
          note TEXT NOT NULL DEFAULT '',
          started_at INTEGER NOT NULL,
          ended_at INTEGER,
          last_seen_at INTEGER NOT NULL,
          CHECK ((status = 'ended') = (outcome IS NOT NULL)),
          CHECK ((status = 'ended') = (ended_at IS NOT NULL))
        );
        -- At most one session that has not ended.
        CREATE UNIQUE INDEX one_active_session ON session((ended_at IS NULL)) WHERE ended_at IS NULL;

        CREATE TABLE segment (
          id INTEGER PRIMARY KEY,
          session_id INTEGER NOT NULL REFERENCES session(id) ON DELETE CASCADE,
          started_at INTEGER NOT NULL,
          ended_at INTEGER CHECK (ended_at IS NULL OR ended_at >= started_at)
        );
        CREATE INDEX segment_start ON segment(started_at);
        CREATE UNIQUE INDEX one_open_segment ON segment(session_id) WHERE ended_at IS NULL;

        CREATE TABLE habit (
          id INTEGER PRIMARY KEY,
          title TEXT NOT NULL,
          sort_order INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          archived_at INTEGER
        );

        CREATE TABLE habit_check (
          habit_id INTEGER NOT NULL REFERENCES habit(id),
          day TEXT NOT NULL,
          PRIMARY KEY (habit_id, day)
        );

        CREATE TABLE day_note (
          day TEXT PRIMARY KEY,
          body TEXT NOT NULL
        );
        """
}
