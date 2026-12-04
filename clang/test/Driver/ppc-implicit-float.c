// RUN: %clang -### --target=powerpc64-unknown-linux-gnu -mno-implicit-float %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NO-IMPLICIT
// RUN: %clang -### --target=powerpc-unknown-linux-gnu -mno-implicit-float %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NO-IMPLICIT
// RUN: %clang -### --target=powerpc64le-unknown-linux-gnu -mno-implicit-float \
// RUN:   -mimplicit-float %s 2>&1 | FileCheck %s --check-prefix=IMPLICIT
// RUN: %clang -### --target=powerpc64le-unknown-linux-gnu %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=IMPLICIT

// NO-IMPLICIT: "-no-implicit-float"
// IMPLICIT-NOT: "-no-implicit-float"
