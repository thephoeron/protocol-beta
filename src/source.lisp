;;;; src/source.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; A schema as Lisp source: the forms that define what LOAD-SCHEMA would, for a
;;; person to read and a compiler to compile.  Everything is written with the
;;; package CL-USER in mind, so names from a schema have their package in front.

(defun write-datum (value stream)
  "Write VALUE, a part of a definition, so that the reader returns its equal."
  (typecase value
    (string (prin1 value stream))
    ;; Some Lisps write the type of a specialized vector too.
    (vector (format stream "#(~{~D~^ ~})" (coerce value 'list)))
    (float (write-float-datum value stream))
    (cons (format stream "(")
     (loop for (element . more) on value
           do (write-datum element stream)
              (when more (write-char #\Space stream)))
     (format stream ")"))
    (t (prin1 value stream))))

(defun write-float-datum (value stream)
  "Write VALUE, a float.  An infinity or NaN is written as the keyword for it."
  (let ((kind (classify-float value)))
    (if (eq kind :finite)
        ;; Some Lisps write the exponent in upper case.
        (write-string (string-downcase (prin1-to-string value)) stream)
        (prin1 kind stream))))

(defun write-slot (slot stream)
  "Write SLOT, a canonical slot specification that SLOT-DEFINITION returned."
  (destructuring-bind (&key name initargs readers writers &allow-other-keys) slot
    (declare (ignore writers))
    (format stream "(~S :accessor ~S :initarg ~S~%   " name (first readers) (first initargs)))
  (loop for (key value) on slot by #'cddr
        do (unless (member key '(:name :initargs :readers :writers :documentation))
             (format stream " ~S " key)
             (write-datum value stream)))
  (format stream "~@[~%    :documentation ~S~])" (getf slot :documentation)))

(defun write-class (definition stream)
  "Write the DEFCLASS form for DEFINITION, from CLASS-DEFINITION."
  (destructuring-bind (name &key direct-slots message-set schema-name reserved-names documentation)
      definition
    (format stream "~2%(defclass ~S (~S)~%  (" name 'message)
    (loop for (slot . more) on direct-slots
          do (write-slot slot stream)
             (when more (format stream "~%   ")))
    (format stream ")~%  (:metaclass ~S)~@[~%  (:message-set ~S)~]~%  (:schema-name ~S)~@[~%  (:reserved-names~{ ~S~})~]~@[~%  (:documentation ~S)~])"
            'message-class message-set schema-name reserved-names documentation)))

(defun write-enum (definition stream)
  "Write the form that makes an enum of DEFINITION, from ENUM-DEFINITION."
  (destructuring-bind (name numbered &key closed documentation schema-name names json-names)
      definition
    (format stream "~2%(~S '~S~%  '(~{~S~^~%    ~})~@[~%  :closed ~S~]~%  :schema-name ~S~@[~%  :names '~S~]~@[~%  :json-names '~S~]~@[~%  :documentation ~S~])"
            'ensure-enum name numbered closed schema-name names json-names documentation)))

(defun write-extension (definition stream)
  "Write the form that makes an extension of DEFINITION, from EXTENSION-DEFINITION."
  (destructuring-bind (name class &rest options) definition
    (format stream "~2%(~S '~S '~S~% " 'ensure-extension name class)
    (loop for (key value) on options by #'cddr
          do (format stream " ~S " key)
             (unless (constantp value)
               (write-char #\' stream))
             (write-datum value stream))
    (write-char #\) stream)))

(defun symbols-of (package definitions)
  "The symbols of PACKAGE that occur in DEFINITIONS, in order."
  (let ((symbols '())
        (seen (make-hash-table :test 'eq)))
    (labels ((visit (part)
               (cond ((consp part)
                      ;; An enum can have more values than a stack has room for.
                      (loop while (consp part)
                            do (visit (pop part))))
                     ((and (symbolp part) (eq (symbol-package part) package) (not (gethash part seen)))
                      (setf (gethash part seen) t)
                      (push part symbols)))))
      (visit definitions))
    (nreverse symbols)))

(defun write-package (package chosen-p symbols stream)
  "Write the form that makes PACKAGE and exports SYMBOLS from it."
  (flet ((bare (name) (make-symbol (string name))))
    (format stream "~2%(eval-when (:compile-toplevel :load-toplevel :execute)~%  (~S '~S~%    '(~{~S~^~%      ~})~@[~%    :chosen ~S~]))"
            'ensure-schema-package (bare (package-name package)) (mapcar #'bare symbols)
            (and chosen-p t))))

(defun write-packages (naming files definitions stream)
  "Write the forms for the packages of FILES and of what they import, with the
symbols in DEFINITIONS."
  (let ((written '()))
    (dolist (file files)
      (let ((package (file-package file (naming-packages naming))))
        (unless (member package written)
          (push package written)
          (let ((symbols (symbols-of package definitions)))
            (when symbols
              (write-package package (assoc (file-package-name file) (naming-packages naming)
                                            :test #'string=)
                             symbols stream))))))))

(defun write-source (naming file files stream)
  "Write the source that defines what FILES declare, for the schema FILE."
  (multiple-value-bind (enums classes) (type-definitions naming files)
    (let ((extensions '()))
      (dolist (file files)
        (map-extensions (lambda (extension)
                          (push (extension-definition naming extension) extensions))
                        file))
      (setf extensions (nreverse extensions))
      (format stream ";;;; Made by PROTOCOL-BETA from the Protocol Buffers schema~%;;;; ~A~%;;;; Change that instead of this file.~2%(in-package #:cl-user)"
              (substitute-if-not #\Space #'graphic-char-p (descriptor-name file)))
      (write-packages naming (imported-files file) (list enums classes extensions) stream)
      (dolist (enum enums)
        (write-enum enum stream))
      (dolist (class classes)
        (write-class class stream))
      (dolist (extension extensions)
        (write-extension extension stream))
      (terpri stream))))

(defun schema-source (file &key (directories (list *default-pathname-defaults*)) sources packages
                                (max-size +default-max-schema-size+) without)
  "The source, a string, of a Lisp file that defines what LOAD-SCHEMA defines for the
same arguments.  What the files whose names are in WITHOUT define is left out;
the source needs it to be there, as Google's well-known types are.  Two more values are lists of names of files: those
whose definitions are in the source, and all that were read."
  (let* ((file (compile-file-schema file directories sources max-size))
         (naming (make-naming packages))
         (defined (files-to-define naming (imported-files file without)))
         (source (with-output-to-string (stream)
                   (with-standard-io-syntax
                     (let ((*print-readably* nil) (*print-case* :downcase))
                       (write-source naming file defined stream))))))
    (values source (mapcar #'descriptor-name defined) (read-files file))))
