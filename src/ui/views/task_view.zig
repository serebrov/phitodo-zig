const std = @import("std");
const vaxis = @import("vaxis");

const Theme = @import("../theme.zig").Theme;
const FocusArea = @import("../theme.zig").FocusArea;
const Task = @import("../../models/task.zig").Task;
const TaskListState = @import("../components/task_list.zig").TaskListState;
const task_list = @import("../components/task_list.zig");
const task_detail = @import("../components/task_detail.zig");
const status_bar = @import("../components/status_bar.zig");
const StatusBarContext = @import("../components/status_bar.zig").StatusBarContext;

/// Generic task view that can be used for Inbox, Today, Upcoming, etc.
pub const TaskView = struct {
    allocator: std.mem.Allocator,
    title: []const u8,
    list_state: TaskListState,
    focus: FocusArea,

    pub fn init(allocator: std.mem.Allocator, title: []const u8) TaskView {
        return .{
            .allocator = allocator,
            .title = title,
            .list_state = TaskListState.init(allocator, title),
            .focus = .list,
        };
    }

    pub fn setTasks(self: *TaskView, tasks: []const Task) void {
        self.list_state.setTasks(tasks);
    }

    pub fn selectedTask(self: *const TaskView) ?*const Task {
        return self.list_state.selectedTask();
    }

    pub fn selectNext(self: *TaskView) void {
        self.list_state.selectNext();
    }

    pub fn selectPrevious(self: *TaskView) void {
        self.list_state.selectPrevious();
    }

    pub fn selectFirst(self: *TaskView) void {
        self.list_state.selectFirst();
    }

    pub fn selectLast(self: *TaskView) void {
        self.list_state.selectLast();
    }

    pub fn focusNext(self: *TaskView) void {
        self.focus = self.focus.next();
    }

    pub fn focusPrev(self: *TaskView) void {
        self.focus = self.focus.prev();
    }

    pub fn render(self: *TaskView, win: vaxis.Window) void {
        if (win.height < 3) return;

        // Calculate layout
        // Main area: task list (60%) | task detail (40%)
        // Bottom: status bar (1 line)

        const status_height: usize = 1;
        const main_height = win.height -| status_height;

        const list_width = @max(win.width * 6 / 10, 30);
        const detail_width = win.width -| list_width;

        // Task list
        const list_win = win.child(.{
            .x_off = 0,
            .y_off = 0,
            .width = @intCast(list_width),
            .height = @intCast(main_height),
        });

        self.list_state.focused = (self.focus == .list);
        task_list.render(list_win, &self.list_state);

        // Task detail
        if (detail_width > 10) {
            const detail_win = win.child(.{
                .x_off = list_width,
                .y_off = 0,
                .width = @intCast(detail_width),
                .height = @intCast(main_height),
            });

            task_detail.render(
                detail_win,
                self.selectedTask(),
                self.focus == .detail,
                self.allocator,
            );
        }

        // Status bar
        const status_win = win.child(.{
            .x_off = 0,
            .y_off = @intCast(main_height),
            .width = @intCast(win.width),
            .height = @intCast(status_height),
        });

        var context = StatusBarContext.init(self.focus);
        if (self.selectedTask()) |task| {
            context.has_selection = true;
            context.is_completed = task.isCompleted();
        }

        status_bar.render(status_win, &context);
    }
};
