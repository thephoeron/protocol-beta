;;;; benchmark/package.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:protocol-beta-benchmark
  (:use #:cl)
  (:documentation "How long PROTOCOL-BETA takes to decode and encode.")
  (:export #:run))
