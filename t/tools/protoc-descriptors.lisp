;;;; t/tools/protoc-descriptors.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

;;;; Saves what protoc makes of the schemas in proto/ and t/data/google/, for the
;;;; tests to compare with what the library makes of them.  protoc is needed
;;;; only here, and only when those schemas change.  From the repository root:
;;;;   sbcl --script t/tools/protoc-descriptors.lisp PROTOC
;;;; with the path of protoc 37.1, from protoc-37.1-linux-x86_64.zip (SHA-256
;;;; 46f17ec11a31c78aee697c1e588924b8a3c85d72ffbd10690f6b617a331e4bd8) on
;;;; https://github.com/protocolbuffers/protobuf/releases.
;;;;
;;;; For each schema X.proto it writes t/data/descriptors/X.textproto, from:
;;;;   protoc -I proto -I t/data/google --experimental_editions --retain_options
;;;;     --descriptor_set_out=SET X.proto
;;;;   protoc -I proto -I t/data/google --experimental_editions
;;;;     --decode=google.protobuf.FileDescriptorSet
;;;;     google/protobuf/descriptor.proto X.proto < SET

(require :asdf)

(defparameter *protoc* (second sb-ext:*posix-argv*))
(defparameter *roots* '("proto/" "t/data/google/"))
(defparameter *set* "/tmp/protocol-beta-descriptor-set")

(defun run (arguments &key input output)
  "Run protoc with ARGUMENTS."
  (uiop:run-program (list* *protoc* "-I" "proto" "-I" "t/data/google"
                           "--experimental_editions" arguments)
                    :input input :output output :error-output nil))

(defun schemas (root)
  "The names of the .proto files below ROOT, as protoc is to be given them."
  (sort (mapcar (lambda (path) (enough-namestring path (truename root)))
                (directory (concatenate 'string root "**/*.proto")))
        #'string<))

(defparameter *names* (mapcan #'schemas *roots*))

(with-open-file (out "t/data/schemas.sexp" :direction :output :if-exists :supersede)
  (format out ";;; The schemas in t/data/descriptors/, listed by~%~
               ;;; t/tools/protoc-descriptors.lisp.~%(~{~S~^~% ~})~%" *names*))

(dolist (name *names*)
  (let ((target (merge-pathnames (concatenate 'string "t/data/descriptors/"
                                              (subseq name 0 (- (length name) 6)) ".textproto")
                                 (uiop:getcwd))))
    (ensure-directories-exist target)
    (run (list "--retain_options"
               (concatenate 'string "--descriptor_set_out=" *set*) name))
    ;; The options a file sets are defined by itself or what it imports, so the
    ;; same file, given again, makes protoc write their names.
    (run (remove-duplicates (list "--decode=google.protobuf.FileDescriptorSet"
                                  "google/protobuf/descriptor.proto" name)
                            :test #'string=)
         :input (pathname *set*) :output target)
    (format t "~A~%" target)))
