const std = @import("std");
const vaxis = @import("vaxis");

const Theme = @import("../theme.zig").Theme;
const github_column = @import("../components/github_column.zig");
const GitHubColumnState = github_column.GitHubColumnState;
const GitHubIssue = github_column.GitHubIssue;
const status_bar = @import("../components/status_bar.zig");
const StatusBarContext = @import("../components/status_bar.zig").StatusBarContext;
const FocusArea = @import("../theme.zig").FocusArea;

pub const GitHubFocus = enum {
    review_prs,
    my_prs,
    assigned_issues,

    pub fn next(self: GitHubFocus) GitHubFocus {
        return switch (self) {
            .review_prs => .my_prs,
            .my_prs => .assigned_issues,
            .assigned_issues => .review_prs,
        };
    }

    pub fn prev(self: GitHubFocus) GitHubFocus {
        return switch (self) {
            .review_prs => .assigned_issues,
            .my_prs => .review_prs,
            .assigned_issues => .my_prs,
        };
    }
};

pub const GitHubView = struct {
    allocator: std.mem.Allocator,
    review_prs: GitHubColumnState,
    my_prs: GitHubColumnState,
    assigned_issues: GitHubColumnState,
    focus: GitHubFocus,
    loading: bool,
    error_message: ?[]const u8,

    pub fn init(allocator: std.mem.Allocator) GitHubView {
        return .{
            .allocator = allocator,
            .review_prs = GitHubColumnState.init("Review Requested"),
            .my_prs = GitHubColumnState.init("My PRs"),
            .assigned_issues = GitHubColumnState.init("Assigned Issues"),
            .focus = .review_prs,
            .loading = false,
            .error_message = null,
        };
    }

    pub fn setData(
        self: *GitHubView,
        review_prs: []const GitHubIssue,
        my_prs: []const GitHubIssue,
        assigned_issues: []const GitHubIssue,
    ) void {
        self.review_prs.setItems(review_prs);
        self.my_prs.setItems(my_prs);
        self.assigned_issues.setItems(assigned_issues);
        self.loading = false;
        self.error_message = null;
    }

    pub fn setError(self: *GitHubView, message: []const u8) void {
        self.error_message = message;
        self.loading = false;
    }

    pub fn setLoading(self: *GitHubView, loading: bool) void {
        self.loading = loading;
    }

    pub fn currentColumn(self: *GitHubView) *GitHubColumnState {
        return switch (self.focus) {
            .review_prs => &self.review_prs,
            .my_prs => &self.my_prs,
            .assigned_issues => &self.assigned_issues,
        };
    }

    pub fn selectedItem(self: *const GitHubView) ?*const GitHubIssue {
        return switch (self.focus) {
            .review_prs => self.review_prs.selectedItem(),
            .my_prs => self.my_prs.selectedItem(),
            .assigned_issues => self.assigned_issues.selectedItem(),
        };
    }

    pub fn selectNext(self: *GitHubView) void {
        self.currentColumn().selectNext();
    }

    pub fn selectPrevious(self: *GitHubView) void {
        self.currentColumn().selectPrevious();
    }

    pub fn selectFirst(self: *GitHubView) void {
        self.currentColumn().selectFirst();
    }

    pub fn selectLast(self: *GitHubView) void {
        self.currentColumn().selectLast();
    }

    pub fn focusNext(self: *GitHubView) void {
        self.currentColumn().focused = false;
        self.focus = self.focus.next();
        self.currentColumn().focused = true;
    }

    pub fn focusPrev(self: *GitHubView) void {
        self.currentColumn().focused = false;
        self.focus = self.focus.prev();
        self.currentColumn().focused = true;
    }

    pub fn render(self: *GitHubView, win: vaxis.Window) void {
        if (win.height < 3) return;

        // Status bar height
        const status_height: usize = 1;
        const main_height = win.height -| status_height;

        // Three columns
        const col_width = win.width / 3;

        // Update focused state
        self.review_prs.focused = (self.focus == .review_prs);
        self.my_prs.focused = (self.focus == .my_prs);
        self.assigned_issues.focused = (self.focus == .assigned_issues);

        // Loading or error overlay
        if (self.loading) {
            renderMessage(win, "Loading GitHub data...", Theme.infoStyle());
            return;
        }

        if (self.error_message) |msg| {
            renderMessage(win, msg, Theme.errorStyle());
            return;
        }

        // Column 1: Review PRs
        const col1 = win.child(.{
            .x_off = 0,
            .y_off = 0,
            .width = @intCast(col_width),
            .height = @intCast(main_height),
        });
        github_column.render(col1, &self.review_prs);

        // Column 2: My PRs
        const col2 = win.child(.{
            .x_off = col_width,
            .y_off = 0,
            .width = @intCast(col_width),
            .height = @intCast(main_height),
        });
        github_column.render(col2, &self.my_prs);

        // Column 3: Assigned Issues
        const col3 = win.child(.{
            .x_off = col_width * 2,
            .y_off = 0,
            .width = @intCast(win.width -| col_width * 2),
            .height = @intCast(main_height),
        });
        github_column.render(col3, &self.assigned_issues);

        // Status bar
        const status_win = win.child(.{
            .x_off = 0,
            .y_off = @intCast(main_height),
            .width = @intCast(win.width),
            .height = @intCast(status_height),
        });

        var context = StatusBarContext.init(.list);
        context.has_selection = self.selectedItem() != null;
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
