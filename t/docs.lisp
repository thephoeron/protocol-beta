;;;; t/docs.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; The documentation can't fall behind the library.  Every exported symbol has
;;; an entry on one of the pages in docs/: a "## " or "### " heading that names
;;; it, with a "**Kind:**" line below.  And every example gives the value the
;;; page shows: in a block marked as Lisp, "=> VALUE" after a form says what
;;; the form returns.  The examples of a page run in order, in a package of
;;; their own that uses COMMON-LISP and PROTOCOL-BETA.

(defsuite docs :parent all
  :documentation "The pages in docs/ and the README against the library.")

(defun page-lines (path)
  "The lines of the page at PATH, without carriage returns."
  (mapcar (lambda (line) (string-right-trim '(#\Return) line))
          (uiop:split-string (uiop:read-file-string path :external-format uiop:*utf-8-external-format*)
                             :separator '(#\Newline))))

(defun pages ()
  "The README and every page in docs/."
  (let ((docs (asdf:system-relative-pathname "protocol-beta" "docs/")))
    (unless (uiop:directory-exists-p docs)
      (skip-test "docs/ isn't next to the system"))
    (cons (asdf:system-relative-pathname "protocol-beta" "README.md")
          (uiop:directory-files docs "*.md"))))

(defun prefix-p (prefix line)
  "True if LINE starts with PREFIX."
  (let ((mismatch (mismatch prefix line)))
    (or (null mismatch) (= mismatch (length prefix)))))

(defun documented-names (lines)
  "The names in the headings of LINES that have a \"**Kind:**\" line below."
  (let ((names '()) (documented '()))
    (dolist (line lines documented)
      (cond ((or (prefix-p "## " line) (prefix-p "### " line))
             (setf names (loop for part in (uiop:split-string (remove #\` line) :separator " ,")
                               unless (or (string= part "") (prefix-p "#" part))
                                 collect (string-upcase part))))
            ((prefix-p "**Kind:**" line)
             (setf documented (append names documented)))))))

(defun lisp-blocks (lines)
  "The text of each block of LINES that is marked as Lisp."
  (let ((blocks '()) (block nil))
    (dolist (line lines (nreverse blocks))
      (cond ((and (null block) (string= line "```lisp"))
             (setf block (list "")))
            ((and block (string= line "```"))
             (push (format nil "~{~A~%~}" (reverse block)) blocks)
             (setf block nil))
            (block (push line block))))))

(defun next-step (text start)
  "The form in TEXT from START on, as (FORM), or as (FORM VALUE) if a value is
shown, and where it ends.  Returns NIL at the end.  Reads no further than that: a
form may make the package that the next one needs."
  (flet ((skip-blanks (start)
           (or (position #\Space text :start start
                                      :test-not (lambda (space char)
                                                  (or (char= char space) (char= char #\Newline))))
               (length text))))
    (when (< (skip-blanks start) (length text))
      (multiple-value-bind (form end) (read-from-string text t nil :start start)
        (let ((next (skip-blanks end)))
          (if (and (< (1+ next) (length text)) (string= "=>" text :start2 next :end2 (+ next 2)))
              (multiple-value-bind (value end) (read-from-string text t nil :start (+ next 2))
                (values (list form value) end))
              (values (list form) end)))))))

(defun wrong-examples (lines)
  "Run the examples in LINES.  Returns each form that didn't give the value
shown, with that value and what it gave."
  (let* ((name (symbol-name (gensym "PROTOCOL-BETA-EXAMPLES-")))
         (*package* (make-package name :use '(#:common-lisp #:protocol-beta)))
         (wrong '()))
    (unwind-protect
         (dolist (text (lisp-blocks lines) (nreverse wrong))
           (loop with position = 0
                 for step = (multiple-value-bind (step end) (next-step text position)
                              (setf position end)
                              step)
                 while step
                 do (let ((value (handler-bind ((warning #'muffle-warning))
                                   (eval (first step)))))
                      (when (and (rest step) (not (equalp value (second step))))
                        (push (append step (list value)) wrong)))))
      (delete-package name))))

(deftest docs-cover-exports
    (:suite docs :claim "Every exported symbol has an entry in docs/")
  (let ((documented (loop for page in (pages) append (documented-names (page-lines page))))
        (missing '()))
    (do-external-symbols (symbol '#:protocol-beta)
      (unless (member (symbol-name symbol) documented :test #'string=)
        (push (symbol-name symbol) missing)))
    (expect-equal '() (sort missing #'string<))))

(deftest conditions-are-in-the-tree
    (:suite docs :claim "The tree at the top of docs/conditions.md has every condition type")
  (let ((names (loop for line in (page-lines (find "conditions" (pages)
                                                   :key #'pathname-name :test #'equal))
                     for start = (search (map 'string #'code-char '(#x2500 #x2500 #x20)) line)
                     when start
                       collect (string-upcase (subseq line (+ start 3)))))
        (types '()))
    (do-external-symbols (symbol '#:protocol-beta)
      (when (and (find-class symbol nil)
                 (not (eq symbol 'protocol-beta:protocol-beta-error))
                 (subtypep symbol 'protocol-beta:protocol-beta-error))
        (push (symbol-name symbol) types)))
    (expect-equal (sort types #'string<) (sort names #'string<))))

(deftest docs-examples-hold
    (:suite docs :claim "Every example in the documentation gives the value it shows")
  (dolist (page (pages))
    (expect-equal '() (wrong-examples (page-lines page)) :description (file-namestring page))))

(deftest docs-checks-catch
    (:suite docs :claim "The checks find an entry without its kind and an example with another value")
  (expect-equal '("B" "A")
                (documented-names '("## `b`, `a`" "" "**Kind:** function." "### c" "Text")))
  (expect-equal 1 (length (wrong-examples '("```lisp" "(+ 1 1)" "=> 2" "(+ 1 1)" "=> 3" "```"
                                            "```" "(error \"not Lisp\")" "```"))))
  (expect-equal '() (wrong-examples '("```lisp" "(defun two () 2)" "(two)" "=> 2" "```"))))
