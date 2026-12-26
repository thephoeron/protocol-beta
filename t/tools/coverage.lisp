;;;; t/tools/coverage.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; Branch coverage of PROTOCOL-BETA under its cl-falsify suite, on SBCL with
;;;; sb-cover.  From the repository root, with cl-falsify where ASDF finds it:
;;;;   sbcl --non-interactive --no-userinit --load t/tools/coverage.lisp
;;;; writes an HTML report to ./coverage/, prints each file's totals, and exits
;;;; 1 if the suite fails.

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(require :sb-cover)
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload '("cl-falsify" "closer-mop") :silent t)
(declaim (optimize sb-cover:store-coverage-data))
(asdf:load-system "protocol-beta" :force '("protocol-beta"))
(declaim (optimize (sb-cover:store-coverage-data 0)))
(asdf:load-system "protocol-beta/test" :force '("protocol-beta/test"))

(defun plain-text (html)
  "HTML without its tags, its numeric character references replaced."
  (with-output-to-string (out)
    (let ((position 0))
      (loop while (< position (length html))
            do (let ((char (char html position)))
                 (cond ((char= char #\<)
                        (setf position (1+ (position #\> html :start position))))
                       ((and (char= char #\&) (char= (char html (1+ position)) #\#))
                        (let ((end (position #\; html :start position)))
                          (write-char (code-char (parse-integer html :start (+ position 2) :end end))
                                      out)
                          (setf position (1+ end))))
                       (t (write-char char out) (incf position))))))))

(defun print-gaps (page name)
  "Print the lines of PAGE, the report on file NAME, whose branches weren't all
taken, and the unexecuted lines inside functions."
  (let ((inside nil))
    (dolist (line (uiop:read-file-lines page))
      (when (search "<div class='line-number'>" line)
        (let* ((text (plain-text line))
               (code (subseq text (or (position-if-not #'digit-char-p text) (length text)))))
          (when (and (> (length code) 1) (char= (char code 1) #\())
            (setf inside (or (search "(defun" code) (search "(defmethod" code))))
          (cond ((or (search "state-6'" line) (search "state-9'" line))
                 (format t "~&~A ~A one branch taken~%" name text))
                ((search "state-10'" line)
                 (format t "~&~A ~A no branch taken~%" name text))
                ((and inside (search "state-2'" line))
                 (format t "~&~A ~A not executed~%" name text))))))))

(let ((report (cl-falsify:run (uiop:find-symbol* '#:all '#:protocol-beta-test)))
      (directory (merge-pathnames "coverage/" (uiop:getcwd))))
  (sb-cover:report directory)
  (dolist (line (uiop:read-file-lines (merge-pathnames "cover-index.html" directory)))
    (loop with start = 0
          for cell = (search "<td class='text-cell'>" line :start2 start)
          while cell
          do (let* ((end (or (search "</tr>" line :start2 cell) (length line)))
                    (row (subseq line cell end))
                    (link (search "href='" row))
                    (page (subseq row (+ link 6) (search ".html'" row)))
                    (name (plain-text (subseq row 0 (search "</a>" row)))))
               (setf start end)
               (format t "~&~A~%" (plain-text (uiop:frob-substrings row '("</td><td>") " | ")))
               (print-gaps (merge-pathnames (concatenate 'string page ".html") directory) name))))
  ;; The compiled files count what runs, which makes them slow.  They are deleted, so that
  ;; the next program to load PROTOCOL-BETA doesn't get them.
  (dolist (file (asdf:required-components "protocol-beta" :other-systems nil
                                                          :component-type 'asdf:cl-source-file))
    (mapc #'uiop:delete-file-if-exists (asdf:output-files 'asdf:compile-op file)))
  (uiop:quit (if (cl-falsify:report-passed-p report) 0 1)))
