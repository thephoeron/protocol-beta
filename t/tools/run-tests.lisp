;;;; t/tools/run-tests.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; Run the whole test suite in this Lisp and quit, with status 0 if it
;;;; passes.  It needs Quicklisp in your home directory, and cl-falsify, which
;;;; isn't in Quicklisp, in ~/quicklisp/local-projects/.  From the repository
;;;; root:
;;;;
;;;;   lw81.exe -build t/tools/run-tests.lisp
;;;;   sbcl --non-interactive --no-userinit --load t/tools/run-tests.lisp
;;;;
;;;; It writes the report to test-report.txt as well, since a LispWorks console
;;;; closes when it quits.

(in-package #:cl-user)

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))

(let* ((root (uiop:pathname-parent-directory-pathname
              (uiop:pathname-parent-directory-pathname
               (uiop:pathname-directory-pathname (or *load-truename* *default-pathname-defaults*)))))
       (report (merge-pathnames "test-report.txt" root))
       (passed nil))
  (push root asdf:*central-registry*)
  (with-open-file (file report :direction :output :if-exists :supersede)
    (let ((*standard-output* (make-broadcast-stream *standard-output* file)))
      (format t "~&~A ~A on ~A~%" (lisp-implementation-type) (lisp-implementation-version)
              (machine-type))
      (handler-case
          (progn
            (uiop:symbol-call '#:ql '#:quickload "protocol-beta/test")
            (asdf:test-system "protocol-beta")
            (setf passed t))
        (serious-condition (condition)
          (format t "~&~S: ~A~%" (type-of condition) condition)))
      (format t "~&PROTOCOL-BETA-TESTS-~:[FAILED~;PASSED~]~%" passed)
      (finish-output)))
  (uiop:quit (if passed 0 1)))
