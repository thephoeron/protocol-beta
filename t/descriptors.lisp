;;;; t/descriptors.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; The schema compiler against protoc.  t/data/descriptors/ holds what protoc
;;; 37.1 makes of Google's own schemas and test schemas, written by
;;; t/tools/protoc-descriptors.lisp in Google's text format.  Here the library's
;;; descriptors are put in the same form, a tree of names and values, and the
;;; two trees have to be the same.
;;;
;;; A node of a tree is a pair of a name and a value.  A value is a list of nodes
;;; sorted by name, a number, a string, a list of octets for one that isn't
;;; UTF-8, or (:WORD NAME) for true, false or the value of an enum.

(defsuite descriptors :parent all
  :documentation "Schemas compiled as protoc compiles them.")

(defun data-file (name)
  "The path of the file called NAME below t/data/."
  (asdf:system-relative-pathname "protocol-beta" (concatenate 'string "t/data/" name)))

(defun file-octets (path)
  "The octets of the file at PATH."
  (protocol-beta::read-file-octets path (* 16 1024 1024)))

(defun word (text)
  "The value of a tree that stands for the word TEXT."
  (list :word text))

(defun text-value (octets)
  "The value of a tree that stands for the string OCTETS."
  (or (protocol-beta::decode-utf-8 octets 0 (length octets)) (coerce octets 'list)))

(defun sort-nodes (nodes)
  "NODES in order of their names."
  (stable-sort nodes #'string< :key #'first))

;;; What protoc says

(defun literal-tree (literal)
  "The value of a tree that LITERAL, from protoc's text, stands for."
  (let ((value (protocol-beta::literal-value literal)))
    (ecase (protocol-beta::literal-kind literal)
      (:identifier (word value))
      ((:integer :float) value)
      (:string (text-value value))
      (:message (entries-tree value)))))

(defun entries-tree (entries)
  "The tree of ENTRIES, from protoc's text."
  (sort-nodes (mapcar (lambda (entry)
                        (let ((name (protocol-beta::entry-name entry)))
                          (cons (if (consp name) (format nil "[~A]" (first name)) name)
                                (literal-tree (protocol-beta::entry-value entry)))))
                      entries)))

(defun text-tree (octets)
  "The tree of OCTETS, a message in Google's text format."
  (let ((parser (protocol-beta::make-parser (protocol-beta::make-file-descriptor)
                                            (protocol-beta::tokenize octets))))
    (entries-tree (loop until (protocol-beta::at-type-p parser :end)
                        collect (protocol-beta::parse-entry parser)))))

;;; What the library says

(defun nodes (&rest plist)
  "Nodes from PLIST, names and values.  A name whose value is :NONE is left out."
  (sort-nodes (loop for (name value) on plist by #'cddr
                    unless (eq value :none)
                      collect (cons name value))))

(defun merge-nodes (&rest lists)
  "The nodes of LISTS as one tree."
  (sort-nodes (apply #'append lists)))

(defun each (name values &optional (key #'identity))
  "A node called NAME for each of VALUES, whose value is what KEY gives for it."
  (mapcar (lambda (value) (cons name (funcall key value))) values))

(defun option-tree (values)
  "The tree of VALUES, interpreted options."
  (sort-nodes
   (loop for (field . value) in values
         collect (cons (cond ((protocol-beta::field-descriptor-extendee field)
                              ;; protoc calls an element of a MessageSet by its type.
                              (format nil "[~A]"
                                      (protocol-beta::descriptor-full-name
                                       (if (protocol-beta::message-set-p
                                            (protocol-beta::field-descriptor-extendee field))
                                           (protocol-beta::field-descriptor-reference field)
                                           field))))
                             ((eq (protocol-beta::field-descriptor-type field) :group)
                              (protocol-beta::descriptor-name
                               (protocol-beta::field-descriptor-reference field)))
                             (t (protocol-beta::descriptor-name field)))
                       (option-value-tree field value)))))

(defun option-value-tree (field value)
  "The value of a tree for VALUE, the interpreted value of an option FIELD."
  (ecase (protocol-beta::field-descriptor-type field)
    ((:message :group)
     (if (and value (listp (cdr (first value)))
              (string= (protocol-beta::descriptor-full-name (car (first value)))
                       "google.protobuf.Any.type_url"))
         (destructuring-bind (url message) (cdr (first value))
           (nodes "type_url" url "value" (text-value (strings-octets message))))
         (option-tree value)))
    (:enum (word (protocol-beta::descriptor-name value)))
    (:bool (word (if value "true" "false")))
    (:bytes (text-value value))
    (:string (if (stringp value) value (text-value value)))
    ((:float :double :int32 :int64 :uint32 :uint64 :sint32 :sint64
      :fixed32 :fixed64 :sfixed32 :sfixed64)
     value)))

(defun strings-octets (values)
  "The encoding of VALUES, the interpreted fields of a message that has only
strings.  protoc encodes a message that an Any holds."
  (written (lambda (writer)
             (loop for (field . value) in (reverse values)
                   do (assert (eq (protocol-beta::field-descriptor-type field) :string))
                      (protocol-beta::call-measured
                       writer (lambda (writer) (protocol-beta::write-utf-8 writer value)))
                      (protocol-beta::write-tag
                       writer (protocol-beta::field-descriptor-number field) 2)))))

(defun options-node (descriptor &rest more)
  "The options node of DESCRIPTOR, with MORE as well, or nothing."
  (let ((options (append more (option-tree (protocol-beta::descriptor-option-values descriptor)))))
    (when options
      (list (cons "options" (sort-nodes options))))))

(defun dotted (descriptor)
  "The full name of DESCRIPTOR with a dot in front."
  (concatenate 'string "." (protocol-beta::descriptor-full-name descriptor)))

(defun default-tree (field)
  "FIELD's default as protoc writes it, but for numbers, which stay numbers."
  (let ((value (protocol-beta::field-descriptor-default field)))
    (ecase (protocol-beta::field-descriptor-type field)
      (:enum (protocol-beta::descriptor-name value))
      (:bool (if value "true" "false"))
      (:string (if (stringp value) value (text-value value)))
      (:bytes (coerce value 'list))
      ((:float :double :int32 :int64 :uint32 :uint64 :sint32 :sint64
        :fixed32 :fixed64 :sfixed32 :sfixed64)
       value))))

(defun field-tree (field oneofs)
  "The tree of FIELD, whose message has ONEOFS, or NIL for an extension.  From
editions on, protoc leaves what the features say to the features."
  (let* ((type (protocol-beta::field-descriptor-type field))
         (label (protocol-beta::field-descriptor-label field))
         (reference (protocol-beta::field-descriptor-reference field))
         (editions-p (> (protocol-beta::edition-of field) 999))
         (oneof (position (or (protocol-beta::field-descriptor-oneof field) field) oneofs)))
    (merge-nodes
     (nodes "name" (protocol-beta::descriptor-name field)
            "number" (protocol-beta::field-descriptor-number field)
            "label" (word (format nil "LABEL_~A"
                                  (if (and editions-p (eq label :required)) :optional label)))
            "type" (word (format nil "TYPE_~A"
                                 (if (and editions-p (eq type :group)) :message type)))
            "type_name" (if reference (dotted reference) :none)
            "extendee" (if (protocol-beta::field-descriptor-extendee field)
                           (dotted (protocol-beta::field-descriptor-extendee field))
                           :none)
            "default_value" (if (protocol-beta::field-descriptor-default-p field)
                                (default-tree field)
                                :none)
            "json_name" (protocol-beta::json-name field)
            "oneof_index" (or oneof :none)
            "proto3_optional" (if (protocol-beta::field-descriptor-optional-keyword-p field)
                                  (word "true")
                                  :none))
     (options-node field))))

(defun synthetic-oneofs (message)
  "The oneofs that protoc makes up for the optional fields of MESSAGE in proto3:
pairs of a field and a name that nothing else in MESSAGE has."
  (let ((names (mapcar #'protocol-beta::descriptor-name
                       (append (protocol-beta::message-descriptor-fields message)
                               (protocol-beta::message-descriptor-oneofs message)))))
    (loop for field in (protocol-beta::message-descriptor-fields message)
          when (protocol-beta::field-descriptor-optional-keyword-p field)
            collect (let ((name (protocol-beta::descriptor-name field)))
                      (unless (char= (char name 0) #\_)
                        (setf name (concatenate 'string "_" name)))
                      (loop while (member name names :test #'string=)
                            do (setf name (concatenate 'string "X" name)))
                      (push name names)
                      (cons field name)))))

(defun range-tree (range &optional (beyond 1))
  "The tree of RANGE, whose end protoc counts BEYOND its last number."
  (merge-nodes (nodes "start" (protocol-beta::range-descriptor-start range)
                      "end" (+ (protocol-beta::range-descriptor-end range) beyond))
               (options-node range)))

(defun visibility-node (visibility)
  "The node for VISIBILITY, or nothing."
  (when visibility
    (nodes "visibility" (word (format nil "VISIBILITY_~A" visibility)))))

(defun enum-tree (enum)
  "The tree of ENUM."
  (merge-nodes
   (nodes "name" (protocol-beta::descriptor-name enum))
   (each "value" (protocol-beta::enum-descriptor-enum-values enum)
         (lambda (value)
           (merge-nodes (nodes "name" (protocol-beta::descriptor-name value)
                               "number" (protocol-beta::enum-value-descriptor-number value))
                        (options-node value))))
   (each "reserved_range" (protocol-beta::enum-descriptor-reserved-ranges enum)
         (lambda (range) (range-tree range 0)))
   (each "reserved_name" (protocol-beta::enum-descriptor-reserved-names enum))
   (visibility-node (protocol-beta::enum-descriptor-visibility enum))
   (options-node enum)))

(defun message-tree (message)
  "The tree of MESSAGE."
  (let* ((synthetic (synthetic-oneofs message))
         (oneofs (append (protocol-beta::message-descriptor-oneofs message)
                         (mapcar #'car synthetic))))
    (merge-nodes
     (nodes "name" (protocol-beta::descriptor-name message))
     (each "field" (protocol-beta::message-descriptor-fields message)
           (lambda (field) (field-tree field oneofs)))
     (each "extension" (protocol-beta::message-descriptor-extensions message)
           (lambda (field) (field-tree field '())))
     (each "nested_type" (protocol-beta::message-descriptor-messages message) #'message-tree)
     (each "enum_type" (protocol-beta::message-descriptor-enums message) #'enum-tree)
     (each "extension_range" (protocol-beta::message-descriptor-extension-ranges message)
           #'range-tree)
     (each "reserved_range" (protocol-beta::message-descriptor-reserved-ranges message)
           #'range-tree)
     (each "reserved_name" (protocol-beta::message-descriptor-reserved-names message))
     (each "oneof_decl" (protocol-beta::message-descriptor-oneofs message)
           (lambda (oneof)
             (merge-nodes (nodes "name" (protocol-beta::descriptor-name oneof))
                          (options-node oneof))))
     (each "oneof_decl" synthetic (lambda (pair) (nodes "name" (cdr pair))))
     (visibility-node (protocol-beta::message-descriptor-visibility message))
     (if (protocol-beta::message-descriptor-map-entry-p message)
         (options-node message (cons "map_entry" (word "true")))
         (options-node message)))))

(defun service-tree (service)
  "The tree of SERVICE."
  (merge-nodes
   (nodes "name" (protocol-beta::descriptor-name service))
   (each "method" (protocol-beta::service-descriptor-methods service)
         (lambda (method)
           (merge-nodes
            (nodes "name" (protocol-beta::descriptor-name method)
                   "input_type" (dotted (protocol-beta::method-descriptor-input method))
                   "output_type" (dotted (protocol-beta::method-descriptor-output method))
                   "client_streaming"
                   (if (protocol-beta::method-descriptor-client-streaming-p method)
                       (word "true")
                       :none)
                   "server_streaming"
                   (if (protocol-beta::method-descriptor-server-streaming-p method)
                       (word "true")
                       :none))
            ;; protoc writes the options of a method even when there are none
            ;; between the braces.
            (options-node method))))
   (options-node service)))

(defun file-tree (file)
  "The tree of FILE."
  (let ((imports (remove :option (protocol-beta::file-descriptor-imports file)
                         :key #'protocol-beta::import-kind))
        (edition (protocol-beta::file-descriptor-edition file))
        (package (protocol-beta::file-descriptor-package file)))
    (flet ((indices (kind)
             (loop for import in imports
                   for index from 0
                   when (eq (protocol-beta::import-kind import) kind)
                     collect index)))
      (merge-nodes
       (nodes "name" (protocol-beta::descriptor-name file)
              "package" (if (string= package "") :none package)
              "syntax" (case edition (998 :none) (999 "proto3") (t "editions"))
              "edition" (if (> edition 999)
                            (word (format nil "EDITION_~A"
                                          (car (rassoc edition protocol-beta::*editions*))))
                            :none))
       (each "dependency" imports #'protocol-beta::import-name)
       (each "public_dependency" (indices :public))
       (each "weak_dependency" (indices :weak))
       (each "option_dependency"
             (remove :option (protocol-beta::file-descriptor-imports file)
                     :test-not #'eq :key #'protocol-beta::import-kind)
             #'protocol-beta::import-name)
       (each "message_type" (protocol-beta::file-descriptor-messages file) #'message-tree)
       (each "enum_type" (protocol-beta::file-descriptor-enums file) #'enum-tree)
       (each "service" (protocol-beta::file-descriptor-services file) #'service-tree)
       (each "extension" (protocol-beta::file-descriptor-extensions file)
             (lambda (field) (field-tree field '())))
       (options-node file)))))

;;; The comparison

(defun same-number-p (ours theirs)
  "True if OURS, a number or a FLOAT-SENTINEL, is what THEIRS, as protoc writes
it, stands for."
  (cond ((integerp ours) (eql ours theirs))
        ((consp theirs)
         (eq (protocol-beta:classify-float ours)
             (cdr (assoc (second theirs) '(("inf" . :infinity) ("nan" . :nan)) :test #'string=))))
        ((typep ours 'single-float)
         (eql (protocol-beta::single-bits ours) (protocol-beta::single-bits theirs)))
        (t (eql (protocol-beta::double-bits ours) (protocol-beta::double-bits theirs)))))

(defun default-number (text)
  "The number that TEXT, a default as protoc writes it, stands for."
  (let ((parser (protocol-beta::make-parser
                 (protocol-beta::make-file-descriptor)
                 (protocol-beta::tokenize (written #'protocol-beta::write-utf-8 text)))))
    (literal-tree (protocol-beta::parse-number parser))))

(defun unescaped (text)
  "The octets that TEXT, the default of a bytes field as protoc writes it, stands for."
  (let ((quoted (concatenate 'string "\"" text "\"")))
    (coerce (protocol-beta::token-value
             (aref (protocol-beta::tokenize (written #'protocol-beta::write-utf-8 quoted)) 0))
            'list)))

(defun difference (ours theirs &optional (path '()))
  "Where the trees OURS and THEIRS first differ, as a list of the names that
lead there and the two values, or NIL if they are the same."
  (flet ((differ () (list (reverse path) ours theirs)))
    (cond ((and (equal (first path) "default_value") (stringp theirs) (not (stringp ours)))
           (cond ((listp ours) (if (equal ours (unescaped theirs)) nil (differ)))
                 ((same-number-p ours (default-number theirs)) nil)
                 (t (differ))))
          ((or (null ours) (null theirs)) (if (eq ours theirs) nil (differ)))
          ((and (consp ours) (consp (first ours)) (consp theirs) (consp (first theirs)))
           (loop for ((name . value) . more) on ours
                 for ((other-name . other-value) . other-more) on theirs
                 for found = (if (equal name other-name)
                                 (difference value other-value (cons name path))
                                 (list (reverse path) name other-name))
                 when found
                   return found
                 when (not (eq (null more) (null other-more)))
                   return (list (reverse path) (caar more) (caar other-more))))
          ((or (realp ours) (typep ours 'protocol-beta::float-sentinel))
           (if (same-number-p ours theirs) nil (differ)))
          (t (if (equal ours theirs) nil (differ))))))

(defun data-schemas ()
  "The names of the schemas that protoc's descriptors were saved for."
  (with-open-file (stream (data-file "schemas.sexp"))
    (read stream)))

(defun compile-data-schema (name)
  "The schema of the file called NAME among Google's."
  (protocol-beta::compile-schema (list name) :directories (list (data-file "google/"))))

(defun saved-tree (name)
  "The tree of what protoc makes of the schema called NAME."
  (cdr (first (text-tree (file-octets (data-file (concatenate 'string "descriptors/"
                                                              (subseq name 0 (- (length name) 6))
                                                              ".textproto")))))))

(defun supported-p (tree)
  "True if TREE, a file's, is of an edition that the library supports."
  (not (equal (cdr (assoc "edition" tree :test #'string=)) '(:word "EDITION_UNSTABLE"))))

(deftest descriptors-match-protoc
    (:suite descriptors :claim "Google's schemas compile to the descriptors protoc makes of them")
  (let ((compared 0))
    (dolist (name (data-schemas))
      (let ((theirs (saved-tree name)))
        (cond ((supported-p theirs)
               (incf compared)
               (expect-equal nil
                             (difference (file-tree (gethash name (protocol-beta::schema-files
                                                                   (compile-data-schema name))))
                                         theirs)
                             :description name))
              (t (expect-signals protocol-beta:schema-error (compile-data-schema name))))))
    (expect (> compared 60))))

(deftest differences-are-found
    (:suite descriptors :claim "The comparison with protoc finds a wrong value, a missing node and an extra one")
  (let ((tree '(("a" ("b" . 1) ("c" . "x")) ("d" :word "true"))))
    (expect-equal nil (difference tree tree))
    (expect-equal '(("a" "b") 1 2)
                  (difference tree '(("a" ("b" . 2) ("c" . "x")) ("d" :word "true"))))
    (expect-equal '(("d") (:word "true") (:word "false"))
                  (difference tree '(("a" ("b" . 1) ("c" . "x")) ("d" :word "false"))))
    (expect-equal '(() "d" nil) (difference tree '(("a" ("b" . 1) ("c" . "x")))))
    (expect-equal '(("a") nil "d")
                  (difference tree '(("a" ("b" . 1) ("c" . "x") ("d" . 1)) ("d" :word "true"))))))

(deftest feature-defaults-match-google
    (:suite descriptors :claim "The features of each edition are those descriptor.proto's edition_defaults give")
  (let ((features (protocol-beta::message-descriptor-fields
                   (gethash "google.protobuf.FeatureSet"
                            (protocol-beta::schema-symbols (protocol-beta::option-definitions))))))
    (loop for (edition . ours) in protocol-beta::*feature-defaults*
          do (loop for (name key . values) in protocol-beta::*known-features*
                   for field = (find name features :test #'string= :key #'protocol-beta::descriptor-name)
                   for defaults = (protocol-beta::all-option-values
                                   (protocol-beta::descriptor-option-values field) "edition_defaults")
                   ;; The one for the latest edition that isn't after this one
                   for (nil . value) = (loop with best = '(0 . nil)
                                             for default in defaults
                                             for number = (protocol-beta::enum-value-descriptor-number
                                                           (protocol-beta::option-value default "edition"))
                                             when (and (<= number edition) (> number (car best)))
                                               do (setf best (cons number (protocol-beta::option-value
                                                                           default "value")))
                                             finally (return best))
                   do (expect-equal (cdr (assoc value values :test #'string=)) (getf ours key)
                                    :description (format nil "~A in ~D" name edition))))))

;;; Errors

(defun schema-cases ()
  "The cases in t/data/schema-cases.sexp."
  (with-open-file (stream (data-file "schema-cases.sexp"))
    (read stream)))

(defun schema-differences ()
  "The schemas in t/data/schema-differences.sexp, each a list of lines."
  (with-open-file (stream (data-file "schema-differences.sexp"))
    (read stream)))

(defun case-octets (case)
  "The schema of CASE as octets."
  (written #'protocol-beta::write-utf-8 (format nil "~{~A~^~%~}" (first case))))

(defun schema-problem (octets)
  "The SCHEMA-ERROR that compiling the schema in OCTETS signals, or NIL."
  (handler-case (progn (protocol-beta::compile-schema '("t.proto")
                                                      :sources (list (list "t.proto" octets))
                                                      :directories (list (data-file "imports/")))
                       nil)
    (protocol-beta:schema-error (condition) condition)))

(deftest schemas-are-judged-as-protoc-does
    (:suite descriptors :claim "Each valid schema is accepted, and each invalid one refused where and for the reason it should be")
  (dolist (case (schema-cases))
    (destructuring-bind (lines &optional line column reason) case
      (let ((problem (schema-problem (case-octets case)))
            (description (format nil "~{~A~^ ~}" lines)))
        (cond ((null line)
               (expect-equal nil (and problem (princ-to-string problem)) :description description))
              ((null problem)
               (expect-equal reason nil :description description))
              (t
               (expect-equal (list "t.proto" line column)
                             (list (protocol-beta:schema-error-file problem)
                                   (protocol-beta:schema-error-line problem)
                                   (protocol-beta:schema-error-column problem))
                             :description description)
               (expect (search reason (protocol-beta:schema-error-reason problem)))))))))
