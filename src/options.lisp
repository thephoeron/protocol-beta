;;;; src/options.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Options, interpreted by the messages that descriptor.proto and its
;;; extensions define for them, and the features that some of them set.
;;;
;;; An interpreted option is a pair of a FIELD-DESCRIPTOR and a value.  A message
;;; value is a list of such pairs, an enum value an ENUM-VALUE-DESCRIPTOR, and a
;;; repeated field has a pair for each element.

(defvar *option-definitions* nil
  "The schema that holds descriptor.proto alone, once it has been needed.")

(defun option-definitions ()
  "The schema that holds descriptor.proto alone."
  (or *option-definitions*
      (setf *option-definitions* (compile-schema '("google/protobuf/descriptor.proto")))))

(defun option-target (descriptor)
  "What descriptor.proto calls the options of a declaration like DESCRIPTOR, and
the declaration itself: the name of a message, and of a value of
OptionTargetType."
  (etypecase descriptor
    (file-descriptor (values "FileOptions" "TARGET_TYPE_FILE"))
    (message-descriptor (values "MessageOptions" "TARGET_TYPE_MESSAGE"))
    (field-descriptor (values "FieldOptions" "TARGET_TYPE_FIELD"))
    (oneof-descriptor (values "OneofOptions" "TARGET_TYPE_ONEOF"))
    (enum-descriptor (values "EnumOptions" "TARGET_TYPE_ENUM"))
    (enum-value-descriptor (values "EnumValueOptions" "TARGET_TYPE_ENUM_ENTRY"))
    (service-descriptor (values "ServiceOptions" "TARGET_TYPE_SERVICE"))
    (method-descriptor (values "MethodOptions" "TARGET_TYPE_METHOD"))
    (range-descriptor (values "ExtensionRangeOptions" "TARGET_TYPE_EXTENSION_RANGE"))))

(defun options-message (schema descriptor)
  "The message that defines the options of DESCRIPTOR: SCHEMA's own, if it holds
descriptor.proto, or the library's."
  (let ((name (concatenate 'string "google.protobuf." (option-target descriptor))))
    (or (gethash name (schema-symbols schema))
        (gethash name (schema-symbols (option-definitions))))))

(defun written-name (option)
  "The name of OPTION as it is written."
  (format nil "~{~A~^.~}"
          (mapcar (lambda (part) (if (consp part) (format nil "(~A)" (first part)) part))
                  (option-name option))))

;;; Reading interpreted options

(defun option-field-name (field)
  "What sets the option FIELD in a schema: its name, or for an extension its full name in
parentheses."
  (if (field-descriptor-extendee field)
      (format nil "(~A)" (descriptor-full-name field))
      (descriptor-name field)))

(defun option-value (values &rest names)
  "The value of the option in VALUES called by NAMES, as OPTION-FIELD-NAME gives them, each
inside the one before.  The second value is true if it is there."
  (loop for (name . more) on names
        for pair = (find name values :test #'string=
                                     :key (lambda (pair) (option-field-name (car pair))))
        do (cond ((null pair) (return (values nil nil)))
                 ((null more) (return (values (cdr pair) t)))
                 (t (setf values (cdr pair))))))

(defun all-option-values (values name)
  "The values of the repeated option in VALUES called NAME."
  (loop for (field . value) in values
        when (string= (option-field-name field) name)
          collect value))

;;; Interpreting

(defparameter *integer-ranges*
  (flet ((signed (bits) (list (- (ash 1 (1- bits))) (1- (ash 1 (1- bits)))))
         (unsigned (bits) (list 0 (1- (ash 1 bits)))))
    `((:int32 ,@(signed 32)) (:sint32 ,@(signed 32)) (:sfixed32 ,@(signed 32))
      (:int64 ,@(signed 64)) (:sint64 ,@(signed 64)) (:sfixed64 ,@(signed 64))
      (:uint32 ,@(unsigned 32)) (:fixed32 ,@(unsigned 32))
      (:uint64 ,@(unsigned 64)) (:fixed64 ,@(unsigned 64))))
  "The least and the greatest value of each integer type.")

(defun nearest-float (type value)
  "The value of TYPE, :FLOAT or :DOUBLE, nearest to VALUE, a real number or a
FLOAT-SENTINEL.  A number too large becomes an infinity."
  (let ((double (or (double-bits value) (double-bits (if (plusp value) :infinity :-infinity)))))
    (if (eq type :double)
        (bits-double double)
        (let ((value (bits-double double)))
          (bits-single (or (single-bits value)
                           (single-bits (if (plusp value) :infinity :-infinity))))))))

(defun interpret-literal (schema descriptor field literal what)
  "The value that LITERAL, written in DESCRIPTOR, gives to FIELD.  WHAT is what
to call it in an error."
  (let ((kind (literal-kind literal))
        (value (literal-value literal))
        (type (field-descriptor-type field)))
    (flet ((refuse (expected)
             (fail-linking descriptor (literal-token literal) "~A must be ~A." what expected)))
      (case type
        ((:message :group)
         (unless (eq kind :message)
           (refuse (format nil "a message of type \"~A\", between braces"
                           (field-descriptor-type-name field))))
         (interpret-entries schema descriptor (field-descriptor-reference field) value))
        (:enum
         (or (and (eq kind :identifier)
                  (find value (enum-descriptor-enum-values (field-descriptor-reference field))
                        :key #'descriptor-name :test #'string=))
             (refuse (format nil "a value of \"~A\""
                             (descriptor-full-name (field-descriptor-reference field))))))
        (:bool
         (cond ((and (eq kind :identifier) (string= value "true")) t)
               ((and (eq kind :identifier) (string= value "false")) nil)
               (t (refuse "true or false"))))
        ((:float :double)
         (nearest-float type
                        (cond ((member kind '(:integer :float)) value)
                              ((and (eq kind :identifier) (string-equal value "inf")) :infinity)
                              ((and (eq kind :identifier) (string-equal value "nan")) :nan)
                              (t (refuse "a number")))))
        (:string
         (if (eq kind :string)
             (or (decode-utf-8 value 0 (length value)) value)
             (refuse "a string")))
        (:bytes
         (if (eq kind :string) value (refuse "a string")))
        (t
         (destructuring-bind (minimum maximum) (rest (assoc type *integer-ranges*))
           (if (and (eq kind :integer) (<= minimum value maximum))
               value
               (refuse (format nil "an integer from ~D to ~D" minimum maximum)))))))))

(defun singular-p (field)
  "True if FIELD holds at most one value."
  (not (eq (field-descriptor-label field) :repeated)))

(defun find-extension (schema name descriptor message token)
  "The extension of MESSAGE that NAME means where DESCRIPTOR is declared."
  (let ((extension (resolve-name schema name descriptor
                                 (file-descriptor-option-files
                                  (or (descriptor-file descriptor) descriptor)))))
    (unless (and (field-descriptor-p extension) (field-descriptor-extendee extension)
                 (string= (descriptor-full-name (field-descriptor-extendee extension))
                          (descriptor-full-name message)))
      (fail-linking descriptor token "\"~A\" is not an extension of \"~A\" that this file can see."
                    name (descriptor-full-name message)))
    extension))

(defun find-field-named (message name)
  "The field of MESSAGE called NAME, or NIL.  A group also goes by the name of
its type."
  (or (find name (message-descriptor-fields message) :key #'descriptor-name :test #'string=)
      (find-if (lambda (field)
                 (and (eq (field-descriptor-type field) :group)
                      (string= name (descriptor-name (field-descriptor-reference field)))))
               (message-descriptor-fields message))))

(defun find-option-field (schema descriptor message name token)
  "The field of MESSAGE that NAME, a string or a list of one string, refers to."
  (cond ((consp name) (find-extension schema (first name) descriptor message token))
        ((find-field-named message name))
        (t (fail-linking descriptor token "\"~A\" has no option or field called \"~A\"."
                         (descriptor-full-name message) name))))

(defun interpret-entries (schema descriptor message entries)
  "The interpreted form of ENTRIES, a message value for MESSAGE, in reverse."
  (let ((values '()))
    (dolist (entry entries values)
      (let ((name (entry-name entry)))
        (if (and (consp name) (find #\/ (first name)))
            (push (interpret-any schema descriptor message entry) values)
            (let ((field (find-option-field schema descriptor message name (entry-token entry)))
                  (literal (entry-value entry)))
              (when (and (singular-p field) (assoc field values))
                (fail-linking descriptor (entry-token entry) "\"~A\" is set twice."
                              (descriptor-name field)))
              (when (and (singular-p field) (eq (literal-kind literal) :list))
                (fail-linking descriptor (literal-token literal) "\"~A\" takes one value."
                              (descriptor-name field)))
              (dolist (element (if (eq (literal-kind literal) :list)
                                   (literal-value literal)
                                   (list literal)))
                (push (cons field (interpret-literal schema descriptor field element
                                                     (format nil "\"~A\"" (descriptor-name field))))
                      values))))))))

(defun interpret-any (schema descriptor message entry)
  "The interpreted form of ENTRY, a message in an Any behind its type's URL: a
pair of MESSAGE's type_url field and a list of the URL and the message."
  (let* ((url (first (entry-name entry)))
         (name (subseq url (1+ (position #\/ url :from-end t))))
         (type (resolve-name schema (concatenate 'string "." name) descriptor
                             (file-descriptor-option-files
                              (or (descriptor-file descriptor) descriptor)))))
    (unless (string= (descriptor-full-name message) "google.protobuf.Any")
      (fail-linking descriptor (entry-token entry) "Only a google.protobuf.Any can hold \"[~A]\"."
                    url))
    (unless (message-descriptor-p type)
      (fail-linking descriptor (entry-token entry) "\"~A\" is not a message type." name))
    (unless (eq (literal-kind (entry-value entry)) :message)
      (fail-linking descriptor (entry-token entry) "\"[~A]\" must be followed by a message." url))
    (cons (find-field-named message "type_url")
          (list url (in-written-order
                     (interpret-entries schema descriptor type
                                        (literal-value (entry-value entry))))))))

(defun in-written-order (values)
  "VALUES, interpreted options collected in reverse at every level, in order."
  (let ((ordered (reverse values)))
    (dolist (pair ordered ordered)
      (when (member (field-descriptor-type (car pair)) '(:message :group))
        (setf (cdr pair) (in-written-order (cdr pair)))))))

(defun interpret-option (schema descriptor option message values)
  "Add OPTION of DESCRIPTOR to VALUES, interpreted options in reverse order of
the message type MESSAGE, and return them."
  (labels ((add (parts message values)
             (let* ((field (find-option-field schema descriptor message (first parts)
                                              (option-token option)))
                    (pair (and (singular-p field) (assoc field values))))
               (cond ((rest parts)
                      (unless (and (singular-p field)
                                   (member (field-descriptor-type field) '(:message :group)))
                        (fail-linking descriptor (option-token option)
                                      "Option \"~A\" goes inside \"~A\", which isn't a single message."
                                      (written-name option) (descriptor-name field)))
                      (unless pair
                        (setf pair (cons field '()))
                        (push pair values))
                      (setf (cdr pair)
                            (add (rest parts) (field-descriptor-reference field) (cdr pair)))
                      values)
                     (pair
                      (fail-linking descriptor (option-token option) "Option \"~A\" is set twice."
                                    (written-name option)))
                     (t (acons field
                               (interpret-literal schema descriptor field (option-literal option)
                                                  (format nil "Option \"~A\"" (written-name option)))
                               values))))))
    (add (option-name option) message values)))

(defun interpret-options (schema descriptor)
  "Interpret the options of DESCRIPTOR."
  (when (descriptor-options descriptor)
    (let ((message (options-message schema descriptor))
          (values '()))
      (dolist (option (descriptor-options descriptor))
        (when (equal (first (option-name option)) "uninterpreted_option")
          (fail-linking descriptor (option-token option)
                        "Option \"uninterpreted_option\" is for protoc's own use."))
        (setf values (interpret-option schema descriptor option message values)))
      (setf (descriptor-option-values descriptor) (in-written-order values)))))

;;; Features.  They are property lists that share their parents' tails, from the
;;; defaults of the file's edition down to each declaration.

(defparameter *known-features*
  '(("field_presence" :field-presence
     ("EXPLICIT" . :explicit) ("IMPLICIT" . :implicit) ("LEGACY_REQUIRED" . :legacy-required))
    ("enum_type" :enum-type ("OPEN" . :open) ("CLOSED" . :closed))
    ("repeated_field_encoding" :repeated-field-encoding
     ("PACKED" . :packed) ("EXPANDED" . :expanded))
    ("utf8_validation" :utf8-validation ("VERIFY" . :verify) ("NONE" . :none))
    ("message_encoding" :message-encoding
     ("LENGTH_PREFIXED" . :length-prefixed) ("DELIMITED" . :delimited))
    ("json_format" :json-format ("ALLOW" . :allow) ("LEGACY_BEST_EFFORT" . :legacy-best-effort))
    ("enforce_naming_style" :enforce-naming-style
     ("STYLE2024" . :style2024) ("STYLE_LEGACY" . :style-legacy) ("STYLE2026" . :style2026))
    ("default_symbol_visibility" :default-symbol-visibility
     ("EXPORT_ALL" . :export-all) ("EXPORT_TOP_LEVEL" . :export-top-level)
     ("LOCAL_ALL" . :local-all) ("STRICT" . :strict))
    ("enforce_proto_limits" :enforce-proto-limits
     ("LEGACY_NO_EXPLICIT_LIMITS" . :legacy-no-explicit-limits)
     ("PROTO_LIMITS2026" . :proto-limits2026)))
  "The features of descriptor.proto's FeatureSet and their values.")

(defparameter *feature-defaults*
  '((998 :field-presence :explicit :enum-type :closed :repeated-field-encoding :expanded
     :utf8-validation :none :message-encoding :length-prefixed :json-format :legacy-best-effort
     :enforce-naming-style :style-legacy :default-symbol-visibility :export-all
     :enforce-proto-limits :legacy-no-explicit-limits)
    (999 :field-presence :implicit :enum-type :open :repeated-field-encoding :packed
     :utf8-validation :verify :message-encoding :length-prefixed :json-format :allow
     :enforce-naming-style :style-legacy :default-symbol-visibility :export-all
     :enforce-proto-limits :legacy-no-explicit-limits)
    (1000 :field-presence :explicit :enum-type :open :repeated-field-encoding :packed
     :utf8-validation :verify :message-encoding :length-prefixed :json-format :allow
     :enforce-naming-style :style-legacy :default-symbol-visibility :export-all
     :enforce-proto-limits :legacy-no-explicit-limits)
    (1001 :field-presence :explicit :enum-type :open :repeated-field-encoding :packed
     :utf8-validation :verify :message-encoding :length-prefixed :json-format :allow
     :enforce-naming-style :style2024 :default-symbol-visibility :export-top-level
     :enforce-proto-limits :legacy-no-explicit-limits)
    (1002 :field-presence :explicit :enum-type :open :repeated-field-encoding :packed
     :utf8-validation :verify :message-encoding :length-prefixed :json-format :allow
     :enforce-naming-style :style2026 :default-symbol-visibility :strict
     :enforce-proto-limits :proto-limits2026))
  "The features of each edition, as descriptor.proto gives them.")

(defun feature (descriptor name)
  "The value that the feature NAME, a keyword, has for DESCRIPTOR."
  (getf (descriptor-features descriptor) name))

(defun edition-of (descriptor)
  "The edition of the file that DESCRIPTOR is in."
  (file-descriptor-edition (or (descriptor-file descriptor) descriptor)))

(defun explicit-features (descriptor)
  "The features written for DESCRIPTOR itself, as a property list.  Those for
one language, which are extensions, are left out."
  (loop for (field . value) in (option-value (descriptor-option-values descriptor) "features")
        for (nil key . values) = (assoc (descriptor-name field) *known-features* :test #'string=)
        when (and key (not (field-descriptor-extendee field)))
          append (list key
                       (or (cdr (assoc (descriptor-name value) values :test #'string=))
                           (fail-linking descriptor (feature-token descriptor) "Feature \"~A\" can't be ~A."
                                         (descriptor-name field) (descriptor-name value))))))

(defun feature-token (descriptor)
  "Where the first feature of DESCRIPTOR is written, or NIL if it has none."
  (let ((option (find "features" (descriptor-options descriptor)
                      :test #'equal :key (lambda (option) (first (option-name option))))))
    (and option (option-token option))))

(defun option-token-for (descriptor field)
  "Where the first option of DESCRIPTOR that sets FIELD is written, or NIL."
  (let ((option (find-if (lambda (option)
                           (let ((name (first (option-name option))))
                             (if (consp name)
                                 (field-descriptor-extendee field)
                                 (string= name (descriptor-name field)))))
                         (descriptor-options descriptor))))
    (and option (option-token option))))

(defun check-option-fields (descriptor values &optional token)
  "Refuse an option in VALUES that the edition of DESCRIPTOR's file doesn't have,
or that isn't for declarations like DESCRIPTOR.  TOKEN is where they are written,
if they are inside another option."
  (let ((edition (edition-of descriptor))
        (target (nth-value 1 (option-target descriptor))))
    (loop for (field . value) in values
          for place = (or token (option-token-for descriptor field))
          for settings = (descriptor-option-values field)
          for targets = (all-option-values settings "targets")
          do (flet ((limit (name)
                      (let ((limit (option-value settings "feature_support" name)))
                        (and limit (enum-value-descriptor-number limit)))))
               (let ((introduced (limit "edition_introduced"))
                     (removed (limit "edition_removed")))
                 (when (and introduced (< edition introduced))
                   (fail-linking descriptor place "This file's edition doesn't have the option \"~A\" yet."
                                 (descriptor-name field)))
                 (when (and removed (>= edition removed))
                   (fail-linking descriptor place "This file's edition has the option \"~A\" no more."
                                 (descriptor-name field)))))
             (when (and (field-descriptor-extendee field)
                        (eq (descriptor-file field) (or (descriptor-file descriptor) descriptor))
                        (string= (descriptor-full-name (field-descriptor-extendee field))
                                 "google.protobuf.FeatureSet"))
               (fail-linking descriptor place
                             "The feature \"~A\" can't be used in the file that defines it."
                             (descriptor-name field)))
             (when (and targets (not (member target targets :key #'descriptor-name :test #'string=)))
               (fail-linking descriptor place "The option \"~A\" can't be set here."
                             (descriptor-name field)))
             (when (string= (option-field-name field) "features")
               (check-option-fields descriptor value place)))))

(defun legacy-features (field)
  "The features that proto2 and proto3 say in other ways for FIELD."
  (multiple-value-bind (packed-p set-p) (option-value (descriptor-option-values field) "packed")
    (append (when (eq (field-descriptor-label field) :required)
              '(:field-presence :legacy-required))
            (when (field-descriptor-optional-keyword-p field)
              '(:field-presence :explicit))
            (when (eq (field-descriptor-type field) :group)
              '(:message-encoding :delimited))
            (cond (packed-p '(:repeated-field-encoding :packed))
                  (set-p '(:repeated-field-encoding :expanded))))))

(defun resolve-features (descriptor)
  "Give DESCRIPTOR its features, and a field what follows from them."
  (let ((explicit (explicit-features descriptor))
        (legacy-p (<= (edition-of descriptor) +edition-proto3+)))
    (when (and legacy-p (option-value (descriptor-option-values descriptor) "features"))
      (fail-linking descriptor (feature-token descriptor) "Only editions have features."))
    (check-option-fields descriptor (descriptor-option-values descriptor))
    (setf (descriptor-features descriptor)
          (append explicit
                  (when (and legacy-p (field-descriptor-p descriptor))
                    (legacy-features descriptor))
                  (cond ((file-descriptor-p descriptor)
                         (rest (assoc (file-descriptor-edition descriptor) *feature-defaults*)))
                        ((and (field-descriptor-p descriptor) (field-descriptor-oneof descriptor))
                         (descriptor-features (field-descriptor-oneof descriptor)))
                        (t (descriptor-features (descriptor-parent descriptor))))))
    (when (field-descriptor-p descriptor)
      (apply-features descriptor))))

(defun packable-p (field)
  "True if the values of FIELD can be written packed."
  (and (not (singular-p field))
       (not (member (field-descriptor-type field) '(:string :bytes :message :group)))))

(defun map-field-p (field)
  "True if FIELD is a map."
  (let ((reference (field-descriptor-reference field)))
    (and (message-descriptor-p reference) (message-descriptor-map-entry-p reference))))

(defun apply-features (field)
  "Set what FIELD's features decide: whether it is required, delimited, packed."
  (when (and (singular-p field) (eq (feature field :field-presence) :legacy-required))
    (setf (field-descriptor-label field) :required))
  (when (and (eq (field-descriptor-type field) :message)
             (eq (feature field :message-encoding) :delimited)
             (not (map-field-p field))
             (not (and (message-descriptor-p (descriptor-parent field))
                       (message-descriptor-map-entry-p (descriptor-parent field)))))
    (setf (field-descriptor-type field) :group))
  (setf (field-descriptor-packed-p field)
        (and (packable-p field) (eq (feature field :repeated-field-encoding) :packed))))

(defun presence (field)
  "How FIELD can be unset: :REQUIRED, :EXPLICIT, :IMPLICIT, or NIL if repeated."
  (cond ((not (singular-p field)) nil)
        ((eq (field-descriptor-label field) :required) :required)
        ((or (field-descriptor-oneof field) (field-descriptor-extendee field)
             (member (field-descriptor-type field) '(:message :group)))
         :explicit)
        (t (feature field :field-presence))))

(defun closed-enum-p (enum)
  "True if ENUM holds only the values it declares."
  (eq (feature enum :enum-type) :closed))
