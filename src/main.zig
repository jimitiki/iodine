const std = @import("std");
const rl = @import("raylib");
const iodine = @import("iodine");

const Interpreter = iodine.Interpreter;

pub fn main() !void {
    const offsetx = 320;
    const offsety = 160;
    const scale_factor = 10;
    var interpreter = iodine.Interpreter.init();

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

    while (!rl.windowShouldClose()) {
        try interpreter.execute();
        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.white);
        drawScreen(interpreter, offsetx, 0, scale_factor);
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
