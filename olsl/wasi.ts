// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// wasi.ts -- the engine's WASI glue. Raw WASI snapshot preview1
// imports, no libraries: stdout, argv, exit, monotonic clock.
// The engine prints its report to stdout and exits with the
// failure count, so the CLI reads real results, never a status code
// standing in for them.

// --- WASI imports ---
@external("wasi_snapshot_preview1", "fd_write")
declare function fd_write(fd: i32, iovs: i32, iovs_len: i32, nwritten: i32): i32;
@external("wasi_snapshot_preview1", "args_sizes_get")
declare function args_sizes_get(argc_ptr: i32, argv_buf_size_ptr: i32): i32;
@external("wasi_snapshot_preview1", "args_get")
declare function args_get(argv_ptr: i32, argv_buf_ptr: i32): i32;
@external("wasi_snapshot_preview1", "proc_exit")
declare function proc_exit(code: i32): void;
@external("wasi_snapshot_preview1", "clock_time_get")
declare function clock_time_get(id: i32, precision: i64, time_ptr: i32): i32;

// Scratch cells, allocated once.
const IOV: usize = heap.alloc(8);
const NWRITTEN: usize = heap.alloc(4);
const ARGC_PTR: usize = heap.alloc(4);
const ARGV_BUF_SIZE_PTR: usize = heap.alloc(4);
const TIME_PTR: usize = heap.alloc(8);

function writeFd(fd: i32, bytes: ArrayBuffer): void {
  const ptr = changetype<usize>(bytes);
  const len = bytes.byteLength;
  store<u32>(IOV, <u32>ptr);
  store<u32>(IOV + 4, <u32>len);
  store<u32>(NWRITTEN, 0);
  const errno = fd_write(fd, <i32>IOV, 1, <i32>NWRITTEN);
  if (errno != 0) proc_exit(99);
}

// Print a string to stdout as UTF-8.
export function print(s: string): void {
  writeFd(1, String.UTF8.encode(s));
}

// Print a string to stderr as UTF-8.
export function printErr(s: string): void {
  writeFd(2, String.UTF8.encode(s));
}

// The command-line arguments (argv[0] is the program name).
export function args(): Array<string> {
  const e1 = args_sizes_get(<i32>ARGC_PTR, <i32>ARGV_BUF_SIZE_PTR);
  if (e1 != 0) return new Array<string>();
  const argc = load<u32>(ARGC_PTR);
  const bufSize = load<u32>(ARGV_BUF_SIZE_PTR);
  const argvPtr = heap.alloc(argc * 4);
  const argvBuf = heap.alloc(bufSize);
  const e2 = args_get(<i32>argvPtr, <i32>argvBuf);
  if (e2 != 0) return new Array<string>();
  const out = new Array<string>(argc);
  for (let i: u32 = 0; i < argc; i++) {
    const strPtr = load<u32>(argvPtr + i * 4);
    // NUL-terminated UTF-8; scan for the terminator.
    let end = strPtr;
    while (load<u8>(end) != 0) end++;
    const len = end - strPtr;
    const buf = new ArrayBuffer(len);
    memory.copy(changetype<usize>(buf), strPtr, len);
    out[i] = String.UTF8.decode(buf);
  }
  return out;
}

// Exit with a code. 0 = all checks passed.
export function exit(code: i32): void {
  proc_exit(code);
}

// Monotonic time in nanoseconds.
export function nowNs(): i64 {
  const errno = clock_time_get(1, 0, <i32>TIME_PTR);
  if (errno != 0) return 0;
  return load<i64>(TIME_PTR);
}

// Current linear memory size in bytes.
export function memoryBytes(): i32 {
  return memory.size() * 65536;
}
