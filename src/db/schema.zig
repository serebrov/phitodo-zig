const std = @import("std");
const sqlite = @import("sqlite");

pub const SCHEMA_VERSION = 1;

pub const create_tables_sql =
    \\CREATE TABLE IF NOT EXISTS schema_version (
    \\    version INTEGER PRIMARY KEY
    \\);
    \\
    \\CREATE TABLE IF NOT EXISTS projects (
    \\    id TEXT PRIMARY KEY,
    \\    name TEXT NOT NULL,
    \\    description TEXT,
    \\    color TEXT,
    \\    icon TEXT,
    \\    order_index INTEGER NOT NULL DEFAULT 0,
    \\    deleted INTEGER NOT NULL DEFAULT 0
    \\);
    \\
    \\CREATE TABLE IF NOT EXISTS tags (
    \\    id TEXT PRIMARY KEY,
    \\    name TEXT NOT NULL UNIQUE,
    \\    color TEXT
    \\);
    \\
    \\CREATE TABLE IF NOT EXISTS tasks (
    \\    id TEXT PRIMARY KEY,
    \\    title TEXT NOT NULL,
    \\    notes TEXT,
    \\    created_at INTEGER NOT NULL,
    \\    updated_at INTEGER NOT NULL,
    \\    due_date INTEGER,
    \\    start_date INTEGER,
    \\    completed_at INTEGER,
    \\    project_id TEXT REFERENCES projects(id),
    \\    priority TEXT NOT NULL DEFAULT 'none',
    \\    status TEXT NOT NULL DEFAULT 'inbox',
    \\    order_index INTEGER NOT NULL DEFAULT 0,
    \\    deleted INTEGER NOT NULL DEFAULT 0,
    \\    kind TEXT,
    \\    size TEXT,
    \\    assignee TEXT,
    \\    context_url TEXT,
    \\    metadata TEXT
    \\);
    \\
    \\CREATE TABLE IF NOT EXISTS task_tags (
    \\    task_id TEXT NOT NULL REFERENCES tasks(id),
    \\    tag_id TEXT NOT NULL REFERENCES tags(id),
    \\    PRIMARY KEY (task_id, tag_id)
    \\);
    \\
    \\CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);
    \\CREATE INDEX IF NOT EXISTS idx_tasks_due_date ON tasks(due_date);
    \\CREATE INDEX IF NOT EXISTS idx_tasks_project ON tasks(project_id);
    \\CREATE INDEX IF NOT EXISTS idx_tasks_deleted ON tasks(deleted);
    \\CREATE INDEX IF NOT EXISTS idx_task_tags_task ON task_tags(task_id);
    \\CREATE INDEX IF NOT EXISTS idx_task_tags_tag ON task_tags(tag_id);
    \\CREATE INDEX IF NOT EXISTS idx_projects_deleted ON projects(deleted);
;

pub fn initializeSchema(db: *sqlite.Db) !void {
    // Execute schema creation
    var stmt_iter = std.mem.splitSequence(u8, create_tables_sql, ";");
    while (stmt_iter.next()) |sql_part| {
        const trimmed = std.mem.trim(u8, sql_part, " \t\n\r");
        if (trimmed.len == 0) continue;

        // Create a null-terminated copy for SQLite
        var sql_buf: [2048]u8 = undefined;
        if (trimmed.len >= sql_buf.len) continue;
        @memcpy(sql_buf[0..trimmed.len], trimmed);
        sql_buf[trimmed.len] = ';';
        sql_buf[trimmed.len + 1] = 0;

        db.execDynamic(sql_buf[0 .. trimmed.len + 2], .{}, .{}) catch |e| {
            std.debug.print("SQL Error: {any}\nSQL: {s}\n", .{ e, trimmed });
            return e;
        };
    }

    // Check schema version
    const version = getSchemaVersion(db) catch 0;
    if (version == 0) {
        try setSchemaVersion(db, SCHEMA_VERSION);
    } else if (version < SCHEMA_VERSION) {
        try runMigrations(db, version);
    }
}

fn getSchemaVersion(db: *sqlite.Db) !i64 {
    const row = db.oneAlloc(i64, std.heap.page_allocator, "SELECT version FROM schema_version LIMIT 1", .{}, .{}) catch {
        return 0;
    };
    if (row) |v| {
        return v;
    }
    return 0;
}

fn setSchemaVersion(db: *sqlite.Db, version: i64) !void {
    try db.execDynamic("DELETE FROM schema_version", .{}, .{});
    try db.execDynamic("INSERT INTO schema_version (version) VALUES (?)", .{}, .{version});
}

fn runMigrations(db: *sqlite.Db, from_version: i64) !void {
    var current = from_version;

    while (current < SCHEMA_VERSION) : (current += 1) {
        switch (current) {
            // Add migration cases as needed
            // 1 => try migrateV1toV2(db),
            else => {},
        }
    }

    try setSchemaVersion(db, SCHEMA_VERSION);
}
