//! By convention, root.zig is the root source file when making a library.
const std = @import("std");

const font = [_]u8{
    0xF0, 0x90, 0x90, 0x90, 0xF0, // 0
    0x20, 0x60, 0x20, 0x20, 0x70, // 1
    0xF0, 0x10, 0xF0, 0x80, 0xF0, // 2
    0xF0, 0x10, 0xF0, 0x10, 0xF0, // 3
    0x90, 0x90, 0xF0, 0x10, 0x10, // 4
    0xF0, 0x80, 0xF0, 0x10, 0xF0, // 5
    0xF0, 0x80, 0xF0, 0x90, 0xF0, // 6
    0xF0, 0x10, 0x20, 0x40, 0x40, // 7
    0xF0, 0x90, 0xF0, 0x90, 0xF0, // 8
    0xF0, 0x90, 0xF0, 0x10, 0xF0, // 9
    0xF0, 0x90, 0xF0, 0x90, 0x90, // A
    0xE0, 0x90, 0xE0, 0x90, 0xE0, // B
    0xF0, 0x80, 0x80, 0x80, 0xF0, // C
    0xE0, 0x90, 0x90, 0x90, 0xE0, // D
    0xF0, 0x80, 0xF0, 0x80, 0xF0, // E
    0xF0, 0x80, 0xF0, 0x80, 0x80, // F
};

const Instruction = packed struct(u16) {
    arg: u12,
    cmd: u4,
};

const SingleRegister = packed struct(u12) {
    value: u8,
    r: u4,
};

const DoubleRegister = packed struct(u12) {
    value: u4,
    r2: u4,
    r1: u4,
};

const Registers = struct {
    index: u16 = 0,
    delay: u8 = 0,
    sound: u8 = 0,
    vars: [16]u8 = .{0} ** 16,
};

pub const Interpreter = struct {
    ram: [4096]u8 = undefined,
    screen: [32][64]bool = .{.{false} ** 64} ** 32,
    stack: [16]u16 = undefined,
    registers: Registers = Registers{},
    pc: u12 = 0x200,

    pub fn init() Interpreter {
        var interpreter: Interpreter = .{};
        @memcpy(interpreter.ram[0x050..0x0a0], &font);
        return interpreter;
    }

    pub fn load(self: *Interpreter, program: []const u8) void {
        @memcpy(self.ram[0x200..], program);
    }

    pub fn execute(self: *Interpreter) !void {
        const code: u16 = (@as(u16, self.ram[self.pc]) << 8) + @as(u16, self.ram[self.pc + 1]);
        const inst: Instruction = @bitCast(code);
        switch (inst.cmd) {
            0x0 => {
                switch (inst.arg) {
                    0x0e0 => {
                        self.screen = .{.{false} ** 64} ** 32;
                    },
                    else => {
                        return error.InvalidInstruction;
                    },
                }
            },
            0x1 => {
                self.pc = inst.arg;
                return;
            },
            0x6 => {
                const args: SingleRegister = @bitCast(inst.arg);
                self.registers.vars[args.r] = args.value;
            },
            0x7 => {
                const args: SingleRegister = @bitCast(inst.arg);
                self.registers.vars[args.r] += args.value;
            },
            0xa => {
                self.registers.index = inst.arg;
            },
            0xd => {
                const args: DoubleRegister = @bitCast(inst.arg);
                const xstart = self.registers.vars[args.r1] % 64;
                const ystart = self.registers.vars[args.r2] % 32;
                self.registers.vars[15] = 0;

                var index = self.registers.index;
                for (0..args.value) |row| {
                    const ypos = row + ystart;
                    if (ypos <= 0) continue;
                    if (ypos >= 32) continue;
                    for (0..8) |col| {
                        const xpos = col + xstart;
                        if (xpos <= 0) continue;
                        if (xpos >= 64) continue;
                        const bit: u3 = @intCast(7 - col);
                        const flip: u1 = @intCast((self.ram[index] >> bit) & 0x01);
                        if (flip == 1) {
                            if (self.screen[ypos][xpos]) {
                                self.registers.vars[15] = 1;
                            }
                            self.screen[ypos][xpos] = ~self.screen[ypos][xpos];
                        }
                    }
                    index += 1;
                }
            },
            else => {
                return error.InvalidInstruction;
            },
        }
        self.pc += 2;
    }
};
