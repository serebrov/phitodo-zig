const std = @import("std");
const Allocator = std.mem.Allocator;

const Task = @import("../models/task.zig").Task;
const TaskStatus = @import("../models/task.zig").TaskStatus;

pub const FilterType = enum {
    inbox,
    today,
    upcoming,
    anytime,
    completed,
    project,
    tag,
    all,
};

pub const TaskFilter = struct {
    filter_type: FilterType,
    project_id: ?[]const u8,
    tag_name: ?[]const u8,

    pub fn inbox() TaskFilter {
        return .{
            .filter_type = .inbox,
            .project_id = null,
            .tag_name = null,
        };
    }

    pub fn today() TaskFilter {
        return .{
            .filter_type = .today,
            .project_id = null,
            .tag_name = null,
        };
    }

    pub fn upcoming() TaskFilter {
        return .{
            .filter_type = .upcoming,
            .project_id = null,
            .tag_name = null,
        };
    }

    pub fn anytime() TaskFilter {
        return .{
            .filter_type = .anytime,
            .project_id = null,
            .tag_name = null,
        };
    }

    pub fn completed() TaskFilter {
        return .{
            .filter_type = .completed,
            .project_id = null,
            .tag_name = null,
        };
    }

    pub fn byProject(project_id: []const u8) TaskFilter {
        return .{
            .filter_type = .project,
            .project_id = project_id,
            .tag_name = null,
        };
    }

    pub fn byTag(tag_name: []const u8) TaskFilter {
        return .{
            .filter_type = .tag,
            .project_id = null,
            .tag_name = tag_name,
        };
    }

    pub fn all() TaskFilter {
        return .{
            .filter_type = .all,
            .project_id = null,
            .tag_name = null,
        };
    }
};

/// Filter tasks based on filter criteria
pub fn filterTasks(
    allocator: Allocator,
    tasks: []const Task,
    filter: TaskFilter,
) !std.array_list.Managed(*const Task) {
    var result = std.array_list.Managed(*const Task).init(allocator);
    errdefer result.deinit();

    const today = todayTimestamp();
    const tomorrow = today + 86400;
    const week_later = tomorrow + 86400 * 6;

    for (tasks) |*task| {
        if (task.deleted) continue;

        const matches = switch (filter.filter_type) {
            .inbox => task.status == .inbox,

            .today => blk: {
                if (task.status == .completed or task.status == .cancelled) break :blk false;
                if (task.due_date) |due| {
                    // Due today or overdue
                    break :blk due < tomorrow;
                }
                break :blk false;
            },

            .upcoming => blk: {
                if (task.status == .completed or task.status == .cancelled) break :blk false;
                if (task.due_date) |due| {
                    // Due in the next 7 days (excluding today)
                    break :blk due >= tomorrow and due < week_later;
                }
                break :blk false;
            },

            .anytime => blk: {
                if (task.status == .completed or task.status == .cancelled) break :blk false;
                // Active tasks without due date
                break :blk task.status == .active and task.due_date == null;
            },

            .completed => task.status == .completed,

            .project => blk: {
                if (filter.project_id) |pid| {
                    if (task.project_id) |task_pid| {
                        break :blk std.mem.eql(u8, task_pid, pid) and
                            task.status != .completed and task.status != .cancelled;
                    }
                }
                break :blk false;
            },

            .tag => blk: {
                if (filter.tag_name) |tag| {
                    for (task.tags.items) |task_tag| {
                        if (std.mem.eql(u8, task_tag, tag)) {
                            break :blk task.status != .completed and task.status != .cancelled;
                        }
                    }
                }
                break :blk false;
            },

            .all => task.status != .cancelled,
        };

        if (matches) {
            try result.append(task);
        }
    }

    return result;
}

/// Get tasks for review (scheduled tasks that are past their start date)
pub fn getReviewTasks(
    allocator: Allocator,
    tasks: []const Task,
) !std.array_list.Managed(*const Task) {
    var result = std.array_list.Managed(*const Task).init(allocator);
    errdefer result.deinit();

    const today = todayTimestamp();

    for (tasks) |*task| {
        if (task.deleted) continue;
        if (task.status == .completed or task.status == .cancelled) continue;

        // Tasks that are scheduled and past their start date
        if (task.status == .scheduled) {
            if (task.start_date) |start| {
                if (start <= today) {
                    try result.append(task);
                }
            }
        }

        // Overdue tasks
        if (task.due_date) |due| {
            if (due < today) {
                // Check if not already added
                var found = false;
                for (result.items) |r| {
                    if (std.mem.eql(u8, r.id, task.id)) {
                        found = true;
                        break;
                    }
                }
                if (!found) {
                    try result.append(task);
                }
            }
        }
    }

    return result;
}

/// Sort tasks by due date, then priority, then creation date
pub fn sortTasks(tasks: []*const Task) void {
    std.mem.sort(*const Task, tasks, {}, struct {
        fn lessThan(_: void, a: *const Task, b: *const Task) bool {
            // Sort by due date first (tasks with due dates come first)
            if (a.due_date != null and b.due_date == null) return true;
            if (a.due_date == null and b.due_date != null) return false;
            if (a.due_date) |a_due| {
                if (b.due_date) |b_due| {
                    if (a_due != b_due) return a_due < b_due;
                }
            }

            // Then by priority (high first)
            const a_prio = @intFromEnum(a.priority);
            const b_prio = @intFromEnum(b.priority);
            if (a_prio != b_prio) return a_prio > b_prio;

            // Then by order_index
            if (a.order_index != b.order_index) return a.order_index < b.order_index;

            // Finally by creation date (newer first)
            return a.created_at > b.created_at;
        }
    }.lessThan);
}

fn todayTimestamp() i64 {
    const now = std.time.timestamp();
    return @divFloor(now, 86400) * 86400;
}
