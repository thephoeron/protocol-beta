;;;; t/tools/conformance-testee.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; The program that Google's conformance runner tests.  It reads requests from
;;;; standard input and writes answers to standard output until the input ends.
;;;; It runs on SBCL:
;;;;
;;;;   conformance_test_runner --maximum_edition 2026 \
;;;;     --failure_list t/data/conformance/failures.txt t/tools/conformance-testee.sh
;;;;
;;;; If the environment variable RECORD names a file, each request that isn't
;;;; skipped is written to it with its answer, for t/conformance.lisp to replay.

(in-package #:cl-user)

;; Standard output belongs to the runner.
(setf *standard-output* *error-output*)

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))

(push (merge-pathnames "../../" (make-pathname :name nil :type nil :defaults *load-truename*))
      asdf:*central-registry*)

(uiop:symbol-call '#:ql '#:quickload "protocol-beta/test" :silent t)

(in-package #:protocol-beta-test)

(defun skipped-p (answer)
  "True if ANSWER, an encoded ConformanceResponse, says that the request was skipped."
  (protocol-beta:field-set-p
   (protocol-beta:decode-message (conformance-name "CONFORMANCE-RESPONSE") answer)
   (conformance-name "SKIPPED")))

(defun answer-requests (input output record)
  "Answer each request of the stream INPUT on the stream OUTPUT.  RECORD is a stream to
write requests and answers to, or NIL."
  (loop for request = (read-frame input)
        while request
        do (let ((answer (answer-request request)))
             (write-frame answer output)
             (when (and record (not (skipped-p answer)))
               (write-frame request record)
               (write-frame answer record)))))

(load-conformance-types)

(let ((input (sb-sys:make-fd-stream 0 :element-type '(unsigned-byte 8) :buffering :full))
      (output (sb-sys:make-fd-stream 1 :output t :input nil :element-type '(unsigned-byte 8)
                                       :buffering :full))
      (record (uiop:getenvp "RECORD")))
  (if record
      ;; The runner starts the program once for each of its suites.
      (with-open-file (stream record :direction :output :element-type '(unsigned-byte 8)
                                     :if-exists :append :if-does-not-exist :create)
        (answer-requests input output stream))
      (answer-requests input output nil)))
