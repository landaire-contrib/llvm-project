; RUN: not llc -mtriple=powerpc64-unknown-xbox360-ilp32 < %s -o /dev/null 2>&1 \
; RUN:   | FileCheck %s

; The Xbox 360 __C_specific_handler calls the filter of every scope that holds
; the faulting address; a scope without a filter has no encoding.

; CHECK: error: {{.*}}catch_all{{.*}}an Xbox 360 scope needs a filter function

declare i32 @g()
declare i32 @__C_specific_handler(...)

define i32 @catch_all() personality ptr @__C_specific_handler {
entry:
  %r = invoke i32 @g()
          to label %done unwind label %dispatch
dispatch:
  %cs = catchswitch within none [label %pad] unwind to caller
pad:
  %cp = catchpad within %cs [ptr null]
  catchret from %cp to label %done
done:
  %v = phi i32 [ %r, %entry ], [ -1, %pad ]
  ret i32 %v
}
