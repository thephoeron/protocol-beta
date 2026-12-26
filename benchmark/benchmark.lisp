;;;; benchmark/benchmark.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-benchmark)

;;; Three loads, each a list of a class and octets that every message is decoded from:
;;;
;;;   descriptor  the octets that Google's own C++ benchmark reads and writes
;;;   all types   one message of Google's test schemas with a field of every kind
;;;   tokens      Biscuit's 41 sample tokens
;;;
;;; benchmark/README.md has the results, and how to measure Google's library beside them.

(defun source-path (name)
  "The path of the file called NAME in the repository."
  (asdf:system-relative-pathname "protocol-beta" name))

(defun file-octets (path)
  "The octets of the file at PATH."
  (with-open-file (stream path :element-type '(unsigned-byte 8))
    (let ((octets (make-array (file-length stream) :element-type '(unsigned-byte 8))))
      (read-sequence octets stream)
      octets)))

(defun load-type (name file &rest directories)
  "The message class of the type called NAME, from the schema FILE in DIRECTORIES."
  (or (protocol-beta:find-message-type name)
      (progn (protocol-beta:load-schema file :directories directories)
             (protocol-beta:find-message-type name))))

(defun descriptor-load ()
  "What Google's benchmark uses: the descriptor of one of its schemas."
  (list (cons (load-type "google.protobuf.FileDescriptorProto" "google/protobuf/descriptor.proto")
              (file-octets (source-path "benchmark/descriptor.bin")))))

(defun all-types-load ()
  "One message with a field of every kind."
  (let ((class (load-type "protobuf_test_messages.proto3.TestAllTypesProto3"
                          "google/protobuf/test_messages_proto3.proto"
                          (source-path "t/data/google/"))))
    (list (cons class (protocol-beta:encode-message
                       (protocol-beta:decode-text
                        class (file-octets (source-path "benchmark/all-types.textproto"))))))))

(defun tokens-load ()
  "Biscuit's sample tokens, but for one with an emoji on a Lisp that has none."
  (let ((class (load-type "biscuit.format.schema.Biscuit" "schema.proto"
                          (source-path "t/data/biscuit/"))))
    (loop for path in (sort (uiop:directory-files (source-path "t/data/biscuit/samples/") "*.bc")
                            #'string< :key #'pathname-name)
          for octets = (file-octets path)
          when (handler-case (protocol-beta:decode-message class octets)
                 (protocol-beta:unsupported-character () nil))
            collect (cons class octets))))

(defun seconds (function count)
  "How many seconds COUNT calls of FUNCTION take."
  (let ((start (get-internal-real-time)))
    (dotimes (index count)
      (funcall function))
    (/ (- (get-internal-real-time) start) internal-time-units-per-second)))

(defun enough-calls (function duration)
  "How many calls of FUNCTION take about DURATION seconds."
  (loop for count = 1 then (* 2 count)
        for time = (seconds function count)
        when (>= time (/ duration 4))
          return (max 1 (round (* count duration) time))))

(defun measure (function duration samples)
  "The times in microseconds that a call of FUNCTION takes in each of SAMPLES runs of about
DURATION seconds, shortest first."
  (let ((count (enough-calls function duration)))
    (sort (loop repeat samples
                collect (/ (* 1e6 (seconds function count)) count))
          #'<)))

(defun report (name times size stream)
  "Write to STREAM what TIMES, from MEASURE, say of NAME, which handles SIZE octets."
  (let ((median (nth (floor (length times) 2) times)))
    (format stream "~&| ~A | ~D | ~,1F | ~,1F to ~,1F | ~,2F |~%" name size median
            (first times) (first (last times))
            (/ size median))))

(defun run (&key (duration 1/2) (samples 5) (stream *standard-output*))
  "Decode and encode each load, and write a table of the times to STREAM.  Each time is the
median of SAMPLES runs of about DURATION seconds."
  (format stream "~&~A ~A, protocol-beta ~A~2%" (lisp-implementation-type)
          (lisp-implementation-version) (asdf:component-version (asdf:find-system "protocol-beta")))
  (format stream "| Load | Octets | Median, microseconds | Range | MB/s |~%|---|---|---|---|---|~%")
  (loop for (name . load) in (list (cons "descriptor" (descriptor-load))
                                   (cons "all types" (all-types-load))
                                   (cons "tokens" (tokens-load)))
        for messages = (loop for (class . octets) in load
                             collect (protocol-beta:decode-message class octets))
        for size = (loop for (nil . octets) in load
                         sum (length octets))
        do (loop for message in messages
                 for (nil . octets) in load
                 unless (equalp octets (protocol-beta:encode-message message))
                   do (error "The load ~A doesn't come back as it was." name))
           (let ((load load) (messages messages))
             (report (concatenate 'string name ", decode")
                     (measure (lambda ()
                                (loop for (class . octets) in load
                                      do (protocol-beta:decode-message class octets)))
                              duration samples)
                     size stream)
             (report (concatenate 'string name ", encode")
                     (measure (lambda () (mapc #'protocol-beta:encode-message messages))
                              duration samples)
                     size stream))
           (finish-output stream)))
