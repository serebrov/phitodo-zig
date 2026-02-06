const std = @import("std");
const Allocator = std.mem.Allocator;
const http = std.http;

pub const GitHubUser = struct {
    login: []const u8,
};

pub const GitHubRepository = struct {
    full_name: []const u8,
};

pub const GitHubIssue = struct {
    allocator: Allocator,
    id: i64,
    number: i64,
    title: []const u8,
    html_url: []const u8,
    state: []const u8,
    body: ?[]const u8,
    repository_name: []const u8,
    user_login: ?[]const u8,
    is_pr: bool,

    pub fn deinit(self: *GitHubIssue) void {
        self.allocator.free(self.title);
        self.allocator.free(self.html_url);
        self.allocator.free(self.state);
        if (self.body) |b| self.allocator.free(b);
        self.allocator.free(self.repository_name);
        if (self.user_login) |u| self.allocator.free(u);
    }
};

pub const GitHubData = struct {
    allocator: Allocator,
    review_prs: std.array_list.Managed(GitHubIssue),
    my_prs: std.array_list.Managed(GitHubIssue),
    assigned_issues: std.array_list.Managed(GitHubIssue),

    pub fn init(allocator: Allocator) GitHubData {
        return .{
            .allocator = allocator,
            .review_prs = std.array_list.Managed(GitHubIssue).init(allocator),
            .my_prs = std.array_list.Managed(GitHubIssue).init(allocator),
            .assigned_issues = std.array_list.Managed(GitHubIssue).init(allocator),
        };
    }

    pub fn deinit(self: *GitHubData) void {
        for (self.review_prs.items) |*issue| issue.deinit();
        self.review_prs.deinit();

        for (self.my_prs.items) |*issue| issue.deinit();
        self.my_prs.deinit();

        for (self.assigned_issues.items) |*issue| issue.deinit();
        self.assigned_issues.deinit();
    }
};

