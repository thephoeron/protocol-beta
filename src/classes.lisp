;;;; src/classes.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From a schema to classes and enums, made through the metaobject protocol.
;;; Everything that is wrong with the names is found before anything is defined.

(defun documentation-text (descriptor)
  "The comment that DESCRIPTOR has in the schema, as documentation, or NIL."
  (let ((comment (descriptor-comment descriptor)))
    (when comment
      (let ((text (string-trim '(#\Space #\Tab #\Newline)
                               (format nil "~{~A~^~%~}"
                                       (mapcar (lambda (line) (string-trim '(#\Space #\Tab) line))
                                               (split-lines comment))))))
        (if (string= text "") nil text)))))

;;; Enums

(defun value-keyword (value)
  "The keyword for VALUE, a value of an enum."
  (intern (lisp-name (descriptor-name value)) '#:keyword))

(defun enum-definition (naming enum)
  "The arguments with which ENSURE-ENUM makes ENUM."
  (let ((enum-values '()))
    ;; Two names for one number, like MOO and moo, may be one keyword.
    (dolist (value (enum-descriptor-enum-values enum))
      (unless (find-if (lambda (other)
                         (and (eq (value-keyword other) (value-keyword value))
                              (= (enum-value-descriptor-number other)
                                 (enum-value-descriptor-number value))))
                       enum-values)
        (push value enum-values)))
    (setf enum-values (nreverse enum-values))
    (check-distinct enum-values (mapcar #'value-keyword enum-values))
    (list (type-symbol naming enum)
          (mapcar (lambda (value) (list (value-keyword value) (enum-value-descriptor-number value)))
                  enum-values)
          :closed (closed-enum-p enum)
          :documentation (documentation-text enum))))

;;; Messages

(defun lisp-field-type (naming field)
  "The :FIELD-TYPE of the slot for FIELD."
  (cond ((map-field-p field)
         (cons :map (mapcar (lambda (part) (lisp-field-type naming part))
                            (message-descriptor-fields (field-descriptor-reference field)))))
        ((field-descriptor-reference field)
         (type-symbol naming (field-descriptor-reference field)))
        (t (field-descriptor-type field))))

(defun lisp-default (field)
  "The value that FIELD's default stands for in Lisp."
  (let ((default (field-descriptor-default field)))
    (if (eq (field-descriptor-type field) :enum)
        (value-keyword default)
        default)))

(defun field-options (naming field)
  "The options that describe FIELD in a slot definition.  What has its default
value is left out."
  (let ((map-p (map-field-p field))
        (presence (presence field))
        (oneof (field-descriptor-oneof field))
        (type (field-descriptor-type field)))
    (append (list :number (field-descriptor-number field)
                  :field-type (lisp-field-type naming field))
            (cond (map-p '())
                  ((eq presence :required) '(:label :required))
                  ((null presence) '(:label :repeated)))
            (when (field-descriptor-default-p field)
              (list :default (lisp-default field)))
            (when oneof
              (list :oneof (schema-symbol naming (descriptor-name oneof) oneof)))
            (when (eq presence :implicit)
              '(:presence :implicit))
            (when (and (packable-p field) (not (field-descriptor-packed-p field)))
              '(:packed nil))
            (when (eq type :group)
              '(:delimited t))
            (when (and (or (eq type :string)
                           (and map-p (find :string (message-descriptor-fields
                                                     (field-descriptor-reference field))
                                            :key #'field-descriptor-type)))
                       (not (eq (feature field :utf8-validation) :verify)))
              '(:verify-utf-8 nil)))))

(defun slot-definition (naming field)
  "The canonical slot specification for FIELD."
  (let ((name (schema-symbol naming (descriptor-name field) field))
        (documentation (documentation-text field)))
    (append (list :name name
                  :initargs (list (intern (symbol-name name) '#:keyword))
                  :readers (list name)
                  :writers (list `(setf ,name)))
            (when documentation
              (list :documentation documentation))
            (field-options naming field))))

(defun class-definition (naming message)
  "The arguments with which ENSURE-CLASS makes the class for MESSAGE."
  (let* ((fields (message-descriptor-fields message))
         (slots (mapcar (lambda (field) (slot-definition naming field)) fields))
         (documentation (documentation-text message)))
    (check-distinct fields (mapcar (lambda (slot) (getf slot :name)) slots))
    (append (list (type-symbol naming message)
                  :direct-slots slots)
            (when (message-set-p message)
              '(:message-set t))
            (when documentation
              (list :documentation documentation)))))

;;; Extensions

(defun extension-definition (naming extension)
  "The arguments with which ENSURE-EXTENSION makes EXTENSION."
  (list* (schema-symbol naming (scoped-name extension) extension)
         (type-symbol naming (field-descriptor-extendee extension))
         (field-options naming extension)))

(defun map-extensions (function file)
  "Call FUNCTION with each extension that FILE declares."
  (mapc function (file-descriptor-extensions file))
  (map-messages (lambda (message)
                  (mapc function (message-descriptor-extensions message)))
                file))

(defun define-extensions (naming files)
  "Define the extensions that FILES declare, once their classes are."
  (dolist (file files)
    (map-extensions (lambda (extension)
                      (handler-case
                          (apply #'ensure-extension (extension-definition naming extension))
                        (invalid-field-definition (condition)
                          (fail-linking extension nil "The extension \"~A\" can't be used: ~A."
                                        (descriptor-full-name extension)
                                        (invalid-field-definition-reason condition)))))
                    file)))

;;; Files

(defun map-types (function file)
  "Call FUNCTION with each message and enum that FILE declares, but for the entries
of maps, and return a list of what it returns."
  (let ((results '()))
    (flet ((visit (parent)
             (when (and (message-descriptor-p parent) (not (message-descriptor-map-entry-p parent)))
               (push (funcall function parent) results))
             (dolist (enum (declared-enums parent))
               (push (funcall function enum) results))))
      (visit file)
      (map-messages #'visit file))
    (nreverse results)))

(defun imported-files (file)
  "FILE and every file it imports, directly or not, each after what it imports.
Those imported only for their options are left out."
  (let ((files '()))
    (labels ((visit (file)
               (unless (member file files)
                 (dolist (import (file-descriptor-imports file))
                   (unless (eq (import-kind import) :option)
                     (visit (import-file import))))
                 (pushnew file files))))
      (visit file))
    (nreverse files)))

(defun define-types (files packages)
  "Define the enums and classes for all that FILES declare."
  (let* ((naming (make-naming packages))
         (enums '())
         (classes '()))
    (dolist (file files)
      (map-types (lambda (type)
                   (if (enum-descriptor-p type)
                       (push (enum-definition naming type) enums)
                       (push (class-definition naming type) classes)))
                 file))
    ;; Enums first: a symbol that names neither yet is taken for a class.
    (dolist (definition (nreverse enums))
      (apply #'ensure-enum definition))
    (loop with superclasses = (list (find-class 'message))
          for (name . options) in (nreverse classes)
          do (apply #'c2mop:ensure-class name :metaclass (find-class 'message-class)
                                              :direct-superclasses superclasses options))
    (define-extensions naming files)
    naming))

(defun source-octets (source)
  "SOURCE, a list of a name and a string or vector of octets, with octets."
  (destructuring-bind (name contents) source
    (list name (if (stringp contents) (string-octets contents) (coerce-octets contents)))))

(defun load-schema (file &key (directories (list *default-pathname-defaults*)) sources packages
                              (max-size +default-max-schema-size+))
  "Define classes and enums for the messages and enums of the .proto file called
FILE and of the files it imports.  Returns a list of the symbols that name those
of FILE itself.

FILE is a string, the name that another file would import it by, or a pathname.
Files are looked for among SOURCES, lists of a name and a string or a vector of
octets, then in DIRECTORIES, then among the ones that come with the library.
Each package of the schema becomes a Lisp package; PACKAGES, lists of the name of
one and a Lisp package, says which to use instead.  MAX-SIZE is the most octets
to read from a file.  Signals a SCHEMA-ERROR, and defines no class, if a file is
missing or isn't valid, or if two names would be the same in Lisp."
  (let* ((name (if (pathnamep file) (file-namestring file) file))
         (directories (if (pathnamep file)
                          (cons (merge-pathnames (make-pathname :name nil :type nil :version nil
                                                                :defaults file))
                                directories)
                          directories))
         (schema (compile-schema (list name) :sources (mapcar #'source-octets sources)
                                             :directories directories :max-size max-size))
         (file (gethash name (schema-files schema)))
         (naming (define-types (imported-files file) packages)))
    (map-types (lambda (type) (type-symbol naming type)) file)))
