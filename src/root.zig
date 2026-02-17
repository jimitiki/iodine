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

const Op = enum(u6) {
    sys, // 0iii
    ret, // 00EE
    call, // 2iii
    jump, // 1iii
    jump_offset, // Biii

    clear, // 00E0
    draw, // Dxyn

    skip_eq_b, // 3xkk
    skip_eq_r, // 5xy0
    skip_ne_b, // 4xkk
    skip_ne_r, // 9xy0
    skip_key_pressed, // Ex9E
    skip_key_notpressed, // ExA1

    set_index, // Aiii
    set_sound, // Fx18
    set_delay, // Fx15
    read_delay, // Fx07
    read_key, // Fx0A
    read_b, // 6xkk
    read_r, // 8xy0
    read_multi, // Fx65
    store_multi, // Fx55
    store_glyph, // Fx29
    store_digits, // Fx33

    bwor, // 8xy1
    bwand, // 8xy2
    bwxor, // 8xy3
    add_b, // 7xkk
    add_i, // Fx1E
    add_r, // 8xy4
    subtract, // 8xy5
    subtract_inv, // 8xy7
    shift_right, // 8xy6
    shift_left, // 8xyE
    random, // Cxkk
};

/// A set of two operands where the second is a register.
const DoubleR = packed struct {
    ry: u4,
    rx: u4,
};
/// A set of two operands where the second is a byte.
const DoubleB = packed struct {
    value: u8,
    rx: u4,
};
/// A set of three operands.
const Triple = packed struct(u12) {
    value: u4,
    ry: u4,
    rx: u4,
};
/// All possible operand layouts.
const Operands = union {
    empty: void,
    one_reg: u4,
    addr: u12,
    two_reg: DoubleR,
    one_reg_plus: DoubleB,
    triple: Triple,
};

const Instruction = struct {
    op: Op,
    operands: Operands,

    pub fn init(op: Op, comptime T: type, rest: u12) Instruction {
        const operands: Operands = switch (T) {
            void => .{ .empty = {} },
            u4 => .{ .one_reg = @intCast(rest >> 8) },
            u12 => .{ .addr = rest },
            DoubleR => .{ .two_reg = @bitCast(@as(u8, @intCast(rest >> 4))) },
            DoubleB => .{ .one_reg_plus = @bitCast(rest) },
            Triple => .{ .triple = @bitCast(rest) },
            else => @compileError("Invalid operands type"),
        };
        return Instruction{ .op = op, .operands = operands };
    }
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
    sp: ?usize = null,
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

    pub fn execute(self: *Interpreter) !Instruction {
        const code: u16 = self.fetch();
        const inst: Instruction = try Interpreter.decode(code);
        switch (inst.op) {
            .sys => {
                return error.UnsupportedInstruction;
            },
            .ret => {
                self.pc = self.stack[self.sp.?];
                if (self.sp.? == 0) {
                    self.sp = null;
                }
            },
            .clear => {
                self.screen = .{.{false} ** 64} ** 32;
            },
            .jump => {
                self.pc = inst.operands.addr;
                return inst;
            },
            .read_b => {
                self.registers.vars[inst.operands.one_reg_plus.rx] = inst.operands.one_reg_plus.value;
            },
            .add_b => {
                self.registers.vars[inst.operands.one_reg_plus.rx] += inst.operands.one_reg_plus.value;
            },
            .set_index => {
                self.registers.index = inst.operands.addr;
            },
            .draw => {
                const operands = inst.operands.triple;
                const xstart = self.registers.vars[operands.rx] % 64;
                const ystart = self.registers.vars[operands.ry] % 32;
                self.registers.vars[15] = 0;

                var index = self.registers.index;
                for (0..operands.value) |row| {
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
        return inst;
    }

    pub fn fetch(self: Interpreter) u16 {
        return (@as(u16, self.ram[self.pc]) << 8) + self.ram[self.pc + 1];
    }

    pub fn decode(code: u16) !Instruction {
        const rest: u12 = @truncate(code);
        const n1: u4 = @intCast(code >> 12);
        return switch (n1) {
            0x0 => switch (code) {
                0x0e0 => Instruction.init(.clear, void, rest),
                else => return error.InvalidInstruction,
            },
            0x1 => Instruction.init(.jump, u12, rest),
            0x6 => Instruction.init(.read_b, DoubleB, rest),
            0x7 => Instruction.init(.add_b, DoubleB, rest),
            0xa => Instruction.init(.set_index, u12, rest),
            0xd => Instruction.init(.draw, Triple, rest),
            else => return error.InvalidInstruction,
        };
    }
};
