;;;; t/tools/deliberate-breaks.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

;;;; Shows that the tests can fail.  Each break in t/tools/breaks.sexp replaces
;;;; one piece of text in one definition of the library, and names the tests
;;;; that have to end falsified because of it.  Every break happens in its own
;;;; forked SBCL, so nothing needs restoring.  From the repository root:
;;;;   sbcl --non-interactive --no-userinit --load t/tools/deliberate-breaks.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(require :sb-posix)
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/test" :silent t)
(in-package #:protocol-beta-test)

(defun occurrences (text string)
  "How many times TEXT occurs in STRING."
  (loop with start = 0
        for found = (search text string :start2 start)
        while found
        count t
        do (setf start (1+ found))))

(defun file-package-name (file)
  "The name of the package that src/FILE is in."
  (if (string= file "asdf") "PROTOCOL-BETA/ASDF" "PROTOCOL-BETA"))

(defun read-definition (string start package)
  "The form of STRING, a source file in PACKAGE, that spans START, as text."
  (let ((*package* (find-package package))
        (position 0))
    (loop
      (multiple-value-bind (form end) (read-from-string string t nil :start position)
        (declare (ignore form))
        (when (> end start)
          (return (subseq string position end)))
        (setf position end)))))

(defun broken-definition (file old new)
  "The text of the definition in src/FILE that holds OLD, with NEW in its place."
  (let* ((source (remove #\Return (uiop:read-file-string (format nil "src/~A.lisp" file))))
         (count (occurrences old source)))
    (unless (= count 1)
      (error "~S occurs ~D times in ~A." old count file))
    (let* ((text (read-definition source (search old source) (file-package-name file)))
           (position (search old text)))
      (concatenate 'string (subseq text 0 position) new
                   (subseq text (+ position (length old)))))))

(defun falsified-p (name)
  "True if the test NAME ends falsified."
  (member (cl-falsify:result-verdict
           (first (cl-falsify:report-results (cl-falsify:run name :print nil))))
          '(:falsified :flaky)))

(defparameter *processes* 4
  "How many breaks to try at a time.")

(defun start-break (file old new tests)
  "Start a process that says whether each of TESTS is falsified once OLD is NEW in
src/FILE, and return its number."
  (let ((definition (broken-definition file old new))
        (process (sb-posix:fork)))
    (if (zerop process)
        (let ((caught nil))
          (sb-ext:disable-debugger)
          (ignore-errors
           (handler-bind ((warning #'muffle-warning))
             (let ((*error-output* (make-broadcast-stream)))
               (load (make-string-input-stream
                      (format nil "(cl:in-package ~S) ~A" (file-package-name file) definition)))
               (setf caught (every #'falsified-p tests)))))
          (sb-ext:exit :code (if caught 0 1) :abort t))
        process)))

(defun caught-p (process)
  "True if PROCESS, from START-BREAK, ends by saying that every test failed."
  (zerop (sb-posix:wexitstatus (nth-value 1 (sb-posix:waitpid process 0)))))

(let ((missed 0)
      (breaks (uiop:read-file-form "t/tools/breaks.sexp"))
      (running '()))
  (flet ((finish-one ()
           (destructuring-bind (description . process) (pop running)
             (unless (caught-p process)
               (incf missed)
               (format t "~&NOT CAUGHT  ~A~%" description)))))
    (loop for (description file old new . tests) in breaks
          do (when (= (length running) *processes*)
               (finish-one))
             (handler-case (setf running
                                 (append running
                                         (list (cons description (start-break file old new tests)))))
               (error (condition)
                 (incf missed)
                 (format t "~&CAN'T BREAK  ~A: ~A~%" description condition))))
    (loop while running
          do (finish-one)))
  (let* ((report (cl-falsify:run 'all :print nil))
         (clean (cl-falsify:report-passed-p report)))
    (unless clean
      (cl-falsify:print-report report))
    (format t "~&~D of ~D breaks caught; the unbroken suite ~:[fails~;passes~].~%"
            (- (length breaks) missed) (length breaks) clean)
    (uiop:quit (if (and clean (zerop missed)) 0 1))))
