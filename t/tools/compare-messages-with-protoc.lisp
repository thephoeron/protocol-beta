;;;; t/tools/compare-messages-with-protoc.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; Compares the library with protoc on random messages of the types of Google's
;;;; conformance tests: the octets that protoc writes for the library's octets by
;;;; way of text, those for the library's text, those of the library for protoc's
;;;; text, and what each makes of a text with something altered in it.  Exits 1 if
;;;; anything differs.  From the repository root, with the
;;;; path of protoc 37.1 (see t/tools/protoc-descriptors.lisp), how many messages
;;;; to try, and a seed:
;;;;   PROTOC=/path/to/protoc COUNT=300 SEED=1
;;;;     sbcl --non-interactive --no-userinit
;;;;     --load t/tools/compare-messages-with-protoc.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/test" :silent t)
(in-package #:protocol-beta-test)

(defparameter *seed* (parse-integer (or (uiop:getenv "SEED") "1")))

(defparameter *directory* (format nil "/tmp/protocol-beta-messages-~D/" *seed*))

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

(defun write-input (name octets)
  "Write OCTETS to the file NAME."
  (with-open-file (out (ensure-directories-exist (concatenate 'string *directory* name))
                       :direction :output :if-exists :supersede :element-type '(unsigned-byte 8))
    (write-sequence octets out)))

(defun protoc-text (octets type file)
  "The text, as octets, in which protoc writes OCTETS, a message of TYPE."
  (write-input "octets" octets)
  (run-protoc (list (concatenate 'string "--decode=" type)) file "octets" "text")
  (file-octets (concatenate 'string *directory* "text")))

(defun protoc-octets (text type file)
  "The octets in which protoc writes the message of TYPE that TEXT, octets too, stands for,
or NIL if it refuses it."
  (write-input "text" text)
  (handler-case
      (progn (run-protoc (list "--deterministic_output" (concatenate 'string "--encode=" type))
                         file "text" "octets")
             (file-octets (concatenate 'string *directory* "octets")))
    (uiop:subprocess-error () nil)))

(defun our-octets (class text)
  "The octets in which the library writes the message of CLASS that TEXT, octets, stands for,
or NIL if it refuses it.  Second, why."
  (handler-case (protocol-beta:encode-message
                 (plain-message (protocol-beta:decode-text class text :check-required nil))
                 :check-required nil)
    (protocol-beta:decode-error (condition) (values nil (princ-to-string condition)))))

(defun last-entries (class octets)
  "OCTETS, a message of CLASS or NIL, with only the last entry for each key of a map.  protoc
writes all that a text has."
  (and octets
       (protocol-beta:encode-message
        (protocol-beta:decode-message class octets :check-required nil) :check-required nil)))

(defun altered-text (text prng)
  "TEXT, a string, with one stretch of it left out, repeated or replaced."
  (flet ((below (limit) (draw (integers 0 (1- limit)) prng)))
    (let* ((start (below (length text)))
           (end (min (length text) (+ start (below 4))))
           (piece (subseq text start end))
           (additions '("" "" ":" "," ";" "{" "}" "<" ">" "[" "]" "-" "." "0" "0x" "1" "7" "f" "e" "\""
                        "'" "\\" "\\1" "\\x" "\\u00" "#" "/" " " "a" "nan" "inf " "true" "_")))
      (concatenate 'string
                   (subseq text 0 start)
                   (case (below 4)
                     (0 piece)
                     (1 (concatenate 'string piece piece))
                     (t (nth (below (length additions)) additions)))
                   (subseq text end)))))

(let ((generator (random-messages))
      (prng (make-prng *seed*))
      (count (parse-integer (or (uiop:getenv "COUNT") "300")))
      (different 0) (refused 0))
  (labels ((report (what type &rest details)
             (incf different)
             (format t "~&~A, ~A:~{ ~A~}~%" what type details))
           (try-message (message)
             (destructuring-bind (type file)
                 (rest (assoc (package-name (symbol-package (class-name (class-of message))))
                              *types* :test #'string=))
               (let* ((class (class-of message))
                      (octets (protocol-beta:encode-message message :check-required nil))
                      (theirs (protoc-text octets type file))
                      (ours (protocol-beta:encode-text message :check-required nil)))
                 (unless (equalp octets (protoc-octets theirs type file))
                   (report "Octets" type (coerce octets 'list)))
                 (unless (equalp octets (protoc-octets (utf-8 ours) type file))
                   (report "Our text" type ours))
                 (unless (equalp octets (our-octets class theirs))
                   (report "Text of protoc" type (nth-value 1 (our-octets class theirs))
                           (map 'string #'code-char theirs)))
                 (when (plusp (length ours))
                   (try-altered class (utf-8 (altered-text ours prng)) type file)))))
           (try-altered (class text type file)
             (let ((expected (last-entries class (protoc-octets text type file))))
               (unless expected
                 (incf refused))
               (multiple-value-bind (octets problem) (our-octets class text)
                 (unless (equalp expected octets)
                   (report "Altered text" type (if expected "read" "refused") "by protoc." problem
                           (map 'string #'code-char text)))))))
    (loop repeat count
          do (try-message (plain-message (draw generator prng))))
    (format t "~&~D differences in ~D messages.  protoc refused ~D of their altered texts.~%"
            different count refused)
    (uiop:quit (if (zerop different) 0 1))))
