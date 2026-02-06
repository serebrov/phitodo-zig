const std = @import("std");
const vaxis = @import("vaxis");

const Theme = @import("../theme.zig").Theme;
const toggl_chart = @import("../components/toggl_chart.zig");
const TogglChartState = toggl_chart.TogglChartState;
const TogglEntry = toggl_chart.TogglEntry;
const ProjectDuration = toggl_chart.ProjectDuration;
const status_bar = @import("../components/status_bar.zig");
const StatusBarContext = @import("../components/status_bar.zig").StatusBarContext;
const FocusArea = @import("../theme.zig").FocusArea;

pub const TogglView = struct {
    allocator: std.mem.Allocator,
    chart_state: TogglChartState,
    loading: bool,
    error_message: ?[]const u8,

    pub fn init(allocator: std.mem.Allocator) TogglView {
        return .{
            .allocator = allocator,
            .chart_state = TogglChartState.init(),
            .loading = false,
            .error_message = null,
        };
    }

    pub fn setData(
        self: *TogglView,
        entries: []const TogglEntry,
        by_project: []const ProjectDuration,
        total: i64,
    ) void {
        self.chart_state.setData(entries, by_project, total);
        self.loading = false;
        self.error_message = null;
    }

    pub fn setError(self: *TogglView, message: []const u8) void {
        self.error_message = message;
        self.loading = false;
    }

    pub fn setLoading(self: *TogglView, loading: bool) void {
        self.loading = loading;
    }

    pub fn selectNext(self: *TogglView) void {
        self.chart_state.selectNext();
    }

    pub fn selectPrevious(self: *TogglView) void {
        self.chart_state.selectPrevious();
    }

    pub fn render(self: *TogglView, win: vaxis.Window) void {
        if (win.height < 3) return;

        // Status bar height
        const status_height: usize = 1;
        const main_height = win.height -| status_height;

        // Loading or error overlay
        if (self.loading) {
            renderMessage(win, "Loading Toggl data...", Theme.infoStyle());
            return;
        }

        if (self.error_message) |msg| {
            renderMessage(win, msg, Theme.errorStyle());
            return;
        }

        // Main chart
        const main_win = win.child(.{
            .x_off = 0,
            .y_off = 0,
            .width = @intCast(win.width),
            .height = @intCast(main_height),
        });

        self.chart_state.focused = true;
        toggl_chart.render(main_win, &self.chart_state);

        // Status bar
        const status_win = win.child(.{
            .x_off = 0,
            .y_off = @intCast(main_height),
            .width = @intCast(win.width),
            .height = @intCast(status_height),
        });

        const context = StatusBarContext.init(.list);
        status_bar.render(status_win, &context);
    }
};

fn renderMessage(win: vaxis.Window, text: []const u8, style: vaxis.Cell.Style) void {
    const row = win.height / 2;
    const col = (win.width -| text.len) / 2;

    var c: usize = 0;
    for (text) |ch| {
        if (col + c >= win.width) break;
        win.writeCell(@intCast(col + c), @intCast(row), .{
            .char = .{ .grapheme = &[_]u8{ch}, .width = 1 },
            .style = style,
        });
        c += 1;
    }
}
