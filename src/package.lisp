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
           #:decode-error-line
           #:decode-error-column
           #:invalid-text
           #:invalid-text-reason
           #:truncated-input
           #:invalid-varint
           #:invalid-tag
           #:invalid-utf-8
           #:unsupported-character
           #:limit-exceeded
           #:limit-exceeded-limit
           #:limit-exceeded-kind
           #:encode-error
           #:encode-error-value
           #:encode-error-path
           #:encode-error-reason
           #:unknown-field
           #:unknown-field-number
           #:missing-field
           #:missing-field-name
           #:invalid-value
           #:invalid-value-value
           #:invalid-value-reason
           #:unknown-type
           #:unknown-type-name
           ;; Floats a Lisp may not be able to represent
           #:classify-float
           ;; Messages
           #:message
           #:message-class
           #:invalid-field-definition
           #:invalid-field-definition-class-name
           #:invalid-field-definition-slot-name
           #:invalid-field-definition-reason
           #:encode-message
           #:decode-message
           #:field-set-p
           #:clear-field
           #:oneof-case
           #:unknown-fields
           #:ensure-extension
           #:extension
           #:extension-set-p
           #:clear-extension
           #:merge-message
           #:message-type-name
           #:find-message-type
           ;; Well-known types
           #:lisp-value
           #:wrap-value
           #:pack-any
           #:unpack-any
           #:any-type-name
           ;; JSON
           #:encode-json
           #:decode-json
           ;; The text format
           #:encode-text
           #:decode-text
           ;; Streams
           #:read-message
           #:write-message
           #:read-delimited-message
           #:write-delimited-message
           #:read-json
           #:read-text
           #:write-json
           #:write-text
           ;; Enums
           #:ensure-enum
           #:enum-values
           #:enum-number
           #:enum-keyword
           ;; Schemas
           #:load-schema
           #:schema-source
           #:ensure-schema-package
           #:schema-error
           #:schema-error-file
           #:schema-error-line
           #:schema-error-column
           #:schema-error-reason))
