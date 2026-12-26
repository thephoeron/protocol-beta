;;;; src/linker.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; From parsed files to a schema: every name is entered in one table, every
;;; reference is looked up by protoc's rules, innermost scope first, and the
;;; options are interpreted by the definitions in descriptor.proto.

(defstruct (schema (:copier nil) (:predicate nil))
  "Files and everything they declare, by full name.  A package's entry is
:PACKAGE.  The key of an extension is a list of the message's name and the number."
  (files (make-hash-table :test 'equal) :type hash-table :read-only t)
  (extensions (make-hash-table :test 'equal) :type hash-table :read-only t)
  (symbols (make-hash-table :test 'equal) :type hash-table :read-only t))

(defmethod print-object ((schema schema) stream)
  "Show how much SCHEMA holds."
  (print-unreadable-object (schema stream :type t)
    (format stream "~D file~:P" (hash-table-count (schema-files schema)))))

(defun fail-linking (descriptor token control &rest arguments)
  "Signal a SCHEMA-ERROR about DESCRIPTOR, at TOKEN or where it is declared."
  (apply #'fail-at (or (descriptor-file descriptor) descriptor)
         (or token (descriptor-token descriptor)) control arguments))

;;; Walking over what a file declares

(defun map-messages (function parent)
  "Call FUNCTION with every message declared in PARENT, a file or message, each
before those inside it."
  (dolist (message (if (file-descriptor-p parent)
                       (file-descriptor-messages parent)
                       (message-descriptor-messages parent)))
    (funcall function message)
    (map-messages function message)))

(defun declared-enums (parent)
  "The enums declared directly in PARENT, a file or message."
  (if (file-descriptor-p parent) (file-descriptor-enums parent) (message-descriptor-enums parent)))

(defun declared-extensions (parent)
  "The extensions declared directly in PARENT, a file or message."
  (if (file-descriptor-p parent)
      (file-descriptor-extensions parent)
      (message-descriptor-extensions parent)))

(defun map-descriptors (function file)
  "Call FUNCTION with FILE and everything declared in it, parents first.  The
reserved ranges, which have no options, are left out."
  (flet ((visit-parent (parent)
           (funcall function parent)
           (when (message-descriptor-p parent)
             (mapc function (message-descriptor-oneofs parent))
             (mapc function (message-descriptor-fields parent))
             (mapc function (message-descriptor-extension-ranges parent)))
           (mapc function (declared-extensions parent))
           (dolist (enum (declared-enums parent))
             (funcall function enum)
             (mapc function (enum-descriptor-enum-values enum)))))
    (visit-parent file)
    (map-messages #'visit-parent file)
    (dolist (service (file-descriptor-services file))
      (funcall function service)
      (mapc function (service-descriptor-methods service)))))

;;; Names

(defun qualify (scope name)
  "The full name of NAME in SCOPE, which may be empty."
  (if (string= scope "") name (concatenate 'string scope "." name)))

(defun scope-of (descriptor)
  "The full name of the scope that DESCRIPTOR's own name is in.  The values of an
enum are siblings of the enum, as in C++."
  (let ((parent (descriptor-parent descriptor)))
    (cond ((file-descriptor-p parent) (file-descriptor-package parent))
          ((enum-descriptor-p parent) (scope-of parent))
          (t (descriptor-full-name parent)))))

(defun declare-package (schema file)
  "Enter FILE's package in SCHEMA, and the packages it is in."
  (let ((name (file-descriptor-package file))
        (symbols (schema-symbols schema)))
    (loop for end = (length name) then (position #\. name :end end :from-end t)
          while (and end (plusp end))
          do (let* ((package (subseq name 0 end))
                    (entry (gethash package symbols :package)))
               (unless (eq entry :package)
                 (fail-linking file nil "\"~A\" is defined as something other than a package in \"~A\"."
                               package (descriptor-name (descriptor-file entry))))
               (setf (gethash package symbols) :package)))))

(defun before-p (first second)
  "True if the descriptor FIRST is declared above SECOND, in the same file."
  (let ((first (descriptor-token first)) (second (descriptor-token second)))
    (or (< (token-line first) (token-line second))
        (and (= (token-line first) (token-line second))
             (< (token-column first) (token-column second))))))

(defun declare-descriptor (schema descriptor)
  "Give DESCRIPTOR its full name, and enter it in SCHEMA."
  (setf (descriptor-options descriptor) (reverse (descriptor-options descriptor)))
  (when (message-descriptor-p descriptor)
    (close-ranges descriptor))
  (unless (or (file-descriptor-p descriptor) (range-descriptor-p descriptor))
    (let* ((name (qualify (scope-of descriptor) (descriptor-name descriptor)))
           (entry (gethash name (schema-symbols schema))))
      (when (> (length name) +max-name-length+)
        (fail-linking descriptor nil "This name is too long."))
      ;; Of two in this file, the second one is at fault, whichever is seen first.
      (when (and (descriptor-p entry) (eq (descriptor-file entry) (descriptor-file descriptor))
                 (before-p descriptor entry))
        (rotatef descriptor entry))
      (when entry
        (fail-linking descriptor nil "\"~A\" is already defined~@[ in \"~A\"~].~@[  ~A~]" name
                      (if (eq entry :package)
                          "a package"
                          (descriptor-name (descriptor-file entry)))
                      (when (enum-value-descriptor-p descriptor)
                        "The values of an enum are named beside the enum, not inside it.")))
      (setf (descriptor-full-name descriptor) name
            (gethash name (schema-symbols schema)) descriptor))))

(defun file-in-package-p (file package)
  "True if FILE's package is PACKAGE or inside it."
  (let ((name (file-descriptor-package file)))
    (and (prefix-of-p package name)
         (or (= (length name) (length package))
             (char= (char name (length package)) #\.)))))

(defun prefix-of-p (prefix string)
  "True if STRING starts with PREFIX."
  (and (<= (length prefix) (length string))
       (string= prefix string :end2 (length prefix))))

(defun find-visible (schema name files)
  "What SCHEMA has under the full NAME, if one of FILES declares it, or NIL."
  (let ((entry (gethash name (schema-symbols schema))))
    (cond ((null entry) nil)
          ((eq entry :package)
           (and (some (lambda (file) (file-in-package-p file name)) files) entry))
          ((member (descriptor-file entry) files) entry))))

(defun scope-p (entry)
  "True if ENTRY can have names inside it."
  (or (eq entry :package) (message-descriptor-p entry) (enum-descriptor-p entry)
      (service-descriptor-p entry)))

(defun resolve-name (schema name descriptor files &optional types-only-p)
  "What NAME means where DESCRIPTOR is declared, seeing only what FILES declare,
or NIL.  With TYPES-ONLY-P, passes over anything but messages and enums."
  (if (char= (char name 0) #\.)
      (find-visible schema (subseq name 1) files)
      (let* ((dot (position #\. name))
             (first (subseq name 0 dot))
             (scope (if (file-descriptor-p descriptor)
                        (file-descriptor-package descriptor)
                        (scope-of descriptor))))
        (loop
          (let ((entry (find-visible schema (qualify scope first) files)))
            (cond ((null entry))
                  ;; The first part decides: if it is found but the rest isn't in
                  ;; it, protoc looks no further.
                  ((and dot (scope-p entry))
                   (return (find-visible schema (qualify scope name) files)))
                  (dot)
                  ((or (not types-only-p) (message-descriptor-p entry) (enum-descriptor-p entry))
                   (return entry))))
          (when (string= scope "")
            (return nil))
          (setf scope (subseq scope 0 (or (position #\. scope :from-end t) 0)))))))

(defun resolve-type (schema name descriptor token)
  "The message or enum that NAME means where DESCRIPTOR is declared.  Signals a
SCHEMA-ERROR at TOKEN if there is none."
  (let ((entry (resolve-name schema name descriptor
                             (file-descriptor-visible-files (descriptor-file descriptor)) t)))
    (cond ((or (message-descriptor-p entry) (enum-descriptor-p entry)) entry)
          (entry (fail-linking descriptor token "\"~A\" is not a type." name))
          (t (let ((hidden (resolve-name schema name descriptor (all-files schema) t)))
               (fail-linking descriptor token
                             "\"~A\" is not defined.~@[  It is defined in \"~A\", which this file doesn't import.~]"
                             name (and (descriptor-p hidden)
                                       (descriptor-name (descriptor-file hidden)))))))))

(defun all-files (schema)
  "Every file of SCHEMA."
  (loop for file being the hash-values of (schema-files schema)
        collect file))

(defun resolve-message (schema name descriptor token)
  "The message that NAME means where DESCRIPTOR is declared, as RESOLVE-TYPE."
  (let ((type (resolve-type schema name descriptor token)))
    (unless (message-descriptor-p type)
      (fail-linking descriptor token "\"~A\" is not a message type." name))
    type))

;;; Imports

(defun public-files (file)
  "FILE, and every file that importing FILE makes visible."
  (let ((files '()))
    (labels ((visit (file)
               (unless (member file files)
                 (push file files)
                 (dolist (import (file-descriptor-imports file))
                   (when (eq (import-kind import) :public)
                     (visit (import-file import)))))))
      (visit file))
    files))

(defun find-visible-files (file)
  "Set which files FILE can use names from: for its types, and for its options."
  (loop for import in (file-descriptor-imports file)
        for files = (public-files (import-file import))
        if (eq (import-kind import) :option)
          append files into option-files
        else
          append files into type-files
        finally (let ((visible (remove-duplicates (cons file type-files))))
                  (setf (file-descriptor-visible-files file) visible
                        (file-descriptor-option-files file)
                        (remove-duplicates (append visible option-files))))))

;;; References

(defun link-field (schema field)
  "Look up the types that FIELD refers to."
  (when (field-descriptor-extendee-name field)
    (setf (field-descriptor-extendee field)
          (resolve-message schema (field-descriptor-extendee-name field) field
                           (field-descriptor-extendee-token field)))
    (declare-extension schema field))
  (when (field-descriptor-type-name field)
    (let ((type (resolve-type schema (field-descriptor-type-name field) field
                              (field-descriptor-type-token field))))
      (setf (field-descriptor-reference field) type
            (field-descriptor-type field) (if (enum-descriptor-p type) :enum :message)))))

(defun declare-extension (schema field)
  "Enter FIELD, an extension, in SCHEMA under its number."
  (let* ((key (list (descriptor-full-name (field-descriptor-extendee field))
                    (field-descriptor-number field)))
         (other (gethash key (schema-extensions schema))))
    (when other
      (fail-linking field (field-descriptor-number-token field)
                    "\"~A\" has number ~D for \"~A\" already."
                    (descriptor-full-name other) (second key) (first key)))
    (setf (gethash key (schema-extensions schema)) field)))

(defun link-method (schema method)
  "Look up the types that METHOD refers to."
  (setf (method-descriptor-input method)
        (resolve-message schema (method-descriptor-input-name method) method
                         (method-descriptor-input-token method))
        (method-descriptor-output method)
        (resolve-message schema (method-descriptor-output-name method) method
                         (method-descriptor-output-token method))))

(defun link-file (schema file)
  "Link FILE, whose imports are linked already, and enter it in SCHEMA."
  (setf (gethash (descriptor-name file) (schema-files schema)) file)
  (find-visible-files file)
  (declare-package schema file)
  (map-descriptors (lambda (descriptor) (declare-descriptor schema descriptor)) file)
  (map-descriptors (lambda (descriptor)
                     (typecase descriptor
                       (field-descriptor (link-field schema descriptor))
                       (method-descriptor (link-method schema descriptor))))
                   file)
  (map-descriptors (lambda (descriptor) (interpret-options schema descriptor)) file)
  (map-descriptors #'resolve-features file)
  (map-descriptors #'check-descriptor file)
  (check-edition-rules file)
  file)

;;; Finding files

(defun canonical-name-p (name)
  "True if NAME is a relative path with no empty, . or .. component."
  (and (not (find #\\ name)) (not (find (code-char 0) name)) (not (find #\: name))
       (loop with start = 0
             for end = (position #\/ name :start start)
             never (member (subseq name start end) '("" "." "..") :test #'string=)
             while end
             do (setf start (1+ end)))))

(defun read-file-octets (path max-size)
  "The octets of the file at PATH, up to MAX-SIZE of them."
  (with-open-file (stream path :element-type 'octet)
    (let ((size (file-length stream)))
      (when (> size max-size)
        (error 'schema-error :file (file-namestring path)
                             :reason (format nil "The file is larger than the limit of ~D octets."
                                             max-size)))
      (let ((octets (make-array size :element-type 'octet)))
        (if (= (read-sequence octets stream) size)
            octets
            (error 'schema-error :file (file-namestring path)
                                 :reason "The file changed while it was read."))))))

(defun find-in-directory (name directory)
  "The path of the file called NAME, with slashes, below DIRECTORY, or NIL."
  (let* ((slash (position #\/ name :from-end t))
         (base (subseq name (if slash (1+ slash) 0)))
         (dot (position #\. base :from-end t))
         (path (merge-pathnames
                (make-pathname :directory (cons :relative
                                                (loop with start = 0
                                                      for end = (position #\/ name :start start)
                                                      while end
                                                      collect (subseq name start end)
                                                      do (setf start (1+ end))))
                               :name (subseq base 0 dot)
                               :type (and dot (subseq base (1+ dot))))
                directory))
         ;; An import can name a file "*.proto", which some Lisps take for a pattern,
         ;; or a directory, for which some signal an error.
         (found (and (not (wild-pathname-p path))
                     (handler-case (probe-file path)
                       (file-error () nil)))))
    (and found (pathname-name found) found)))

(defstruct (loader (:copier nil) (:predicate nil))
  "What is needed to find and link the files of a schema."
  (schema nil :read-only t)
  (sources '() :type list :read-only t)
  (directories '() :type list :read-only t)
  (max-size +default-max-schema-size+ :type (integer 0) :read-only t)
  (pending '() :type list))

(defun find-source (loader name)
  "The octets of the file called NAME, or NIL if there is none.  Looks in the
sources given, then in the directories, then in what comes with the library."
  (let ((source (assoc name (loader-sources loader) :test #'string=)))
    (cond (source (second source))
          ((loop for directory in (loader-directories loader)
                 for path = (find-in-directory name directory)
                 when path
                   return (read-file-octets path (loader-max-size loader))))
          (t (bundled-source name)))))

(defun load-file (loader name &optional importer import)
  "The linked file called NAME, read with everything it imports if it isn't in
LOADER's schema yet.  IMPORTER and IMPORT say who asks for it, for errors."
  (flet ((refuse (control &rest arguments)
           (if importer
               (apply #'fail-at importer (import-token import) control arguments)
               (error 'schema-error :file name
                                    :reason (apply #'format nil control arguments)))))
    (or (gethash name (schema-files (loader-schema loader)))
        (cond ((not (canonical-name-p name))
               (refuse "\"~A\" isn't a relative path with \"/\" between its parts." name))
              ((member name (loader-pending loader) :test #'string=)
               (refuse "The files import each other: ~{~A~^ -> ~}."
                       (reverse (cons name (loader-pending loader)))))
              ((>= (length (loader-pending loader)) +default-max-depth+)
               (refuse "The imports are nested too deeply.")))
        (let ((octets (or (find-source loader name)
                          (refuse "The file \"~A\" wasn't found." name))))
          (push name (loader-pending loader))
          (when (> (length octets) (loader-max-size loader))
            (refuse "The file is larger than the limit of ~D octets." (loader-max-size loader)))
          (let ((file (parse-file octets name)))
            (loop with seen = '()
                  for import in (file-descriptor-imports file)
                  do (when (member (import-name import) seen :test #'string=)
                       (fail-at file (import-token import) "\"~A\" is imported twice."
                                (import-name import)))
                     (push (import-name import) seen)
                     (setf (import-file import)
                           (load-file loader (import-name import) file import)))
            (pop (loader-pending loader))
            (link-file (loader-schema loader) file))))))

(defun compile-schema (names &key sources directories (max-size +default-max-schema-size+)
                               (schema (make-schema)))
  "Read the .proto files called NAMES and all they import into SCHEMA, and
return it.  SOURCES is a list of (NAME OCTETS), and DIRECTORIES a list of
pathnames to look in."
  (let ((loader (make-loader :schema schema :sources sources :directories directories
                             :max-size max-size)))
    (dolist (name names schema)
      (load-file loader name))))
