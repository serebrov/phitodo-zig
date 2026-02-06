const std = @import("std");
const vaxis = @import("vaxis");

const App = @import("app.zig").App;
const handler = @import("events/handler.zig");

// Define our event type for the loop
const Event = vaxis.Event;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Initialize application
    var app = try App.init(allocator);
    defer app.deinit();

    // Initialize terminal
    var tty_buf: [4096]u8 = undefined;
    var tty = try vaxis.Tty.init(&tty_buf);
    defer tty.deinit();

    // Initialize vaxis
    var vx = try vaxis.init(allocator, .{});
    defer vx.deinit(allocator, tty.writer());

    // Set up the event loop
    var loop: vaxis.Loop(Event) = .{
        .tty = &tty,
        .vaxis = &vx,
    };
    try loop.init();
    defer loop.stop();

    // Start the input thread
    try loop.start();

    // Enter alternate screen
    try vx.enterAltScreen(tty.writer());

    // Query terminal capabilities with timeout
    try vx.queryTerminal(tty.writer(), 1_000_000_000);

    // Main event loop
    var running = true;
    while (running) {
        // Get next event (blocking)
        const event = loop.nextEvent();

        switch (event) {
            .key_press => |key| {
                running = handler.handleKeyEvent(&app, key);
            },
            .winsize => |ws| {
                try vx.resize(allocator, tty.writer(), ws);
            },
            else => {},
        }

        // Render
        const win = vx.window();
        app.render(win);

        // Flush to terminal
        try vx.render(tty.writer());
        try tty.writer().flush();
    }

    // Cleanup - exit alt screen
    try vx.exitAltScreen(tty.writer());
}

// Re-export modules for testing
pub const models = struct {
    pub const task = @import("models/task.zig");
    pub const project = @import("models/project.zig");
    pub const tag = @import("models/tag.zig");
};

pub const db = struct {
    pub const schema = @import("db/schema.zig");
    pub const repository = @import("db/repository.zig");
};

pub const services = struct {
    pub const filter = @import("services/filter.zig");
    pub const github = @import("services/github.zig");
    pub const toggl = @import("services/toggl.zig");
};

pub const ui = struct {
    pub const theme = @import("ui/theme.zig");
};

pub const config = @import("config.zig");

test {
    std.testing.refAllDecls(@This());
}
