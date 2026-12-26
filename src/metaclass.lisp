;;;; src/metaclass.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; Messages are instances of ordinary classes whose metaclass is
;;; MESSAGE-CLASS.  A slot with a :NUMBER option is a field; its other options
;;; say the rest.  Left out, they mean what Edition 2023 means by default:
;;;
;;;   :NUMBER        the field number
;;;   :FIELD-TYPE    a scalar type such as :INT32, the name of a message class or
;;;                  an enum, or (:MAP KEY-TYPE VALUE-TYPE)
;;;   :LABEL         :OPTIONAL (the default), :REQUIRED or :REPEATED
;;;   :DEFAULT       what an unset field reads as, if not its type's default
;;;   :ONEOF         the name of the oneof the field belongs to
;;;   :PRESENCE      :EXPLICIT (the default) or :IMPLICIT
;;;   :PACKED        whether repeated numbers are written packed; T by default
;;;   :DELIMITED     whether a message is written as a group; NIL by default
;;;   :VERIFY-UTF-8  whether a string has to be UTF-8; T by default
;;;   :SCHEMA-NAME   what the schema calls the field; by default the slot's name
;;;                  in lower case with underscores
;;;   :JSON-NAME     its name in JSON; by default the schema's in lowerCamelCase
;;;
;;; An unset field is an unbound slot.  Reading it gives the default and leaves
;;; it unset.  Only direct slot definitions carry the options: the fields of a
;;; class are gathered from its precedence list, so nothing depends on how a
;;; Lisp computes effective slot definitions.

(defclass message-class (standard-class)
  ((class-layout :initform nil :accessor cached-layout
                 :documentation "The LAYOUT of this class, once it has been computed.")
   (extensions :initform '() :accessor class-extensions
               :documentation "The FIELDs that ENSURE-EXTENSION gave this class.")
   (message-set :initform nil :accessor class-message-set
                :documentation "What the class option :MESSAGE-SET says.")
   (schema-name :initform nil :accessor class-schema-name
                :documentation "What the class option :SCHEMA-NAME says.")
   (reserved-names :initform '() :accessor class-reserved-names
                   :documentation "What the class option :RESERVED-NAMES says."))
  (:documentation "The metaclass of message classes."))

(defmethod c2mop:validate-superclass ((class message-class) (superclass standard-class))
  "Let a message class inherit from ordinary classes, as every one does from MESSAGE."
  t)

