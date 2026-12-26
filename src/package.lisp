;;;; src/package.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:protocol-beta
  (:use #:cl)
  (:documentation "Native, portable Protocol Buffers for Common Lisp.")
  (:export ;; Conditions
           #:protocol-beta-error
           #:decode-error
           #:decode-error-position
           #:decode-error-path
           #:truncated-input
           #:invalid-varint
           #:invalid-tag
           #:invalid-utf-8
           #:limit-exceeded
           #:limit-exceeded-limit
           #:limit-exceeded-kind
           #:encode-error
           #:encode-error-value
           #:encode-error-path
           ;; Floats a Lisp may not be able to represent
           #:classify-float
           ;; Messages
           #:message
           #:message-class
           #:invalid-field-definition
           ;; Schemas
           #:schema-error
           #:schema-error-file
           #:schema-error-line
           #:schema-error-column
           #:schema-error-reason))
