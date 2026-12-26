;;;; t/package.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:cl-user)

(defpackage #:protocol-beta-test
  (:use #:cl #:cl-falsify)
  (:documentation "The cl-falsify test suite of PROTOCOL-BETA.")
  (:export #:all))
