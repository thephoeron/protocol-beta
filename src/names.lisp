;;;; src/names.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From the names in a schema to Lisp names.  PublicKey, public_key and
;;; publicKey all become PUBLIC-KEY.  Two names that become the same one where
;;; both would be used are an error, never a silent choice.

(defun all-caps-p (word)
  "True if WORD has no lower-case letter."
  (notany #'lower-case-p word))

(defun word-start-p (word index)
  "True if a new word starts at INDEX in WORD, which is written in camelCase: at a
capital letter after a small one, or before one."
  (and (plusp index)
       (upper-case-p (char word index))
       (or (not (upper-case-p (char word (1- index))))
           (and (< (1+ index) (length word)) (lower-case-p (char word (1+ index)))))))

(defun lisp-name (name)
  "NAME, from a schema, as the name of a symbol: in upper case, with hyphens
between its words.  A dot stays."
  (with-output-to-string (out)
    (loop with start = 0
          for end = (position-if (lambda (char) (find char "._")) name :start start)
          for word = (subseq name start end)
          for caps-p = (all-caps-p word)
          do (loop for char across word
                   for index from 0
                   do (when (and (not caps-p) (word-start-p word index))
                        (write-char #\- out))
                      (write-char (char-upcase char) out))
          while end
          do (write-char (if (char= (char name end) #\_) #\- #\.) out)
             (setf start (1+ end)))))

;;; Packages

(defun file-package-name (file)
  "What FILE's names are in: its package, or the name of the file itself, without
directories and type, if it has none."
  (let ((package (file-descriptor-package file))
        (name (descriptor-name file)))
    (if (string= package "")
        (let ((start (1+ (or (position #\/ name :from-end t) -1))))
          (substitute #\_ #\. (subseq name start (position #\. name :from-end t :start start))))
        package)))

(defvar *schema-packages* '()
  "The names of the Lisp packages that were made for schemas.")

(defun schema-package (name chosen-p)
  "The Lisp package called NAME, made if there is none, or NIL if there is one that
wasn't made here.  With CHOSEN-P that one will do."
  (let ((package (find-package name)))
    (cond ((null package)
           (push name *schema-packages*)
           (make-package name :use '()))
          ((or chosen-p (member name *schema-packages* :test #'string=)) package))))

(defun file-package (file packages)
  "The Lisp package for the names in FILE.  PACKAGES is a list of lists of a
package's name in a schema and the Lisp package to use for it.  Without one, it
is made if need be; one with the same name that wasn't made here is an error."
  (let* ((name (file-package-name file))
         (given (assoc name packages :test #'string=))
         (lisp-name (if given (string (second given)) (lisp-name name))))
    (or (schema-package lisp-name given)
        (fail-linking file nil "There is a Lisp package called ~A already.  Choose the one for \"~A\" with :PACKAGES."
                      lisp-name name))))

(defun export-name (name package)
  "The symbol called NAME in PACKAGE, exported if it is PACKAGE's own."
  (let ((symbol (intern name package)))
    (when (eq (symbol-package symbol) package)
      (export symbol package))
    symbol))

(defun ensure-schema-package (name symbols &key chosen)
  "The Lisp package called NAME, made if there is none, with the symbols that have
the names of SYMBOLS exported.  The source that SCHEMA-SOURCE writes calls this.
Signals a SCHEMA-ERROR if there is a package called NAME that wasn't made for a
schema, unless it was CHOSEN for this one."
  (let ((package (or (schema-package (string name) chosen)
                     (error 'schema-error
                            :reason (format nil "There is a Lisp package called ~A already." name)))))
    (dolist (symbol symbols package)
      (export-name (string symbol) package))))

;;; Symbols

(defun scoped-name (descriptor)
  "The name of DESCRIPTOR, a message or an enum, with those of the messages it is
in: Outer.Inner."
  (let ((package (file-descriptor-package (descriptor-file descriptor)))
        (name (descriptor-full-name descriptor)))
    (if (string= package "") name (subseq name (1+ (length package))))))

(defstruct (naming (:copier nil) (:predicate nil)
                   (:constructor make-naming (packages)))
  "How the names of a schema become symbols, and which ones have."
  (packages '() :type list :read-only t)
  (types (make-hash-table :test 'eq) :type hash-table :read-only t))

(defun schema-symbol (naming name descriptor)
  "The symbol for NAME, which DESCRIPTOR declares, exported from the Lisp package
for its file."
  (let ((symbol (export-name (lisp-name name)
                             (file-package (descriptor-file descriptor) (naming-packages naming)))))
    (when (eq (symbol-package symbol) (find-package '#:common-lisp))
      (fail-linking descriptor nil "\"~A\" would redefine the symbol ~S of Common Lisp." name symbol))
    symbol))

(defun type-symbol (naming descriptor)
  "The symbol that names the class or enum for DESCRIPTOR."
  (let* ((symbol (schema-symbol naming (scoped-name descriptor) descriptor))
         (other (gethash symbol (naming-types naming))))
    (when (and other (not (eq other descriptor)))
      (fail-linking descriptor nil "\"~A\" and \"~A\" would both be called ~S in Lisp."
                    (descriptor-full-name other) (descriptor-full-name descriptor) symbol))
    (setf (gethash symbol (naming-types naming)) descriptor)
    symbol))

(defun check-distinct (descriptors names)
  "Signal a SCHEMA-ERROR if two of DESCRIPTORS have the same one of NAMES, their
names in Lisp."
  (let ((seen (make-hash-table :test 'eq)))
    (loop for descriptor in descriptors
          for name in names
          for other = (gethash name seen)
          do (when other
               (fail-linking descriptor nil "\"~A\" and \"~A\" would both be called ~S in Lisp."
                             (descriptor-name other) (descriptor-name descriptor) name))
             (setf (gethash name seen) descriptor))))
