;;;; t/tools/compare-with-protoc.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

;;;; Checks the library's verdict on schemas against protoc's: on every case in
;;;; t/data/schema-cases.sexp, and on schemas made by changing tokens of valid
;;;; ones at random.  Also checks that protoc still refuses the schemas in
;;;; t/data/schema-differences.sexp.  Prints each disagreement, and exits 1 if a
;;;; case has one.
;;;; From the repository root, with the path of protoc 37.1 (see
;;;; t/tools/protoc-descriptors.lisp), how many changed schemas to try, and a
;;;; seed:
;;;;   PROTOC=/path/to/protoc COUNT=1000 SEED=1
;;;;     sbcl --non-interactive --no-userinit --load t/tools/compare-with-protoc.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/test" :silent t)
(in-package #:protocol-beta-test)

(defparameter *directory* "/tmp/protocol-beta-schemas/")
(defparameter *random* (sb-ext:seed-random-state (parse-integer (or (uiop:getenv "SEED") "1"))))

(defun protoc-error (octets)
  "What protoc says is wrong with the schema in OCTETS, or NIL if it is valid."
  (let ((path (concatenate 'string *directory* "case.proto")))
    (with-open-file (out (ensure-directories-exist path)
                         :direction :output :if-exists :supersede
                         :element-type '(unsigned-byte 8))
      (write-sequence octets out))
    (multiple-value-bind (output error status)
        (uiop:run-program (list (uiop:getenv "PROTOC") "-I" *directory* "-I" "proto"
                                "-I" "t/data/imports" "-I" "t/data/google"
                                "--descriptor_set_out=/dev/null"
                                "case.proto")
                          :ignore-error-status t :error-output :string
                          ;; It may quote octets that aren't UTF-8.
                          :external-format :latin-1)
      (declare (ignore output))
      (if (zerop status)
          nil
          (or (find-if-not (lambda (line) (search "warning" line))
                           (protocol-beta::split-at #\Newline error))
              "no reason")))))

(defun our-error (octets)
  "What the library says is wrong with the schema in OCTETS, or NIL."
  (handler-case (progn (protocol-beta::compile-schema
                        '("case.proto") :sources (list (list "case.proto" octets))
                                        :directories (list (data-file "imports/")
                                                           (data-file "google/")))
                       nil)
    (protocol-beta:schema-error (condition) (princ-to-string condition))
    (error (condition) (format nil "BUG: ~S ~A" (type-of condition) condition))))

(defun disagreement-p (octets)
  "Print the schema in OCTETS and both verdicts if they differ, and return true."
  (let ((ours (our-error octets)) (theirs (protoc-error octets)))
    (when (or (and ours (not theirs)) (and theirs (not ours)) (and ours (prefix-p "BUG" ours)))
      (format t "~&~A~%  ours:   ~:[valid~;~:*~A~]~%  protoc: ~:[valid~;~:*~A~]~%"
              (let ((text (map 'string #'code-char octets)))
                (if (< (length text) 700) text "(a long schema)"))
              ours theirs)
      t)))

(let ((wrong (count-if (lambda (case)
                         (let ((octets (case-octets case)))
                           (or (disagreement-p octets)
                               (not (eq (null (rest case)) (null (our-error octets)))))))
                       (schema-cases)))
      (sources (coerce (append (loop for case in (schema-cases)
                                     unless (rest case)
                                       collect (pieces (case-octets case)))
                               (loop for name in '("map_unittest" "unittest_mset" "unittest_features"
                                                   "unittest_proto3_optional" "unittest_import"
                                                   "unittest_retention" "map_proto2_unittest"
                                                   "unittest_lite_edition_2024")
                                     collect (pieces (file-octets
                                                      (data-file (format nil "google/google/protobuf/~A.proto"
                                                                         name))))))
                       'vector))
      (accepted (remove-if (lambda (lines) (protoc-error (case-octets (list lines))))
                           (schema-differences)))
      (count (parse-integer (or (uiop:getenv "COUNT") "1000"))))
  (format t "~&~D cases, ~D wrong.~%" (length (schema-cases)) wrong)
  (format t "~&~D known differences~@[, but protoc accepts ~S~].~%"
          (length (schema-differences)) accepted)
  (format t "~&~D changed schemas, ~D disagreements.~%" count
          (loop repeat count
                count (disagreement-p (changed (aref sources (random (length sources) *random*))
                                               (lambda (limit) (random limit *random*))))))
  (uiop:quit (if (and (zerop wrong) (null accepted)) 0 1)))