pub const GitHubService = struct {
    allocator: Allocator,
    token: []const u8,

    const base_url = "api.github.com";

    pub fn init(allocator: Allocator, token: []const u8) !GitHubService {
        return .{
            .allocator = allocator,
            .token = try allocator.dupe(u8, token),
        };
    }

    pub fn deinit(self: *GitHubService) void {
        self.allocator.free(self.token);
    }

    pub fn fetchAllData(self: *GitHubService) !GitHubData {
        var data = GitHubData.init(self.allocator);
        errdefer data.deinit();

        // Fetch assigned issues
        try self.fetchAssignedIssues(&data.assigned_issues);

        // Fetch review requested PRs
        try self.fetchReviewPrs(&data.review_prs);

        // Fetch my PRs
        try self.fetchMyPrs(&data.my_prs);

        return data;
    }

    fn fetchAssignedIssues(self: *GitHubService, list: *std.array_list.Managed(GitHubIssue)) !void {
        const path = "/issues?filter=assigned&state=open&per_page=100";
        try self.fetchIssues(path, list, false);
    }

    fn fetchReviewPrs(self: *GitHubService, list: *std.array_list.Managed(GitHubIssue)) !void {
        const path = "/search/issues?q=review-requested:@me+is:open+is:pr&per_page=100";
        try self.fetchSearchResults(path, list);
    }

    fn fetchMyPrs(self: *GitHubService, list: *std.array_list.Managed(GitHubIssue)) !void {
        const path = "/search/issues?q=author:@me+is:open+is:pr&per_page=100";
        try self.fetchSearchResults(path, list);
    }

    fn fetchIssues(self: *GitHubService, path: []const u8, list: *std.array_list.Managed(GitHubIssue), _: bool) !void {
        const response = try self.makeRequest(path);
        defer self.allocator.free(response);

        // Parse JSON array of issues
        var parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, response, .{});
        defer parsed.deinit();

        if (parsed.value != .array) return;

        for (parsed.value.array.items) |item| {
            if (self.parseIssue(item)) |issue| {
                try list.append(issue);
            }
        }
    }

    fn fetchSearchResults(self: *GitHubService, path: []const u8, list: *std.array_list.Managed(GitHubIssue)) !void {
        const response = try self.makeRequest(path);
        defer self.allocator.free(response);

        // Parse JSON search result
        var parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, response, .{});
        defer parsed.deinit();

        if (parsed.value != .object) return;

        const items = parsed.value.object.get("items") orelse return;
        if (items != .array) return;

        for (items.array.items) |item| {
            if (self.parseIssue(item)) |issue| {
                try list.append(issue);
            }
        }
    }

    fn parseIssue(self: *GitHubService, value: std.json.Value) ?GitHubIssue {
        if (value != .object) return null;

        const obj = value.object;

        const id = if (obj.get("id")) |v| switch (v) {
            .integer => |i| i,
            else => return null,
        } else return null;

        const number = if (obj.get("number")) |v| switch (v) {
            .integer => |i| i,
            else => return null,
        } else return null;

        const title = if (obj.get("title")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch return null,
            else => return null,
        } else return null;

        const html_url = if (obj.get("html_url")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch {
                self.allocator.free(title);
                return null;
            },
            else => {
                self.allocator.free(title);
                return null;
            },
        } else {
            self.allocator.free(title);
            return null;
        };

        const state = if (obj.get("state")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch "open",
            else => self.allocator.dupe(u8, "open") catch "open",
        } else self.allocator.dupe(u8, "open") catch "open";

        const body: ?[]const u8 = if (obj.get("body")) |v| switch (v) {
            .string => |s| self.allocator.dupe(u8, s) catch null,
            else => null,
        } else null;

        // Check if it's a PR
        const is_pr = obj.get("pull_request") != null;

        // Extract repository name from URL
        const repo_name = extractRepoFromUrl(self.allocator, html_url) catch self.allocator.dupe(u8, "unknown/repo") catch "unknown/repo";

        // User login
        const user_login: ?[]const u8 = if (obj.get("user")) |user_val| switch (user_val) {
            .object => |user_obj| if (user_obj.get("login")) |login_val| switch (login_val) {
                .string => |s| self.allocator.dupe(u8, s) catch null,
                else => null,
            } else null,
            else => null,
        } else null;

        return GitHubIssue{
            .allocator = self.allocator,
            .id = id,
            .number = number,
            .title = title,
            .html_url = html_url,
            .state = state,
            .body = body,
            .repository_name = repo_name,
            .user_login = user_login,
            .is_pr = is_pr,
        };
    }

    fn makeRequest(self: *GitHubService, path: []const u8) ![]const u8 {
        var client = http.Client{ .allocator = self.allocator };
        defer client.deinit();

        // Build authorization header
        var auth_buf: [256]u8 = undefined;
        const auth_header = std.fmt.bufPrint(&auth_buf, "token {s}", .{self.token}) catch return error.BufferTooSmall;

        const uri = std.Uri{
            .scheme = "https",
            .host = .{ .raw = base_url },
            .path = .{ .raw = path },
        };

        var headers = http.Header.init(self.allocator);
        defer headers.deinit();

        var req = try client.open(.GET, uri, .{
            .extra_headers = &.{
                .{ .name = "Authorization", .value = auth_header },
                .{ .name = "Accept", .value = "application/vnd.github.v3+json" },
                .{ .name = "User-Agent", .value = "phitodo-tui-zig" },
            },
        });
        defer req.deinit();

        try req.send();
        try req.wait();

        if (req.status != .ok) {
            return error.HttpError;
        }

        const body = try req.reader().readAllAlloc(self.allocator, 1024 * 1024);
        return body;
    }
};

fn extractRepoFromUrl(allocator: Allocator, url: []const u8) ![]const u8 {
    // URL format: https://github.com/owner/repo/...
    const prefix = "https://github.com/";
    if (!std.mem.startsWith(u8, url, prefix)) {
        return allocator.dupe(u8, "unknown/repo");
    }

    const after_prefix = url[prefix.len..];
    var parts = std.mem.splitScalar(u8, after_prefix, '/');

    const owner = parts.next() orelse return allocator.dupe(u8, "unknown/repo");
    const repo = parts.next() orelse return allocator.dupe(u8, "unknown/repo");

    return std.fmt.allocPrint(allocator, "{s}/{s}", .{ owner, repo });
}

pub const GitHubError = error{
    InvalidToken,
    RateLimited,
    NetworkError,
    ParseError,
};
