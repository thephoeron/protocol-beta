;;;; src/enums.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Enums.  A value of an enum is a keyword; one that the enum doesn't name is an
;;; integer, if the enum is open.  An enum has no class: its symbol carries the
;;; ENUM on its property list, and is defined as a type as well.  JSON and the text
;;; format use the names that the schema gives the values.

(defstruct (enum (:copier nil) (:predicate nil))
  "An enum: the keywords and numbers of its values."
  (name nil :type symbol :read-only t)
  (numbered '() :type list)
  (closed-p nil)
  (numbers (make-hash-table :test 'eq) :type hash-table)
  (keywords (make-hash-table) :type hash-table)
  (schema-name nil :type (or null string))
  (names (make-hash-table :test 'eq) :type hash-table)
  (named (make-hash-table :test 'equal) :type hash-table)
  (json-names (make-hash-table :test 'eq) :type hash-table)
  (json-named (make-hash-table :test 'equal) :type hash-table))

(defmethod print-object ((enum enum) stream)
  "Show the name of ENUM."
  (print-unreadable-object (enum stream :type t)
    (prin1 (enum-name enum) stream)))

(defun find-enum (name)
  "The ENUM that the symbol NAME stands for, or NIL."
  (values (get name 'enum)))

(defun require-enum (name)
  "The ENUM that the symbol NAME stands for.  Signals a TYPE-ERROR if there is none."
  (or (and (symbolp name) (find-enum name))
      (error 'type-error :datum name :expected-type '(satisfies find-enum))))

(defun check-enum-values (name numbered)
  "Refuse NUMBERED, lists of a keyword and a number, if the enum NAME can't have
them as its values."
  (flet ((refuse (control &rest arguments)
           (error 'invalid-field-definition :class-name name
                                            :reason (apply #'format nil control arguments))))
    (check-type name (and symbol (not null)))
    (unless numbered
      (refuse "an enum needs at least one value"))
    (let ((seen (make-hash-table :test 'eq)))
      (dolist (value numbered)
        (unless (and (typep value '(cons keyword (cons (signed-byte 32) null))))
          (refuse "~S is not a list of a keyword and a 32-bit integer" value))
        (when (gethash (first value) seen)
          (refuse "it has the value ~S twice" (first value)))
        (setf (gethash (first value) seen) t)))))

(defun name-p (name)
  "True if NAME can be a name in a schema."
  (and (stringp name) (plusp (length name))))

(defun default-value-name (keyword)
  "What a schema most likely calls the value of an enum that is KEYWORD in Lisp."
  (substitute #\_ #\- (symbol-name keyword)))

(defun check-enum-names (name numbered names json-names schema-name)
  "Refuse NAMES, JSON-NAMES and SCHEMA-NAME, for the enum NAME with the values NUMBERED,
unless they are what ENSURE-ENUM takes."
  (flet ((refuse (control &rest arguments)
           (error 'invalid-field-definition :class-name name
                                            :reason (apply #'format nil control arguments))))
    (unless (or (null schema-name) (name-p schema-name))
      (refuse "~S is not a name in a schema" schema-name))
    (dolist (entry names)
      (unless (and (typep entry '(cons string (cons keyword null)))
                   (name-p (first entry))
                   (assoc (second entry) numbered))
        (refuse "~S is not a list of a name in the schema and one of its keywords" entry)))
    (dolist (entry json-names)
      (unless (and (typep entry '(cons string (cons keyword null)))
                   (assoc (second entry) numbered))
        (refuse "~S is not a list of a name in JSON and one of its keywords" entry)))))

(defun fill-names (entries names named)
  "Put ENTRIES, lists of a string and a keyword, in the tables NAMES, from a keyword to its
first string, and NAMED, from a string to its first keyword."
  (loop for (string keyword) in entries
        do (unless (gethash string named)
             (setf (gethash string named) keyword))
           (unless (gethash keyword names)
             (setf (gethash keyword names) string))))

(defun ensure-enum (name numbered &key closed documentation schema-name names json-names)
  "Define or redefine the enum NAME, a symbol, and return NAME.  NUMBERED is a list
of its values, each a list of a keyword and its number, and the first one is the
default.  Of two keywords with one number, the first is what that number reads
as.  A CLOSED enum has no other values.  NAME becomes a type too.

SCHEMA-NAME is the full name of the enum in its schema.  NAMES is a list of what
the schema calls its values, each a list of a string and the keyword.  A keyword
that isn't in it has its own name there, with underscores; one with several is
written as the first.  JSON-NAMES is a list like it of the names that JSON writes instead,
which may be any strings; JSON is read with either."
  (check-enum-values name numbered)
  (check-enum-names name numbered names json-names schema-name)
  (let ((enum (or (find-enum name) (make-enum :name name)))
        (numbers (make-hash-table :test 'eq))
        (keywords (make-hash-table))
        (value-names (make-hash-table :test 'eq))
        (named (make-hash-table :test 'equal))
        (value-json-names (make-hash-table :test 'eq))
        (json-named (make-hash-table :test 'equal)))
    (fill-names names value-names named)
    (fill-names json-names value-json-names json-named)
    (loop for (keyword number) in numbered
          do (setf (gethash keyword numbers) number)
             (unless (gethash number keywords)
               (setf (gethash number keywords) keyword))
             (unless (gethash keyword value-names)
               (let ((value-name (default-value-name keyword)))
                 (setf (gethash keyword value-names) value-name
                       (gethash value-name named) keyword))))
    ;; Fields keep the object, so a redefinition has to change it in place.
    (setf (enum-numbered enum) (copy-tree numbered)
          (enum-closed-p enum) closed
          (enum-numbers enum) numbers
          (enum-keywords enum) keywords
          (enum-schema-name enum) schema-name
          (enum-names enum) value-names
          (enum-named enum) named
          (enum-json-names enum) value-json-names
          (enum-json-named enum) json-named
          (get name 'enum) enum)
    ;; A type has no functional interface.
    (eval `(deftype ,name ()
             ,@(when documentation (list documentation))
             '(or (member ,@(mapcar #'first numbered))
                  ,@(unless closed '((signed-byte 32))))))
    ;; ABCL doesn't keep the documentation of a DEFTYPE.
    #+abcl
    (setf (documentation name 'type) documentation)
    name))

(defun enum-values (name)
  "The values of the enum NAME: a fresh list of lists of a keyword and its number,
in the order they were defined."
  (copy-tree (enum-numbered (require-enum name))))

(defun enum-number (name value)
  "The number of VALUE, a keyword, in the enum NAME, or NIL if it has none.  An
integer is its own number."
  (let ((enum (require-enum name)))
    (if (integerp value)
        value
        (values (gethash value (enum-numbers enum))))))

(defun enum-keyword (name number)
  "The keyword for NUMBER in the enum NAME, or NIL if it has none."
  (values (gethash number (enum-keywords (require-enum name)))))

(defun enum-default (enum)
  "The value that an unset field of the type ENUM reads as: its first."
  (first (first (enum-numbered enum))))

(defun number-value (enum number)
  "What NUMBER, read from the wire, means in ENUM: a keyword, or the number
itself if ENUM is open.  NIL if it is closed and has no such value."
  (or (gethash number (enum-keywords enum))
      (if (enum-closed-p enum) nil number)))

(defun value-number (enum value)
  "The number to write for VALUE of ENUM, or NIL if ENUM has no such value."
  (cond ((keywordp value) (values (gethash value (enum-numbers enum))))
        ((not (typep value '(signed-byte 32))) nil)
        ((or (not (enum-closed-p enum)) (gethash value (enum-keywords enum))) value)))
