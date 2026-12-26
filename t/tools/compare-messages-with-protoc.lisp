;;;; t/tools/compare-messages-with-protoc.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; Encodes random messages of the types of Google's conformance tests, has
;;;; protoc turn each into text and back into octets, and checks that the octets
;;;; are the same.  Exits 1 if one differs.  From the repository root, with the
;;;; path of protoc 37.1 (see t/tools/protoc-descriptors.lisp), how many messages
;;;; to try, and a seed:
;;;;   PROTOC=/path/to/protoc COUNT=300 SEED=1
;;;;     sbcl --non-interactive --no-userinit
;;;;     --load t/tools/compare-messages-with-protoc.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/test" :silent t)
(in-package #:protocol-beta-test)

(defparameter *directory* "/tmp/protocol-beta-messages/")

(defparameter *types*
  '(("PROTOBUF-TEST-MESSAGES.PROTO2" "protobuf_test_messages.proto2.TestAllTypesProto2"
     "google/protobuf/test_messages_proto2.proto")
    ("PROTOBUF-TEST-MESSAGES.PROTO3" "protobuf_test_messages.proto3.TestAllTypesProto3"
     "google/protobuf/test_messages_proto3.proto")
    ("PROTOBUF-TEST-MESSAGES.EDITIONS" "protobuf_test_messages.editions.TestAllTypesEdition2023"
     "conformance/test_protos/test_messages_edition2023.proto"))
  "The Lisp package, name and file of each type.")

(defun plain-value (value)
  "VALUE, of any field, with every NaN in it the ordinary one: protoc's text says only
that a number is NaN, and not which."
  (typecase value
    (float (if (eq (protocol-beta:classify-float value) :nan) :nan value))
    (protocol-beta:message (plain-message value))
    ((or string (vector (unsigned-byte 8))) value)
    (vector (map 'vector #'plain-value value))
    (hash-table (maphash (lambda (key element)
                           (setf (gethash key value) (plain-value element)))
                         value)
     value)
    (t value)))

(defun plain-message (message)
  "MESSAGE, with each of its values made plain in place."
  (loop for field across (protocol-beta::layout-fields
                          (protocol-beta::class-layout (class-of message)))
        do (when (protocol-beta::field-bound-p message field)
             (setf (protocol-beta::field-value message field)
                   (plain-value (protocol-beta::field-value message field)))))
  message)

(defun run-protoc (options file input output)
  "Run protoc with OPTIONS for a type of FILE on the file INPUT, writing to OUTPUT."
  (uiop:run-program `(,(uiop:getenv "PROTOC") "-I" "t/data/google" "-I" "proto" ,@options ,file)
                    :input (concatenate 'string *directory* input)
                    :output (concatenate 'string *directory* output)
                    :if-output-exists :supersede :error-output nil))

(defun protoc-octets (octets type file)
  "What protoc makes of OCTETS, a message of TYPE, by way of text."
  (with-open-file (out (ensure-directories-exist (concatenate 'string *directory* "ours"))
                       :direction :output :if-exists :supersede :element-type '(unsigned-byte 8))
    (write-sequence octets out))
  (run-protoc (list (concatenate 'string "--decode=" type)) file "ours" "text")
  (run-protoc (list "--deterministic_output" (concatenate 'string "--encode=" type))
              file "text" "theirs")
  (file-octets (concatenate 'string *directory* "theirs")))

(let ((generator (random-messages))
      (prng (make-prng (parse-integer (or (uiop:getenv "SEED") "1"))))
      (count (parse-integer (or (uiop:getenv "COUNT") "300")))
      (different 0))
  (loop repeat count
        do (let* ((message (plain-message (draw generator prng)))
                  (octets (protocol-beta:encode-message message :check-required nil)))
             (destructuring-bind (type file)
                 (rest (assoc (package-name (symbol-package (class-name (class-of message))))
                              *types* :test #'string=))
               (unless (equalp octets (protoc-octets octets type file))
                 (incf different)
                 (format t "~&~A: ~{~2,'0X~^ ~}~%" type (coerce octets 'list))))))
  (format t "~&~D of ~D messages differ.~%" different count)
  (uiop:quit (if (zerop different) 0 1)))
