<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Title: (expt 2 29) compiles to a negative fixnum on 32-bit platforms

On 32-bit platforms, compiled code computes `(expt 2 29)` as -536870912 when
the compiler knows the argument types but does not fold the call.
`src/cmp/cmpbackend-cxx/cmpc-inl-sysfun.lsp` has

```lisp
(def-inline cl:expt :always ((integer 2 2) (integer 0 29)) :fixnum "(1<<(#1))")
```

but `most-positive-fixnum` is 2^29 - 1 there, so `1<<29` does not fit a
fixnum and boxes as -2^29.  An exponent bound of 28 is right for 30-bit
fixnums.

Reproducer, compiled with `compile-file` and loaded in ECL 26.5.5 on
i686-linux:

```lisp
(declaim (inline wrapped-expt))
(defun wrapped-expt (base power)
  (if (and (rationalp base) (integerp power))
      (cl:expt base power)
      (error "not rational")))
(defun f () (wrapped-expt 2 29))
(defun g (n) (declare (type (integer 0 29) n)) (expt 2 n))
(print (f))    ; -536870912
(print (g 29)) ; -536870912
```

Both print 536870912 with the bound lowered to 28, and on x86_64-linux.

This breaks building SBCL with ECL as the host on i686-linux: SBCL's
cross-compiler wraps `expt` like `wrapped-expt` above, so its default
dynamic space size of `(expt 2 29)` turns negative and genesis stops with
"Space bounds look bad: DYNAMIC = 9000000..-17000000".
