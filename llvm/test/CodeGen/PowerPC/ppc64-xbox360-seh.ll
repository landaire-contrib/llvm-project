; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s
; RUN: llc -mtriple=powerpc64-unknown-xbox360-ilp32 -verify-machineinstrs \
; RUN:   -function-sections -filetype=obj < %s -o %t.o
; RUN: llvm-objdump -d -r --no-show-raw-insn %t.o | FileCheck %s --check-prefix=OBJ

; Structured exception handling on the Xbox 360. A function with the
; __C_specific_handler personality gets the function type 3 in its function
; table entry, and the two words before it hold the language handler and its
; data, a scope table: the number of records, then for each the first address
; of the scope, the address after its last instruction, the filter and the
; __except block, innermost scope first. The runtime calls a filter with
; EXCEPTION_POINTERS in r3, the filter's own address in r4 and the
; establisher frame, the stack pointer at entry of the parent, in r5, and
; enters the __except block with the exception code in r3.

declare i32 @g(i32)
declare void @use(ptr)
declare i32 @__C_specific_handler(...)
declare i32 @llvm.eh.exceptioncode(token)
declare ptr @llvm.eh.recoverfp(ptr, ptr)
declare ptr @llvm.localrecover(ptr, ptr, i32 immarg)
declare void @llvm.localescape(...)

; One scope around one call. The __except block returns the exception code,
; which arrives in the 32-bit r3.
define i32 @single(i32 %x) personality ptr @__C_specific_handler {
; CHECK-LABEL:   .globl single
; CHECK:         .p2align 2
; CHECK-NEXT:    .type single,@function
; CHECK-NEXT:    .long __C_specific_handler
; CHECK-NEXT:    .long .Lscope_table0
; CHECK-NEXT:  single:
; CHECK:         mflr 0
; CHECK-NEXT:    stw 0, -8(1)
; CHECK-NEXT:    stwu 1, -96(1)
; CHECK-NEXT:  .Lprolog_end0:
; CHECK:       [[BEGIN:.Ltmp[0-9]+]]:
; CHECK-NEXT:    bl g
; CHECK-NEXT:  [[END:.Ltmp[0-9]+]]:
; CHECK-NEXT:  [[RET:.LBB0_[0-9]+]]:
; CHECK-NEXT:    addi 1, 1, 96
; CHECK-NEXT:    lwz 0, -8(1)
; CHECK-NEXT:    mtlr 0
; CHECK-NEXT:    blr
; CHECK-NEXT:  [[EXCEPT:.LBB0_[0-9]+]]:
; CHECK-NEXT:    b [[RET]]
; CHECK-NEXT:  .Lfunc_end0:
; CHECK:         .p2align 2, 0x0
; CHECK-NEXT:  .Lscope_table0:
; CHECK-NEXT:    .long 1
; CHECK-NEXT:    .long [[BEGIN]]
; CHECK-NEXT:    .long [[END]]
; CHECK-NEXT:    .long single_filter
; CHECK-NEXT:    .long [[EXCEPT]]
; CHECK:         .section .pdata,"ao",@progbits,.text
; CHECK-NEXT:    .p2align 2, 0x0
; CHECK-NEXT:    .long single
; CHECK-NEXT:    .long (3221225472|(((.Lfunc_end0-single)>>2)<<8))|((.Lprolog_end0-single)>>2)
entry:
  %call = invoke i32 @g(i32 %x)
          to label %done unwind label %dispatch
dispatch:
  %cs = catchswitch within none [label %pad] unwind to caller
pad:
  %cp = catchpad within %cs [ptr @single_filter]
  catchret from %cp to label %except
except:
  %code = call i32 @llvm.eh.exceptioncode(token %cp)
  br label %done
done:
  %r = phi i32 [ %code, %except ], [ %call, %entry ]
  ret i32 %r
}

define internal i32 @single_filter(ptr %exception_pointers, ptr %helper, ptr %frame) {
  ret i32 1
}

; The handler words and the function share the function's section: the symbol
; is eight bytes into it, and the words take the addresses of the handler and
; of the scope table, which follows the function in its section.
; OBJ-LABEL: <.text.single>:
; OBJ-NEXT:    0: <unknown>
; OBJ-NEXT:    00000000: R_PPC_ADDR32 __C_specific_handler
; OBJ-NEXT:    4: <unknown>
; OBJ-NEXT:    00000004: R_PPC_ADDR32 .text.single+0x2c
; OBJ-EMPTY:
; OBJ-NEXT:  00000008 <single>:
; OBJ-NEXT:    8: mflr 0

