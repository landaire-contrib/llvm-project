; RUN: llc -ppc-reg-with-percent-prefix -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s

; Each Xbox 360 thread stack is guarded by a single unmapped 4 KiB page, so
; frames larger than 4096 bytes and dynamic allocations touch every page from
; the top down. A large frame's pages are touched below the stack pointer and
; the frame is claimed by one update, which the kernel's unwinder undoes.

declare void @use(ptr)

; The back-chain store probes a frame of at most 4096 bytes.
; CHECK-LABEL: frame_4096:
; CHECK:       mflr %r0
; CHECK-NEXT:  stw %r0, -8(%r1)
; CHECK-NEXT:  stwu %r1, -4096(%r1)
; CHECK-NEXT:  .Lprolog_end0:
; CHECK-NEXT:  .cfi_def_cfa_offset 4096

define void @frame_4096() {
  %slot = alloca [4000 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; CHECK-LABEL: frame_8k:
; CHECK:       mflr %r0
; CHECK-NEXT:  stw %r0, -8(%r1)
; CHECK-NEXT:  stw %r0, -4096(%r1)
; CHECK-NEXT:  stw %r0, -8192(%r1)
; CHECK-NEXT:  stwu %r1, -8288(%r1)
; CHECK-NEXT:  .Lprolog_end1:
; CHECK-NEXT:  .cfi_def_cfa_offset 8288
; CHECK:       addi %r1, %r1, 8288
; CHECK-NEXT:  lwz %r0, -8(%r1)

define void @frame_8k() {
  %slot = alloca [8192 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; Touches beyond the reach of a displacement go through r12, and a frame larger
; than 32 KiB is claimed by stwux.
; CHECK-LABEL: frame_64k:
; CHECK:       addis %r12, %r1, -1
; CHECK:       stw %r0, -32768(%r1)
; CHECK-NEXT:  stw %r0, 28672(%r12)
; CHECK:       stw %r0, 0(%r12)
; CHECK-NEXT:  lis %r0, -2
; CHECK-NEXT:  ori %r0, %r0, 65440
; CHECK-NEXT:  stwux %r1, %r1, %r0
; CHECK-NEXT:  .Lprolog_end2:
; CHECK:       lwz %r1, 0(%r1)

define void @frame_64k() {
  %slot = alloca [65536 x i8], align 16
  call void @use(ptr %slot)
  ret void
}

; Dynamic allocations probe each 4 KiB block with a 32-bit store-with-update.
; CHECK-LABEL: dynamic_alloca:
; CHECK:       stwux [[CHAIN:%r[0-9]+]], %r1, {{%r[0-9]+}}
; CHECK:       .LBB{{[0-9_]+}}:
; CHECK-NEXT:  stwu [[CHAIN]], -4096(%r1)
; CHECK-NEXT:  cmpw %r1, {{%r[0-9]+}}
; CHECK-NEXT:  bne %cr0, .LBB

define void @dynamic_alloca(i32 %size) {
  %slot = alloca i8, i32 %size, align 16
  call void @use(ptr %slot)
  ret void
}

; A realigned frame touches the pages that the realignment may add as well.
; CHECK-LABEL: aligned_8k:
; CHECK:       mr %r30, %r1
; CHECK:       stw %r0, -4096(%r1)
; CHECK-NEXT:  stw %r0, -8192(%r1)
; CHECK-NEXT:  clrlwi %r0, %r1, 26
; CHECK-NEXT:  subfic %r0, %r0, -8384
; CHECK-NEXT:  stwux %r1, %r1, %r0
; CHECK:       mr %r1, %r30

define void @aligned_8k() {
  %slot = alloca [8192 x i8], align 64
  call void @use(ptr %slot)
  ret void
}

; An explicit probe-stack attribute overrides the default.
; CHECK-LABEL: no_probe:
; CHECK:       stwu %r1, -8288(%r1)

define void @no_probe() "probe-stack"="none" {
  %slot = alloca [8192 x i8], align 16
  call void @use(ptr %slot)
  ret void
}
