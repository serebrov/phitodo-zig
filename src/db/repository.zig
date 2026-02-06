const std = @import("std");
const sqlite = @import("sqlite");
const Allocator = std.mem.Allocator;

const Task = @import("../models/task.zig").Task;
const TaskStatus = @import("../models/task.zig").TaskStatus;
const TaskPriority = @import("../models/task.zig").TaskPriority;
const TaskKind = @import("../models/task.zig").TaskKind;
const TaskSize = @import("../models/task.zig").TaskSize;
const Project = @import("../models/project.zig").Project;
const Tag = @import("../models/tag.zig").Tag;
const schema = @import("schema.zig");

// Row types for typed queries
const TaskRow = struct {
    id: []const u8,
    title: []const u8,
    notes: ?[]const u8,
    created_at: i64,
    updated_at: i64,
    due_date: ?i64,
    start_date: ?i64,
    completed_at: ?i64,
    project_id: ?[]const u8,
    priority: ?[]const u8,
    status: ?[]const u8,
    order_index: i64,
    deleted: i64,
    kind: ?[]const u8,
    size: ?[]const u8,
    assignee: ?[]const u8,
    context_url: ?[]const u8,
    metadata: ?[]const u8,
};

const ProjectRow = struct {
    id: []const u8,
    name: []const u8,
    description: ?[]const u8,
    color: ?[]const u8,
    icon: ?[]const u8,
    order_index: i64,
    deleted: i64,
};

const TagRow = struct {
    id: []const u8,
    name: []const u8,
    color: ?[]const u8,
};

const CountRow = struct {
    count: i64,
};

const TagNameRow = struct {
    name: []const u8,
};

const IdRow = struct {
    id: []const u8,
};