(defclass field-slot (c2mop:standard-direct-slot-definition)
  ((field-number :initarg :number :documentation "The field number.")
   (field-type :initarg :field-type :documentation "The type of the field's values.")
   (field-label :initarg :label :documentation ":OPTIONAL, :REQUIRED or :REPEATED.")
   (field-default :initarg :default :documentation "The default given.")
   (field-oneof :initarg :oneof :documentation "The name of the field's oneof.")
   (field-presence :initarg :presence :documentation ":EXPLICIT or :IMPLICIT.")
   (field-packed :initarg :packed :documentation "Whether numbers are written packed.")
   (field-delimited :initarg :delimited :documentation "Whether a message is written as a group.")
   (field-verify :initarg :verify-utf-8 :documentation "Whether strings have to be UTF-8.")
   (field-schema-name :initarg :schema-name :documentation "What the schema calls the field.")
   (field-json-name :initarg :json-name :documentation "The field's name in JSON."))
  (:documentation "A direct slot definition that describes a field.  An option that
wasn't given leaves its slot unbound."))

(defparameter *field-options*
  '((:number . field-number) (:field-type . field-type) (:label . field-label)
    (:default . field-default) (:oneof . field-oneof) (:presence . field-presence)
    (:packed . field-packed) (:delimited . field-delimited) (:verify-utf-8 . field-verify)
    (:schema-name . field-schema-name) (:json-name . field-json-name))
  "The slot options that describe a field, and the slots of FIELD-SLOT they fill.")

#+abcl
(defmethod initialize-instance :after ((slot field-slot) &rest options)
  "Keep the options.  ABCL fills only its own slots of a slot definition, and
ignores the initforms of the rest, so FIELD-SLOT has none."
  (loop for (option . fact) in *field-options*
        do (multiple-value-bind (found value tail) (get-properties options (list option))
             (declare (ignore found))
             (when tail
               (setf (slot-value slot fact) value)))))

(defun slot-fact (slot fact &optional default)
  "The option of SLOT, a FIELD-SLOT, kept in its slot FACT, or DEFAULT."
  (if (slot-boundp slot fact) (slot-value slot fact) default))

(defmethod c2mop:direct-slot-definition-class ((class message-class) &rest initargs)
  "Use FIELD-SLOT for a slot that has any field option."
  (if (loop for (key) on initargs by #'cddr
              thereis (assoc key *field-options*))
      (find-class 'field-slot)
      (call-next-method)))

;;; What the options may be

(defparameter *scalar-types*
  '(("double" . :double) ("float" . :float) ("int32" . :int32) ("int64" . :int64)
    ("uint32" . :uint32) ("uint64" . :uint64) ("sint32" . :sint32) ("sint64" . :sint64)
    ("fixed32" . :fixed32) ("fixed64" . :fixed64) ("sfixed32" . :sfixed32)
    ("sfixed64" . :sfixed64) ("bool" . :bool) ("string" . :string) ("bytes" . :bytes))
  "The names of the scalar types.")

(defun scalar-type-p (type)
  "True if TYPE is one of the scalar types."
  (and (rassoc type *scalar-types*) t))

(defun map-type-p (type)
  "True if TYPE says that a field is a map."
  (and (consp type) (eq (first type) :map)))

(defun value-type-p (type)
  "True if TYPE can be the type of one value: a scalar type, or a symbol that may
name a message class or an enum."
  (or (scalar-type-p type)
      (and type (symbolp type) (not (keywordp type)))))

(defun field-type-p (type)
  "True if TYPE can be the :FIELD-TYPE of a field."
  (if (map-type-p type)
      (and (typep type '(cons t (cons t (cons t null))))
           (scalar-type-p (second type))
           (not (member (second type) '(:float :double :bytes)))
           (value-type-p (third type)))
      (value-type-p type)))

;;; Names in the schema, which JSON and the text format use

(defun camel-case (name)
  "NAME without its underscores, each letter after one and the first in upper case."
  (with-output-to-string (out)
    (let ((up t))
      (loop for char across name
            do (cond ((char= char #\_) (setf up t))
                     (t (write-char (if up (char-upcase char) char) out)
                        (setf up nil)))))))

(defun default-json-name (name)
  "NAME without its underscores, and each letter after one in upper case."
  (let ((camel (camel-case (concatenate 'string "a" name))))
    (subseq camel 1)))

(defun default-schema-name (name)
  "What a schema most likely calls the field that is NAME, a symbol or its name, in Lisp."
  (substitute #\_ #\- (string-downcase name)))

(defun field-problem (options &optional (maximum +max-field-number+))
  "What is wrong with OPTIONS, the property list of a field's slot, or NIL.  MAXIMUM
is the largest number it can have."
  (destructuring-bind (&key (number nil number-p) (field-type nil field-type-p) (label :optional)
                         (default nil default-p) oneof (presence :explicit)
                         (schema-name "a") (json-name "a")
                       &allow-other-keys)
      options
    (let ((plural-p (or (eq label :repeated) (map-type-p field-type))))
      (cond ((not number-p) "a field needs a :NUMBER")
            ((not (typep number `(integer 1 ,maximum)))
             (format nil "~S is not a field number" number))
            ((<= 19000 number 19999)
             "the numbers from 19000 to 19999 are for Protocol Buffers' own use")
            ((not field-type-p) "a field needs a :FIELD-TYPE")
            ((not (field-type-p field-type)) (format nil "~S is not a field type" field-type))
            ((not (member label '(:optional :required :repeated)))
             (format nil "~S is not a label" label))
            ((not (member presence '(:explicit :implicit)))
             (format nil "~S is not a kind of presence" presence))
            ((not (symbolp oneof)) (format nil "~S is not the name of a oneof" oneof))
            ((not (name-p schema-name)) (format nil "~S is not a name in a schema" schema-name))
            ((not (stringp json-name)) (format nil "~S is not a name in JSON" json-name))
            ((and default-p plural-p) "a repeated field or a map can't have a default")
            ((and default-p (scalar-type-p field-type)
                  (null (ignore-errors (list (scalar-default field-type default)))))
             (format nil "~S can't be the default of a field of the type ~S" default field-type))
            ((and oneof (or plural-p (eq label :required)))
             "a member of a oneof can't be required, repeated or a map")
            ((and (map-type-p field-type) (not (eq label :optional))) "a map has no label")
            ((getf options :initfunction)
             "a field can't have an initform, because an unset one is unbound")
            ((not (eq (getf options :allocation :instance) :instance))
             "a field can't be shared by its class")))))

(defun check-slots (class-name slots)
  "Signal INVALID-FIELD-DEFINITION unless SLOTS, canonical slot specifications of
the class CLASS-NAME, describe valid fields."
  (let ((numbers (make-hash-table)))
    (dolist (options slots)
      (when (loop for (key) on options by #'cddr thereis (assoc key *field-options*))
        (let ((problem (or (field-problem options)
                           (let ((other (gethash (getf options :number) numbers)))
                             (and other (format nil "it has the number of ~S" other))))))
          (when problem
            (error 'invalid-field-definition :class-name class-name :slot-name (getf options :name)
                                             :reason problem))
          (setf (gethash (getf options :number) numbers) (getf options :name)))))))

;;; The layout of a class: what the codec needs to know, found once

(defstruct (field (:copier nil) (:predicate nil))
  "A field of a message class, or an extension of one.  Its KIND is :SCALAR, :MESSAGE
or :ENUM, the last two with the class or the ENUM as the REFERENT, or NIL until
its type is defined.  A map has the field for its values, number 2 of each entry,
as the VALUE-FIELD.  The WIRE-TYPE of a value is worked out when it is first needed.
SLOT is the effective slot definition in the class whose LAYOUT has the field."
  (name nil :type symbol :read-only t)
  (number 0 :type integer :read-only t)
  (type nil :type symbol :read-only t)
  (key-type nil :type symbol :read-only t)
  (label :optional :type symbol :read-only t)
  (oneof nil :type symbol :read-only t)
  (default nil :read-only t)
  (default-p nil :read-only t)
  (implicit-p nil :read-only t)
  (packed-p t :read-only t)
  (delimited-p nil :read-only t)
  (verify-p t :read-only t)
  (schema-name "" :type string :read-only t)
  (json-name "" :type string :read-only t)
  (extension-p nil :read-only t)
  (value-field nil :read-only t)
  (kind nil :type symbol)
  (referent nil)
  (wire-type nil :type (or null (integer 0 5)))
  (slot nil))

(defstruct (layout (:copier nil) (:predicate nil))
  "The fields and extensions of a message class, in order of field number.  BY-NAME
has only the fields, and EXTENSIONS the rest by name: a field and an extension
may have the same one.  JSON-NAMES has the fields by both their names in JSON and
in the schema.  SCHEMA-NAMES has them by the latter alone, and EXTENSION-NAMES has
the extensions.  RESERVED-NAMES are those that a schema sets aside.  With
MESSAGE-SET-P, messages have the old MessageSet encoding.  REQUIRED-P is true if a field
is required, and BARE-P if a new message has no slot to fill but those of MESSAGE."
  (fields #() :type simple-vector :read-only t)
  (by-name (make-hash-table :test 'eq) :type hash-table :read-only t)
  (by-number (make-hash-table) :type hash-table :read-only t)
  (extensions (make-hash-table :test 'eq) :type hash-table :read-only t)
  (json-names (make-hash-table :test 'equal) :type hash-table :read-only t)
  (schema-names (make-hash-table :test 'equal) :type hash-table :read-only t)
  (extension-names (make-hash-table :test 'equal) :type hash-table :read-only t)
  (reserved-names '() :type list :read-only t)
  (message-set-p nil :read-only t)
  (required-p nil :read-only t)
  (bare-p nil :read-only t))

(defun options-field (name extension-p
                      &key number field-type (label :optional) (default nil default-p) oneof
                        (presence :explicit) (packed t) delimited (verify-utf-8 t)
                        (schema-name (default-schema-name name))
                        (json-name (default-json-name schema-name)))
  "The FIELD called NAME that the options of a slot or an extension describe."
  (let ((map-p (map-type-p field-type)))
    (make-field :name name
                :number number
                :type (if map-p (third field-type) field-type)
                :key-type (and map-p (second field-type))
                :label (if map-p :map label)
                :oneof oneof
                :default (if (and default-p (scalar-type-p field-type))
                             (scalar-default field-type default)
                             default)
                :default-p default-p
                :implicit-p (eq presence :implicit)
                :packed-p packed
                :delimited-p delimited
                :value-field (and map-p (make-field :name name :number 2 :type (third field-type)
                                                    :verify-p verify-utf-8))
                :verify-p verify-utf-8
                :schema-name schema-name
                :json-name json-name
                :extension-p extension-p)))

(defun slot-field (slot)
  "The FIELD that SLOT, a FIELD-SLOT, describes."
  (apply #'options-field (c2mop:slot-definition-name slot) nil
         (loop for (option . fact) in *field-options*
               when (slot-boundp slot fact)
                 append (list option (slot-value slot fact)))))

(defun resolve-field (field)
  "Find out what FIELD's type is, if it isn't known yet, and return its kind.
Signals INVALID-FIELD-DEFINITION if the type isn't defined."
  (or (field-kind field)
      (let* ((type (field-type field))
             (enum (find-enum type))
             (class (find-class type nil)))
        (cond ((scalar-type-p type) (setf (field-kind field) :scalar))
              (enum (setf (field-referent field) enum
                          (field-kind field) :enum))
              ((typep class 'message-class)
               (setf (field-referent field) class
                     (field-kind field) :message))
              (t (error 'invalid-field-definition
                        :class-name nil :slot-name (field-name field)
                        :reason (format nil "~S is not the name of a message class or an enum"
                                        type)))))))

(defun compute-layout (class)
  "The LAYOUT of the message class CLASS, with inherited fields and extensions."
  (c2mop:ensure-finalized class)
  (let ((by-name (make-hash-table :test 'eq))
        (by-number (make-hash-table))
        (extensions (make-hash-table :test 'eq))
        (json-names (make-hash-table :test 'equal))
        (schema-names (make-hash-table :test 'equal))
        (extension-names (make-hash-table :test 'equal))
        (fields '())
        (ancestors (remove-if-not (lambda (ancestor) (typep ancestor 'message-class))
                                  (c2mop:class-precedence-list class))))
    (labels ((refuse (name reason)
               (error 'invalid-field-definition :class-name (class-name class) :slot-name name
                                                :reason reason))
             (add (name field names)
               (let ((other (gethash (field-number field) by-number)))
                 (when other
                   (refuse name (format nil "it has the number of ~S" (field-name other)))))
               (setf (gethash name names) field
                     (gethash (field-number field) by-number) field)
               (push field fields)))
      (dolist (ancestor ancestors)
        (dolist (slot (c2mop:class-direct-slots ancestor))
          (let ((name (c2mop:slot-definition-name slot)))
            (when (and (typep slot 'field-slot) (not (gethash name by-name)))
              (add name (slot-field slot) by-name)))))
      (when (and fields (some #'class-message-set ancestors))
        (refuse (field-name (first fields)) "a MessageSet has only extensions"))
      (dolist (ancestor ancestors)
        (dolist (extension (class-extensions ancestor))
          (unless (gethash (field-name extension) extensions)
            (add (field-name extension) extension extensions)))))
    (dolist (slot (c2mop:class-slots class))
      (let ((field (gethash (c2mop:slot-definition-name slot) by-name)))
        (when field
          (setf (field-slot field) slot))))
    (dolist (field fields)
      (if (field-extension-p field)
          (setf (gethash (field-schema-name field) extension-names) field)
          (setf (gethash (field-schema-name field) schema-names) field
                (gethash (field-schema-name field) json-names) field)))
    ;; A name that was meant for JSON wins.
    (dolist (field fields)
      (unless (field-extension-p field)
        (setf (gethash (field-json-name field) json-names) field)))
    (make-layout :fields (sort (coerce fields 'simple-vector) #'< :key #'field-number)
                 :by-name by-name :by-number by-number :extensions extensions
                 :json-names json-names :schema-names schema-names
                 :extension-names extension-names
                 :reserved-names (reduce #'append ancestors :key #'class-reserved-names)
                 :message-set-p (some #'class-message-set ancestors)
                 :required-p (find :required fields :key #'field-label)
                 :bare-p (notany (lambda (slot)
                                   (and (c2mop:slot-definition-initfunction slot)
                                        (not (member (c2mop:slot-definition-name slot)
                                                     '(unknown-octets extensions)))))
                                 (c2mop:class-slots class)))))

(defun class-layout (class)
  "The LAYOUT of the message class CLASS, computed the first time it is asked for."
  (or (cached-layout class)
      (setf (cached-layout class) (compute-layout class))))

(defun find-field (class name)
  "The FIELD of the message class CLASS in slot NAME, or NIL."
  (values (gethash name (layout-by-name (class-layout class)))))

(defun find-field-numbered (class number)
  "The FIELD of the message class CLASS with the field NUMBER, or NIL."
  (values (gethash number (layout-by-number (class-layout class)))))

(defun message-set-class-p (class)
  "True if the messages of the message class CLASS have the old MessageSet encoding."
  (layout-message-set-p (class-layout class)))

(defun forget-layout (class)
  "Forget the computed LAYOUT of CLASS and of every class below it."
  (setf (cached-layout class) nil)
  (mapc #'forget-layout (c2mop:class-direct-subclasses class)))
;;; Setting one member of a oneof clears the others.  Each writer of such a
;;; slot gets an :AFTER method for its class.  Setting a slot by name, with
;;; (SETF SLOT-VALUE), goes round it.

(defun clear-oneof-siblings (message name)
  "Make unbound every slot of MESSAGE in the same oneof as slot NAME but NAME.
Extensions are never in one."
  (let* ((class (class-of message))
         (field (find-field class name)))
    (when (and field (field-oneof field))
      (loop for other across (layout-fields (class-layout class))
            when (and (eq (field-oneof other) (field-oneof field))
                      (not (eq (field-name other) name)))
              do (unset-field message other)))))

(defun add-after-writer (writer class name)
  "Make WRITER, a generic function's name, clear the siblings of slot NAME in
instances of CLASS after it has set the slot, if it has no method that does."
  (let ((generic-function
          (ensure-generic-function writer :lambda-list '(value object)))
        (specializers (list (find-class t) class)))
    ;; A redefined class has it already, for the same slot.
    (when (find-method generic-function '(:after) specializers nil)
      (return-from add-after-writer))
    ;; What a method's function is called with depends on the Lisp, and
    ;; closer-mop's ENSURE-METHOD hides that except from two: LispWorks passes
    ;; the generic function's own arguments, and Clasp a list of them and a
    ;; list of the next methods.
    #+(or lispworks clasp)
    (add-method generic-function
                (make-instance 'standard-method
                               :qualifiers '(:after)
                               :specializers specializers
                               :lambda-list '(value object)
                               :function
                               #+lispworks
                               (lambda (value object &rest more)
                                 (declare (ignore value more))
                                 (clear-oneof-siblings object name))
                               #+clasp
                               (lambda (arguments next-methods)
                                 (declare (ignore next-methods))
                                 (clear-oneof-siblings (second arguments) name))))
    #-(or lispworks clasp)
    (c2mop:ensure-method generic-function
                         `(lambda (value object)
                            (declare (ignore value))
                            (clear-oneof-siblings object ',name))
                         :qualifiers '(:after)
                         :specializers specializers)))

(defun install-oneof-writers (class)
  "Give the writers of CLASS's own oneof members the method that clears the rest."
  (dolist (slot (c2mop:class-direct-slots class))
    (when (and (typep slot 'field-slot) (slot-fact slot 'field-oneof))
      (dolist (writer (c2mop:slot-definition-writers slot))
        (add-after-writer writer class (c2mop:slot-definition-name slot))))))

(defmethod initialize-instance :before ((class message-class) &key name direct-slots schema-name
                                                                reserved-names)
  "Refuse slots that don't describe valid fields before there is a class."
  (check-schema-name name schema-name)
  (check-reserved-option name reserved-names)
  (check-slots name direct-slots))

;;; Message types by the names that schemas give them, for what names a type as it
;;; goes: an Any, or an extension in the text format.

(defvar *message-types* (make-hash-table :test 'equal)
  "The message classes that have a :SCHEMA-NAME, by that name.")

(defun set-class-options (class message-set schema-name reserved-names)
  "Note what the class options :MESSAGE-SET, :SCHEMA-NAME and :RESERVED-NAMES were given
for CLASS: DEFCLASS makes a list of each."
  (flet ((value (option) (if (consp option) (first option) option)))
    (let ((name (value schema-name))
          (old (class-schema-name class)))
      (when (and old (eq (gethash old *message-types*) class))
        (remhash old *message-types*))
      (setf (class-message-set class) (value message-set)
            (class-schema-name class) name
            (class-reserved-names class) reserved-names)
      (when name
        (setf (gethash name *message-types*) class)))))

(defun check-schema-name (class-name option)
  "Refuse OPTION, what the class CLASS-NAME was given as its :SCHEMA-NAME, unless it
is a string."
  (let ((name (if (consp option) (first option) option)))
    (unless (or (null name) (name-p name))
      (error 'invalid-field-definition :class-name class-name
                                       :reason (format nil "~S is not a name in a schema" name)))))

(defun check-reserved-option (class-name option)
  "Refuse OPTION, what the class CLASS-NAME was given as its :RESERVED-NAMES, unless it
is a list of strings."
  (unless (and (listp option) (every #'stringp option))
    (error 'invalid-field-definition :class-name class-name
                                     :reason (format nil "~S are not names to reserve" option))))

(defmethod initialize-instance :after ((class message-class) &key message-set schema-name
                                                               reserved-names)
  "Prepare the writers of a new message class."
  (set-class-options class message-set schema-name reserved-names)
  (install-oneof-writers class))

(defmethod reinitialize-instance :before ((class message-class) &key direct-slots schema-name
                                                                  reserved-names)
  "Refuse slots that don't describe valid fields, and leave the class as it was."
  (check-schema-name (class-name class) schema-name)
  (check-reserved-option (class-name class) reserved-names)
  (check-slots (class-name class) direct-slots))

(defmethod reinitialize-instance :after ((class message-class) &key message-set schema-name
                                                                 reserved-names)
  "Forget what was computed for a redefined message class, and prepare it again."
  (set-class-options class message-set schema-name reserved-names)
  (forget-layout class)
  (install-oneof-writers class))

;;; Messages

(defclass message ()
  ;; UNKNOWN-FIELDS is exported, so a field could have that name.
  ((unknown-octets :initform nil :type (or null vector) :accessor %unknown-fields
                   :documentation "The octets of the fields that decoding didn't know, or NIL.")
   (extensions :initform nil :type (or null hash-table) :accessor message-extensions
               :documentation "The values of the extensions that are set, by name, or NIL."))
  (:documentation "The superclass of every message."))

(defmethod shared-initialize ((message message) slot-names &rest options)
  "Fill the slots of a new message.  Most are made by decoding, with no options and no slot
that has a value to start with, and Lisps can take milliseconds to find that out from a
class with many slots."
  (declare (ignorable options))
  (let ((class (class-of message)))
    (cond ((and (null options) (eq slot-names t) (typep class 'message-class)
                (layout-bare-p (class-layout class)))
           (unless (slot-boundp message 'unknown-octets)
             (setf (%unknown-fields message) nil))
           (unless (slot-boundp message 'extensions)
             (setf (message-extensions message) nil))
           message)
          (t (call-next-method)))))

(defun message-class-of (message)
  "The class of MESSAGE.  Signals a TYPE-ERROR if it isn't a message."
  (let ((class (class-of message)))
    (if (typep class 'message-class)
        class
        (error 'type-error :datum message :expected-type 'message))))

(defun type-default (type)
  "What an unset field of the scalar TYPE reads as."
  (case type
    (:double 0d0)
    (:float 0f0)
    ((:int32 :int64 :uint32 :uint64 :sint32 :sint64
      :fixed32 :fixed64 :sfixed32 :sfixed64)
     0)
    (:string "")
    (:bytes (make-array 0 :element-type 'octet))
    (t nil)))

(defun field-default-value (field)
  "What FIELD, which holds one value, reads as when it isn't set."
  (let ((default (field-default field)))
    (cond ((not (field-default-p field))
           (if (eq (resolve-field field) :enum)
               (enum-default (field-referent field))
               (type-default (field-type field))))
          ;; A caller may change what it is given, but not the definition.
          ((typep default 'vector) (copy-seq default))
          (t default))))

(defun make-values ()
  "An empty vector for a repeated field, which can grow."
  (make-array 0 :adjustable t :fill-pointer 0))

(defun make-map ()
  "An empty hash table for a map."
  (make-hash-table :test 'equal))

;;; The value of a field: in a slot, or in the table of extensions

;;; Finding a slot by its name takes some Lisps as long as the class has slots, so these go
;;; by the slot definition.  LispWorks has its own way with those, and keeps to names.

(defun slot-bound-p (message field)
  "True if the slot of FIELD in MESSAGE is bound."
  #-lispworks (c2mop:slot-boundp-using-class (class-of message) message (field-slot field))
  #+lispworks (slot-boundp message (field-name field)))

(defun field-bound-p (message field)
  "True if MESSAGE holds a value for FIELD."
  (if (field-extension-p field)
      (let ((table (message-extensions message)))
        (and table (nth-value 1 (gethash (field-name field) table))))
      (slot-bound-p message field)))

(defun (setf field-value) (value message field)
  "Make VALUE what MESSAGE holds for FIELD.  Clears no other member of a oneof."
  (if (field-extension-p field)
      (let ((table (or (message-extensions message)
                       (setf (message-extensions message) (make-hash-table :test 'eq)))))
        (setf (gethash (field-name field) table) value))
      (setf #-lispworks (c2mop:slot-value-using-class (class-of message) message (field-slot field))
            #+lispworks (slot-value message (field-name field))
            value)))

(defun unset-value (message field)
  "What FIELD of MESSAGE, which holds nothing for it, reads as.  A repeated field or
a map gets an empty vector or hash table, which counts as unset until it is
filled."
  (ecase (field-label field)
    ((:optional :required) (field-default-value field))
    (:repeated (setf (field-value message field) (make-values)))
    (:map (setf (field-value message field) (make-map)))))

(defun field-value (message field)
  "The value of FIELD in MESSAGE, or what it reads as if it isn't set."
  (cond ((not (field-extension-p field))
         #-lispworks (c2mop:slot-value-using-class (class-of message) message (field-slot field))
         #+lispworks (slot-value message (field-name field)))
        ((field-bound-p message field)
         (values (gethash (field-name field) (message-extensions message))))
        (t (unset-value message field))))

(defun unset-field (message field)
  "Make MESSAGE hold nothing for FIELD."
  (cond ((not (field-extension-p field))
         #-lispworks (c2mop:slot-makunbound-using-class (class-of message) message (field-slot field))
         #+lispworks (slot-makunbound message (field-name field)))
        ((message-extensions message)
         (remhash (field-name field) (message-extensions message)))))

(defmethod slot-unbound (class (message message) slot-name)
  "Read an unset field as its default, and leave it unset."
  (let ((field (and (typep class 'message-class) (find-field class slot-name))))
    (if (null field)
        (call-next-method)
        (values (unset-value message field)))))
