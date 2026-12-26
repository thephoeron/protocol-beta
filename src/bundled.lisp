;;;; src/bundled.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Google's own .proto files from proto/, those that come with protoc: the text
;;; of each is part of the compiled library, so nothing has to be found on disk
;;; when a program runs.  They are ASCII, under Google's BSD licence in
;;; proto/LICENSE.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun file-chunks (path)
    "The text of the ASCII file at PATH, as a list of strings of at most 4096
characters.  Some Lisps can't compile a much longer one."
    (with-open-file (stream path :element-type '(unsigned-byte 8))
      (let ((octets (make-array (file-length stream) :element-type '(unsigned-byte 8))))
        (read-sequence octets stream)
        (loop for start from 0 below (length octets) by 4096
              collect (map 'string #'code-char
                           (subseq octets start (min (length octets) (+ start 4096)))))))))

(defparameter *bundled-files* (make-hash-table :test 'equal)
  "The .proto files that come with the library: chunks of ASCII text by name.")

(defmacro bundle-file (name)
  "Enter the text of the file in proto/ called NAME, read when this is compiled,
in *BUNDLED-FILES*."
  `(setf (gethash ,name *bundled-files*)
         ',(file-chunks (merge-pathnames
                         (concatenate 'string "../proto/" name)
                         (or *compile-file-truename* *load-truename*)))))

;;; A form for each: ABCL can't compile all of them as one.
(bundle-file "google/protobuf/any.proto")
(bundle-file "google/protobuf/api.proto")
(bundle-file "google/protobuf/c_sharp_features.proto")
(bundle-file "google/protobuf/cpp_features.proto")
(bundle-file "google/protobuf/cpp_file_options.proto")
(bundle-file "google/protobuf/cpp_options.proto")
(bundle-file "google/protobuf/descriptor.proto")
(bundle-file "google/protobuf/duration.proto")
(bundle-file "google/protobuf/empty.proto")
(bundle-file "google/protobuf/field_mask.proto")
(bundle-file "google/protobuf/go_features.proto")
(bundle-file "google/protobuf/java_features.proto")
(bundle-file "google/protobuf/json_enumvalue_options.proto")
(bundle-file "google/protobuf/json_options.proto")
(bundle-file "google/protobuf/source_context.proto")
(bundle-file "google/protobuf/struct.proto")
(bundle-file "google/protobuf/timestamp.proto")
(bundle-file "google/protobuf/type.proto")
(bundle-file "google/protobuf/wrappers.proto")

(defun bundled-source (name)
  "The octets of the bundled file called NAME, or NIL if there is none."
  (let ((chunks (gethash name *bundled-files*)))
    (when chunks
      (let ((octets (make-array (reduce #'+ chunks :key #'length) :element-type 'octet))
            (start 0))
        (dolist (chunk chunks octets)
          (loop for char across chunk
                do (setf (aref octets start) (char-code char))
                   (incf start)))))))
