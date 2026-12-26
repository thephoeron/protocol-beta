;;;; src/asdf.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:protocol-beta/asdf
  (:use #:cl)
  (:documentation "Protocol Buffers schemas as components of ASDF systems.")
  (:export #:schema-file
           #:generate-op))

(in-package #:protocol-beta/asdf)

;;; A .proto file in a system.  GENERATE-OP writes its Lisp source among the
;;; compiled files; ASDF compiles and loads that in the place of the component.

(defclass schema-file (asdf:cl-source-file)
  ((type :initform "proto" :documentation "The type of the file's name.")
   (directories :initarg :directories :initform '() :reader schema-file-directories
                :documentation "Where to look for this file and for what it imports,
relative to the system.  Without any, that is where the component's module is.")
   (packages :initarg :packages :initform '() :reader schema-file-packages
             :documentation "The PACKAGES for SCHEMA-SOURCE."))
  (:documentation "A component that is a .proto file."))

(defclass generate-op (asdf:selfward-operation)
  ((asdf:selfward-operation :initform 'asdf:prepare-op :allocation :class
                            :documentation "What has to be done before: loading what
the component depends on."))
  (:documentation "The operation that writes the Lisp source of a SCHEMA-FILE."))

;;; The names by which .proto files import each other

(defun roots (component)
  "The directories that COMPONENT's schema and its imports are in, as pathnames."
  (if (schema-file-directories component)
      (mapcar (lambda (directory)
                (asdf:system-relative-pathname (asdf:component-system component)
                                               (uiop:ensure-directory-pathname directory)))
              (schema-file-directories component))
      (list (asdf:component-pathname (asdf:component-parent component)))))

(defun import-name (component)
  "The name by which another schema would import the one of COMPONENT."
  (let ((path (asdf:component-pathname component)))
    (uiop:unix-namestring (or (some (lambda (root) (uiop:subpathp path root)) (roots component))
                              (file-namestring path)))))

(defun import-paths (component names)
  "The pathnames of those of the files called NAMES that are in COMPONENT's
directories.  The rest came with the library."
  (loop for name in names
        for path = (some (lambda (root) (probe-file (uiop:subpathname root name)))
                         (roots component))
        when path
          collect path))

;;; Schemas that this one can count on

(defun dependency (component specification)
  "The component that SPECIFICATION, from the :DEPENDS-ON of COMPONENT, stands for,
or NIL."
  (let ((name (if (consp specification)
                  (case (first specification)
                    (:version (second specification))
                    (:feature (and (uiop:featurep (second specification)) (third specification))))
                  specification)))
    (when name
      (if (asdf:component-parent component)
          (asdf:find-component (asdf:component-parent component) name)
          (asdf:find-system name nil)))))

(defun schemas-before (component)
  "The SCHEMA-FILEs that are loaded before COMPONENT because it, or something that
it is part of, depends on them."
  (let ((seen '())
        (found '()))
    (labels ((visit (component)
               (unless (member component seen)
                 (push component seen)
                 (when (typep component 'schema-file)
                   (push component found))
                 (when (typep component 'asdf:parent-component)
                   (mapc #'visit (asdf:component-children component)))
                 (visit-dependencies component)))
             (visit-dependencies (component)
               (dolist (specification (asdf:component-sideway-dependencies component))
                 (let ((dependency (dependency component specification)))
                   (when dependency
                     (visit dependency))))))
      (loop for part = component then (asdf:component-parent part)
            while part
            do (visit-dependencies part)))
    found))

;;; The operations

(defun last-names (component)
  "What GENERATE-OP wrote down about COMPONENT the last time, or NIL: a list of the
names of the schemas that its Lisp source defines, and one of all that were
read."
  (let ((file (second (asdf:output-files 'generate-op component))))
    (when (probe-file file)
      (uiop:safe-read-file-form file))))

(defmethod asdf:input-files ((operation generate-op) (component schema-file))
  "The schema, and what it imported last time: any change to those counts."
  (remove-duplicates (cons (asdf:component-pathname component)
                           (import-paths component (second (last-names component))))
                     :test #'uiop:pathname-equal :from-end t))

(defmethod asdf:output-files ((operation generate-op) (component schema-file))
  "The Lisp source, and what LAST-NAMES reads.  Their names can't clash with those
for a Lisp file of the same name."
  (let* ((path (asdf:component-pathname component))
         (name (format nil "~A-proto" (pathname-name path))))
    (list (make-pathname :name name :type "lisp" :defaults path)
          (make-pathname :name name :type "names" :defaults path))))

(defun write-text (path text)
  "Make TEXT the contents of the file PATH, in UTF-8."
  (with-open-file (stream path :direction :output :if-exists :supersede
                               :element-type '(unsigned-byte 8))
    (write-sequence (protocol-beta::string-octets text) stream)))

(defmethod asdf:perform ((operation generate-op) (component schema-file))
  "Write the Lisp source of COMPONENT's schema."
  (multiple-value-bind (source defined read)
      (protocol-beta:schema-source (import-name component)
                                   :directories (roots component)
                                   :packages (schema-file-packages component)
                                   :without (mapcan (lambda (schema)
                                                      (copy-list (first (last-names schema))))
                                                    (schemas-before component)))
    (destructuring-bind (source-file names-file) (asdf:output-files operation component)
      (ensure-directories-exist source-file)
      (write-text source-file source)
      (write-text names-file (with-standard-io-syntax
                               (let ((*print-readably* nil))
                                 (prin1-to-string (list defined read))))))))

(defmethod asdf:component-depends-on ((operation asdf:compile-op) (component schema-file))
  "The Lisp source comes before the compiled file."
  `((generate-op ,component) ,@(call-next-method)))

(defmethod asdf:component-depends-on ((operation asdf:load-source-op) (component schema-file))
  "The Lisp source has to be written before it is loaded."
  `((generate-op ,component) ,@(call-next-method)))

(defmethod asdf:input-files ((operation asdf:compile-op) (component schema-file))
  "The Lisp source that GENERATE-OP wrote."
  (list (first (asdf:output-files 'generate-op component))))

(defmethod asdf:input-files ((operation asdf:load-source-op) (component schema-file))
  "The Lisp source that GENERATE-OP wrote."
  (list (first (asdf:output-files 'generate-op component))))
