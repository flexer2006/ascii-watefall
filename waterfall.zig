const std = @import("std");

const WIDTH: usize = 20;
const HEIGHT: usize = 40;
const FPS: u32 = 24;
const FRAME_NS: u64 = 1_000_000_000 / FPS;

const Glyph = []const u8;

const empty: Glyph = " ";
const clear_home: []const u8 = "\x1b[H";
const clear_screen: []const u8 = "\x1b[2J\x1b[H";

const body_glyphs = [_]Glyph{
    "│",
    "╵",
    "╷",
    "~",
    "░",
    "▒",
    "▓",
    ".",
};

const splash_glyphs = [_]Glyph{
    "*",
    "°",
    "•",
    "¨",
    "'",
};

const floor_left: Glyph = "└";
const floor_mid: Glyph = "▄";
const floor_right: Glyph = "┘";

const Drop = struct {
    x: usize,
    y: isize,
    delay: u2,
    glyph: u3,
    active: bool,
};

var rng_state: u32 = 1234;

inline fn nextRandom() u32 {
    rng_state = rng_state *% 1103515245 +% 12345;
    return (rng_state >> 16) & 0x7fff;
}

inline fn appendByte(buf: []u8, len: *usize, b: u8) void {
    buf[len.*] = b;
    len.* += 1;
}

inline fn appendSlice(buf: []u8, len: *usize, s: []const u8) void {
    for (s) |b| {
        buf[len.*] = b;
        len.* += 1;
    }
}

fn initDrops() [WIDTH]Drop {
    var drops: [WIDTH]Drop = undefined;
    for (&drops, 0..) |*d, i| {
        d.* = .{
            .x = i,
            .y = -@as(isize, @intCast(i % 10)),
            .delay = @as(u2, @intCast(i % 3)),
            .glyph = @as(u3, @intCast(i % body_glyphs.len)),
            .active = true,
        };
    }
    return drops;
}

pub fn main(init: std.process.Init) !void {
    var drops = initDrops();
    const stdout = std.Io.File.stdout();

    try stdout.writeStreamingAll(init.io, clear_screen);

    const max_frame_bytes: usize =
        clear_home.len + HEIGHT * (WIDTH * 4 + 1);

    var out_buf: [max_frame_bytes]u8 = undefined;

    while (true) {
        var frame: [HEIGHT][WIDTH]Glyph = undefined;

        for (0..HEIGHT) |row| {
            for (0..WIDTH) |col| {
                frame[row][col] = empty;
            }
        }

        for (0..WIDTH) |col| {
            frame[HEIGHT - 1][col] = floor_mid;
        }
        frame[HEIGHT - 1][0] = floor_left;
        frame[HEIGHT - 1][WIDTH - 1] = floor_right;

        for (&drops) |*d| {
            if (!d.active) {
                if (nextRandom() % 20 == 0) {
                    d.* = .{
                        .x = @as(usize, @intCast(nextRandom() % WIDTH)),
                        .y = -1,
                        .delay = @as(u2, @intCast(nextRandom() % 3)),
                        .glyph = @as(u3, @intCast(nextRandom() % body_glyphs.len)),
                        .active = true,
                    };
                }
                continue;
            }

            if (d.delay > 0) {
                d.delay -= 1;
            } else {
                d.y += 1;
                d.delay = @as(u2, @intCast(nextRandom() % 3));
            }

            if (d.y >= @as(isize, @intCast(HEIGHT - 1))) {
                d.active = false;

                const splash_row = HEIGHT - 2;

                if (d.x > 0) {
                    frame[splash_row][d.x - 1] = splash_glyphs[@as(
                        usize,
                        @intCast(nextRandom() % splash_glyphs.len),
                    )];
                }

                frame[splash_row][d.x] = splash_glyphs[@as(
                    usize,
                    @intCast(nextRandom() % splash_glyphs.len),
                )];

                if (d.x + 1 < WIDTH) {
                    frame[splash_row][d.x + 1] = splash_glyphs[@as(
                        usize,
                        @intCast(nextRandom() % splash_glyphs.len),
                    )];
                }
            } else if (d.y >= 0) {
                frame[@as(usize, @intCast(d.y))][d.x] = body_glyphs[d.glyph];
            }
        }

        var out_len: usize = 0;
        appendSlice(&out_buf, &out_len, clear_home);

        for (0..HEIGHT) |row| {
            for (0..WIDTH) |col| {
                appendSlice(&out_buf, &out_len, frame[row][col]);
            }
            appendByte(&out_buf, &out_len, '\n');
        }

        try stdout.writeStreamingAll(init.io, out_buf[0..out_len]);

        try std.Io.sleep(init.io, .{ .nanoseconds = FRAME_NS }, .awake);
    }
}