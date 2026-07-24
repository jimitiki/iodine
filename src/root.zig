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

    pub fn needs_pc_inc(self: Op) bool {
        return switch (self) {
            .call, .ret, .read_key, .jump, .jump_offset => false,
            else => true,
        };
    }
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

const Stack = struct {
    items: [16]u12 = undefined,
    size: usize = 0,

    pub fn init() Stack {
        return Stack{};
    }

    pub fn push(self: *Stack, item: u12) void {
        self.size += 1;
        self.items[self.size] = item;
    }

    pub fn pop(self: *Stack) u12 {
        const item = self.items[self.size];
        self.size -= 1;
        return item;
    }
};

pub const Interpreter = struct {
    ram: [4096]u8 = undefined,
    screen: [32][64]bool = .{.{false} ** 64} ** 32,
    stack: Stack = Stack.init(),
    registers: Registers = Registers{},
    pc: u12 = 0x200,
    rand: std.Random,

    pub fn init(rand: std.Random) Interpreter {
        var interpreter: Interpreter = .{ .rand = rand };
        @memcpy(interpreter.ram[0x050..0x0a0], &font);
        return interpreter;
    }

    pub fn load(self: *Interpreter, program: []const u8) void {
        @memcpy(self.ram[0x200..], program);
    }

    pub fn execute(self: *Interpreter) !Instruction {
        const code: u16 = self.fetch();
        const inst: Instruction = Interpreter.decode(code) catch {
            return error.InvalidInstruction;
        };
        switch (inst.op) {
            .sys => {
                return error.UnsupportedInstruction;
            },
            .ret => {
                self.pc = self.stack.pop();
            },
            .call => {
                self.stack.push(self.pc);
                self.pc = inst.operands.addr;
            },
            .jump => {
                self.pc = inst.operands.addr;
            },
            .jump_offset => {
                self.pc = inst.operands.addr + self.registers.vars[0];
            },
            .clear => {
                self.screen = .{.{false} ** 64} ** 32;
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
            .skip_eq_b => {
                const operands = inst.operands.one_reg_plus;
                if (self.registers.vars[operands.rx] == operands.value) {
                    self.pc += 2;
                }
            },
            .skip_eq_r => {
                const operands = inst.operands.two_reg;
                if (self.registers.vars[operands.rx] == self.registers.vars[operands.ry]) {
                    self.pc += 2;
                }
            },
            .skip_ne_b => {
                const operands = inst.operands.one_reg_plus;
                if (self.registers.vars[operands.rx] != operands.value) {
                    self.pc += 2;
                }
            },
            .skip_ne_r => {
                const operands = inst.operands.two_reg;
                if (self.registers.vars[operands.rx] != self.registers.vars[operands.ry]) {
                    self.pc += 2;
                }
            },
            .skip_key_pressed => {
                // TODO
            },
            .skip_key_notpressed => {
                // TODO
            },
            .set_index => {
                self.registers.index = inst.operands.addr;
            },
            .set_sound => {
                self.registers.sound = self.registers.vars[inst.operands.one_reg];
            },
            .set_delay => {
                self.registers.delay = self.registers.vars[inst.operands.one_reg];
            },
            .read_delay => {
                self.registers.vars[inst.operands.one_reg] = self.registers.delay;
            },
            .read_key => {
                // TODO
            },
            .read_b => {
                self.registers.vars[inst.operands.one_reg_plus.rx] = inst.operands.one_reg_plus.value;
            },
            .read_r => {
                self.registers.vars[inst.operands.two_reg.rx] = self.registers.vars[inst.operands.two_reg.ry];
            },
            .read_multi => {
                for (0..inst.operands.one_reg + 1) |i| {
                    self.registers.vars[i] = self.ram[self.registers.index + i];
                }
            },
            .store_multi => {
                for (0..inst.operands.one_reg + 1) |i| {
                    self.ram[self.registers.index + i] = self.registers.vars[i];
                }
            },
            .store_glyph => {
                self.registers.index = 0x050 + @as(u12, inst.operands.one_reg);
            },
            .store_digits => {
                const value = self.registers.vars[inst.operands.one_reg];
                self.ram[self.registers.index] = value / 100;
                self.ram[self.registers.index + 1] = value / 10 % 10;
                self.ram[self.registers.index + 2] = value % 10;
            },
            .bwor => {
                self.registers.vars[inst.operands.two_reg.rx] |= self.registers.vars[inst.operands.two_reg.ry];
            },
            .bwand => {
                self.registers.vars[inst.operands.two_reg.rx] &= self.registers.vars[inst.operands.two_reg.ry];
            },
            .bwxor => {
                self.registers.vars[inst.operands.two_reg.rx] ^= self.registers.vars[inst.operands.two_reg.ry];
            },
            .add_b => {
                self.registers.vars[inst.operands.one_reg_plus.rx] += inst.operands.one_reg_plus.value;
            },
            .add_i => {
                self.registers.vars[inst.operands.one_reg] += self.ram[self.registers.index];
            },
            .add_r => {
                const rxp = &self.registers.vars[inst.operands.two_reg.rx];
                rxp.*, self.registers.vars[0xf] = @addWithOverflow(rxp.*, self.registers.vars[inst.operands.two_reg.rx]);
            },
            .subtract => {
                const rxp = &self.registers.vars[inst.operands.two_reg.rx];
                const ry = self.registers.vars[inst.operands.two_reg.ry];
                self.registers.vars[0xf] = @intFromBool(rxp.* > ry);
                rxp.*, _ = @subWithOverflow(rxp.*, ry);
            },
            .subtract_inv => {
                const rxp = &self.registers.vars[inst.operands.two_reg.rx];
                const ry = self.registers.vars[inst.operands.two_reg.ry];
                self.registers.vars[0xf] = @intFromBool(ry > rxp.*);
                rxp.*, _ = @subWithOverflow(ry, rxp.*);
            },
            .shift_right => {
                const rxp = &self.registers.vars[inst.operands.two_reg.rx];
                self.registers.vars[0xf] = 0b00000001 & rxp.*;
                rxp.* >>= 1;
            },
            .shift_left => {
                const rxp = &self.registers.vars[inst.operands.two_reg.rx];
                self.registers.vars[0xf] = 0b10000000 & rxp.*;
                rxp.*, _ = @shlWithOverflow(rxp.*, 1);
            },
            .random => {
                self.registers.vars[inst.operands.one_reg_plus.rx] = self.rand.int(u8) & inst.operands.one_reg_plus.value;
            },
        }

        if (inst.op.needs_pc_inc()) {
            self.pc += 2;
        }
        return inst;
    }

    pub fn fetch(self: Interpreter) u16 {
        return (@as(u16, self.ram[self.pc]) << 8) + self.ram[self.pc + 1];
    }

    pub fn decode(code: u16) !Instruction {
        const rest: u12 = @truncate(code);
        const n1: u4 = @intCast(code >> 12);
        return switch (n1) {
            0x0 => switch (rest) {
                0x0e0 => Instruction.init(.clear, void, rest),
                0x0ee => Instruction.init(.ret, void, rest),
                else => error.InvalidInstruction,
            },
            0x1 => Instruction.init(.jump, u12, rest),
            0x2 => Instruction.init(.call, u12, rest),
            0x3 => Instruction.init(.skip_eq_b, DoubleB, rest),
            0x4 => Instruction.init(.skip_ne_b, DoubleB, rest),
            0x5 => switch (@as(u4, @truncate(rest))) {
                0x0 => Instruction.init(.skip_eq_r, DoubleR, rest),
                else => error.InvalidInstruction,
            },
            0x6 => Instruction.init(.read_b, DoubleB, rest),
            0x7 => Instruction.init(.add_b, DoubleB, rest),
            0x8 => switch (@as(u4, @truncate(rest))) {
                0x0 => Instruction.init(.read_r, DoubleR, rest),
                0x1 => Instruction.init(.bwor, DoubleR, rest),
                0x2 => Instruction.init(.bwand, DoubleR, rest),
                0x3 => Instruction.init(.bwxor, DoubleR, rest),
                0x4 => Instruction.init(.add_r, DoubleR, rest),
                0x5 => Instruction.init(.subtract, DoubleR, rest),
                0x6 => Instruction.init(.shift_right, DoubleR, rest),
                0x7 => Instruction.init(.subtract_inv, DoubleR, rest),
                0xe => Instruction.init(.shift_left, DoubleR, rest),
                else => error.InvalidInstruction,
            },
            0x9 => switch (@as(u4, @truncate(rest))) {
                0x0 => Instruction.init(.skip_ne_r, DoubleR, rest),
                else => error.InvalidInstruction,
            },
            0xa => Instruction.init(.set_index, u12, rest),
            0xb => Instruction.init(.jump_offset, u12, rest),
            0xc => Instruction.init(.random, DoubleB, rest),
            0xd => Instruction.init(.draw, Triple, rest),
            0xe => switch (@as(u8, @truncate(rest))) {
                0x9e => Instruction.init(.skip_key_pressed, u4, rest),
                0xa1 => Instruction.init(.skip_key_notpressed, u4, rest),
                else => error.InvalidInstruction,
            },
            0xf => switch (@as(u8, @truncate(rest))) {
                0x07 => Instruction.init(.read_delay, u4, rest),
                0x0a => Instruction.init(.read_key, u4, rest),
                0x15 => Instruction.init(.set_delay, u4, rest),
                0x18 => Instruction.init(.set_sound, u4, rest),
                0x1e => Instruction.init(.add_i, u4, rest),
                0x29 => Instruction.init(.store_glyph, u4, rest),
                0x33 => Instruction.init(.store_digits, u4, rest),
                0x55 => Instruction.init(.store_multi, u4, rest),
                0x65 => Instruction.init(.read_multi, u4, rest),
                else => error.InvalidInstruction,
            },
        };
    }

    pub fn dec_timers(self: *Interpreter) void {
        if (self.registers.delay > 0) {
            self.registers.delay -= 1;
        }
        if (self.registers.sound > 0) {
            self.registers.delay -= 1;
        }
    }
};