; Nested scopes: the inner call is in the inner scope and in the outer one,
; inner first. The inner filter reads the parent's escaped local from the
; establisher frame in r5 at its offset from the parent's stack pointer at
; entry; the inner __except block stores the exception code in it.
define i32 @nested(i32 %x) personality ptr @__C_specific_handler {
; CHECK-LABEL: nested:
; CHECK:         stwu 1, -112(1)
; CHECK:       .Lprolog_end1:
; CHECK:       .Lnested$frame_escape_0 = -28
; CHECK-NEXT:    stw [[R:[0-9]+]], 84(1)
; CHECK:       [[O1:.Ltmp[0-9]+]]:
; CHECK-NEXT:    li 3, 1
; CHECK-NEXT:    bl g
; CHECK-NEXT:  [[O1E:.Ltmp[0-9]+]]:
; CHECK:       [[I:.Ltmp[0-9]+]]:
; CHECK-NEXT:    mr 3, 30
; CHECK-NEXT:    bl g
; CHECK-NEXT:  [[IE:.Ltmp[0-9]+]]:
; CHECK-NEXT:  [[CONT:.LBB2_[0-9]+]]:
; CHECK:       [[O2:.Ltmp[0-9]+]]:
; CHECK-NEXT:    li 3, 2
; CHECK-NEXT:    bl g
; CHECK-NEXT:  [[O2E:.Ltmp[0-9]+]]:
; CHECK:       [[INNER:.LBB2_[0-9]+]]: {{.*}}%inner.pad
; CHECK-NEXT:    stw 3, 84(1)
; CHECK-NEXT:    b [[CONT]]
; CHECK-NEXT:  [[OUTER:.LBB2_[0-9]+]]: {{.*}}%outer.pad
; CHECK-NEXT:    li 3, -1
; CHECK:       .Lscope_table1:
; CHECK-NEXT:    .long 4
; CHECK-NEXT:    .long [[O1]]
; CHECK-NEXT:    .long [[O1E]]
; CHECK-NEXT:    .long outer_filter
; CHECK-NEXT:    .long [[OUTER]]
; CHECK-NEXT:    .long [[I]]
; CHECK-NEXT:    .long [[IE]]
; CHECK-NEXT:    .long inner_filter
; CHECK-NEXT:    .long [[INNER]]
; CHECK-NEXT:    .long [[I]]
; CHECK-NEXT:    .long [[IE]]
; CHECK-NEXT:    .long outer_filter
; CHECK-NEXT:    .long [[OUTER]]
; CHECK-NEXT:    .long [[O2]]
; CHECK-NEXT:    .long [[O2E]]
; CHECK-NEXT:    .long outer_filter
; CHECK-NEXT:    .long [[OUTER]]
; CHECK:         .long nested
; CHECK-NEXT:    .long (3221225472|(((.Lfunc_end2-nested)>>2)<<8))|((.Lprolog_end1-nested)>>2)
entry:
  %local = alloca i32, align 4
  call void (...) @llvm.localescape(ptr %local)
  store i32 5, ptr %local, align 4
  call void @use(ptr %local)
  %c1 = invoke i32 @g(i32 1)
          to label %inner.try unwind label %outer.dispatch
inner.try:
  %c2 = invoke i32 @g(i32 %x)
          to label %inner.cont unwind label %inner.dispatch
inner.dispatch:
  %ics = catchswitch within none [label %inner.pad] unwind label %outer.dispatch
inner.pad:
  %icp = catchpad within %ics [ptr @inner_filter]
  catchret from %icp to label %inner.except
inner.except:
  %icode = call i32 @llvm.eh.exceptioncode(token %icp)
  store i32 %icode, ptr %local, align 4
  br label %inner.cont
inner.cont:
  %c3 = invoke i32 @g(i32 2)
          to label %outer.cont unwind label %outer.dispatch
outer.dispatch:
  %ocs = catchswitch within none [label %outer.pad] unwind to caller
outer.pad:
  %ocp = catchpad within %ocs [ptr @outer_filter]
  catchret from %ocp to label %outer.except
outer.except:
  br label %done
outer.cont:
  %v = load i32, ptr %local, align 4
  br label %done
done:
  %r = phi i32 [ %v, %outer.cont ], [ -1, %outer.except ]
  ret i32 %r
}

