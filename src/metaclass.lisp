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
;;;
;;; An unset field is an unbound slot.  Reading it gives the default and leaves
;;; it unset.  Only direct slot definitions carry the options: the fields of a
;;; class are gathered from its precedence list, so nothing depends on how a
;;; Lisp computes effective slot definitions.

(defclass message-class (standard-class)
  ((class-layout :initform nil :accessor cached-layout
                 :documentation "The LAYOUT of this class, once it has been computed."))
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
   (field-verify :initarg :verify-utf-8 :documentation "Whether strings have to be UTF-8."))
  (:documentation "A direct slot definition that describes a field.  An option that
wasn't given leaves its slot unbound."))

(defparameter *field-options*
  '((:number . field-number) (:field-type . field-type) (:label . field-label)
    (:default . field-default) (:oneof . field-oneof) (:presence . field-presence)
    (:packed . field-packed) (:delimited . field-delimited) (:verify-utf-8 . field-verify))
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

(defun field-problem (options)
  "What is wrong with OPTIONS, the property list of a field's slot, or NIL."
  (destructuring-bind (&key (number nil number-p) (field-type nil field-type-p) (label :optional)
                         (default nil default-p) oneof (presence :explicit)
                       &allow-other-keys)
      options
    (declare (ignore default))
    (let ((plural-p (or (eq label :repeated) (map-type-p field-type))))
      (cond ((not number-p) "a field needs a :NUMBER")
            ((not (typep number `(integer 1 ,+max-field-number+)))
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
            ((and default-p plural-p) "a repeated field or a map can't have a default")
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
  (let ((numbers '()))
    (dolist (options slots)
      (when (loop for (key) on options by #'cddr thereis (assoc key *field-options*))
        (let ((problem (or (field-problem options)
                           (let ((other (assoc (getf options :number) numbers)))
                             (and other
                                  (format nil "it has the number of ~S" (cdr other)))))))
          (when problem
            (error 'invalid-field-definition :class-name class-name :slot-name (getf options :name)
                                             :reason problem))
          (push (cons (getf options :number) (getf options :name)) numbers))))))

;;; The layout of a class: what the codec needs to know, found once

(defstruct (field (:copier nil) (:predicate nil))
  "A field of a message class.  Its KIND is :SCALAR, :MESSAGE or :ENUM, the last
two with the class or the ENUM as the REFERENT, or NIL until its type is defined.
A map has the field for its values, number 2 of each entry, as the VALUE-FIELD."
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
  (value-field nil :read-only t)
  (kind nil :type symbol)
  (referent nil))

(defstruct (layout (:copier nil) (:predicate nil))
  "The fields of a message class, in order of field number."
  (fields #() :type simple-vector :read-only t)
  (by-name (make-hash-table :test 'eq) :type hash-table :read-only t)
  (by-number (make-hash-table) :type hash-table :read-only t))

(defun slot-field (slot)
  "The FIELD that SLOT, a FIELD-SLOT, describes."
  (let* ((type (slot-fact slot 'field-type))
         (map-p (map-type-p type))
         (name (c2mop:slot-definition-name slot))
         (verify-p (slot-fact slot 'field-verify t)))
    (make-field :name name
                :number (slot-fact slot 'field-number)
                :type (if map-p (third type) type)
                :key-type (and map-p (second type))
                :label (if map-p :map (slot-fact slot 'field-label :optional))
                :oneof (slot-fact slot 'field-oneof)
                :default (slot-fact slot 'field-default)
                :default-p (slot-boundp slot 'field-default)
                :implicit-p (eq (slot-fact slot 'field-presence) :implicit)
                :packed-p (slot-fact slot 'field-packed t)
                :delimited-p (slot-fact slot 'field-delimited)
                :value-field (and map-p (make-field :name name :number 2 :type (third type)
                                                    :verify-p verify-p))
                :verify-p verify-p)))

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

(defun singular-field-p (field)
  "True if FIELD holds one value, not a vector or a map."
  (not (member (field-label field) '(:repeated :map))))

(defun compute-layout (class)
  "The LAYOUT of the message class CLASS, inherited fields included."
  (c2mop:ensure-finalized class)
  (let ((by-name (make-hash-table :test 'eq))
        (by-number (make-hash-table))
        (fields '()))
    (dolist (ancestor (c2mop:class-precedence-list class))
      (when (typep ancestor 'message-class)
        (dolist (slot (c2mop:class-direct-slots ancestor))
          (let ((name (c2mop:slot-definition-name slot)))
            (when (and (typep slot 'field-slot) (not (gethash name by-name)))
              (let* ((field (slot-field slot))
                     (other (gethash (field-number field) by-number)))
                (when other
                  (error 'invalid-field-definition
                         :class-name (class-name class) :slot-name name
                         :reason (format nil "it has the number of ~S" (field-name other))))
                (setf (gethash name by-name) field
                      (gethash (field-number field) by-number) field)
                (push field fields)))))))
    (make-layout :fields (sort (coerce fields 'simple-vector) #'< :key #'field-number)
                 :by-name by-name :by-number by-number)))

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

(defun forget-layout (class)
  "Forget the computed LAYOUT of CLASS and of every class below it."
  (setf (cached-layout class) nil)
  (mapc #'forget-layout (c2mop:class-direct-subclasses class)))
;;; Setting one member of a oneof clears the others.  Each writer of such a
;;; slot gets an :AFTER method for its class.  Setting a slot by name, with
;;; (SETF SLOT-VALUE), goes round it.

(defun clear-oneof-siblings (message name)
  "Make unbound every slot of MESSAGE in the same oneof as slot NAME but NAME."
  (let* ((class (class-of message))
         (field (find-field class name)))
    (when (and field (field-oneof field))
      (loop for other across (layout-fields (class-layout class))
            when (and (eq (field-oneof other) (field-oneof field))
                      (not (eq (field-name other) name)))
              do (slot-makunbound message (field-name other))))))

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

(defmethod initialize-instance :before ((class message-class) &key name direct-slots)
  "Refuse slots that don't describe valid fields before there is a class."
  (check-slots name direct-slots))

(defmethod initialize-instance :after ((class message-class) &key)
  "Prepare the writers of a new message class."
  (install-oneof-writers class))

(defmethod reinitialize-instance :before ((class message-class) &key direct-slots)
  "Refuse slots that don't describe valid fields, and leave the class as it was."
  (check-slots (class-name class) direct-slots))

(defmethod reinitialize-instance :after ((class message-class) &key)
  "Forget what was computed for a redefined message class, and prepare it again."
  (forget-layout class)
  (install-oneof-writers class))

;;; Messages

(defclass message ()
  ((unknown-fields :initform nil :type (or null vector) :reader %unknown-fields
                   :documentation "The octets of the fields that decoding didn't know, or NIL."))
  (:documentation "The superclass of every message."))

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

(defmethod slot-unbound (class (message message) slot-name)
  "Read an unset field as its default, and leave it unset.  A repeated field or a
map gets an empty vector or hash table, which counts as unset until it is filled."
  (let ((field (and (typep class 'message-class) (find-field class slot-name))))
    (if (null field)
        (call-next-method)
        (values (ecase (field-label field)
                  ((:optional :required) (field-default-value field))
                  (:repeated (setf (slot-value message slot-name) (make-values)))
                  (:map (setf (slot-value message slot-name) (make-map))))))))
