//! By convention, root.zig is the root source file when making a library.
const std = @import("std");

pub const Interpreter = struct {
    ram: [4096]u8 = undefined,
    screen: [32][64]bool = .{.{false} ** 64} ** 32,
    stack: [16]u16 = undefined,
    rdelay: u8 = 0,
    rsound: u8 = 0,
    rvars: [16]u8 = undefined,
    pc: u12 = 0,

    pub fn init() Interpreter {
        return Interpreter{};
    }

    pub fn load(self: *Interpreter, program: []const u8) void {
        @memcpy(self.ram[0x200..], program);
    }
};