; The exception code of a filter is the first word of the exception record,
; which the first word of EXCEPTION_POINTERS points to.
define internal i32 @outer_filter(ptr %exception_pointers, ptr %helper, ptr %frame) {
; CHECK-LABEL: outer_filter:
; CHECK:         lwz 3, 0(3)
; CHECK-NEXT:    lwz 3, 0(3)
  %record = load ptr, ptr %exception_pointers, align 4
  %code = load i32, ptr %record, align 4
  %is = icmp eq i32 %code, -1073741819
  %r = zext i1 %is to i32
  ret i32 %r
}

; llvm.eh.recoverfp returns the establisher frame, and the escaped local is at
; its offset from it.
define internal i32 @inner_filter(ptr %exception_pointers, ptr %helper, ptr %frame) {
; CHECK-LABEL: inner_filter:
; CHECK-DAG:     lis [[OFF:[0-9]+]], .Lnested$frame_escape_0@ha
; CHECK-DAG:     addi [[OFF]], [[OFF]], .Lnested$frame_escape_0@l
; CHECK-DAG:     lwz 3, 0(3)
; CHECK:         lwzx {{[0-9]+}}, 5, [[OFF]]
  %fp = call ptr @llvm.eh.recoverfp(ptr @nested, ptr %frame)
  %local = call ptr @llvm.localrecover(ptr @nested, ptr %fp, i32 0)
  %record = load ptr, ptr %exception_pointers, align 4
  %code = load i32, ptr %record, align 4
  %value = load i32, ptr %local, align 4
  %is = icmp eq i32 %code, %value
  %r = zext i1 %is to i32
  ret i32 %r
}

; An escaped local more than 32 KB below the entry stack pointer: the offset
; takes both halves. A dynamic allocation moves the stack pointer but not the
; local's offset from the establisher frame.
define i32 @large_frame(i32 %n) personality ptr @__C_specific_handler {
; CHECK-LABEL: large_frame:
; CHECK:       .Llarge_frame$frame_escape_0 = -40020
entry:
  %big = alloca [40000 x i8], align 4
  %local = alloca i32, align 4
  call void (...) @llvm.localescape(ptr %local)
  %dyn = alloca i8, i32 %n, align 4
  call void @use(ptr %dyn)
  call void @use(ptr %big)
  call void @use(ptr %local)
  %c = invoke i32 @g(i32 1)
          to label %done unwind label %dispatch
dispatch:
  %cs = catchswitch within none [label %pad] unwind to caller
pad:
  %cp = catchpad within %cs [ptr @large_frame_filter]
  catchret from %cp to label %done
done:
  ret i32 0
}

define internal i32 @large_frame_filter(ptr %exception_pointers, ptr %helper, ptr %frame) {
; CHECK-LABEL: large_frame_filter:
; CHECK:         lis [[OFF:[0-9]+]], .Llarge_frame$frame_escape_0@ha
; CHECK-NEXT:    addi [[OFF]], [[OFF]], .Llarge_frame$frame_escape_0@l
; CHECK-NEXT:    lwzx 3, 5, [[OFF]]
; OBJ-LABEL: <large_frame_filter>:
; OBJ-NEXT:    lis 3, -1
; OBJ-NEXT:    addi 3, 3, 25516
  %fp = call ptr @llvm.eh.recoverfp(ptr @large_frame, ptr %frame)
  %local = call ptr @llvm.localrecover(ptr @large_frame, ptr %fp, i32 0)
  %value = load i32, ptr %local, align 4
  ret i32 %value
}

; A function with the personality but without an invoke has no handler.
define i32 @no_scope(i32 %x) personality ptr @__C_specific_handler {
; CHECK-LABEL:   .globl no_scope
; CHECK-NOT:     .long __C_specific_handler
; CHECK:       no_scope:
; CHECK:         .long no_scope
; CHECK-NEXT:    .long (1073741824|
  %r = call i32 @g(i32 %x)
  ret i32 %r
}
