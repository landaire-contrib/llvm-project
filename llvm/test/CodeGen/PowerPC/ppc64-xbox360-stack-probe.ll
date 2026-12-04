; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s

; Each Xbox 360 thread stack is guarded by a single unmapped 4 KiB page, so
; frames larger than 4096 bytes and dynamic allocations touch every page from
; the top down. A large frame's pages are touched below the stack pointer and
; the frame is claimed by one update, which the kernel's unwinder undoes.

declare void @use(ptr)

; The back-chain store probes a frame of at most 4096 bytes.
; CHECK-LABEL: frame_4096:
; CHECK:       mflr 0
; CHECK-NEXT:  stw 0, -8(1)
; CHECK-NEXT:  stwu 1, -4096(1)
; CHECK-NEXT:  .Lprolog_end0:
; CHECK-NEXT:  .cfi_def_cfa_offset 4096

define void @frame_4096() {
  %slot = alloca [4000 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; CHECK-LABEL: frame_8k:
; CHECK:       mflr 0
; CHECK-NEXT:  stw 0, -8(1)
; CHECK-NEXT:  stw 0, -4096(1)
; CHECK-NEXT:  stw 0, -8192(1)
; CHECK-NEXT:  stwu 1, -8288(1)
; CHECK-NEXT:  .Lprolog_end1:
; CHECK-NEXT:  .cfi_def_cfa_offset 8288
; CHECK:       addi 1, 1, 8288
; CHECK-NEXT:  lwz 0, -8(1)

define void @frame_8k() {
  %slot = alloca [8192 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; Touches beyond the reach of a displacement go through r12, and a frame larger
; than 32 KiB is claimed by stwux.
; CHECK-LABEL: frame_64k:
; CHECK:       addis 12, 1, -1
; CHECK:       stw 0, -32768(1)
; CHECK-NEXT:  stw 0, 28672(12)
; CHECK:       stw 0, 0(12)
; CHECK-NEXT:  lis 0, -2
; CHECK-NEXT:  ori 0, 0, 65440
; CHECK-NEXT:  stwux 1, 1, 0
; CHECK-NEXT:  .Lprolog_end2:
; CHECK:       lwz 1, 0(1)

define void @frame_64k() {
  %slot = alloca [65536 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; Dynamic allocations probe each 4 KiB block with a 32-bit store-with-update.
; CHECK-LABEL: dynamic_alloca:
; CHECK:       stwux [[CHAIN:[0-9]+]], 1, {{[0-9]+}}
; CHECK:       .LBB{{[0-9_]+}}:
; CHECK-NEXT:  stwu [[CHAIN]], -4096(1)
; CHECK-NEXT:  cmpw 1, {{[0-9]+}}
; CHECK-NEXT:  bne 0, .LBB

define void @dynamic_alloca(i32 %size) {
  %slot = alloca i8, i32 %size, align 16
  call void @use(ptr %slot)
  ret void
}

; A realigned frame touches the pages that the realignment may add as well.
; CHECK-LABEL: aligned_8k:
; CHECK:       mr 30, 1
; CHECK:       stw 0, -4096(1)
; CHECK-NEXT:  stw 0, -8192(1)
; CHECK-NEXT:  clrlwi 0, 1, 26
; CHECK-NEXT:  subfic 0, 0, -8384
; CHECK-NEXT:  stwux 1, 1, 0
; CHECK:       mr 1, 30

define void @aligned_8k() {
  %slot = alloca [8192 x i8], align 64
  call void @use(ptr %slot)
  ret void
}

; An explicit probe-stack attribute overrides the default.
; CHECK-LABEL: no_probe:
; CHECK:       stwu 1, -8288(1)

define void @no_probe() "probe-stack"="none" {
  %slot = alloca [8192 x i8], align 16
  call void @use(ptr %slot)
  ret void
}
