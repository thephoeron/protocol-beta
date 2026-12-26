;;;; src/checks.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What a schema has to satisfy once its names, options and features are known.

(defun map-entry-field-p (field)
  "True if FIELD is the key or the value of a map's entries."
  (let ((parent (descriptor-parent field)))
    (and (message-descriptor-p parent) (message-descriptor-map-entry-p parent))))

(defun check-descriptor (descriptor)
  "Signal a SCHEMA-ERROR if DESCRIPTOR isn't valid."
  (typecase descriptor
    (file-descriptor (check-file descriptor))
    (message-descriptor (check-message descriptor))
    (field-descriptor (check-field descriptor))
    (enum-descriptor (check-enum descriptor))))

(defun check-file (file)
  "Check what FILE says for everything in it."
  (when (eq (feature file :field-presence) :legacy-required)
    (fail-linking file (feature-token file) "A file can't make every field required.")))

;;; Numbers

(defun check-numbers (descriptor items)
  "Refuse two of ITEMS, fields, enum values and ranges of DESCRIPTOR, that share
a number.  Two values of an enum may; CHECK-ALIASES sees to those."
  (flet ((start (item)
           (typecase item
             (field-descriptor (field-descriptor-number item))
             (enum-value-descriptor (enum-value-descriptor-number item))
             (t (range-descriptor-start item))))
         (end (item)
           (typecase item
             (field-descriptor (field-descriptor-number item))
             (enum-value-descriptor (enum-value-descriptor-number item))
             (t (range-descriptor-end item)))))
    ;; In order of their starts, each only has to be compared with the one before:
    ;; the first overlap ends the check.
    (let ((previous nil))
      (dolist (item (stable-sort (copy-list items) #'< :key #'start))
        (when (and previous (<= (start item) (end previous))
                   (not (and (enum-value-descriptor-p item) (enum-value-descriptor-p previous))))
          (multiple-value-bind (range other)
              (if (range-descriptor-p item) (values item previous) (values previous item))
            (cond ((not (range-descriptor-p range))
                   (fail-linking other (field-descriptor-number-token other)
                                 "Number ~D is used by \"~A\" and \"~A\"."
                                 (start other) (descriptor-name previous) (descriptor-name item)))
                  ((range-descriptor-p other)
                   (fail-linking item nil "The range from ~D to ~D overlaps another in \"~A\"."
                                 (start item) (end item) (descriptor-full-name descriptor)))
                  (t (fail-linking other nil
                                   "\"~A\" uses number ~D, which is reserved or set aside for extensions."
                                   (descriptor-name other) (start other))))))
        (setf previous item)))))

(defun check-ranges (ranges minimum maximum)
  "Refuse one of RANGES that is empty or not within MINIMUM and MAXIMUM."
  (dolist (range ranges)
    (unless (<= minimum (range-descriptor-start range) (range-descriptor-end range) maximum)
      (fail-linking range nil "A range has to go upwards, within ~D and ~D." minimum maximum))))

(defun check-reserved-names (descriptor names items)
  "Refuse a name that is twice in NAMES, reserved in DESCRIPTOR, or used by ITEMS."
  (let ((reserved (make-hash-table :test 'equal)))
    (dolist (name names)
      (when (gethash name reserved)
        (fail-linking descriptor nil "The name \"~A\" is reserved twice." name))
      (setf (gethash name reserved) t))
    (dolist (item items)
      (when (gethash (descriptor-name item) reserved)
        (fail-linking item nil "The name \"~A\" is reserved." (descriptor-name item))))))

(defun message-set-p (message)
  "True if MESSAGE has the old MessageSet encoding."
  (some (lambda (option)
          (and (equal (option-name option) '("message_set_wire_format"))
               (equal (literal-value (option-literal option)) "true")))
        (descriptor-options message)))

(defun maximum-number (message)
  "The largest number that a field or extension of MESSAGE can have."
  (if (message-set-p message) (- (ash 1 31) 2) +max-field-number+))

(defun close-ranges (message)
  "Give the ranges of MESSAGE that go to the maximum their last number."
  (dolist (range (append (message-descriptor-extension-ranges message)
                         (message-descriptor-reserved-ranges message)))
    (when (eq (range-descriptor-end range) :max)
      (setf (range-descriptor-end range) (maximum-number message)))))

;;; JSON names

(defun json-name (field)
  "The name of FIELD in JSON: its own, or lowerCamelCase."
  (or (field-descriptor-json-name field)
      (default-json-name (descriptor-name field))))

(defun check-json-names (message)
  "Refuse two fields of MESSAGE that have the same name in JSON.  proto2 allows
it for names that aren't chosen with json_name."
  (unless (option-value (descriptor-option-values message)
                        "deprecated_legacy_json_field_conflicts")
    (dolist (key (list #'json-name
                       (lambda (field) (default-json-name (descriptor-name field)))))
      (let ((names (make-hash-table :test 'equal)))
        (dolist (field (message-descriptor-fields message))
          (let* ((name (funcall key field))
                 (other (gethash name names)))
            (when (and other
                       (or (eq (feature message :json-format) :allow)
                           (and (field-descriptor-json-name field)
                                (field-descriptor-json-name other)
                                (string= (json-name field) (json-name other)))))
              (fail-linking field nil "\"~A\" and \"~A\" have the same name in JSON, \"~A\"."
                            (descriptor-name other) (descriptor-name field) name))
            (setf (gethash name names) field)))))))

;;; Messages

(defun check-message (message)
  "Check the numbers and names in MESSAGE."
  (let ((fields (message-descriptor-fields message))
        (extensions (message-descriptor-extension-ranges message))
        (reserved (message-descriptor-reserved-ranges message))
        (maximum (maximum-number message)))
    (check-ranges extensions 1 maximum)
    (check-ranges reserved 1 maximum)
    (check-numbers message (append fields extensions reserved))
    (check-reserved-names message (message-descriptor-reserved-names message) fields)
    (check-json-names message)
    (when (option-value (descriptor-option-values message) "map_entry")
      (fail-linking message nil "Write map<key, value> instead of setting map_entry."))
    (when (and (message-set-p message) fields)
      (fail-linking message nil "A MessageSet has no fields, only extensions."))
    (when (and (= (edition-of message) +edition-proto3+)
               (or extensions (message-set-p message)))
      (fail-linking message nil "proto3 has no extensions, except of the options."))))

;;; Fields

(defun option-extension-p (field)
  "True if FIELD is an extension of one of descriptor.proto's option messages."
  (let ((name (descriptor-full-name (field-descriptor-extendee field)))
        (package "google.protobuf."))
    (and (prefix-of-p package name)
         (member (subseq name (length package))
                 '("FileOptions" "MessageOptions" "FieldOptions" "OneofOptions" "EnumOptions"
                   "EnumValueOptions" "ServiceOptions" "MethodOptions" "ExtensionRangeOptions"
                   "FeatureSet" "StreamOptions" "SourceRetentionOptions")
                 :test #'string=))))

(defun check-field (field)
  "Check FIELD's number, type, label, default and features."
  (check-field-number field)
  (check-default field)
  (when (map-field-p field)
    (check-map-field field))
  (when (and (field-descriptor-extendee field) (eq (field-descriptor-label field) :required))
    (fail-linking field nil "An extension can't be required."))
  (when (and (field-descriptor-extendee field) (field-descriptor-json-name field))
    (fail-linking field nil "An extension has no json_name."))
  (when (and (field-descriptor-extendee field) (message-set-p (field-descriptor-extendee field))
             (not (and (singular-p field) (eq (field-descriptor-type field) :message))))
    (fail-linking field nil "An extension of a MessageSet holds one message."))
  (when (= (edition-of field) +edition-proto3+)
    (check-proto3-field field))
  (multiple-value-bind (packed-p set-p) (option-value (descriptor-option-values field) "packed")
    (when (and set-p (> (edition-of field) +edition-proto3+))
      (fail-linking field nil "Editions have features.repeated_field_encoding instead of packed."))
    (when (and packed-p (not (packable-p field)))
      (fail-linking field nil "Only a repeated field of numbers, booleans or enums can be packed.")))
  (when (and (not (map-entry-field-p field)) (> (edition-of field) +edition-proto3+))
    (check-field-features field))
  (when (and (eq (presence field) :implicit) (eq (field-descriptor-type field) :enum)
             (closed-enum-p (field-descriptor-reference field)))
    (fail-linking field nil "The enum \"~A\" is closed, so a field that holds it needs explicit presence."
                  (descriptor-full-name (field-descriptor-reference field)))))

(defun check-field-number (field)
  "Check that FIELD may have its number."
  (let ((number (field-descriptor-number field))
        (token (field-descriptor-number-token field))
        (extendee (field-descriptor-extendee field)))
    (cond ((and extendee
                (notany (lambda (range)
                          (<= (range-descriptor-start range) number (range-descriptor-end range)))
                        (message-descriptor-extension-ranges extendee)))
           (fail-linking field token "\"~A\" doesn't set number ~D aside for extensions."
                         (descriptor-full-name extendee) number))
          ((and (null extendee) (not (<= 1 number +max-field-number+)))
           (fail-linking field token "A field number is from 1 to ~D." +max-field-number+))
          ((<= 19000 number 19999)
           (fail-linking field token
                         "Numbers 19000 to 19999 are for Protocol Buffers' own use.")))))

(defun check-default (field)
  "Interpret the default of FIELD, and check that it may have one."
  (let ((literal (field-descriptor-default field)))
    (when literal
      (flet ((refuse (reason)
               (fail-linking field (literal-token literal) "~A can't have a default." reason)))
        (cond ((not (singular-p field)) (refuse "A repeated field"))
              ((member (field-descriptor-type field) '(:message :group)) (refuse "A message"))
              ((= (edition-of field) +edition-proto3+) (refuse "A field in proto3"))
              ((eq (presence field) :implicit) (refuse "A field without presence"))))
      (setf (field-descriptor-default field)
            (interpret-literal nil field field literal "The default")))))

(defun check-map-field (field)
  "Check that FIELD, a map, was written as one, and what it maps."
  (let ((entry (field-descriptor-reference field)))
    (when (field-descriptor-type-name field)
      (fail-linking field (field-descriptor-type-token field)
                    "\"~A\" is the type of a map's entries, which no other field can use."
                    (descriptor-full-name entry)))
    (destructuring-bind (key value) (message-descriptor-fields entry)
      (when (member (field-descriptor-type key) '(:float :double :bytes :message :group :enum))
        (fail-linking field (descriptor-token key)
                      "The keys of a map are integers, booleans or strings."))
      (when (and (eq (field-descriptor-type value) :enum)
                 (/= 0 (enum-value-descriptor-number
                        (first (enum-descriptor-enum-values (field-descriptor-reference value))))))
        (fail-linking field (descriptor-token value)
                      "An enum in a map needs 0 as the number of its first value.")))))

(defun check-proto3-field (field)
  "Refuse in FIELD what proto3 doesn't have."
  (flet ((refuse (what)
           (fail-linking field nil "proto3 has no ~A." what)))
    (cond ((eq (field-descriptor-label field) :required) (refuse "required fields"))
          ((eq (field-descriptor-type field) :group) (refuse "groups"))
          ((and (field-descriptor-extendee field) (not (option-extension-p field)))
           (refuse "extensions, except of the options"))
          ((and (eq (field-descriptor-type field) :enum)
                (closed-enum-p (field-descriptor-reference field)))
           (fail-linking field (field-descriptor-type-token field)
                         "The enum \"~A\" is closed, and proto3 uses only open ones."
                         (descriptor-full-name (field-descriptor-reference field)))))))

(defun check-field-features (field)
  "Refuse features written for FIELD that mean nothing there."
  (let ((features (explicit-features field))
        (message-p (member (field-descriptor-type field) '(:message :group))))
    (flet ((refuse-if (test name reason)
             (when (and test (getf features name))
               (fail-linking field nil "~A" reason))))
      (refuse-if (or (field-descriptor-oneof field) (not (singular-p field))
                     (field-descriptor-extendee field))
                 :field-presence
                 "Members of a oneof, repeated fields and extensions have no field_presence.")
      (refuse-if (and message-p (eq (getf features :field-presence) :implicit))
                 :field-presence "A message field can't have implicit presence.")
      (refuse-if (singular-p field) :repeated-field-encoding
                 "Only a repeated field has a repeated_field_encoding.")
      (refuse-if (and (not (packable-p field))
                      (eq (getf features :repeated-field-encoding) :packed))
                 :repeated-field-encoding
                 "Only a repeated field of numbers, booleans or enums can be packed.")
      (refuse-if (not (or (eq (field-descriptor-type field) :string)
                          (and (map-field-p field)
                               (find :string (message-descriptor-fields
                                              (field-descriptor-reference field))
                                     :key #'field-descriptor-type))))
                 :utf8-validation "Only a string field has utf8_validation.")
      (refuse-if (or (not message-p) (map-field-p field)) :message-encoding
                 "Only a message field has a message_encoding."))))

;;; Enums

(defun check-enum (enum)
  "Check the values of ENUM."
  (let ((enum-values (enum-descriptor-enum-values enum))
        (reserved (enum-descriptor-reserved-ranges enum)))
    (unless enum-values
      (fail-linking enum nil "An enum needs at least one value."))
    (unless (or (closed-enum-p enum) (zerop (enum-value-descriptor-number (first enum-values))))
      (fail-linking (first enum-values) nil "The first value of an open enum has to be 0."))
    (dolist (range reserved)
      (when (eq (range-descriptor-end range) :max)
        (setf (range-descriptor-end range) (1- (ash 1 31)))))
    (check-ranges reserved (- (ash 1 31)) (1- (ash 1 31)))
    (check-numbers enum (append enum-values reserved))
    (check-reserved-names enum (enum-descriptor-reserved-names enum) enum-values)
    (check-aliases enum)
    (check-value-names enum)
    (check-custom-json-names enum)))

(defun check-aliases (enum)
  "Refuse two values of ENUM with one number, unless it has allow_alias, and
allow_alias if there are none."
  (multiple-value-bind (alias-p set-p)
      (option-value (descriptor-option-values enum) "allow_alias")
    (let ((numbers (make-hash-table))
          (found nil))
      (dolist (value (enum-descriptor-enum-values enum))
        (let ((other (gethash (enum-value-descriptor-number value) numbers)))
          (when other
            (setf found t)
            (unless alias-p
              (fail-linking value nil "\"~A\" has the same number as \"~A\".  If that is meant, set allow_alias."
                            (descriptor-name value) (descriptor-name other))))
          (setf (gethash (enum-value-descriptor-number value) numbers) value)))
      (when (and set-p (not found))
        (fail-linking enum nil "allow_alias is set, but no two values have the same number.")))))

(defun stripped-value-name (value-name enum-name)
  "VALUE-NAME without ENUM-NAME in front, case and underscores aside, in
CamelCase: what a language may call the value."
  (let ((rest (loop with prefix = (remove #\_ enum-name)
                    with matched = 0
                    for index from 0 below (length value-name)
                    for char = (char value-name index)
                    do (cond ((char= char #\_))
                             ((= matched (length prefix)) (return (subseq value-name index)))
                             ((char-equal char (char prefix matched)) (incf matched))
                             (t (return value-name)))
                    finally (return value-name))))
    (camel-case (string-downcase rest))))

(defun check-value-names (enum)
  "Refuse two values of ENUM with different numbers whose names are the same
once stripped, which other languages do.  proto2 enums may opt out."
  (unless (and (= (edition-of enum) +edition-proto2+)
               (option-value (descriptor-option-values enum)
                             "deprecated_legacy_json_field_conflicts"))
    (let ((names (make-hash-table :test 'equal)))
      (dolist (value (enum-descriptor-enum-values enum))
        (let* ((name (stripped-value-name (descriptor-name value) (descriptor-name enum)))
               (other (gethash name names)))
          (when (and other (/= (enum-value-descriptor-number value)
                               (enum-value-descriptor-number other)))
            (fail-linking value nil "\"~A\" and \"~A\" are the same without case and the enum's name."
                          (descriptor-name other) (descriptor-name value)))
          (setf (gethash name names) value))))))

(defun custom-json-name (value)
  "What VALUE, a value of an enum, is called in JSON by its option (pb.enumvalue.json), or NIL
if it doesn't have that.  The second value is true if the option gives a name; one that
doesn't means an empty name."
  (multiple-value-bind (settings set-p)
      (option-value (descriptor-option-values value) "(pb.enumvalue.json)")
    (if (and set-p (listp settings))
        (multiple-value-bind (name name-p) (option-value settings "string")
          (if (stringp name) (values name name-p) (values "" nil)))
        (values nil nil))))

(defun written-integer (text)
  "The 32-bit integer that TEXT is when read as a decimal number, or NIL."
  (let* ((text (string-trim (map 'list #'code-char '(9 10 11 12 13 32)) text))
         (sign (if (string= text "") nil (find (char text 0) "+-")))
         (digits (subseq text (if sign 1 0)))
         (short (string-left-trim "0" digits)))
    (when (and (string/= digits "")
               (every (lambda (char) (char<= #\0 char #\9)) digits)
               (<= (length short) 10))
      (let* ((magnitude (if (string= short "") 0 (parse-integer short)))
             (integer (if (eql sign #\-) (- magnitude) magnitude)))
        (and (typep integer '(signed-byte 32)) integer)))))

(defun check-custom-json-names (enum)
  "Refuse names in JSON for the values of ENUM that could be read as another value, or that
differ between two names of one value."
  (let ((names (make-hash-table :test 'equal))
        (primaries (make-hash-table)))
    (dolist (value (enum-descriptor-enum-values enum))
      (multiple-value-bind (custom given-p) (custom-json-name value)
        (let* ((number (enum-value-descriptor-number value))
               (integer (and custom (written-integer custom)))
               (primary (or (gethash number primaries)
                            (setf (gethash number primaries) value))))
          (when (find (code-char 0) custom)
            (fail-linking value nil "The name of \"~A\" in JSON has a null character."
                          (descriptor-name value)))
          (when (and integer (/= integer number))
            (fail-linking value nil "The name of \"~A\" in JSON is a number, but not its own."
                          (descriptor-name value)))
          (unless (equal (and given-p custom)
                         (multiple-value-bind (name name-p) (custom-json-name primary)
                           (and name-p name)))
            (fail-linking value nil "\"~A\" and \"~A\" are one value, so they need the same name in JSON."
                          (descriptor-name primary) (descriptor-name value)))
          (dolist (name (list (descriptor-name value) custom))
            (let ((other (and name (gethash name names))))
              (when (and other (/= (enum-value-descriptor-number other) number))
                (fail-linking value nil "\"~A\" and \"~A\" have the same name in JSON, \"~A\"."
                              (descriptor-name other) (descriptor-name value) name))
              (when (and name (not other))
                (setf (gethash name names) value)))))))))
