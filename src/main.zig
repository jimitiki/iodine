const std = @import("std");
const rl = @import("raylib");
const iodine = @import("iodine");

pub fn main() !void {
    const scale_factor = 10;
    var interpreter = iodine.Interpreter.init();

    rl.initWindow(interpreter.screen[0].len * scale_factor, interpreter.screen.len * scale_factor, "Cobalt");
    defer rl.closeWindow();
    rl.setTargetFPS(60);

    interpreter.screen[6][12] = true;
    interpreter.screen[7][12] = true;

    interpreter.screen[6][18] = true;
    interpreter.screen[7][18] = true;

    interpreter.screen[10][12] = true;
    interpreter.screen[11][13] = true;
    interpreter.screen[12][14] = true;
    interpreter.screen[12][15] = true;
    interpreter.screen[12][16] = true;
    interpreter.screen[11][17] = true;
    interpreter.screen[10][18] = true;
    const pixel_size: rl.Vector2 = .{ .x = scale_factor, .y = scale_factor };

    var program: [0xe00]u8 = undefined;

    const file = try std.fs.cwd().openFile("ibm-logo", .{ .mode = .read_only });
    defer file.close();
    var reader = file.reader(&program);
    try reader.interface.fill((try file.stat()).size);
    interpreter.load(&program);

    while (!rl.windowShouldClose()) {
        try interpreter.execute();
        rl.beginDrawing();
        defer rl.endDrawing();

        rl.clearBackground(.black);
        for (interpreter.screen, 0..) |row, y| {
            for (row, 0..) |pixel, x| {
                if (pixel) {
                    rl.drawRectangleV(.{
                        .x = @as(f32, @floatFromInt(x * 10)),
                        .y = @as(f32, @floatFromInt(y * 10)),
                    }, pixel_size, .white);
                }
            }
        }
    }
}