pub const Repository = struct {
    allocator: Allocator,
    db: sqlite.Db,

    pub fn init(allocator: Allocator, db_path: []const u8) !Repository {
        // Convert path to null-terminated string
        const path_z = try allocator.dupeZ(u8, db_path);
        defer allocator.free(path_z);

        var db = try sqlite.Db.init(.{
            .mode = .{ .File = path_z },
            .open_flags = .{ .write = true, .create = true },
        });

        try schema.initializeSchema(&db);

        return Repository{
            .allocator = allocator,
            .db = db,
        };
    }

    pub fn deinit(self: *Repository) void {
        self.db.deinit();
    }

    // ==================== Tasks ====================

    pub fn getAllTasks(self: *Repository) !std.array_list.Managed(Task) {
        var tasks = std.array_list.Managed(Task).init(self.allocator);
        errdefer {
            for (tasks.items) |*t| t.deinit();
            tasks.deinit();
        }

        const sql =
            \\SELECT id, title, notes, created_at, updated_at, due_date, start_date,
            \\       completed_at, project_id, priority, status, order_index, deleted,
            \\       kind, size, assignee, context_url, metadata
            \\FROM tasks
            \\WHERE deleted = 0
            \\ORDER BY order_index ASC, created_at DESC
        ;

        var stmt = try self.db.prepareDynamic(sql);
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(TaskRow, self.allocator, .{});
        while (try iter.nextAlloc(self.allocator, .{})) |row| {
            var task = try self.rowToTask(row);
            try self.loadTaskTags(&task);
            try tasks.append(task);
        }

        return tasks;
    }

    pub fn getTask(self: *Repository, id: []const u8) !?Task {
        const sql =
            \\SELECT id, title, notes, created_at, updated_at, due_date, start_date,
            \\       completed_at, project_id, priority, status, order_index, deleted,
            \\       kind, size, assignee, context_url, metadata
            \\FROM tasks
            \\WHERE id = ? AND deleted = 0
        ;

        var stmt = try self.db.prepareDynamic(sql);
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(TaskRow, self.allocator, .{id});
        if (try iter.nextAlloc(self.allocator, .{})) |row| {
            var task = try self.rowToTask(row);
            try self.loadTaskTags(&task);
            return task;
        }

        return null;
    }

    pub fn insertTask(self: *Repository, task: *const Task) !void {
        const sql =
            \\INSERT INTO tasks (id, title, notes, created_at, updated_at, due_date, start_date,
            \\                   completed_at, project_id, priority, status, order_index, deleted,
            \\                   kind, size, assignee, context_url, metadata)
            \\VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ;

        const metadata_json = try self.serializeMetadata(task);
        defer if (metadata_json) |m| self.allocator.free(m);

        try self.db.execDynamic(sql, .{}, .{
            task.id,
            task.title,
            task.notes,
            task.created_at,
            task.updated_at,
            task.due_date,
            task.start_date,
            task.completed_at,
            task.project_id,
            task.priority.asStr(),
            task.status.asStr(),
            task.order_index,
            @as(i64, if (task.deleted) 1 else 0),
            if (task.kind) |k| k.asStr() else null,
            if (task.size) |s| s.asStr() else null,
            task.assignee,
            task.context_url,
            metadata_json,
        });

        try self.saveTaskTags(task);
    }

    pub fn updateTask(self: *Repository, task: *const Task) !void {
        const sql =
            \\UPDATE tasks SET
            \\    title = ?, notes = ?, updated_at = ?, due_date = ?, start_date = ?,
            \\    completed_at = ?, project_id = ?, priority = ?, status = ?,
            \\    order_index = ?, deleted = ?, kind = ?, size = ?, assignee = ?,
            \\    context_url = ?, metadata = ?
            \\WHERE id = ?
        ;

        const metadata_json = try self.serializeMetadata(task);
        defer if (metadata_json) |m| self.allocator.free(m);

        try self.db.execDynamic(sql, .{}, .{
            task.title,
            task.notes,
            task.updated_at,
            task.due_date,
            task.start_date,
            task.completed_at,
            task.project_id,
            task.priority.asStr(),
            task.status.asStr(),
            task.order_index,
            @as(i64, if (task.deleted) 1 else 0),
            if (task.kind) |k| k.asStr() else null,
            if (task.size) |s| s.asStr() else null,
            task.assignee,
            task.context_url,
            metadata_json,
            task.id,
        });

        try self.saveTaskTags(task);
    }

    pub fn deleteTask(self: *Repository, id: []const u8) !void {
        try self.db.execDynamic("UPDATE tasks SET deleted = 1 WHERE id = ?", .{}, .{id});
    }

    pub fn hardDeleteTask(self: *Repository, id: []const u8) !void {
        try self.db.execDynamic("DELETE FROM task_tags WHERE task_id = ?", .{}, .{id});
        try self.db.execDynamic("DELETE FROM tasks WHERE id = ?", .{}, .{id});
    }

    fn rowToTask(self: *Repository, row: TaskRow) !Task {
        var task = try Task.initWithId(self.allocator, row.id, row.title);
        errdefer task.deinit();

        // Notes
        if (row.notes) |notes| {
            try task.setNotes(notes);
        }

        // Timestamps
        task.created_at = row.created_at;
        task.updated_at = row.updated_at;
        task.due_date = row.due_date;
        task.start_date = row.start_date;
        task.completed_at = row.completed_at;

        // Project
        if (row.project_id) |project_id| {
            try task.setProjectId(project_id);
        }

        // Enums
        if (row.priority) |priority_str| {
            task.priority = TaskPriority.fromStr(priority_str) orelse .none;
        }
        if (row.status) |status_str| {
            task.status = TaskStatus.fromStr(status_str) orelse .inbox;
        }

        task.order_index = row.order_index;
        task.deleted = row.deleted != 0;

        if (row.kind) |kind_str| {
            task.kind = TaskKind.fromStr(kind_str);
        }
        if (row.size) |size_str| {
            task.size = TaskSize.fromStr(size_str);
        }
        if (row.assignee) |assignee| {
            try task.setAssignee(assignee);
        }
        if (row.context_url) |url| {
            try task.setContextUrl(url);
        }

        // Parse metadata JSON
        if (row.metadata) |metadata_json| {
            try self.parseMetadata(&task, metadata_json);
        }

        return task;
    }

    fn loadTaskTags(self: *Repository, task: *Task) !void {
        var stmt = try self.db.prepareDynamic(
            \\SELECT t.name FROM tags t
            \\JOIN task_tags tt ON t.id = tt.tag_id
            \\WHERE tt.task_id = ?
        );
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(TagNameRow, self.allocator, .{task.id});
        while (try iter.nextAlloc(self.allocator, .{})) |row| {
            try task.addTag(row.name);
        }
    }

    fn saveTaskTags(self: *Repository, task: *const Task) !void {
        // Delete existing tags
        try self.db.execDynamic("DELETE FROM task_tags WHERE task_id = ?", .{}, .{task.id});

        // Insert new tags
        for (task.tags.items) |tag_name| {
            // Ensure tag exists
            const tag_id = try self.ensureTag(tag_name);
            defer self.allocator.free(tag_id);

            try self.db.execDynamic(
                "INSERT OR IGNORE INTO task_tags (task_id, tag_id) VALUES (?, ?)",
                .{},
                .{ task.id, tag_id },
            );
        }
    }

    fn ensureTag(self: *Repository, name: []const u8) ![]const u8 {
        // Check if tag exists
        var stmt = try self.db.prepareDynamic("SELECT id FROM tags WHERE name = ?");
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(IdRow, self.allocator, .{name});
        if (try iter.nextAlloc(self.allocator, .{})) |row| {
            return try self.allocator.dupe(u8, row.id);
        }

        // Create new tag
        var tag = try Tag.init(self.allocator, name);
        defer tag.deinit();

        try self.db.execDynamic(
            "INSERT INTO tags (id, name) VALUES (?, ?)",
            .{},
            .{ tag.id, tag.name },
        );

        return try self.allocator.dupe(u8, tag.id);
    }

    fn serializeMetadata(self: *Repository, task: *const Task) !?[]const u8 {
        if (task.metadata.count() == 0) return null;

        var buf = std.array_list.Managed(u8).init(self.allocator);
        errdefer buf.deinit();

        try buf.appendSlice("{");
        var first = true;
        var iter = task.metadata.iterator();
        while (iter.next()) |entry| {
            if (!first) try buf.appendSlice(",");
            first = false;
            try buf.writer().print("\"{s}\":\"{s}\"", .{ entry.key_ptr.*, entry.value_ptr.* });
        }
        try buf.appendSlice("}");

        return try buf.toOwnedSlice();
    }

    fn parseMetadata(_: *Repository, task: *Task, json: []const u8) !void {
        // Simple JSON parsing for key-value pairs
        if (json.len < 2 or json[0] != '{') return;

        var i: usize = 1;
        while (i < json.len - 1) {
            // Skip whitespace
            while (i < json.len and (json[i] == ' ' or json[i] == ',' or json[i] == '\n')) : (i += 1) {}
            if (i >= json.len - 1 or json[i] == '}') break;

            // Parse key
            if (json[i] != '"') break;
            i += 1;
            const key_start = i;
            while (i < json.len and json[i] != '"') : (i += 1) {}
            const key = json[key_start..i];
            i += 1;

            // Skip colon
            while (i < json.len and (json[i] == ' ' or json[i] == ':')) : (i += 1) {}

            // Parse value
            if (i >= json.len or json[i] != '"') break;
            i += 1;
            const value_start = i;
            while (i < json.len and json[i] != '"') : (i += 1) {}
            const value = json[value_start..i];
            i += 1;

            try task.setMetadata(key, value);
        }
    }

    // ==================== Projects ====================

    pub fn getAllProjects(self: *Repository) !std.array_list.Managed(Project) {
        var projects = std.array_list.Managed(Project).init(self.allocator);
        errdefer {
            for (projects.items) |*p| p.deinit();
            projects.deinit();
        }

        const sql =
            \\SELECT id, name, description, color, icon, order_index, deleted
            \\FROM projects
            \\WHERE deleted = 0
            \\ORDER BY order_index ASC, name ASC
        ;

        var stmt = try self.db.prepareDynamic(sql);
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(ProjectRow, self.allocator, .{});
        while (try iter.nextAlloc(self.allocator, .{})) |row| {
            const project = try self.rowToProject(row);
            try projects.append(project);
        }

        return projects;
    }

    pub fn getProject(self: *Repository, id: []const u8) !?Project {
        const sql =
            \\SELECT id, name, description, color, icon, order_index, deleted
            \\FROM projects
            \\WHERE id = ? AND deleted = 0
        ;

        var stmt = try self.db.prepareDynamic(sql);
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(ProjectRow, self.allocator, .{id});
        if (try iter.nextAlloc(self.allocator, .{})) |row| {
            return try self.rowToProject(row);
        }

        return null;
    }

    pub fn insertProject(self: *Repository, project: *const Project) !void {
        try self.db.execDynamic(
            \\INSERT INTO projects (id, name, description, color, icon, order_index, deleted)
            \\VALUES (?, ?, ?, ?, ?, ?, ?)
        ,
            .{},
            .{
                project.id,
                project.name,
                project.description,
                project.color,
                project.icon,
                project.order_index,
                @as(i64, if (project.deleted) 1 else 0),
            },
        );
    }

    pub fn updateProject(self: *Repository, project: *const Project) !void {
        try self.db.execDynamic(
            \\UPDATE projects SET
            \\    name = ?, description = ?, color = ?, icon = ?,
            \\    order_index = ?, deleted = ?
            \\WHERE id = ?
        ,
            .{},
            .{
                project.name,
                project.description,
                project.color,
                project.icon,
                project.order_index,
                @as(i64, if (project.deleted) 1 else 0),
                project.id,
            },
        );
    }

    pub fn deleteProject(self: *Repository, id: []const u8) !void {
        try self.db.execDynamic("UPDATE projects SET deleted = 1 WHERE id = ?", .{}, .{id});
    }

    fn rowToProject(self: *Repository, row: ProjectRow) !Project {
        var project = try Project.initWithId(self.allocator, row.id, row.name);
        errdefer project.deinit();

        if (row.description) |desc| {
            try project.setDescription(desc);
        }
        if (row.color) |color| {
            try project.setColor(color);
        }
        if (row.icon) |icon| {
            try project.setIcon(icon);
        }

        project.order_index = row.order_index;
        project.deleted = row.deleted != 0;

        return project;
    }

    // ==================== Tags ====================

    pub fn getAllTags(self: *Repository) !std.array_list.Managed(Tag) {
        var tags = std.array_list.Managed(Tag).init(self.allocator);
        errdefer {
            for (tags.items) |*t| t.deinit();
            tags.deinit();
        }

        const sql = "SELECT id, name, color FROM tags ORDER BY name ASC";

        var stmt = try self.db.prepareDynamic(sql);
        defer stmt.deinit();

        var iter = try stmt.iteratorAlloc(TagRow, self.allocator, .{});
        while (try iter.nextAlloc(self.allocator, .{})) |row| {
            var tag = try Tag.initWithId(self.allocator, row.id, row.name);
            if (row.color) |color| {
                try tag.setColor(color);
            }
            try tags.append(tag);
        }

        return tags;
    }

    pub fn deleteTag(self: *Repository, id: []const u8) !void {
        try self.db.execDynamic("DELETE FROM task_tags WHERE tag_id = ?", .{}, .{id});
        try self.db.execDynamic("DELETE FROM tags WHERE id = ?", .{}, .{id});
    }

    // ==================== Statistics ====================

    pub fn getTaskCounts(self: *Repository) !TaskCounts {
        var counts = TaskCounts{};

        // Inbox count
        {
            var stmt = try self.db.prepareDynamic(
                "SELECT COUNT(*) FROM tasks WHERE status = 'inbox' AND deleted = 0",
            );
            defer stmt.deinit();
            var iter = try stmt.iterator(CountRow, .{});
            if (try iter.next(.{})) |row| {
                counts.inbox = @intCast(row.count);
            }
        }

        // Today count
        const today = todayTimestamp();
        const tomorrow = today + 86400;
        {
            var stmt = try self.db.prepareDynamic(
                \\SELECT COUNT(*) FROM tasks
                \\WHERE deleted = 0 AND status != 'completed' AND status != 'cancelled'
                \\AND (due_date >= ? AND due_date < ?)
            );
            defer stmt.deinit();
            var iter = try stmt.iterator(CountRow, .{ today, tomorrow });
            if (try iter.next(.{})) |row| {
                counts.today = @intCast(row.count);
            }
        }

        // Upcoming count (next 7 days)
        const week_later = tomorrow + 86400 * 6;
        {
            var stmt = try self.db.prepareDynamic(
                \\SELECT COUNT(*) FROM tasks
                \\WHERE deleted = 0 AND status != 'completed' AND status != 'cancelled'
                \\AND (due_date >= ? AND due_date < ?)
            );
            defer stmt.deinit();
            var iter = try stmt.iterator(CountRow, .{ tomorrow, week_later });
            if (try iter.next(.{})) |row| {
                counts.upcoming = @intCast(row.count);
            }
        }

        // Anytime count (active tasks without due date)
        {
            var stmt = try self.db.prepareDynamic(
                \\SELECT COUNT(*) FROM tasks
                \\WHERE deleted = 0 AND status = 'active' AND due_date IS NULL
            );
            defer stmt.deinit();
            var iter = try stmt.iterator(CountRow, .{});
            if (try iter.next(.{})) |row| {
                counts.anytime = @intCast(row.count);
            }
        }

        // Completed count
        {
            var stmt = try self.db.prepareDynamic(
                "SELECT COUNT(*) FROM tasks WHERE status = 'completed' AND deleted = 0",
            );
            defer stmt.deinit();
            var iter = try stmt.iterator(CountRow, .{});
            if (try iter.next(.{})) |row| {
                counts.completed = @intCast(row.count);
            }
        }

        return counts;
    }

    pub fn getProjectTaskCount(self: *Repository, project_id: []const u8) !usize {
        var stmt = try self.db.prepareDynamic(
            \\SELECT COUNT(*) FROM tasks
            \\WHERE project_id = ? AND deleted = 0 AND status != 'completed' AND status != 'cancelled'
        );
        defer stmt.deinit();

        var iter = try stmt.iterator(CountRow, .{project_id});
        if (try iter.next(.{})) |row| {
            return @intCast(row.count);
        }

        return 0;
    }
};

pub const TaskCounts = struct {
    inbox: usize = 0,
    today: usize = 0,
    upcoming: usize = 0,
    anytime: usize = 0,
    completed: usize = 0,
    review: usize = 0,
};

fn todayTimestamp() i64 {
    const now = std.time.timestamp();
    return @divFloor(now, 86400) * 86400;
}
