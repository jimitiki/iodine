const std = @import("std");
const rl = @import("raylib");
const gui = @import("raygui");
const iodine = @import("iodine");

const Interpreter = iodine.Interpreter;

const Control = enum {
    play,
    pause,
    step,
    stop,
};

pub fn main() !void {
    var seed: u64 = undefined;
    try std.posix.getrandom(std.mem.asBytes(&seed));
    var prng = std.Random.DefaultPrng.init(seed);
    var interpreter = iodine.Interpreter.init(prng.random());

    const offsetx = 320;
    const offsety = 160;
    const scale_factor = 10;

    rl.initWindow(
        interpreter.screen[0].len * scale_factor + offsetx * 2,
        interpreter.screen.len * scale_factor + offsety * 2,
        "Cobalt",
    );
    defer rl.closeWindow();
    rl.setTargetFPS(60);

    var program: [0xe00]u8 = undefined;
    const file = try std.fs.cwd().openFile("programs/ibm-logo", .{ .mode = .read_only });
    defer file.close();
    var reader = file.reader(&program);
    try reader.interface.fill((try file.stat()).size);
    interpreter.load(&program);
    var paused = true;

    // var show_message = false;

    while (!rl.windowShouldClose()) {
        if (!paused) {
            _ = try interpreter.execute();
        }
        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.white);
        _ = gui.panel(.{ .x = 0, .y = 0, .height = 320, .width = 320 }, null);
        _ = gui.panel(.{ .x = 0, .y = 320, .height = 320, .width = 1280 }, null);
        _ = gui.panel(.{ .x = 960, .y = 0, .height = 320, .width = 320 }, null);
        drawScreen(interpreter, offsetx, 0, scale_factor);

        if (drawCtrlBtns(paused, 0, 0)) |control| {
            switch (control) {
                .play => {
                    paused = false;
                },
                .pause => {
                    paused = true;
                },
                .stop => {
                    break;
                },
                .step => {
                    _ = try interpreter.execute();
                },
            }
        }
    }
}

fn drawScreen(interpreter: Interpreter, offsetx: u16, offsety: u16, scale_factor: u16) void {
    rl.drawRectangle(
        offsetx,
        offsety,
        @intCast(interpreter.screen[0].len * scale_factor),
        @intCast(interpreter.screen.len * scale_factor),
        .black,
    );
    for (interpreter.screen, 0..) |row, y| {
        for (row, 0..) |pixel, x| {
            if (pixel) {
                rl.drawRectangle(
                    @intCast(x * 10 + offsetx),
                    @intCast(y * 10 + offsety),
                    scale_factor,
                    scale_factor,
                    .white,
                );
            }
        }
    }
}

fn drawCtrlBtns(paused: bool, offsetx: u16, offsety: u16) ?Control {
    _ = offsetx;
    _ = offsety;
    var control: ?Control = null;
    if (paused) {
        if (gui.button(
            .{ .x = 0, .y = 0, .width = 32, .height = 32 },
            gui.iconText(@intFromEnum(gui.IconName.player_play), ""),
        )) {
            control = .play;
        }
        if (gui.button(
            .{ .x = 0 + 32, .y = 0, .width = 32, .height = 32 },
            gui.iconText(@intFromEnum(gui.IconName.arrow_right), ""),
        )) {
            control = .step;
        }
    } else {
        if (gui.button(
            .{ .x = 0, .y = 0, .width = 32, .height = 32 },
            gui.iconText(@intFromEnum(gui.IconName.player_pause), ""),
        )) {
            control = .pause;
        }
        _ = gui.button(
            .{ .x = 0 + 32, .y = 0, .width = 32, .height = 32 },
            gui.iconText(@intFromEnum(gui.IconName.arrow_right), ""),
        );
    }
    if (gui.button(
        .{ .x = 0 + 64, .y = 0, .width = 32, .height = 32 },
        gui.iconText(@intFromEnum(gui.IconName.player_stop), ""),
    )) {
        control = .stop;
    }
    return control;
}
